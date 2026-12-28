import Foundation

public enum BarcodeRules {
    public static func normalize(_ code: String) -> String {
        let trimmed = TaskRules.trimmed(code)
        guard trimmed.count == 13, trimmed.hasPrefix("0"), trimmed.allSatisfy(Self.isDigit) else { return trimmed }
        return String(trimmed.dropFirst())
    }

    public static func matches(_ read: String, _ expected: String) -> Bool {
        let wanted = normalize(expected)
        return !wanted.isEmpty && normalize(read) == wanted
    }

    private static func isDigit(_ character: Character) -> Bool {
        character.isASCII && character.isNumber
    }
}
