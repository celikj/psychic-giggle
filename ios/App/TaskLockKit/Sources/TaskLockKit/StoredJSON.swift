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
    static func string(_ container: KeyedDecodingContainer, _ key: KeyedDecodingContainer.Key) -> String? {
        (try? container.decodeIfPresent(String.self, forKey: key)) ?? nil
    }

    /// A number field, or nil when it is absent, null, or not a number.
    static func number(_ container: KeyedDecodingContainer, _ key: KeyedDecodingContainer.Key) -> Double? {
        (try? container.decodeIfPresent(Double.self, forKey: key)) ?? nil
    }

    /// A boolean field, or nil when it is absent, null, or not a boolean.
    static func boolean(_ container: KeyedDecodingContainer, _ key: KeyedDecodingContainer.Key) -> Bool? {
        (try? container.decodeIfPresent(Bool.self, forKey: key)) ?? nil
    }

    /// An integer field, or nil when it is absent, null, or not a whole number. `1.0` is accepted, as JavaScript accepts it.
    static func integer(_ container: KeyedDecodingContainer, _ key: KeyedDecodingContainer.Key) -> Int? {
        if let exact = try? container.decodeIfPresent(Int.self, forKey: key) { return exact }
        guard let double = try? container.decodeIfPresent(Double.self, forKey: key), double.rounded() == double,
              double >= Double(Int.min), double <= Double(Int.max) else { return nil }
        return Int(double)
    }

    /// A count the web layer rounds down and never lets below zero: absent, negative or not a number reads as 0.
    static func count(_ container: KeyedDecodingContainer, _ key: KeyedDecodingContainer.Key) -> Int {
        guard let value = number(container, key), value >= 0, value < 9_007_199_254_740_992 else { return 0 }
        return Int(value.rounded(.down))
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
