import Foundation

/// The Tasks screen's dates and percentage, in the device's format (plan
/// section 3, "Details P3-01b must keep"): ports of the `toLocaleDateString`
/// options in TasksView.tsx and CalendarStrip.tsx and of `formatPercent` in
/// src/lib/i18n.ts. Day keys are the web layer's local `YYYY-MM-DD`
/// (src/lib/date.ts), read and written with the Gregorian calendar in the
/// device's time zone, as JavaScript counts its dates. Foundation only: the
/// view hands in the locale of the app's own strings.
public enum TasksFormat {
    // MARK: Day keys

    /// `YYYY-MM-DD` of an instant in the device's time zone (`toLocalDateStr`).
    public static func localDay(_ date: Date, timeZone: TimeZone = .current) -> String {
        TelemetryBuckets.localDay(date, timeZone: timeZone)
    }

    /// The weekday of an instant, 0 for Sunday, as `Date.getDay()` counts it.
    public static func weekday(_ date: Date, timeZone: TimeZone = .current) -> Int {
        calendar(timeZone).component(.weekday, from: date) - 1
    }

    /// The minutes of the day of an instant (`minutesOfDay`).
    public static func minutesOfDay(_ date: Date, timeZone: TimeZone = .current) -> Int {
        let parts = calendar(timeZone).dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    /// Whether a text is a local day as the web layer writes them.
    public static func isLocalDate(_ text: String) -> Bool {
        Lenient.isLocalDate(text)
    }

    // MARK: The app's locale

    /// The locale of the app's strings: the first of the user's preferred languages in the language the app is shown in ("de-AT" for German in Austria), so a date or a number never comes in another language than the text around it (the web layer's `getDeviceLanguageTag`). The four screens that format dates and numbers share it (the final audit's F20).
    public static func locale(appLanguage: String, preferredLanguages: [String]) -> Locale {
        let language = appLanguage.lowercased()
        func matches(_ tag: String) -> Bool {
            tag.lowercased() == language || tag.lowercased().hasPrefix(language + "-")
        }
        return Locale(identifier: preferredLanguages.first(where: matches) ?? language)
    }

    /// The app's locale on this device: the language the bundle serves (`preferredLocalizations`, "en" when it names none) among the user's `preferredLanguages`.
    public static var appLocale: Locale {
        locale(appLanguage: Bundle.main.preferredLocalizations.first ?? "en", preferredLanguages: Locale.preferredLanguages)
    }

    /// A local day as midnight of that day; nil for a text that is not a local day.
    public static func date(ofLocalDay day: String, timeZone: TimeZone = .current) -> Date? {
        guard Lenient.isLocalDate(day) else { return nil }
        let parts = day.split(separator: "-").compactMap { Int($0) }
        return calendar(timeZone).date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// A local day moved by whole calendar days, across a clock change too; nil for a text that is not a local day.
    public static func day(_ day: String, offsetBy days: Int, timeZone: TimeZone = .current) -> String? {
        guard let date = date(ofLocalDay: day, timeZone: timeZone),
              let moved = calendar(timeZone).date(byAdding: .day, value: days, to: date) else { return nil }
        return localDay(moved, timeZone: timeZone)
    }

    // MARK: Formatting

    private static func calendar(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    private static func style(_ locale: Locale, _ timeZone: TimeZone) -> Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: calendar(timeZone), timeZone: timeZone)
    }

    /// The header's date for a selected day that is not today: "Dec 6" (`month: 'short'`, `day: 'numeric'`).
    public static func headerDate(_ day: String, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        date(ofLocalDay: day, timeZone: timeZone)?.formatted(style(locale, timeZone).month(.abbreviated).day()) ?? day
    }

    /// An overdue row's date: "Sun, Dec 6" (the weekday, the month and the day, short).
    public static func overdueDate(_ day: String, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        date(ofLocalDay: day, timeZone: timeZone)?.formatted(style(locale, timeZone).weekday(.abbreviated).month(.abbreviated).day()) ?? day
    }

    /// A day as VoiceOver names it: "Sunday, December 6".
    public static func fullDate(_ day: String, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        date(ofLocalDay: day, timeZone: timeZone)?.formatted(style(locale, timeZone).weekday(.wide).month(.wide).day()) ?? day
    }

    /// The strip's month line: "December", with the year when the selected day's is not today's ("December 2027").
    public static func monthLabel(of day: String, today: String, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        guard let selected = date(ofLocalDay: day, timeZone: timeZone), let anchor = date(ofLocalDay: today, timeZone: timeZone) else { return day }
        let cal = calendar(timeZone)
        let yearsDiffer = cal.component(.year, from: selected) != cal.component(.year, from: anchor)
        let format = style(locale, timeZone)
        return yearsDiffer ? selected.formatted(format.month(.wide).year()) : selected.formatted(format.month(.wide))
    }

    /// A percentage as `formatPercent` writes it: "50%", or "%50" where the locale puts the sign first.
    public static func percent(_ percent: Int, locale: Locale = .current) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .percent
        formatter.locale = locale
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: Double(percent) / 100)) ?? "\(percent)%"
    }

    // MARK: The calendar strip

    /// One day of the strip.
    public struct StripDay: Equatable, Identifiable {
        /// The local day, `YYYY-MM-DD`.
        public let date: String
        /// The weekday, short: "Sun".
        public let weekday: String
        /// The day of the month.
        public let dayNumber: Int

        public var id: String { date }
    }

    /// The strip's days: the week before and the two weeks after `today`, oldest first (CalendarStrip.tsx).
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
