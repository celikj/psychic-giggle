import Foundation

/// A destination for the events `Telemetry` sends (ADR 0001, section 6):
/// `AptabaseClient` and `PostHogClient`, both in this package. A sink is told
/// about an event only after `Telemetry` has sanitized it and merged in the
/// cohort, the plan and the build context, so no sink can be given less.
/// Nothing in a sink may throw into the app or delay another sink.
public protocol TelemetrySink: AnyObject {
    var name: String { get }

    /// Starts the sink with what the caller knows. False when it can't run in this build (no key), and it then gets no event.
    func start(_ config: Telemetry.Config) -> Bool

    /// One event, with the properties it goes out with.
    func track(event: String, props: [String: TelemetryProp])

    /// Per-person sinks only: RevenueCat's anonymous app user ID. Says what it meant for the sink's identity.
    @discardableResult
    func identify(id: String) -> TelemetryIdentity.Action

    /// Per-person sinks only: coarse person properties (`once`: the first value wins).
    func setPersonProperties(_ props: [String: String], once: Bool)
}

extension TelemetrySink {
    /// Sinks that carry their own configuration, as both clients do, always run.
    public func start(_ config: Telemetry.Config) -> Bool { true }
    public func identify(id: String) -> TelemetryIdentity.Action { .none }
    public func setPersonProperties(_ props: [String: String], once: Bool) {}
}

/// PostHog's half of telemetry (P1-18): the same events and properties as
/// Aptabase, on a stable per-install identity, sent through PostHog's capture
/// API by a client small enough to read whole. The official iOS SDK is not
/// used: it is a heavy dependency that captures on its own by default
/// (application lifecycle, screen views, swizzling), and its device context
/// would have to be pruned on every upgrade, as the web SDK's is.
///
/// What leaves the device, per event, and nothing else: the event name, the
/// app's properties, and these of PostHog's own:
/// `$device_id` (the install's first random id), `$session_id` (a UUIDv7
/// per 30 minutes of inactivity, the form PostHog's sessions table reads),
/// `$os`, `$os_version` (the major version only), `$device_type`,
/// `country` (the region set on the device, two letters), `$timezone`,
/// `$lib`, `$lib_version`, `$insert_id`,
/// `$is_identified`, `$geoip_disable` (so no location is derived from the
/// request IP), and while the install is anonymous `$process_person_profile:
/// false` (so no person is created for it). On `$identify` only:
/// `$anon_distinct_id`, the anonymous id whose events join the person.
/// Each `app_open` is followed by a `$screen` event (`$screen_name: app`, the
/// same app properties), because PostHog's product analytics overview counts
/// only page and screen views; the app has one screen as far as it says.
/// `$set` / `$set_once` carry the person properties, and only to an
/// identified person. No URL, referrer, campaign parameter, device model,
/// screen size or language is ever added.
///
/// Identity as in `docs/telemetry.md`: a random anonymous id until RevenueCat
/// reports its app user ID, then that ID; a different RevenueCat ID later
/// starts a new person and never merges two.
///
/// Thread-safe; every method returns at once and never waits on the network.
public final class PostHogClient: TelemetrySink, @unchecked Sendable {
    public struct Config: Equatable, Sendable {
        /// PostHog's public client key (`phc_…`): it can send events, not read them.
        public var apiKey: String
        /// `https://eu.i.posthog.com` for the EU cloud.
        public var host: String
        /// The major version of the system, as `ios_major` carries it; `unknown` when it could not be read.
        public var osVersion: String
        /// Says the system and the kind of device, as PostHog's `$os` and `$device_type`, and names the device in the `User-Agent`.
        public var device: TelemetryDevice
        /// The two-letter region the device is set to (`deviceCountry()`), sent as `country`. Nil sends none.
        public var country: String?

