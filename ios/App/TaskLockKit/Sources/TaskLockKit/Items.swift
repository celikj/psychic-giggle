import Foundation

// The user's items. Field names are the ones the web layer writes
// (`Task`, `Daily` and `Habit` in `src/types.ts`), because these models
// decode its stored JSON and must write JSON it can read back unchanged.
//
// Where the web layer tolerates a missing field, the model makes it optional.
// Where it does not, a missing or mis-typed field makes the whole key fail to
// decode: the stored text is then kept as it is and simply has no typed value
// (see StoredJSON.decode), which is what the web layer does with a slot it
// cannot use.

/// A to-do. It is not called `Task` because that name belongs to the Swift standard library, and two meanings in one module would be ambiguous.
public struct ToDo: Codable, Equatable, Hashable {
    public var id: String
    public var title: String
    public var completed: Bool
    /// The local calendar day the to-do is for, `YYYY-MM-DD`.
    public var date: String
    public var priority: Priority
    /// While this to-do is open, the chosen apps stay blocked.
    public var isLocking: Bool

    public init(id: String, title: String, completed: Bool, date: String, priority: Priority, isLocking: Bool) {
        self.id = id
        self.title = title
        self.completed = completed
        self.date = date
        self.priority = priority
        self.isLocking = isLocking
    }
}

/// A to-do's priority. The form no longer offers a choice (decision D12), so
/// to-dos added since are `medium`. Older ones keep what they had, and a value
/// this build has never heard of is kept as it is rather than silently changed.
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

/// A routine that repeats on chosen weekdays.
public struct Daily: Codable, Equatable, Hashable {
    public var id: String
    public var title: String
    public var emoji: String
    /// The weekdays the routine is due on, 0 being Sunday, as the web layer counts them.
    public var targetDays: [Int]
    /// `HH:MM`, the time a timed routine starts gating apps. Nil: the routine gates all day.
    public var time: String?
    public var isLocking: Bool
    /// A barcode that has to be scanned to check the routine off.
    public var barcode: String?
    /// The local days the routine was done.
    public var completedDates: [String]?
    /// The local days a streak freeze stood in for it.
    public var frozenDates: [String]?

    public init(
        id: String,
        title: String,
        emoji: String,
        targetDays: [Int],
        time: String? = nil,
        isLocking: Bool,
        barcode: String? = nil,
        completedDates: [String]? = nil,
        frozenDates: [String]? = nil
    ) {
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
}

/// A streak the user keeps up without locking anything.
public struct Habit: Codable, Equatable, Hashable {
    public var id: String
    public var title: String
    public var emoji: String
    public var completedDates: [String]?
    public var frozenDates: [String]?
    public var color: String
    public var targetDays: [Int]

    public init(
        id: String,
        title: String,
        emoji: String,
        completedDates: [String]? = nil,
        frozenDates: [String]? = nil,
        color: String,
        targetDays: [Int]
    ) {
        self.id = id
        self.title = title
        self.emoji = emoji
        self.completedDates = completedDates
        self.frozenDates = frozenDates
        self.color = color
        self.targetDays = targetDays
    }
}
