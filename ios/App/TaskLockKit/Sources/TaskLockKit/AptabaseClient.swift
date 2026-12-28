import Foundation

public final class AptabaseClient: TelemetrySink, @unchecked Sendable {
    public struct Config: Equatable, Sendable {
        public var appKey: String
        public var isDebug: Bool
        public var appVersion: String
        public var locale: String
        public var device: TelemetryDevice

        public init(appKey: String, isDebug: Bool, appVersion: String, locale: String, device: TelemetryDevice = .phone) {
            self.appKey = appKey
            self.isDebug = isDebug
            self.appVersion = appVersion
            self.locale = locale
            self.device = device
        }
    }

    public static let hosts = ["US": "https://us.aptabase.com", "EU": "https://eu.aptabase.com"]
    static let eventPath = "/api/v0/event"
    public static let sessionTimeout: TimeInterval = 60 * 60
    public static let maxQueued = RequestQueue.maxQueued
    static let sdkVersion = "tasklock-swift@1.0.0"

    public let name = "aptabase"

    private let config: Config
    private let endpoint: URL
    private let now: @Sendable () -> Date
    private let makeId: @Sendable () -> String
    private let requests: RequestQueue
    private let lock = NSRecursiveLock()

    private var sessionId: String
    private var lastEventAt: Date?

    public init?(
        config: Config,
        transport: CaptureTransport,
        now: @escaping @Sendable () -> Date = { Date() },
        makeId: @escaping @Sendable () -> String = { String(format: "%08d", Int.random(in: 0..<100_000_000)) }
    ) {
        let parts = config.appKey.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, let host = Self.hosts[String(parts[1])],
              let endpoint = URL(string: host + Self.eventPath) else { return nil }
        self.config = config
        self.endpoint = endpoint
        self.now = now
        self.makeId = makeId
        requests = RequestQueue(transport: transport)
        sessionId = Self.newSessionId(at: now(), makeId)
    }

    public static func preferredLocale(
        _ preferred: [String] = Locale.preferredLanguages,
        current: String = Locale.current.identifier
    ) -> String {
        let identifier = preferred.first { !$0.isEmpty } ?? current
        let tag = identifier.lowercased().replacingOccurrences(of: "_", with: "-")
        let parts = tag.prefix { $0 != "@" }.split(separator: "-", omittingEmptySubsequences: false).prefix(3)
        let locale = parts.joined(separator: "-")
        if locale.count <= 10 { return locale }
        if parts.count == 3, isScript(parts[1]), isRegion(parts[2]) {
            let languageAndRegion = [parts[0], parts[2]].joined(separator: "-")
            if languageAndRegion.count <= 10 { return languageAndRegion }
        }
        let two = parts.prefix(2).joined(separator: "-")
        return two.count <= 10 ? two : String(parts[0].prefix(10))
    }

    private static func isScript(_ part: Substring) -> Bool {
        part.count == 4 && part.allSatisfy { $0.isASCII && $0.isLetter }
    }

    private static func isRegion(_ part: Substring) -> Bool {
        (part.count == 2 && part.allSatisfy { $0.isASCII && $0.isLetter })
            || (part.count == 3 && part.allSatisfy { $0.isASCII && $0.isNumber })
    }

    public func track(event: String, props: [String: TelemetryProp]) {
        lock.withLock {
            let at = now()
            var properties: [String: Any] = [:]
            for (key, value) in props { properties[key] = value.anyValue }
            let body: [String: Any] = [
                "timestamp": CaptureTimestamp.string(from: at),
                "sessionId": session(at: at),
                "eventName": event,
                "systemProps": [
                    "locale": config.locale,
                    "isDebug": config.isDebug,
                    "appVersion": config.appVersion,
                    "sdkVersion": Self.sdkVersion,
                ],
                "props": properties,
            ]
            requests.enqueue(CaptureRequest(
                url: endpoint,
                headers: ["Content-Type": "application/json", "App-Key": config.appKey, "User-Agent": config.device.userAgent],
                body: (try? JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])) ?? Data()
            ))
        }
    }

    private func session(at date: Date) -> String {
        if let lastEventAt, (date.timeIntervalSince(lastEventAt)).rounded(.down) > Self.sessionTimeout {
            sessionId = Self.newSessionId(at: date, makeId)
        }
        lastEventAt = date
        return sessionId
    }

    private static func newSessionId(at date: Date, _ makeId: () -> String) -> String {
        String(Int(date.timeIntervalSince1970.rounded(.down))) + makeId()
    }
}
