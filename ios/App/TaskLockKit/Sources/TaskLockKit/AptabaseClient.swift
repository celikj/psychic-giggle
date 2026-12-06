import Foundation

/// Aptabase's half of telemetry: every event with its properties, anonymous,
/// sent through Aptabase's HTTP API by a client small enough to read whole.
///
/// The official Swift SDK was tried first (#70). It always adds properties of
/// its own that the web SDK never sent: the OS name, the exact iOS version, the
/// build number and the device model identifier. This client sends exactly
/// what `@aptabase/web` sent before P2-08b, so nothing changes for Aptabase
/// and for what `PRIVACY.md` promises: per event, the event name, the app's
/// properties, and these of Aptabase's own: the locale, the debug flag, the
/// app version and this client's name and version. Aptabase groups the events
/// of a process into one session, and starts another after an hour without an
/// event.
///
/// The request is the web SDK's: `POST <host>/api/v0/event`, the app key in
/// the `App-Key` header, and a JSON body of `timestamp`, `sessionId`,
/// `eventName`, `systemProps` and `props`.
///
/// Thread-safe; `track` returns at once and never waits on the network.
public final class AptabaseClient: TelemetrySink, @unchecked Sendable {
    public struct Config: Equatable, Sendable {
        /// `A-EU-…` for the EU cloud: the part after `A-` names the server.
        public var appKey: String
        /// Only a Vite dev build is debug. Aptabase hides debug events from the dashboard's default view.
        public var isDebug: Bool
        /// The app version as the web bundle's `package.json` spells it.
        public var appVersion: String
        /// The device locale as the web SDK reports it (`en-US`, `tr`).
        public var locale: String

        public init(appKey: String, isDebug: Bool, appVersion: String, locale: String) {
            self.appKey = appKey
            self.isDebug = isDebug
            self.appVersion = appVersion
            self.locale = locale
        }
    }

    /// Where each region's server is, by the middle part of the app key.
    public static let hosts = ["US": "https://us.aptabase.com", "EU": "https://eu.aptabase.com"]
    static let eventPath = "/api/v0/event"
    /// How long after an event Aptabase keeps grouping the next one into the same session.
    public static let sessionTimeout: TimeInterval = 60 * 60
    /// Events waiting to be sent. Bounded: past this, a new event is dropped.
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

    /// Nil for an app key that names no server this client knows: tracking is
    /// off then, as it is in the web SDK for an invalid key.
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

    /// The locale in the form the web SDK reports: the language, and the region when the locale has one.
    public static func localeName(_ locale: Locale = .current) -> String {
        let language = locale.language.languageCode?.identifier ?? locale.identifier
        if let region = locale.region?.identifier, !region.isEmpty { return "\(language)-\(region)" }
        return language
    }

    // MARK: What the engine calls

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
                headers: ["Content-Type": "application/json", "App-Key": config.appKey],
                body: (try? JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])) ?? Data()
            ))
        }
    }

    /// The session the event at `date` belongs to: a new one after `sessionTimeout` without an event.
    private func session(at date: Date) -> String {
        if let lastEventAt, (date.timeIntervalSince(lastEventAt)).rounded(.down) > Self.sessionTimeout {
            sessionId = Self.newSessionId(at: date, makeId)
        }
        lastEventAt = date
        return sessionId
    }

    /// The web SDK's shape: the seconds since the epoch, then an eight-digit random number.
    private static func newSessionId(at date: Date, _ makeId: () -> String) -> String {
        String(Int(date.timeIntervalSince1970.rounded(.down))) + makeId()
    }
}
