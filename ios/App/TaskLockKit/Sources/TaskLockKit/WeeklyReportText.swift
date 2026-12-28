import Foundation

public enum WeeklyReportText {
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

    public static func formatString(_ template: String) -> String {
        var result = ""
        var rest = template[...]
        var index = 0
        while let open = rest.firstIndex(of: "{"), let close = rest[open...].firstIndex(of: "}") {
            let name = rest[rest.index(after: open)..<close]
            guard name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }), !name.isEmpty else {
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

    public static var lookup: (String, String) -> String = { key, fallback in
        NSLocalizedString(key, bundle: .main, value: fallback, comment: "")
    }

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

    public static func text(_ key: String, appName: String, values: [String: String] = [:], locale: Locale = .current) -> String {
        guard let template = english[key] else { return key }
        var filled = values
        filled["appName"] = appName
        let arguments = argumentOrder(of: template).map { filled[$0] ?? "" }
        return fill(lookup(key, formatString(template)), arguments)
    }
}
