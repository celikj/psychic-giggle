import Foundation

public struct ScheduledBlock: Codable, Equatable, Hashable {
    public static let fieldNames = ["id", "label", "startTime", "endTime", "days", "enabled"]

    public var id: String
    public var label: String?
    public var startTime: String
    public var endTime: String
    public var days: [Int]
    public var enabled: Bool
    public var snoozedUntil: String?
    public var unknownFields: [String: JSONValue]

    public init(id: String, label: String? = nil, startTime: String, endTime: String, days: [Int], enabled: Bool, snoozedUntil: String? = nil, unknownFields: [String: JSONValue] = [:]) {
        self.id = id
        self.label = label
        self.startTime = startTime
        self.endTime = endTime
        self.days = days
        self.enabled = enabled
        self.snoozedUntil = snoozedUntil
        self.unknownFields = unknownFields
    }

    private var writtenNames: [String] {
        snoozedUntil == nil ? ScheduledBlock.fieldNames : ScheduledBlock.fieldNames + ["snoozedUntil"]
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        id = try c.required("id")
        label = try c.optional("label")
        startTime = try c.required("startTime")
        endTime = try c.required("endTime")
        days = try c.required("days")
        enabled = try c.required("enabled")
        snoozedUntil = (try? c.optional("snoozedUntil", as: String.self)) ?? nil
        unknownFields = try c.unknownMembers(excluding: snoozedUntil == nil ? ScheduledBlock.fieldNames : ScheduledBlock.fieldNames + ["snoozedUntil"])
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: AnyKey.self)
        try c.put(id, "id")
        try c.putIfPresent(label, "label")
        try c.put(startTime, "startTime")
        try c.put(endTime, "endTime")
        try c.put(days, "days")
        try c.put(enabled, "enabled")
        try c.putIfPresent(snoozedUntil, "snoozedUntil")
        try c.putUnknownMembers(unknownFields, excluding: writtenNames, absent: [label == nil ? "label" : nil])
    }
}

public struct FocusSession: Codable, Equatable, Hashable {
    public static let fieldNames = ["id", "duration", "startedAt", "endsAt", "completed"]

    public var id: String
    public var duration: Double
    public var startedAt: String
    public var endsAt: String
    public var completed: Bool
    public var unknownFields: [String: JSONValue]

    public init(id: String, duration: Double, startedAt: String, endsAt: String, completed: Bool, unknownFields: [String: JSONValue] = [:]) {
        self.id = id
        self.duration = duration
        self.startedAt = startedAt
        self.endsAt = endsAt
        self.completed = completed
        self.unknownFields = unknownFields
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        id = try c.required("id")
        duration = try c.required("duration")
        startedAt = try c.required("startedAt")
        endsAt = try c.required("endsAt")
        completed = try c.required("completed")
        unknownFields = try c.unknownMembers(excluding: FocusSession.fieldNames)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: AnyKey.self)
        try c.put(id, "id")
        try c.put(duration, "duration")
        try c.put(startedAt, "startedAt")
        try c.put(endsAt, "endsAt")
        try c.put(completed, "completed")
        try c.putUnknownMembers(unknownFields, excluding: FocusSession.fieldNames)
    }
}

public struct FocusTelemetryMarker: Codable, Equatable, Hashable {
    public var id: String
    public var ended: Bool

    public init(id: String, ended: Bool) {
        self.id = id
        self.ended = ended
    }
}

public struct EmergencyPass: Codable, Equatable, Hashable {
    public static let fieldNames = ["date", "expiresAt", "uses"]

    public var date: String
    public var expiresAt: Double
    public var uses: Int?
    public var unknownFields: [String: JSONValue]

    public init(date: String, expiresAt: Double, uses: Int? = nil, unknownFields: [String: JSONValue] = [:]) {
        self.date = date
        self.expiresAt = expiresAt
        self.uses = uses
        self.unknownFields = unknownFields
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        date = try c.required("date")
        expiresAt = try c.required("expiresAt")
        uses = try c.optional("uses")
        unknownFields = try c.unknownMembers(excluding: EmergencyPass.fieldNames)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: AnyKey.self)
        try c.put(date, "date")
        try c.put(expiresAt, "expiresAt")
        try c.putIfPresent(uses, "uses")
        try c.putUnknownMembers(unknownFields, excluding: EmergencyPass.fieldNames, absent: [uses == nil ? "uses" : nil])
    }

    public func usesOn(_ day: String) -> Int {
        Self.uses(uses, of: date, on: day)
    }

    static func uses(_ uses: Int?, of date: String, on day: String) -> Int {
        date == day ? max(1, uses ?? 1) : 0
    }
}

public enum AppLocale: String, Codable, Equatable, Hashable, CaseIterable {
    case en
    case tr

    public static let fallback: AppLocale = .en

    public init(from decoder: Decoder) throws {
        let raw = (try? decoder.singleValueContainer().decode(String.self)) ?? ""
        self = AppLocale(rawValue: raw) ?? AppLocale.fallback
    }
}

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

public struct FirstLockingMarker: Codable, Equatable, Hashable {
    public var userSet: Bool

    private enum CodingKeys: String, CodingKey {
        case userSet = "user_set"
    }

    public init(userSet: Bool) {
        self.userSet = userSet
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let userSet = Lenient.boolean(container, .userSet) else {
            throw DecodingError.dataCorruptedError(forKey: .userSet, in: container, debugDescription: "Not a first-locking marker.")
        }
        self.userSet = userSet
    }

    public static func reading(_ text: String?) -> FirstLockingMarker? {
        StoredJSON.decode(FirstLockingMarker.self, text)
    }
}

public struct UsageState: Codable, Equatable {
    public static let supportedVersion = 1

    public var lastOpenAt: Double?
    public var day: String?
    public var opensToday: Int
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

    public static func reading(_ text: String?) -> UsageState {
        StoredJSON.decode(UsageState.self, text) ?? UsageState.empty
    }
}