        public init(
            apiKey: String, host: String = PostHogClient.defaultHost, osVersion: String,
            device: TelemetryDevice = .phone, country: String? = nil
        ) {
            self.apiKey = apiKey
            self.host = host
            self.osVersion = osVersion
            self.device = device
            self.country = country.flatMap(PostHogClient.countryCode)
        }
    }

    /// Who events go out under. It outlives the process in the app's defaults,
    /// so a later launch finds the same person and has nothing to identify
    /// again. If that record is ever lost, the next launch starts anonymous
    /// and is identified again with the same RevenueCat ID, which joins the
    /// same person.
    public struct Identity: Codable, Equatable, Sendable {
        /// The install's first random id. Kept when the person changes, as the web SDK keeps it.
        public var deviceId: String
        public var distinctId: String
        public var identified: Bool

        public init(deviceId: String, distinctId: String, identified: Bool) {
            self.deviceId = deviceId
            self.distinctId = distinctId
            self.identified = identified
        }
    }

    public static let defaultHost = "https://eu.i.posthog.com"

    /// The region in the device's settings, as an ISO 3166 two-letter code, or nil.
    /// It is what the person chose in Settings, not where the device is: no
    /// location is read and PostHog is still told not to derive one from the IP.
    public static func deviceCountry(_ locale: Locale = .current) -> String? {
        locale.region.flatMap { countryCode($0.identifier) }
    }

    /// Only a two-letter code passes: numeric regions such as `150` (Europe) and anything else are dropped.
    static func countryCode(_ raw: String) -> String? {
        let code = raw.uppercased()
        return code.count == 2 && code.allSatisfy({ $0.isASCII && $0.isLetter }) ? code : nil
    }
    static let capturePath = "/i/v0/e/"
    /// Outside the `CapacitorStorage.tl_*` keys, as the web layer kept PostHog's state in its own localStorage.
    public static let identityDefaultsKey = "tasklock.telemetry.identity"
    /// How long after an event PostHog keeps grouping the next one into the same session.
    public static let sessionTimeout: TimeInterval = 30 * 60
    /// Events waiting to be sent. Bounded: past this, a new event is dropped.
    public static let maxQueued = RequestQueue.maxQueued
    static let libraryName = "tasklock-swift"
    static let libraryVersion = "1.1.0"
    /// The event that stands for the app being on screen, and the screen view sent after it.
    static let foregroundEvent = "app_open"
    static let screenEvent = "$screen"
    static let screenName = "app"

    public let name = "posthog"

    private let config: Config
    private let endpoint: URL
    /// Nil keeps the identity in memory only.
    private let defaults: UserDefaults?
    private let requests: RequestQueue
    private let now: @Sendable () -> Date
    private let makeId: @Sendable () -> String
    private let makeSessionId: @Sendable (Date) -> String
    private let lock = NSRecursiveLock()

    private var identity: Identity
    private var sessionId: String?
    private var lastEventAt: Date?
    /// Person properties waiting for the next event. Never sent while anonymous.
    private var personSet: [String: String] = [:]
    private var personSetOnce: [String: String] = [:]
    /// Everything set in this process, so a new person after an ID switch gets it too.
    private var knownSet: [String: String] = [:]
    private var knownSetOnce: [String: String] = [:]

