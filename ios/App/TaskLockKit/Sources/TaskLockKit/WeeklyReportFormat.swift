import Foundation

/// The weekly report's sentences and labels, as the screen shows them
/// (roadmap P2-06b): the catalog's text (`WeeklyReportText`) with the
/// numbers and weekday names of the device's locale in it. Pure, with the
/// locale as a parameter, so `WeeklyReportFormatTests` holds each.
///
/// The rules of the plan's "Keeping the count honest" hold here by
/// construction: every sentence that carries the block-screen count goes
/// through a template that says "about" (a test holds the templates to it),
/// zero has its own sentence, a count is the integer in the locale's number
/// format and never rounded again, and the tiles' numbers are the app's own
/// exact counts, which say no "about".
public enum WeeklyReportFormat {
    /// An integer in the locale's number format, with its grouping separators: "1,234" in English, "1.234" in German and Turkish. Never rounded again.
    public static func number(_ count: Int, locale: Locale = .current) -> String {
        count.formatted(.number.locale(locale))
    }

    /// The locale calendar's short weekday symbol, as the chart labels its bars: 0 is Sunday, as `Daily.targetDays` and `Date.getDay()` count weekdays ("Mon" for 1 in English). Nil for any other number.
    public static func weekdaySymbol(_ weekday: Int, locale: Locale = .current) -> String? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let symbols = calendar.shortWeekdaySymbols
        guard symbols.count == 7, (0..<7).contains(weekday) else { return nil }
        return symbols[weekday]
    }

    /// The label under a bar: the locale's weekday symbol, and "Today" for the last one, which is highlighted.
    public static func barCaption(_ bar: WeeklyReportRules.Bar, appName: String, locale: Locale = .current) -> String {
        if bar.isToday { return WeeklyReportText.text("weekly_report.chart.today", appName: appName, locale: locale) }
        return weekdaySymbol(bar.weekday, locale: locale) ?? ""
    }

    /// The value over a bar, for a Premium view: the day's count in the locale's format. A free view shows no value at all.
    public static func barValue(_ bar: WeeklyReportRules.Bar, locale: Locale = .current) -> String {
        number(bar.count, locale: locale)
    }

    /// How VoiceOver reads a bar of a Premium view (the free view's bars are hidden from it): `chart.value`, or `chart.today_value` for today's, and `chart.none` for a day with nothing counted.
    public static func barLabel(_ bar: WeeklyReportRules.Bar, appName: String, locale: Locale = .current) -> String {
        let weekday = barCaption(bar, appName: appName, locale: locale)
        let values = ["weekday": weekday, "count": number(bar.count, locale: locale)]
        if bar.count == 0 { return WeeklyReportText.text("weekly_report.chart.none", appName: appName, values: values, locale: locale) }
        let key = (bar.isToday ? "weekly_report.chart.today_value" : "weekly_report.chart.value") + (bar.count == 1 ? ".one" : ".other")
        return WeeklyReportText.text(key, appName: appName, values: values, locale: locale)
    }

    /// The headline: "about N times" for a count, 1 in the singular, and the zero sentence when nothing was counted.
    public static func headline(_ report: WeeklyReportRules.Report, appName: String, locale: Locale = .current) -> String {
        switch report.week.headline {
        case .zero:
            return WeeklyReportText.text("weekly_report.headline_zero", appName: appName, locale: locale)
        case .count(let count):
            let key = count == 1 ? "weekly_report.headline.one" : "weekly_report.headline.other"
            return WeeklyReportText.text(key, appName: appName, values: ["count": number(count, locale: locale)], locale: locale)
        }
    }

    /// The streak tile's value. Shown only for a streak above zero: the screen never shows a "0 day" streak.
    public static func streakValue(_ streak: Int, appName: String, locale: Locale = .current) -> String {
        WeeklyReportText.text("weekly_report.tiles.streak_value" + (streak == 1 ? ".one" : ".other"), appName: appName, values: ["count": number(streak, locale: locale)], locale: locale)
    }

    /// The active days tile's value, `{count}/7`.
    public static func activeDaysValue(_ activeDays: Int, appName: String, locale: Locale = .current) -> String {
        WeeklyReportText.text("weekly_report.tiles.active_days_value", appName: appName, values: ["count": number(activeDays, locale: locale)], locale: locale)
    }
}
