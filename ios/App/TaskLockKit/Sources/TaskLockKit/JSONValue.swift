import Foundation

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

    public static func parse(_ text: String?) -> JSONValue? {
        StoredJSON.decode(JSONValue.self, text)
    }
}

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

extension KeyedDecodingContainer where K == AnyKey {
    func required<T: Decodable>(_ name: String, as type: T.Type = T.self) throws -> T {
        try decode(T.self, forKey: AnyKey(name))
    }

    func optional<T: Decodable>(_ name: String, as type: T.Type = T.self) throws -> T? {
        try decodeIfPresent(T.self, forKey: AnyKey(name))
    }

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

    mutating func putUnknownMembers(_ members: [String: JSONValue], excluding known: [String], absent: [String?] = []) throws {
        for (name, value) in members where !known.contains(name) || (value == .null && absent.contains(name)) {
            try encode(value, forKey: AnyKey(name))
        }
    }
}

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

    public var items: [Element] {
        entries.compactMap { if case .item(let item) = $0 { return item } else { return nil } }
    }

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