    /// - Parameters:
    ///   - defaults: Where the identity outlives the process. The app passes `.standard`.
    public init(
        config: Config,
        defaults: UserDefaults? = nil,
        transport: CaptureTransport,
        now: @escaping @Sendable () -> Date = { Date() },
        makeId: @escaping @Sendable () -> String = { UUID().uuidString.lowercased() },
        makeSessionId: @escaping @Sendable (Date) -> String = { UUIDv7.string(at: $0) },
        after: @escaping @Sendable (TimeInterval, @escaping @Sendable () -> Void) -> Void = { delay, run in
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + delay, execute: run)
        }
    ) {
        self.config = config
        // A host that does not make a URL (a typo in the one line that names the region)
        // must not trap at launch: PostHog's own host is used then.
        endpoint = URL(string: config.host + Self.capturePath) ?? URL(string: Self.defaultHost + Self.capturePath)!
        self.defaults = defaults
        self.now = now
        self.makeId = makeId
        self.makeSessionId = makeSessionId
        requests = RequestQueue(transport: transport, after: after)
        if let stored = Self.readIdentity(from: defaults) {
            identity = stored
        } else {
            identity = Self.freshIdentity(makeId)
            // Saved at once: the anonymous events of this launch can then join the person
            // when RevenueCat names it, even if the process dies before that.
            saveIdentity()
        }
    }

    // MARK: What the engine calls

    public func track(event: String, props: [String: TelemetryProp]) {
        lock.withLock {
            var set: [String: String] = [:]
            var setOnce: [String: String] = [:]
            if identity.identified {
                set = personSet
                setOnce = personSetOnce
                personSet = [:]
                personSetOnce = [:]
            }
            let date = now()
            requests.enqueue(make(event, at: date, props: props, mergedAnonymousId: nil, set: set, setOnce: setOnce))
            if event == Self.foregroundEvent {
                requests.enqueue(make(Self.screenEvent, at: date, props: props, mergedAnonymousId: nil, set: [:], setOnce: [:],
                                      own: ["$screen_name": Self.screenName]))
            }
        }
    }

    public func setPersonProperties(_ props: [String: String], once: Bool) {
        let clean = PostHogPersonProperties.sanitize(props)
        guard !clean.isEmpty else { return }
        lock.withLock {
            if once {
                // The first value wins: what is already waiting stays.
                personSetOnce.merge(clean) { kept, _ in kept }
                knownSetOnce.merge(clean) { kept, _ in kept }
            } else {
                personSet.merge(clean) { _, latest in latest }
                knownSet.merge(clean) { _, latest in latest }
            }
        }
    }

    /// RevenueCat's app user ID is known, or changed. Anything that is not a
    /// RevenueCat anonymous id is ignored, so no other identifier can get in.
    @discardableResult
    public func identify(id: String) -> TelemetryIdentity.Action {
        lock.withLock {
            let action = TelemetryIdentity.action(currentDistinctId: identity.distinctId, identified: identity.identified, revenueCatId: id)
            let newId: String
            let set: [String: String]
            let setOnce: [String: String]
            switch action {
            case .none:
                return .none
            case .identify(let person):
                newId = person
                set = personSet
                setOnce = personSetOnce
            case .switchPerson(let person):
                newId = person
                // The person properties describe this install, so the new person gets the ones already sent to the old one as well.
                set = knownSet.merging(personSet) { _, latest in latest }
                setOnce = knownSetOnce.merging(personSetOnce) { _, latest in latest }
                // An anonymous id no event went out under, and a new session: the new person starts empty, and nothing joins it to the old one.
                identity.distinctId = makeId()
                identity.identified = false
                sessionId = nil
                lastEventAt = nil
            }
            // The event goes out under the new id and names the anonymous id whose events are the person's.
            let mergedAnonymousId = identity.distinctId
            identity.distinctId = newId
            identity.identified = true
            saveIdentity()
            personSet = [:]
            personSetOnce = [:]
            requests.enqueue(make("$identify", at: now(), props: [:], mergedAnonymousId: mergedAnonymousId, set: set, setOnce: setOnce))
            return action
        }
    }

    // MARK: Requests

    private func make(
        _ event: String,
        at date: Date,
        props: [String: TelemetryProp],
        mergedAnonymousId: String?,
        set: [String: String],
        setOnce: [String: String],
        own: [String: Any] = [:]
    ) -> CaptureRequest {
        var properties: [String: Any] = [:]
        // The app's own properties. One that spells a PostHog property can't stand in for it.
        for (key, value) in props where !key.hasPrefix("$") {
            properties[key] = value.anyValue
        }
        properties["$device_id"] = identity.deviceId
        properties["$session_id"] = session(at: date)
        properties["$os"] = config.device.postHogOS
        if config.osVersion != TelemetryUsage.unknownInstall { properties["$os_version"] = config.osVersion }
        properties["$device_type"] = config.device.postHogDeviceType
        properties["$timezone"] = TimeZone.current.identifier
        if let country = config.country { properties["country"] = country }
        properties["$lib"] = Self.libraryName
        properties["$lib_version"] = Self.libraryVersion
        properties["$insert_id"] = makeId()
        properties["$is_identified"] = identity.identified
        properties["$geoip_disable"] = true
        if !identity.identified { properties["$process_person_profile"] = false }
        if let mergedAnonymousId { properties["$anon_distinct_id"] = mergedAnonymousId }
        if !set.isEmpty { properties["$set"] = set }
        if !setOnce.isEmpty { properties["$set_once"] = setOnce }
        properties.merge(own) { _, mine in mine }
        let body: [String: Any] = [
            "api_key": config.apiKey,
            "event": event,
            "distinct_id": identity.distinctId,
            "timestamp": CaptureTimestamp.string(from: date),
            "properties": properties,
        ]
        return CaptureRequest(
            url: endpoint,
            headers: ["Content-Type": "application/json", "User-Agent": config.device.userAgent],
            body: (try? JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])) ?? Data())
    }

    /// The session the event at `date` belongs to: a new one after `sessionTimeout` without an event.
    private func session(at date: Date) -> String {
        let idle = lastEventAt.map { date.timeIntervalSince($0) }
        if sessionId == nil || idle.map({ $0 > Self.sessionTimeout }) == true {
            sessionId = makeSessionId(date)
        }
        lastEventAt = date
        return sessionId ?? ""
    }

    // MARK: Identity

    private func saveIdentity() {
        defaults?.set(try? JSONEncoder().encode(identity), forKey: Self.identityDefaultsKey)
    }

    private static func freshIdentity(_ makeId: () -> String) -> Identity {
        let id = makeId()
        return Identity(deviceId: id, distinctId: id, identified: false)
    }

    /// The stored identity, when it is one this client could have written; anything else starts over anonymous.
    private static func readIdentity(from defaults: UserDefaults?) -> Identity? {
        guard let defaults, let data = defaults.data(forKey: identityDefaultsKey),
              let saved = try? JSONDecoder().decode(Identity.self, from: data),
              isStoredId(saved.deviceId),
              saved.identified ? TelemetryIdentity.isRevenueCatAnonymousId(saved.distinctId) : isStoredId(saved.distinctId)
        else { return nil }
        return saved
    }

    private static func isStoredId(_ id: String) -> Bool {
        (1...64).contains(id.count) && id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
    }
}

/// A UUID of version 7 (RFC 9562): 48 bits of Unix time in milliseconds, then
/// random bits. PostHog's sessions table takes a session's start from its id,
/// and reads only ids of this form; a random (version 4) id left every
/// session out of it.
public enum UUIDv7 {
    public static func string(at date: Date) -> String {
        var bytes = (0..<16).map { _ in UInt8.random(in: 0...255) }
        let millis = UInt64(max(0, (date.timeIntervalSince1970 * 1000).rounded(.down)))
        for index in 0..<6 {
            bytes[index] = UInt8(truncatingIfNeeded: millis >> UInt64(8 * (5 - index)))
        }
        bytes[6] = (bytes[6] & 0x0F) | 0x70
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        let hex = bytes.map { String(format: "%02x", $0) }.joined()
        let parts = [hex.prefix(8), hex.dropFirst(8).prefix(4), hex.dropFirst(12).prefix(4), hex.dropFirst(16).prefix(4), hex.dropFirst(20)]
        return parts.map(String.init).joined(separator: "-")
    }
}
