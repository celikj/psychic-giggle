import Foundation

public enum WeeklyReportFormat {
    public static func number(_ count: Int, locale: Locale = .current) -> String {
        count.formatted(.number.locale(locale))
    }

    public static func weekdaySymbol(_ weekday: Int, locale: Locale = .current) -> String? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let symbols = calendar.shortWeekdaySymbols
        guard symbols.count == 7, (0..<7).contains(weekday) else { return nil }
        return symbols[weekday]
    }

    public static func barCaption(_ bar: WeeklyReportRules.Bar, appName: String, locale: Locale = .current) -> String {
        if bar.isToday { return WeeklyReportText.text("weekly_report.chart.today", appName: appName, locale: locale) }
        return weekdaySymbol(bar.weekday, locale: locale) ?? ""
    }

    public static func barValue(_ bar: WeeklyReportRules.Bar, locale: Locale = .current) -> String {
        number(bar.count, locale: locale)
    }

    public static func barLabel(_ bar: WeeklyReportRules.Bar, appName: String, locale: Locale = .current) -> String {
        let weekday = barCaption(bar, appName: appName, locale: locale)
        let values = ["weekday": weekday, "count": number(bar.count, locale: locale)]
        if bar.count == 0 { return WeeklyReportText.text("weekly_report.chart.none", appName: appName, values: values, locale: locale) }
        let key = (bar.isToday ? "weekly_report.chart.today_value" : "weekly_report.chart.value") + (bar.count == 1 ? ".one" : ".other")
        return WeeklyReportText.text(key, appName: appName, values: values, locale: locale)
    }

    public static func headline(_ report: WeeklyReportRules.Report, appName: String, locale: Locale = .current) -> String {
        switch report.week.headline {
        case .zero:
            return WeeklyReportText.text("weekly_report.headline_zero", appName: appName, locale: locale)
        case .count(let count):
            let key = count == 1 ? "weekly_report.headline.one" : "weekly_report.headline.other"
            return WeeklyReportText.text(key, appName: appName, values: ["count": number(count, locale: locale)], locale: locale)
        }
    }

    public static func streakValue(_ streak: Int, appName: String, locale: Locale = .current) -> String {
        WeeklyReportText.text("weekly_report.tiles.streak_value" + (streak == 1 ? ".one" : ".other"), appName: appName, values: ["count": number(streak, locale: locale)], locale: locale)
    }

    public static func activeDaysValue(_ activeDays: Int, appName: String, locale: Locale = .current) -> String {
        WeeklyReportText.text("weekly_report.tiles.active_days_value", appName: appName, values: ["count": number(activeDays, locale: locale)], locale: locale)
    }
}
