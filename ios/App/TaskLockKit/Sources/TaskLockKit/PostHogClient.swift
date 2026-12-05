import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A destination for the events `Telemetry` sends (ADR 0001, section 6): the
/// Aptabase SDK in the app target, and `PostHogClient` here. A sink is told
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
    /// Sinks that carry their own configuration, as `PostHogClient` does, always run.
    public func start(_ config: Telemetry.Config) -> Bool { true }
    public func identify(id: String) -> TelemetryIdentity.Action { .none }
    public func setPersonProperties(_ props: [String: String], once: Bool) {}
}

/// One capture request as PostHog's `/i/v0/e/` endpoint takes it.
public struct PostHogRequest: Equatable, Sendable {
    public let url: URL
    /// The JSON body.
    public let body: Data

    public init(url: URL, body: Data) {
        self.url = url
        self.body = body
    }

    /// The body read back as JSON.
    public var json: [String: Any] {
        (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
    }
}

/// Carries requests to PostHog. The app uses `PostHogURLTransport`; tests use
/// a stand-in that answers without a network.
public protocol PostHogTransport: AnyObject, Sendable {
    /// Reports the HTTP status code, or an error when no response arrived.
    func send(_ request: PostHogRequest, completion: @escaping (Result<Int, Error>) -> Void)
}

/// Sends capture requests with a session that keeps no cookies and no cache.
public final class PostHogURLTransport: PostHogTransport, @unchecked Sendable {
    private let session: URLSession

    public init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 15
        session = URLSession(configuration: configuration)
    }

