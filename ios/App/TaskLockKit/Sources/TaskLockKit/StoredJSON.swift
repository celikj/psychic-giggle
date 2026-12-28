import Foundation

public enum StoredJSON {
    public static func decode<T: Decodable>(_ type: T.Type, _ text: String?) -> T? {
        guard let text else { return nil }
        return try? JSONDecoder().decode(T.self, from: Data(text.utf8))
    }

    public static func encode<T: Encodable>(_ value: T) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }
}

enum Lenient {
    static func string<Key: CodingKey>(_ container: KeyedDecodingContainer<Key>, _ key: Key) -> String? {
        (try? container.decodeIfPresent(String.self, forKey: key)) ?? nil
    }

    static func number<Key: CodingKey>(_ container: KeyedDecodingContainer<Key>, _ key: Key) -> Double? {
        guard let value = (try? container.decodeIfPresent(Double.self, forKey: key)) ?? nil, value.isFinite else { return nil }
        return value
    }

    static func boolean<Key: CodingKey>(_ container: KeyedDecodingContainer<Key>, _ key: Key) -> Bool? {
        (try? container.decodeIfPresent(Bool.self, forKey: key)) ?? nil
    }

    static func integer<Key: CodingKey>(_ container: KeyedDecodingContainer<Key>, _ key: Key) -> Int? {
        if let exact = try? container.decodeIfPresent(Int.self, forKey: key) { return exact }
        guard let double = number(container, key) else { return nil }
        return Int(exactly: double)
    }

    static func count<Key: CodingKey>(_ container: KeyedDecodingContainer<Key>, _ key: Key) -> Int {
        guard let value = number(container, key), value.isFinite, value > 0 else { return 0 }
        return Int(exactly: value.rounded(.down)) ?? Int.max
    }

    enum Text: Decodable {
        case text(String)
        case other

        init(from decoder: Decoder) throws {
            if let text = try? decoder.singleValueContainer().decode(String.self) {
                self = .text(text)
            } else {
                self = .other
            }
        }
    }

    static func isLocalDate(_ text: String) -> Bool {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2 else { return false }
        return parts.allSatisfy { $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }
    }
}
