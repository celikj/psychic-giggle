import Foundation

public enum TasksFormat {
    public static func localDay(_ date: Date, timeZone: TimeZone = .current) -> String {
        TelemetryBuckets.localDay(date, timeZone: timeZone)
    }

    public static func weekday(_ date: Date, timeZone: TimeZone = .current) -> Int {
        calendar(timeZone).component(.weekday, from: date) - 1
    }

    public static func minutesOfDay(_ date: Date, timeZone: TimeZone = .current) -> Int {
        let parts = calendar(timeZone).dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    public static func isLocalDate(_ text: String) -> Bool {
        Lenient.isLocalDate(text)
    }

    public static func locale(appLanguage: String, preferredLanguages: [String]) -> Locale {
        let language = appLanguage.lowercased()
        func matches(_ tag: String) -> Bool {
            tag.lowercased() == language || tag.lowercased().hasPrefix(language + "-")
        }
        return Locale(identifier: preferredLanguages.first(where: matches) ?? language)
    }

    public static var appLocale: Locale {
        locale(appLanguage: Bundle.main.preferredLocalizations.first ?? "en", preferredLanguages: Locale.preferredLanguages)
    }

    public static func date(ofLocalDay day: String, timeZone: TimeZone = .current) -> Date? {
        guard Lenient.isLocalDate(day) else { return nil }
        let parts = day.split(separator: "-").compactMap { Int($0) }
        return calendar(timeZone).date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    public static func day(_ day: String, offsetBy days: Int, timeZone: TimeZone = .current) -> String? {
        guard let date = date(ofLocalDay: day, timeZone: timeZone),
              let moved = calendar(timeZone).date(byAdding: .day, value: days, to: date) else { return nil }
        return localDay(moved, timeZone: timeZone)
    }

    private static func calendar(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    private static func style(_ locale: Locale, _ timeZone: TimeZone) -> Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: calendar(timeZone), timeZone: timeZone)
    }

    public static func headerDate(_ day: String, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        date(ofLocalDay: day, timeZone: timeZone)?.formatted(style(locale, timeZone).month(.abbreviated).day()) ?? day
    }

    public static func overdueDate(_ day: String, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        date(ofLocalDay: day, timeZone: timeZone)?.formatted(style(locale, timeZone).weekday(.abbreviated).month(.abbreviated).day()) ?? day
    }

    public static func fullDate(_ day: String, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        date(ofLocalDay: day, timeZone: timeZone)?.formatted(style(locale, timeZone).weekday(.wide).month(.wide).day()) ?? day
    }

    public static func monthLabel(of day: String, today: String, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        guard let selected = date(ofLocalDay: day, timeZone: timeZone), let anchor = date(ofLocalDay: today, timeZone: timeZone) else { return day }
        let cal = calendar(timeZone)
        let yearsDiffer = cal.component(.year, from: selected) != cal.component(.year, from: anchor)
        let format = style(locale, timeZone)
        return yearsDiffer ? selected.formatted(format.month(.wide).year()) : selected.formatted(format.month(.wide))
    }

    public static func percent(_ percent: Int, locale: Locale = .current) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .percent
        formatter.locale = locale
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: Double(percent) / 100)) ?? "\(percent)%"
    }

    public struct StripDay: Equatable, Identifiable {
        public let date: String
        public let weekday: String
        public let dayNumber: Int

        public var id: String { date }
    }

    public static func stripDays(today: String, locale: Locale = .current, timeZone: TimeZone = .current) -> [StripDay] {
        guard let anchor = date(ofLocalDay: today, timeZone: timeZone) else { return [] }
        let cal = calendar(timeZone)
        let weekdayStyle = style(locale, timeZone)
        return (-7...14).compactMap { offset in
            guard let date = cal.date(byAdding: .day, value: offset, to: anchor) else { return nil }
            return StripDay(
                date: localDay(date, timeZone: timeZone),
                weekday: date.formatted(weekdayStyle.weekday(.abbreviated)),
                dayNumber: cal.component(.day, from: date)
            )
        }
    }
}
