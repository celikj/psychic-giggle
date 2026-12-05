import Foundation

// Models of the single values the app persists. Names and shapes are the web
// layer's (`src/lib/focusSessions.ts`, `src/hooks/useStore.ts`,
// `src/lib/telemetryUsage.ts`, `src/lib/shieldThemes.ts`); the comments on
// each say where the web layer is lenient, because the model is lenient in
// exactly those places and strict everywhere else.

/// A block of time on chosen weekdays during which the chosen apps stay blocked, independently of tasks.
public struct ScheduledBlock: Codable, Equatable, Hashable {
    public var id: String
    public var label: String?
    /// `HH:MM`. A block whose end is at or before its start runs past midnight into the next day.
    public var startTime: String
    public var endTime: String
    /// The weekdays the block starts on, 0 being Sunday.
    public var days: [Int]
    public var enabled: Bool

    public init(id: String, label: String? = nil, startTime: String, endTime: String, days: [Int], enabled: Bool) {
        self.id = id
        self.label = label
        self.startTime = startTime
        self.endTime = endTime
        self.days = days
        self.enabled = enabled
    }
}

/// A focus session: the chosen focus apps are blocked until `endsAt`.
public struct FocusSession: Codable, Equatable, Hashable {
    public var id: String
    /// Minutes.
    public var duration: Double
    public var startedAt: String
    public var endsAt: String
    public var completed: Bool

    public init(id: String, duration: Double, startedAt: String, endsAt: String, completed: Bool) {
        self.id = id
        self.duration = duration
        self.startedAt = startedAt
        self.endsAt = endsAt
        self.completed = completed
    }
}

/// Which focus session this build reported as started, and whether its end was reported yet. Telemetry only.
public struct FocusTelemetryMarker: Codable, Equatable, Hashable {
    public var id: String
    public var ended: Bool

    public init(id: String, ended: Bool) {
        self.id = id
        self.ended = ended
    }
}

/// The day's Emergency Pass: the task lock is paused until `expiresAt`.
public struct EmergencyPass: Codable, Equatable, Hashable {
    /// The local day the pass was used. There is one a day.
    public var date: String
    /// Epoch milliseconds.
    public var expiresAt: Double

    public init(date: String, expiresAt: Double) {
        self.date = date
        self.expiresAt = expiresAt
    }
}

/// The app's language. Lenient where the web layer is: a value that is not a known locale reads as English, because every lookup in the web layer falls back to English.
public enum AppLocale: String, Codable, Equatable, Hashable, CaseIterable {
    case en
    case tr

    public static let fallback: AppLocale = .en

    public init(from decoder: Decoder) throws {
        let raw = (try? decoder.singleValueContainer().decode(String.self)) ?? ""
        self = AppLocale(rawValue: raw) ?? AppLocale.fallback
    }
}

/// A saved block screen theme. Lenient the way `useShieldSettings` is: a stored value that is not the id of a theme the app has reads as the default theme.
///
/// The ids mirror `SHIELD_THEMES` in `src/lib/shieldThemes.ts` and `ShieldTheme.all` in `ios/App/ShieldConfig/ShieldTheme.swift`; the tests hold the three lists together.
public struct ShieldThemeId: Codable, Equatable, Hashable {
    public static let fallback = ShieldThemeId("ember")

    public static let knownIds: [String] = ["ember", "ocean", "forest", "dusk", "mono"]

    public let rawValue: String

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    public init(from decoder: Decoder) throws {
        let raw = (try? decoder.singleValueContainer().decode(String.self)) ?? ""
        self.init(ShieldThemeId.knownIds.contains(raw) ? raw : ShieldThemeId.fallback.rawValue)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// Whether the install's first locking item was the user's own (P1-14), so `first_shield_applied` can carry it. Telemetry only: written once, when the first locking item is created, so an install whose first item predates that build never has it.
public struct FirstLockingMarker: Codable, Equatable, Hashable {
    public var userSet: Bool

    private enum CodingKeys: String, CodingKey {
        case userSet = "user_set"
    }

    public init(userSet: Bool) {
        self.userSet = userSet
    }

    /// Lenient as `parseFirstLocking` in `src/lib/firstSession.ts`: an object whose `user_set` is a boolean, or nothing.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let userSet = Lenient.boolean(container, .userSet) else {
            throw DecodingError.dataCorruptedError(forKey: .userSet, in: container, debugDescription: "Not a first-locking marker.")
        }
        self.userSet = userSet
    }

    /// What the web layer makes of the stored text: the marker, or nil for anything it cannot use.
    public static func reading(_ text: String?) -> FirstLockingMarker? {
        StoredJSON.decode(FirstLockingMarker.self, text)
    }
}

/// Local usage counters behind the cohort properties on `appLaunched` and `app_open` (`src/lib/telemetryUsage.ts`). Stored on the device only.
///
/// Lenient exactly as `parseUsage`: a count that is missing or not a whole number reads as 0, a time or day of the wrong kind as nothing, and a record of another version as an empty record.
public struct UsageState: Codable, Equatable {
    public static let supportedVersion = 1

    /// Epoch milliseconds of the latest open (a cold start or a resume).
    public var lastOpenAt: Double?
    /// The local day `opensToday` counts.
    public var day: String?
    public var opensToday: Int
    /// Distinct local days with at least one open.
    public var activeDays: Int

    public init(lastOpenAt: Double? = nil, day: String? = nil, opensToday: Int = 0, activeDays: Int = 0) {
        self.lastOpenAt = lastOpenAt
        self.day = day
        self.opensToday = opensToday
        self.activeDays = activeDays
    }

    public static let empty = UsageState()

    private enum CodingKeys: String, CodingKey {
        case v, lastOpenAt, day, opensToday, activeDays
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard Lenient.integer(container, .v) == UsageState.supportedVersion else {
            throw DecodingError.dataCorruptedError(
                forKey: .v, in: container, debugDescription: "Not a usage record of the version this build reads."
            )
        }
        lastOpenAt = Lenient.number(container, .lastOpenAt)
        day = Lenient.string(container, .day).flatMap { Lenient.isLocalDate($0) ? $0 : nil }
        opensToday = max(0, Lenient.integer(container, .opensToday) ?? 0)
        activeDays = max(0, Lenient.integer(container, .activeDays) ?? 0)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(UsageState.supportedVersion, forKey: .v)
        try container.encodeIfPresent(lastOpenAt, forKey: .lastOpenAt)
        try container.encodeIfPresent(day, forKey: .day)
        try container.encode(opensToday, forKey: .opensToday)
        try container.encode(activeDays, forKey: .activeDays)
    }

    /// What the web layer makes of the stored text: the record, or an empty one for anything it cannot use.
    public static func reading(_ text: String?) -> UsageState {
        StoredJSON.decode(UsageState.self, text) ?? UsageState.empty
    }
}
