import Foundation

public protocol TelemetrySink: AnyObject {
    var name: String { get }

    func start(_ config: Telemetry.Config) -> Bool

    func track(event: String, props: [String: TelemetryProp])

    @discardableResult
    func identify(id: String) -> TelemetryIdentity.Action

    func setPersonProperties(_ props: [String: String], once: Bool)
}

extension TelemetrySink {
    public func start(_ config: Telemetry.Config) -> Bool { true }
    public func identify(id: String) -> TelemetryIdentity.Action { .none }
    public func setPersonProperties(_ props: [String: String], once: Bool) {}
}

public final class PostHogClient: TelemetrySink, @unchecked Sendable {
    public struct Config: Equatable, Sendable {
        public var apiKey: String
        public var host: String
        public var osVersion: String
        public var device: TelemetryDevice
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

    public struct Identity: Codable, Equatable, Sendable {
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

    public static func deviceCountry(_ locale: Locale = .current) -> String? {
        locale.region.flatMap { countryCode($0.identifier) }
    }

    static func countryCode(_ raw: String) -> String? {
        let code = raw.uppercased()
        return code.count == 2 && code.allSatisfy({ $0.isASCII && $0.isLetter }) ? code : nil
    }
    static let capturePath = "/i/v0/e/"
    public static let identityDefaultsKey = "tasklock.telemetry.identity"
    public static let sessionTimeout: TimeInterval = 30 * 60
    public static let maxQueued = RequestQueue.maxQueued
    static let libraryName = "tasklock-swift"
    static let libraryVersion = "1.1.0"
    static let foregroundEvent = "app_open"
    static let screenEvent = "$screen"
    static let screenName = "app"

    public let name = "posthog"

    private let config: Config
    private let endpoint: URL
    private let defaults: UserDefaults?
    private let requests: RequestQueue
    private let now: @Sendable () -> Date
    private let makeId: @Sendable () -> String
    private let makeSessionId: @Sendable (Date) -> String
    private let lock = NSRecursiveLock()

    private var identity: Identity
    private var sessionId: String?
    private var lastEventAt: Date?
    private var personSet: [String: String] = [:]
    private var personSetOnce: [String: String] = [:]
    private var knownSet: [String: String] = [:]
    private var knownSetOnce: [String: String] = [:]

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
            saveIdentity()
        }
    }

    public var identifiedId: String? {
        lock.withLock { identity.identified ? identity.distinctId : nil }
    }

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
                personSetOnce.merge(clean) { kept, _ in kept }
                knownSetOnce.merge(clean) { kept, _ in kept }
            } else {
                personSet.merge(clean) { _, latest in latest }
                knownSet.merge(clean) { _, latest in latest }
            }
        }
    }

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
                set = knownSet.merging(personSet) { _, latest in latest }
                setOnce = knownSetOnce.merging(personSetOnce) { _, latest in latest }
                identity.distinctId = makeId()
                identity.identified = false
                sessionId = nil
                lastEventAt = nil
            }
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
        let eventId = makeId()
        properties["$insert_id"] = eventId
        properties["$is_identified"] = identity.identified
        properties["$geoip_disable"] = true
        if !identity.identified { properties["$process_person_profile"] = false }
        if let mergedAnonymousId { properties["$anon_distinct_id"] = mergedAnonymousId }
        if !set.isEmpty { properties["$set"] = set }
        if !setOnce.isEmpty { properties["$set_once"] = setOnce }
        properties.merge(own) { _, mine in mine }
        let body: [String: Any] = [
            "api_key": config.apiKey,
            "uuid": eventId,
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

    private func session(at date: Date) -> String {
        let idle = lastEventAt.map { date.timeIntervalSince($0) }
        if sessionId == nil || idle.map({ $0 > Self.sessionTimeout }) == true {
            sessionId = makeSessionId(date)
        }
        lastEventAt = date
        return sessionId ?? ""
    }

    private func saveIdentity() {
        defaults?.set(try? JSONEncoder().encode(identity), forKey: Self.identityDefaultsKey)
    }

    private static func freshIdentity(_ makeId: () -> String) -> Identity {
        let id = makeId()
        return Identity(deviceId: id, distinctId: id, identified: false)
    }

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
