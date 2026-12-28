import Foundation

public enum AppVersion {
    public static func threePart(_ version: String) -> String {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false)
        let numeric = parts.allSatisfy { part in !part.isEmpty && part.allSatisfy { $0.isASCII && $0.isNumber } }
        guard !parts.isEmpty, parts.count < 3, numeric else { return version }
        return parts.joined(separator: ".") + String(repeating: ".0", count: 3 - parts.count)
    }

    public static var current: String {
        threePart(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
    }
}
