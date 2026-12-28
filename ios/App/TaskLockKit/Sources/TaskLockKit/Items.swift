import Foundation

public struct ToDo: Codable, Equatable, Hashable {
    public static let fieldNames = ["id", "title", "completed", "date", "priority", "isLocking"]

    public var id: String
    public var title: String
    public var completed: Bool
    public var date: String
    public var priority: Priority
    public var isLocking: Bool
    public var unknownFields: [String: JSONValue]

    public init(id: String, title: String, completed: Bool, date: String, priority: Priority, isLocking: Bool, unknownFields: [String: JSONValue] = [:]) {
        self.id = id
        self.title = title
        self.completed = completed
        self.date = date
        self.priority = priority
        self.isLocking = isLocking
        self.unknownFields = unknownFields
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        id = try c.required("id")
        title = try c.required("title")
        completed = try c.required("completed")
        date = try c.required("date")
        priority = try c.required("priority")
        isLocking = try c.required("isLocking")
        unknownFields = try c.unknownMembers(excluding: ToDo.fieldNames)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: AnyKey.self)
        try c.put(id, "id")
        try c.put(title, "title")
        try c.put(completed, "completed")
        try c.put(date, "date")
        try c.put(priority, "priority")
        try c.put(isLocking, "isLocking")
        try c.putUnknownMembers(unknownFields, excluding: ToDo.fieldNames)
    }
}

public enum Priority: Codable, Equatable, Hashable {
    case low
    case medium
    case high
    case other(String)

    public init(_ rawValue: String) {
        switch rawValue {
        case "low": self = .low
        case "medium": self = .medium
        case "high": self = .high
        default: self = .other(rawValue)
        }
    }

    public var rawValue: String {
        switch self {
        case .low: return "low"
        case .medium: return "medium"
        case .high: return "high"
        case .other(let value): return value
        }
    }

    public init(from decoder: Decoder) throws {
        self.init(try decoder.singleValueContainer().decode(String.self))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

public struct Daily: Codable, Equatable, Hashable {
    public static let fieldNames = ["id", "title", "emoji", "targetDays", "time", "isLocking", "barcode", "completedDates", "frozenDates"]

    public var id: String
    public var title: String
    public var emoji: String
    public var targetDays: [Int]
    public var time: String?
    public var isLocking: Bool
    public var barcode: String?
    public var completedDates: [String]?
    public var frozenDates: [String]?
    public var unknownFields: [String: JSONValue]

    public init(
        id: String,
        title: String,
        emoji: String,
        targetDays: [Int],
        time: String? = nil,
        isLocking: Bool,
        barcode: String? = nil,
        completedDates: [String]? = nil,
        frozenDates: [String]? = nil,
        unknownFields: [String: JSONValue] = [:]
    ) {
        self.unknownFields = unknownFields
        self.id = id
        self.title = title
        self.emoji = emoji
        self.targetDays = targetDays
        self.time = time
        self.isLocking = isLocking
        self.barcode = barcode
        self.completedDates = completedDates
        self.frozenDates = frozenDates
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        id = try c.required("id")
        title = try c.required("title")
        emoji = try c.required("emoji")
        targetDays = try c.required("targetDays")
        time = try c.optional("time")
        isLocking = try c.required("isLocking")
        barcode = try c.optional("barcode")
        completedDates = try c.optional("completedDates")
        frozenDates = try c.optional("frozenDates")
        unknownFields = try c.unknownMembers(excluding: Daily.fieldNames)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: AnyKey.self)
        try c.put(id, "id")
        try c.put(title, "title")
        try c.put(emoji, "emoji")
        try c.put(targetDays, "targetDays")
        try c.putIfPresent(time, "time")
        try c.put(isLocking, "isLocking")
        try c.putIfPresent(barcode, "barcode")
        try c.putIfPresent(completedDates, "completedDates")
        try c.putIfPresent(frozenDates, "frozenDates")
        try c.putUnknownMembers(unknownFields, excluding: Daily.fieldNames, absent: [
            time == nil ? "time" : nil, barcode == nil ? "barcode" : nil,
            completedDates == nil ? "completedDates" : nil, frozenDates == nil ? "frozenDates" : nil,
        ])
    }
}

public struct Habit: Codable, Equatable, Hashable {
    public static let fieldNames = ["id", "title", "emoji", "completedDates", "frozenDates", "color", "targetDays"]

    public var id: String
    public var title: String
    public var emoji: String
    public var completedDates: [String]?
    public var frozenDates: [String]?
    public var color: String
    public var targetDays: [Int]
    public var unknownFields: [String: JSONValue]

    public init(
        id: String,
        title: String,
        emoji: String,
        completedDates: [String]? = nil,
        frozenDates: [String]? = nil,
        color: String,
        targetDays: [Int],
        unknownFields: [String: JSONValue] = [:]
    ) {
        self.unknownFields = unknownFields
        self.id = id
        self.title = title
        self.emoji = emoji
        self.completedDates = completedDates
        self.frozenDates = frozenDates
        self.color = color
        self.targetDays = targetDays
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        id = try c.required("id")
        title = try c.required("title")
        emoji = try c.required("emoji")
        completedDates = try c.optional("completedDates")
        frozenDates = try c.optional("frozenDates")
        color = try c.required("color")
        targetDays = try c.required("targetDays")
        unknownFields = try c.unknownMembers(excluding: Habit.fieldNames)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: AnyKey.self)
        try c.put(id, "id")
        try c.put(title, "title")
        try c.put(emoji, "emoji")
        try c.putIfPresent(completedDates, "completedDates")
        try c.putIfPresent(frozenDates, "frozenDates")
        try c.put(color, "color")
        try c.put(targetDays, "targetDays")
        try c.putUnknownMembers(unknownFields, excluding: Habit.fieldNames, absent: [
            completedDates == nil ? "completedDates" : nil, frozenDates == nil ? "frozenDates" : nil,
        ])
    }
}
