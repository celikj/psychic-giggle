import Foundation

/// The weekly report's copy (roadmap P2-06b): the English source of the
/// plan's "English source copy" table by catalog key, and its lookup in the
/// app's String Catalog (`ios/App/App/Localizable.xcstrings`).
///
/// `WEEKLY_REPORT_COPY` in src/lib/nativeWeeklyReportPlan.ts is the source;
/// `english` here is the same text by catalog key, with `one` and `other`
/// as the plural variants of one key. `scripts/native-strings/weekly-report.json`
/// holds that English with its tr, de, es and fr, and
/// `scripts/sync-native-strings.mjs` writes the catalog from it; a Vitest
/// check holds the three together, and `WeeklyReportTextTests` holds this
/// table to the JSON's.
///
/// The catalog's entry is a format string with positional text specifiers
/// (`%1$@`), as the script writes it, and the English source is turned into
/// the same form when the catalog has no entry (the test bundle's), so one
/// code path fills both. A `{name}` is filled from the values given, and
/// `{appName}` always by the caller, which takes it from `AppBrand`: no
/// template spells the app's name (AGENTS.md rule 10). "Premium" is never
/// translated (the glossary).
public enum WeeklyReportText {
    /// The English source, by catalog key.
    public static let english: [String: String] = [
        "weekly_report.title": "Your week",
        "weekly_report.close": "Close",
        "weekly_report.not_now": "Not now",
        "weekly_report.headline.one": "{appName} stopped you about {count} time this week.",
        "weekly_report.headline.other": "{appName} stopped you about {count} times this week.",
        "weekly_report.headline_zero": "No blocked attempts were counted this week.",
        "weekly_report.count_note": "{appName} counts each block screen it shows, but iOS doesn't report every one. The real number can be higher or lower.",
        "weekly_report.chart.title": "Stopped per day",
        "weekly_report.chart.today": "Today",
        "weekly_report.chart.today_note": "Today isn't finished yet, so its bar can still grow.",
        "weekly_report.chart.value.one": "{weekday}: about {count} time",
        "weekly_report.chart.value.other": "{weekday}: about {count} times",
        "weekly_report.chart.today_value.one": "Today so far: about {count} time",
        "weekly_report.chart.today_value.other": "Today so far: about {count} times",
        "weekly_report.chart.none": "{weekday}: none counted",
        "weekly_report.breakdown.title": "Day by day",
        "weekly_report.breakdown.body": "Premium shows how often each day stopped you.",
        "weekly_report.breakdown.cta": "See Premium",
        "weekly_report.tiles.streak": "Best streak",
        "weekly_report.tiles.streak_value.one": "{count} day",
        "weekly_report.tiles.streak_value.other": "{count} days",
        "weekly_report.tiles.done": "Done this week",
        "weekly_report.tiles.active_days": "Active days",
        "weekly_report.tiles.active_days_value": "{count}/7",
        "weekly_report.offer.body": "Premium also unlocks unlimited locking to-dos and dailies, your day-by-day breakdown and 3 streak freezes a month.",
        "weekly_report.offer.trial_cta": "Start free trial",
        "weekly_report.offer.plans_cta": "See Premium plans",
    ]

    /// The names in a template's braces, in the order the text has them: the order `String(format:)` takes their values in. `{weekday}: about {count} times` is `[weekday, count]`.
    public static func argumentOrder(of template: String) -> [String] {
        var names: [String] = []
        var rest = template[...]
        while let open = rest.firstIndex(of: "{"), let close = rest[open...].firstIndex(of: "}") {
            let name = rest[rest.index(after: open)..<close]
            if name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }), !name.isEmpty { names.append(String(name)) }
            rest = rest[rest.index(after: close)...]
        }
        return names
    }

    /// A template as the catalog holds it: each `{name}` becomes `%N$@` in its order, N from one. Text that is not a placeholder is left as it is.
    public static func formatString(_ template: String) -> String {
        var result = ""
        var rest = template[...]
        var index = 0
        while let open = rest.firstIndex(of: "{"), let close = rest[open...].firstIndex(of: "}") {
            let name = rest[rest.index(after: open)..<close]
            guard name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }), !name.isEmpty else {
                // Not a placeholder: keep looking after this brace.
                result.append(contentsOf: rest[...close])
                rest = rest[rest.index(after: close)...]
                continue
            }
            result.append(contentsOf: rest[..<open])
            index += 1
            result += "%\(index)$@"
            rest = rest[rest.index(after: close)...]
        }
        result.append(contentsOf: rest)
        return result
    }

    /// The catalog's format string for a key, or `fallback` (the English as a format string) when it has none. The app's catalog is the main bundle's; the tests stand in for a translation.
    public static var lookup: (String, String) -> String = { key, fallback in
        NSLocalizedString(key, bundle: .main, value: fallback, comment: "")
    }

    /// A format string of the catalog with its placeholders filled: each `%N$@` becomes the N-th of `arguments`. Nothing else in the text is interpreted, so a literal percent sign in a translation is safe; a placeholder with no value of its number is left as written.
    public static func fill(_ format: String, _ arguments: [String]) -> String {
        var result = ""
        var rest = format[...]
        while let percent = rest.firstIndex(of: "%") {
            let afterPercent = rest.index(after: percent)
            let digits = rest[afterPercent...].prefix { $0.isNumber }
            let afterDigits = digits.endIndex
            if rest[afterDigits...].hasPrefix("$@"), let number = Int(digits), (1...arguments.count).contains(number) {
                result.append(contentsOf: rest[..<percent])
                result += arguments[number - 1]
                let afterDollar = rest.index(after: afterDigits)
                rest = rest[rest.index(after: afterDollar)...]
            } else {
                result.append(contentsOf: rest[...percent])
                rest = rest[afterPercent...]
            }
        }
        result.append(contentsOf: rest)
        return result
    }

    /// The text of a key in the screen's language, with every `{name}` filled: the values given, and always `{appName}`. A key without a template reaches the screen as its own name, as a missing catalog entry would. The values arrive as text: the screen formats its numbers for the locale before (`WeeklyReportFormat`).
    ///
    /// `locale` is not read here. The lookup is in the app's language, as every native screen's is (`NSLocalizedString` in the main bundle, `lookup`), and the numbers come already formatted; the parameter is the format's, carried so that a text and its numbers come from one call (review 6215913513, finding 6).
    public static func text(_ key: String, appName: String, values: [String: String] = [:], locale: Locale = .current) -> String {
        guard let template = english[key] else { return key }
        var filled = values
        filled["appName"] = appName
        let arguments = argumentOrder(of: template).map { filled[$0] ?? "" }
        return fill(lookup(key, formatString(template)), arguments)
    }
}
