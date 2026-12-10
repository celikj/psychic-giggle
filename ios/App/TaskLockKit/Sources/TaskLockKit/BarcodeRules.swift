import Foundation

/// How a daily's barcode is written and compared (roadmap P3-05).
///
/// The web scanner (zxing, `BarcodeScanner.tsx`) stored a UPC-A as its 12
/// digits, because zxing drops the leading zero, and it compared codes as
/// exact text. Apple's scanner (VisionKit's data scanner) reports the same
/// bars as an EAN-13: 13 digits, beginning with "0". So a code registered
/// before P3-05 must verify with the native scanner, and what is stored must
/// not change: every comparison reads both codes as stored (`normalize`), and
/// no stored code is rewritten (AGENTS.md rule 4).
///
/// Used by the scanner cover's own check, by `DailiesModel.verify` (its
/// second check) and by `DailiesModel.registerBarcode` (what it stores).
public enum BarcodeRules {
    /// The code as it is stored: trimmed as JavaScript's `trim()` does, and a code of 13 digits that begins with "0" as the 12 digits after it, which is the UPC-A the web layer stored for the same bars. Anything else is the trimmed text as it is: a code of another length, or one with letters or inner spaces (Code 128).
    public static func normalize(_ code: String) -> String {
        let trimmed = TaskRules.trimmed(code)
        guard trimmed.count == 13, trimmed.hasPrefix("0"), trimmed.allSatisfy(Self.isDigit) else { return trimmed }
        return String(trimmed.dropFirst())
    }

    /// Whether a code read is the code expected: both as stored, so a stored 12-digit code verifies against a 13-digit read and the other way round. An empty code matches nothing, whichever side it is on.
    public static func matches(_ read: String, _ expected: String) -> Bool {
        let wanted = normalize(expected)
        return !wanted.isEmpty && normalize(read) == wanted
    }

    /// An ASCII digit, as a barcode's digits are. `Character.isNumber` alone would also take fractions and other numerics.
    private static func isDigit(_ character: Character) -> Bool {
        character.isASCII && character.isNumber
    }
}
