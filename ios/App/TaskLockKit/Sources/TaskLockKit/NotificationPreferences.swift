import Foundation

public enum NotificationCategory: String, CaseIterable, Hashable, Sendable {
    case routines
    case schedules
    case focus
    case breaks
    case streaks
    case planning
}

public struct NotificationPreferences: Codable, Equatable, Hashable, Sendable {
    public static let fieldNames = NotificationCategory.allCases.map(\.rawValue)

    public var choices: [NotificationCategory: Bool]
    public var unknownFields: [String: JSONValue]

    public init(choices: [NotificationCategory: Bool] = [:], unknownFields: [String: JSONValue] = [:]) {
        self.choices = choices
        self.unknownFields = unknownFields
    }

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

    public static func read(in store: PersistedStore) -> NotificationPreferences {
        store.value(NotificationPreferences.self, for: .notificationPrefs) ?? allOn
    }

    public static func write(_ preferences: NotificationPreferences, in store: PersistedStore) throws {
        try store.write(preferences, for: .notificationPrefs)
    }
}
