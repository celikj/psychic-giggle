import Foundation

/// Any JSON value, kept as it was read so it can be written back unchanged.
///
/// The item models keep the fields they do not know in one of these, and a
/// stored list keeps the elements it cannot read as one: the web layer keeps
/// both (it spreads objects when it updates them, and renders any array), so
/// this layer must never drop them when it writes.
///
/// Booleans and numbers are different values here, as in JSON: `true` is not
/// `1`. Numbers are `Double`, as in JavaScript.
public enum JSONValue: Codable, Equatable, Hashable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: Decoder) throws {
        if var list = try? decoder.unkeyedContainer() {
            var values: [JSONValue] = []
            if let count = list.count { values.reserveCapacity(count) }
            while !list.isAtEnd {
                values.append(try list.decode(JSONValue.self))
            }
            self = .array(values)
            return
        }
        if let object = try? decoder.container(keyedBy: AnyKey.self) {
            var values: [String: JSONValue] = [:]
            for key in object.allKeys {
                values[key.stringValue] = try object.decode(JSONValue.self, forKey: key)
            }
            self = .object(values)
            return
        }
        let single = try decoder.singleValueContainer()
        if single.decodeNil() {
            self = .null
        } else if let bool = try? single.decode(Bool.self) {
            self = .bool(bool)
        } else if let number = try? single.decode(Double.self) {
            self = .number(number)
        } else {
            self = .string(try single.decode(String.self))
        }
    }

    public func encode(to encoder: Encoder) throws {
        switch self {
        case .null:
            var single = encoder.singleValueContainer()
            try single.encodeNil()
        case .bool(let value):
            var single = encoder.singleValueContainer()
            try single.encode(value)
        case .number(let value):
            var single = encoder.singleValueContainer()
            try single.encode(value)
        case .string(let value):
            var single = encoder.singleValueContainer()
            try single.encode(value)
        case .array(let values):
            var list = encoder.unkeyedContainer()
            for value in values { try list.encode(value) }
        case .object(let values):
            var object = encoder.container(keyedBy: AnyKey.self)
            for (key, value) in values { try object.encode(value, forKey: AnyKey(key)) }
        }
    }

    /// The JSON value of a stored text, or nil when the text is not JSON.
    public static func parse(_ text: String?) -> JSONValue? {
        StoredJSON.decode(JSONValue.self, text)
    }
}

/// A coding key for any member name: used where the members of an object are not all known in advance.
struct AnyKey: CodingKey, Hashable {
    let stringValue: String
    var intValue: Int? { nil }

    init(_ stringValue: String) {
        self.stringValue = stringValue
    }

    init?(stringValue: String) {
        self.stringValue = stringValue
    }

    init?(intValue: Int) {
        return nil
    }
}

/// Reading and writing an object model that keeps the members it does not know.
extension KeyedDecodingContainer where K == AnyKey {
    func required<T: Decodable>(_ name: String, as type: T.Type = T.self) throws -> T {
        try decode(T.self, forKey: AnyKey(name))
    }

    /// Absent or `null`: nil. Present with the wrong type: an error, so the element is kept unread rather than changed.
    func optional<T: Decodable>(_ name: String, as type: T.Type = T.self) throws -> T? {
        try decodeIfPresent(T.self, forKey: AnyKey(name))
    }

    /// What the model keeps beside its typed fields: every member whose name is not one of `known`, and a known field stored as an explicit `null` (so that it is written back as `null`, not left out).
    func unknownMembers(excluding known: [String]) throws -> [String: JSONValue] {
        var members: [String: JSONValue] = [:]
        for key in allKeys {
            let value = try decode(JSONValue.self, forKey: key)
            if !known.contains(key.stringValue) || value == .null {
                members[key.stringValue] = value
            }
        }
        return members
    }
}

extension KeyedEncodingContainer where K == AnyKey {
    mutating func put<T: Encodable>(_ value: T, _ name: String) throws {
        try encode(value, forKey: AnyKey(name))
    }

    mutating func putIfPresent<T: Encodable>(_ value: T?, _ name: String) throws {
        try encodeIfPresent(value, forKey: AnyKey(name))
    }

    /// Writes what the model kept: every member it does not know, and an explicit `null` for a known field whose typed value is still nil (`absent`). A known field that now has a value is the model's to write.
    mutating func putUnknownMembers(_ members: [String: JSONValue], excluding known: [String], absent: [String?] = []) throws {
        for (name, value) in members where !known.contains(name) || (value == .null && absent.contains(name)) {
            try encode(value, forKey: AnyKey(name))
        }
    }
}

/// A stored list of items (`tl_tasks`, `tl_dailies`, `tl_habits`, `tl_schedules`), read element by element.
///
/// The web layer accepts any array under these keys and keeps every element.
/// So an element this build cannot read does not make the list unreadable: it
/// is kept, unread and unchanged, in its place, and written back as it was.
/// `items` are the elements that were read; `unreadableCount` says how many
/// were not, so a writer can refuse to replace a list it did not fully read.
/// Text that is not a JSON array is not a list, and does not decode.
public struct StoredList<Element: Codable & Equatable>: Codable, Equatable {
    public enum Entry: Equatable {
        case item(Element)
        case unreadable(JSONValue)
    }

    public var entries: [Entry]

    public init(entries: [Entry]) {
        self.entries = entries
    }

    public init(_ items: [Element]) {
        self.entries = items.map(Entry.item)
    }

    /// The elements that were read, in order.
    public var items: [Element] {
        entries.compactMap { if case .item(let item) = $0 { return item } else { return nil } }
    }

    /// How many elements could not be read. They are kept, and written back unchanged.
    public var unreadableCount: Int {
        entries.reduce(0) { count, entry in
            if case .unreadable = entry { return count + 1 }
            return count
        }
    }

    public var isFullyReadable: Bool { unreadableCount == 0 }

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode([JSONValue].self)
        let encoder = JSONEncoder()
        let elementDecoder = JSONDecoder()
        entries = raw.map { value in
            if let data = try? encoder.encode(value), let item = try? elementDecoder.decode(Element.self, from: data) {
                return .item(item)
            }
            return .unreadable(value)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var list = encoder.unkeyedContainer()
        for entry in entries {
            switch entry {
            case .item(let item): try list.encode(item)
            case .unreadable(let value): try list.encode(value)
            }
        }
    }
}
