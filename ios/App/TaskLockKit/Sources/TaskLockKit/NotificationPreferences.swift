import Foundation

/// The kinds of reminder the Settings tab's Notifications page turns on and off one by one (roadmap P3-13). The
/// Reminders switch (`tl_notifications_enabled`) stays the master switch: with it off, none is scheduled.
public enum NotificationCategory: String, CaseIterable, Hashable, Sendable {
    /// The heads-up before a timed locking routine, and tonight's "still locked" nudge (P3-06).
    case routines
    /// A scheduled block: starting soon, started, ended.
    case schedules
    /// A focus session has ended and the apps are open.
    case focus
    /// The emergency pass: ending soon, ended.
    case breaks
    /// A streak would end tonight.
    case streaks
    /// Nothing is planned for tomorrow yet.
    case planning
}

/// `tl_notification_prefs`: which kinds of reminder are on. Native's alone (P3-13); absent on every install before
/// it, which reads as all on, so an update changes nothing until the user turns a kind off.
///
/// Stored as a JSON object of booleans by category name, holding only the kinds the user touched:
/// `{"schedules":false}`. Lenient the way the other object models are: a member this build does not know is kept and
/// written back, and a kind that is absent or `null` is on. An unreadable value reads as all on.
public struct NotificationPreferences: Codable, Equatable, Hashable, Sendable {
    public static let fieldNames = NotificationCategory.allCases.map(\.rawValue)

    /// The kinds the user set; a kind not listed is on.
    public var choices: [NotificationCategory: Bool]
    /// Fields this build does not know, and a kind stored as `null`: kept as stored and written back.
    public var unknownFields: [String: JSONValue]

    public init(choices: [NotificationCategory: Bool] = [:], unknownFields: [String: JSONValue] = [:]) {
        self.choices = choices
        self.unknownFields = unknownFields
    }

    /// Every kind on: an install that never opened the page.
    public static let allOn = NotificationPreferences()

    public func isOn(_ category: NotificationCategory) -> Bool {
        choices[category] ?? true
    }

    public func setting(_ category: NotificationCategory, on: Bool) -> NotificationPreferences {
        var copy = self
        copy.choices[category] = on
        copy.unknownFields[category.rawValue] = nil
        return copy
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        var choices: [NotificationCategory: Bool] = [:]
        for category in NotificationCategory.allCases {
            if let value = try c.optional(category.rawValue, as: Bool.self) { choices[category] = value }
        }
        self.choices = choices
        unknownFields = try c.unknownMembers(excluding: Self.fieldNames)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: AnyKey.self)
        for category in NotificationCategory.allCases {
            try c.putIfPresent(choices[category], category.rawValue)
        }
        let absent: [String?] = NotificationCategory.allCases.map { choices[$0] == nil ? $0.rawValue : nil }
        try c.putUnknownMembers(unknownFields, excluding: Self.fieldNames, absent: absent)
    }

    /// The saved choices, or all on.
    public static func read(in store: PersistedStore) -> NotificationPreferences {
        store.value(NotificationPreferences.self, for: .notificationPrefs) ?? allOn
    }

    /// Saves the choices. The reminder scheduler reads the key, so the device follows at once.
    public static func write(_ preferences: NotificationPreferences, in store: PersistedStore) throws {
        try store.write(preferences, for: .notificationPrefs)
    }
}
