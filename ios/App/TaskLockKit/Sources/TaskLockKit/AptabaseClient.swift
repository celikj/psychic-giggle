import Foundation

/// Aptabase's half of telemetry: every event with its properties, anonymous,
/// sent through Aptabase's HTTP API by a client small enough to read whole.
///
/// The official Swift SDK was tried first (#70). It always adds properties of
/// its own that the web SDK never sent: the OS name, the exact iOS version, the
/// build number and the device model identifier. This client makes the request
/// `@aptabase/web` made before P2-08b, so nothing changes for Aptabase and for
/// what `PRIVACY.md` promises: per event, the event name, the app's
/// properties, and these of Aptabase's own: the user's first preferred
/// language, the debug flag, the app version, and this client's own name and
/// version where the web SDK named itself. Aptabase groups the events of a
/// process into one session, and starts another after an hour without an
/// event.
///
/// The request is the web SDK's: `POST <host>/api/v0/event`, the app key in
/// the `App-Key` header, and a JSON body of `timestamp`, `sessionId`,
/// `eventName`, `systemProps` and `props`. The `User-Agent` names the device as
/// the web view did on a phone and a tablet, without the OS version, and is a
/// desktop Safari string on a Mac (`TelemetryDevice.userAgent`).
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
        /// The user's first preferred language, in lower case, as Aptabase keeps it (`en-us`, `tr`).
        public var locale: String
        /// Names the device to Aptabase's server, which reads the system from the `User-Agent`.
        public var device: TelemetryDevice

        public init(appKey: String, isDebug: Bool, appVersion: String, locale: String, device: TelemetryDevice = .phone) {
            self.appKey = appKey
            self.isDebug = isDebug
            self.appVersion = appVersion
            self.locale = locale
            self.device = device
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

    /// The locale the web SDK reported: `navigator.languages[0]`, the first entry of the
    /// user's preferred languages, in lower case and with a dash (`en-us`, `tr-tr`), the
    /// form Aptabase keeps. The app's own locale can differ from it when the app has no
    /// localization for that language; the preferred list is what the web view exposed.
    /// `current` stands in when the list is empty. Aptabase refuses an event whose locale is
    /// longer than ten characters, so a calendar suffix (`ja_JP@calendar=japanese`) and
    /// further parts are left off. A language, a script and a region over ten characters keep
    /// the language and the region (`es-Latn-419` is `es-419`) when the middle part really is
    /// a script (four letters) and the last a region (two letters or three digits); anything
    /// else, such as a variant (`en_US_POSIX`), keeps the first two parts as before.
    public static func preferredLocale(
        _ preferred: [String] = Locale.preferredLanguages,
        current: String = Locale.current.identifier
    ) -> String {
        let identifier = preferred.first { !$0.isEmpty } ?? current
        // A system locale identifier may use underscores.
        let tag = identifier.lowercased().replacingOccurrences(of: "_", with: "-")
        let parts = tag.prefix { $0 != "@" }.split(separator: "-", omittingEmptySubsequences: false).prefix(3)
        let locale = parts.joined(separator: "-")
        if locale.count <= 10 { return locale }
        // Too long: drop a script before a region, then cut to the first two parts, then the language.
        if parts.count == 3, isScript(parts[1]), isRegion(parts[2]) {
            let languageAndRegion = [parts[0], parts[2]].joined(separator: "-")
            if languageAndRegion.count <= 10 { return languageAndRegion }
        }
        let two = parts.prefix(2).joined(separator: "-")
        return two.count <= 10 ? two : String(parts[0].prefix(10))
    }

    /// A BCP 47 script subtag: four letters (`latn`, `hant`).
    private static func isScript(_ part: Substring) -> Bool {
        part.count == 4 && part.allSatisfy { $0.isASCII && $0.isLetter }
    }

    /// A BCP 47 region subtag: two letters or three digits (`us`, `419`).
    private static func isRegion(_ part: Substring) -> Bool {
        (part.count == 2 && part.allSatisfy { $0.isASCII && $0.isLetter })
            || (part.count == 3 && part.allSatisfy { $0.isASCII && $0.isNumber })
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
                headers: ["Content-Type": "application/json", "App-Key": config.appKey, "User-Agent": config.device.userAgent],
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