    public func send(_ request: PostHogRequest, completion: @escaping (Result<Int, Error>) -> Void) {
        var urlRequest = URLRequest(url: request.url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = request.body
        session.dataTask(with: urlRequest) { _, response, error in
            if let error {
                completion(.failure(error))
            } else if let http = response as? HTTPURLResponse {
                completion(.success(http.statusCode))
            } else {
                completion(.failure(URLError(.badServerResponse)))
            }
        }.resume()
    }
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
/// `$device_id` (the install's first random id), `$session_id` (a random id
/// per 30 minutes of inactivity), `$os`, `$os_version` (the major version
/// only), `$device_type`, `$timezone`, `$lib`, `$lib_version`, `$insert_id`,
/// `$is_identified`, `$geoip_disable` (so no location is derived from the
/// request IP), and while the install is anonymous `$process_person_profile:
/// false` (so no person is created for it). On `$identify` only:
/// `$anon_distinct_id`, the anonymous id whose events join the person.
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
        /// PostHog's `$device_type`: `Mobile` or `Tablet`.
        public var deviceType: String

        public init(apiKey: String, host: String = PostHogClient.defaultHost, osVersion: String, deviceType: String) {
            self.apiKey = apiKey
            self.host = host
            self.osVersion = osVersion
            self.deviceType = deviceType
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
    static let capturePath = "/i/v0/e/"
    /// Outside the `CapacitorStorage.tl_*` keys, as the web layer kept PostHog's state in its own localStorage.
    public static let identityDefaultsKey = "tasklock.telemetry.identity"
    /// How long after an event PostHog keeps grouping the next one into the same session.
    public static let sessionTimeout: TimeInterval = 30 * 60
    /// Events waiting to be sent. Bounded: past this, a new event is dropped.
    public static let maxQueued = 100
    static let maxAttempts = 2
    static let retryDelay: TimeInterval = 2
    static let libraryName = "tasklock-swift"
    static let libraryVersion = "1.0.0"

    public let name = "posthog"

    private let config: Config
    private let endpoint: URL
    /// Nil keeps the identity in memory only.
    private let defaults: UserDefaults?
    private let transport: PostHogTransport
    private let now: @Sendable () -> Date
    private let makeId: @Sendable () -> String
    private let after: @Sendable (TimeInterval, @escaping @Sendable () -> Void) -> Void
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
    private var queue: [PostHogRequest] = []
    private var inFlight = false

    private static let timestampFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()

    /// - Parameters:
    ///   - defaults: Where the identity outlives the process. The app passes `.standard`.
    public init(
        config: Config,
        defaults: UserDefaults? = nil,
        transport: PostHogTransport,
        now: @escaping @Sendable () -> Date = { Date() },
        makeId: @escaping @Sendable () -> String = { UUID().uuidString.lowercased() },
        after: @escaping @Sendable (TimeInterval, @escaping @Sendable () -> Void) -> Void = { delay, run in
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + delay, execute: run)
        }
    ) {
        self.config = config
        endpoint = URL(string: config.host + Self.capturePath)!
        self.defaults = defaults
        self.transport = transport
        self.now = now
        self.makeId = makeId
        self.after = after
        identity = Self.readIdentity(from: defaults) ?? Self.freshIdentity(makeId)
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
            enqueue(make(event, at: now(), props: props, mergedAnonymousId: nil, set: set, setOnce: setOnce))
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
            enqueue(make("$identify", at: now(), props: [:], mergedAnonymousId: mergedAnonymousId, set: set, setOnce: setOnce))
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
        setOnce: [String: String]
    ) -> PostHogRequest {
        var properties: [String: Any] = [:]
        // The app's own properties. One that spells a PostHog property can't stand in for it.
        for (key, value) in props where !key.hasPrefix("$") {
            properties[key] = value.anyValue
        }
        properties["$device_id"] = identity.deviceId
        properties["$session_id"] = session(at: date)
        properties["$os"] = "iOS"
        if config.osVersion != TelemetryUsage.unknownInstall { properties["$os_version"] = config.osVersion }
        if !config.deviceType.isEmpty { properties["$device_type"] = config.deviceType }
        properties["$timezone"] = TimeZone.current.identifier
        properties["$lib"] = Self.libraryName
        properties["$lib_version"] = Self.libraryVersion
        properties["$insert_id"] = makeId()
        properties["$is_identified"] = identity.identified
        properties["$geoip_disable"] = true
        if !identity.identified { properties["$process_person_profile"] = false }
        if let mergedAnonymousId { properties["$anon_distinct_id"] = mergedAnonymousId }
        if !set.isEmpty { properties["$set"] = set }
        if !setOnce.isEmpty { properties["$set_once"] = setOnce }
        let body: [String: Any] = [
            "api_key": config.apiKey,
            "event": event,
            "distinct_id": identity.distinctId,
            "timestamp": Self.timestampFormatter.string(from: date),
            "properties": properties,
        ]
        return PostHogRequest(url: endpoint, body: (try? JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])) ?? Data())
    }

    /// The session the event at `date` belongs to: a new one after `sessionTimeout` without an event.
    private func session(at date: Date) -> String {
        let idle = lastEventAt.map { date.timeIntervalSince($0) }
        if sessionId == nil || idle.map({ $0 > Self.sessionTimeout }) == true {
            sessionId = makeId()
        }
        lastEventAt = date
        return sessionId ?? ""
    }

    // MARK: Sending

    private func enqueue(_ request: PostHogRequest) {
        guard queue.count < Self.maxQueued else { return }
        queue.append(request)
        pump()
    }

    /// One request at a time, in order: an event never overtakes the `$identify` before it.
    private func pump() {
        guard !inFlight, !queue.isEmpty else { return }
        let request = queue.removeFirst()
        send(request, attempt: 1)
    }

    private func send(_ request: PostHogRequest, attempt: Int) {
        inFlight = true
        transport.send(request) { [weak self] result in
            self?.delivered(request, attempt: attempt, result: result)
        }
    }

    private func delivered(_ request: PostHogRequest, attempt: Int, result: Result<Int, Error>) {
        lock.withLock {
            let retryable: Bool
            switch result {
            case .failure: retryable = true
            case .success(let code): retryable = (500...599).contains(code)
            }
            if retryable, attempt < Self.maxAttempts {
                // Later events wait: nothing may overtake this one.
                after(Self.retryDelay * Double(attempt)) { [weak self] in
                    guard let self else { return }
                    self.lock.withLock { self.send(request, attempt: attempt + 1) }
                }
                return
            }
            // Sent, refused for good (a 4xx: sending it again won't help), or given up on: best effort, like the web SDK.
            inFlight = false
            pump()
        }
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
