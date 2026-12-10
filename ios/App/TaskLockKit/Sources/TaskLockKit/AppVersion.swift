import Foundation

/// The app's version as everything that stores or sends it spells it (the
/// final audit's F12).
///
/// The web build read `package.json`, whose version has three parts (`1.1.0`):
/// the review prompt's once-per-version check stored it, Settings showed it,
/// and every event carried it as Aptabase's `appVersion`. Natively all three
/// read `CFBundleShortVersionString`, the App Store's own version string
/// (`MARKETING_VERSION`, `1.1`), which Apple lets have one to three parts.
/// Left as it is, one store version would split into `1.1.0` and `1.1` in
/// Aptabase, and a user already asked for a review on `1.1.0` would pass the
/// same-version check once more. So the label is made three-part here; the
/// setting itself is the App Store's and does not change.
public enum AppVersion {
    /// The version with three parts: `1.1` becomes `1.1.0` and `2` becomes `2.0.0`. A version that has three or more already is returned as it is, and so is anything that is not dotted numbers (an empty text, a suffix such as `1.1b`): nothing is invented for it.
    public static func threePart(_ version: String) -> String {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false)
        let numeric = parts.allSatisfy { part in !part.isEmpty && part.allSatisfy { $0.isASCII && $0.isNumber } }
        guard !parts.isEmpty, parts.count < 3, numeric else { return version }
        return parts.joined(separator: ".") + String(repeating: ".0", count: 3 - parts.count)
    }

    /// The running app's version, with three parts: what every place that
    /// stores or sends the version uses (the telemetry's `appVersion`, the
    /// review prompt's once-per-version check, Settings' version row).
    public static var current: String {
        threePart(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
    }
}
