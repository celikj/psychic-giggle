import Foundation

/// Reading and writing the JSON text of a Preferences key.
///
/// The web layer parses what it reads, so what matters is that two texts mean
/// the same JSON, never that their bytes match. This build writes keys in
/// alphabetical order and leaves slashes unescaped, so an unchanged value is
/// always written as the same text.
public enum StoredJSON {
    /// Decodes the text stored under a key. Nil when there is no text, when it is not JSON, or when it does not decode as `T`: a corrupt slot, or a shape this build does not know. Reading never changes what is stored.
    public static func decode<T: Decodable>(_ type: T.Type, _ text: String?) -> T? {
        guard let text else { return nil }
        return try? JSONDecoder().decode(T.self, from: Data(text.utf8))
    }

    /// The JSON text for a value, as this build writes it.
    public static func encode<T: Encodable>(_ value: T) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }
}

/// Decoding helpers shared by the models: stored data is untrusted, and the web
/// layer reads it leniently, so the models do too, each where the web does.
enum Lenient {
    /// A string field, or nil when it is absent, null, or not a string.
    static func string<Key: CodingKey>(_ container: KeyedDecodingContainer<Key>, _ key: Key) -> String? {
        (try? container.decodeIfPresent(String.self, forKey: key)) ?? nil
    }

    /// A number field, or nil when it is absent, null, not a number, or not finite (`1e400`, which JavaScript reads as `Infinity` and its parsers then refuse, and which could not be written back as JSON).
    static func number<Key: CodingKey>(_ container: KeyedDecodingContainer<Key>, _ key: Key) -> Double? {
        guard let value = (try? container.decodeIfPresent(Double.self, forKey: key)) ?? nil, value.isFinite else { return nil }
        return value
    }

    /// A boolean field, or nil when it is absent, null, or not a boolean.
    static func boolean<Key: CodingKey>(_ container: KeyedDecodingContainer<Key>, _ key: Key) -> Bool? {
        (try? container.decodeIfPresent(Bool.self, forKey: key)) ?? nil
    }

    /// An integer field, or nil when it is absent, null, not a number, not whole, or outside `Int`'s range. `1.0` is accepted, as JavaScript accepts it. Never traps: `Double(Int.max)` rounds up to 2^63, so a range check against it would let 2^63 through to a conversion that crashes; `Int(exactly:)` refuses it instead.
    static func integer<Key: CodingKey>(_ container: KeyedDecodingContainer<Key>, _ key: Key) -> Int? {
        if let exact = try? container.decodeIfPresent(Int.self, forKey: key) { return exact }
        guard let double = number(container, key) else { return nil }
        return Int(exactly: double)
    }

    /// A count as the web layer reads it: a finite number, rounded down and never below zero (`Math.max(0, Math.floor(n))`); absent or not a number reads as 0. A count too large for `Int` (which JavaScript would keep) reads as `Int.max`, the nearest value, so a limit compared against it still holds. Never traps.
    static func count<Key: CodingKey>(_ container: KeyedDecodingContainer<Key>, _ key: Key) -> Int {
        guard let value = number(container, key), value.isFinite, value > 0 else { return 0 }
        return Int(exactly: value.rounded(.down)) ?? Int.max
    }

    /// One element of an array that should hold text: the text, or something else, which the web layer drops.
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

    /// True when the text is a local calendar date as the web layer writes them: `YYYY-MM-DD`.
    static func isLocalDate(_ text: String) -> Bool {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2 else { return false }
        return parts.allSatisfy { $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }
    }
}
