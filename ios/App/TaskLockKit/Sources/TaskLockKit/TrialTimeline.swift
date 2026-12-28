import Foundation

public enum TrialTimeline {
    public static let dayMs: Double = 24 * 60 * 60 * 1000

    public static let reminderDaysBeforeBilling = 3

    public static let reminderHour = 10

    public static let cancelNoticeMs: Double = dayMs

    public enum Stage: String, Equatable {
        case firstDay = "first_day"
        case trial
        case reminderDay = "reminder_day"
        case lastTrialDay = "last_trial_day"
        case billingDay = "billing_day"
        case ended
    }

    public enum Reminder: String, Equatable {
        case none
        case upcoming
        case passed
    }

    public struct Timeline: Equatable {
        public let dayIndex: Int
        public var dayNumber: Int { dayIndex + 1 }
        public let totalDays: Int
        public let ended: Bool
        public let startedAt: Double
        public let endsAt: Double
        public let reminderDayIndex: Int?
        public let reminderAt: Double?
        public let reminder: Reminder
        public let startDay: String
        public let reminderDay: String?
        public let lastTrialDay: String
        public let billedDay: String
        public let cancelBefore: Double
        public let stage: Stage
    }

    private static func calendar(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    private static func date(_ ms: Double) -> Date { Date(timeIntervalSince1970: ms / 1000) }
    private static func ms(_ date: Date) -> Double { (date.timeIntervalSince1970 * 1000).rounded() }

    static func day(_ ms: Double, _ timeZone: TimeZone) -> String {
        TelemetryBuckets.localDay(date(ms), timeZone: timeZone)
    }

    private static func localTime(on day: String, hour: Int, _ timeZone: TimeZone) -> Double? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        let components = DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: hour, minute: 0, second: 0)
        return calendar(timeZone).date(from: components).map(ms)
    }

    private static func plusDays(_ day: String, _ count: Int, _ timeZone: TimeZone) -> String {
        guard let noon = localTime(on: day, hour: 12, timeZone),
              let later = calendar(timeZone).date(byAdding: .day, value: count, to: date(noon)) else { return day }
        return TelemetryBuckets.localDay(later, timeZone: timeZone)
    }

    public static func trialEndsAt(startedAt: Double, trialDays: Int, timeZone: TimeZone = .current) -> Double {
        guard let end = calendar(timeZone).date(byAdding: .day, value: trialDays, to: date(startedAt)) else {
            return startedAt + Double(trialDays) * dayMs
        }
        return ms(end)
    }

    public static func timeline(startedAt: Double, endsAt: Double, now: Double, reminderHour hour: Int = reminderHour, daysBefore: Int = reminderDaysBeforeBilling, timeZone: TimeZone = .current) -> Timeline {
        let startDay = day(startedAt, timeZone)
        let today = day(now, timeZone)
        let billedDay = day(endsAt, timeZone)
        let dayIndex = max(0, TelemetryBuckets.daysBetween(from: startDay, to: today) ?? 0)
        let totalDays = max(0, TelemetryBuckets.daysBetween(from: startDay, to: billedDay) ?? 0)
        let ended = now >= endsAt

        let reminderDayIndex: Int? = daysBefore >= 1 && totalDays >= daysBefore + 1 ? totalDays - daysBefore : nil
        let reminderDay = reminderDayIndex.map { plusDays(startDay, $0, timeZone) }
        let reminderAt = reminderDay.flatMap { localTime(on: $0, hour: hour, timeZone) }
        let reminder: Reminder = reminderAt.map { now < $0 ? .upcoming : .passed } ?? .none

        let lastTrialDay = totalDays > 0 ? plusDays(startDay, totalDays - 1, timeZone) : startDay

        let stage: Stage
        if ended { stage = .ended }
        else if dayIndex >= totalDays { stage = .billingDay }
        else if dayIndex == 0 { stage = .firstDay }
        else if dayIndex == reminderDayIndex { stage = .reminderDay }
        else if dayIndex == totalDays - 1 { stage = .lastTrialDay }
        else { stage = .trial }

        return Timeline(
            dayIndex: dayIndex,
            totalDays: totalDays,
            ended: ended,
            startedAt: startedAt,
            endsAt: endsAt,
            reminderDayIndex: reminderDayIndex,
            reminderAt: reminderAt,
            reminder: reminder,
            startDay: startDay,
            reminderDay: reminderDay,
            lastTrialDay: lastTrialDay,
            billedDay: billedDay,
            cancelBefore: endsAt - cancelNoticeMs,
            stage: stage
        )
    }

    public static func prospective(now: Double, trialDays: Int, reminderHour hour: Int = reminderHour, daysBefore: Int = reminderDaysBeforeBilling, timeZone: TimeZone = .current) -> Timeline {
        timeline(startedAt: now, endsAt: trialEndsAt(startedAt: now, trialDays: trialDays, timeZone: timeZone), now: now, reminderHour: hour, daysBefore: daysBefore, timeZone: timeZone)
    }

    public enum TrialOffer: Equatable, Sendable {
        case freeTrial(days: Int?)
        case none
    }

    public static func trialDays(fromIntro intro: PaywallIntroPrice?) -> Int? {
        guard let intro, intro.periodNumberOfUnits > 0 else { return nil }
        let units = intro.periodNumberOfUnits * (intro.cycles > 0 ? intro.cycles : 1)
        switch intro.periodUnit.uppercased() {
        case "DAY": return units
        case "WEEK": return units * 7
        default: return nil
        }
    }

    public static func trialOffer(_ product: PaywallProduct, _ eligibility: IntroOfferEligibility?) -> TrialOffer {
        guard eligibility == .eligible, let intro = product.introPrice, intro.price == 0 else { return .none }
        return .freeTrial(days: trialDays(fromIntro: intro))
    }
}
