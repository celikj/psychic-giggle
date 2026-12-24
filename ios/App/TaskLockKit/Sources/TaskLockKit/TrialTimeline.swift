import Foundation

/// The trial timeline of roadmap task P2-05 (P2-05b1): what happens on which
/// day of a free trial, and when the day-5 reminder fires. A port of
/// `src/lib/trialTimeline.ts`; both are held to
/// `src/lib/__fixtures__/trial-timeline.json`, generated from the TypeScript.
///
/// The days are calendar days in `timeZone` (the device's by default). Day 1
/// is the day the trial started. The trial's last full day is not a safe day
/// to cancel: Apple renews unless auto-renew is off at least 24 hours before
/// the end, so every text about avoiding the charge names `cancelBefore`.
public enum TrialTimeline {
    /// Milliseconds in a day, as the web layer counts them.
    public static let dayMs: Double = 24 * 60 * 60 * 1000

    /// The reminder fires this many days before the day the first charge lands: day 5 of a 7-day trial.
    public static let reminderDaysBeforeBilling = 3

    /// Local hour of the reminder: morning, well clear of the quiet hours (decision D17).
    public static let reminderHour = 10

    /// Apple renews unless auto-renew is turned off at least this long before the period ends.
    public static let cancelNoticeMs: Double = dayMs

    public enum Stage: String, Equatable {
        case firstDay = "first_day"
        case trial
        case reminderDay = "reminder_day"
        /// The trial's last full day (day 7). Cancelling today may already be too late: see `cancelBefore`.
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
        /// 0 on the day the trial started ("day 1"), then one more per calendar day.
        public let dayIndex: Int
        public var dayNumber: Int { dayIndex + 1 }
        /// Calendar days from the start day to the day the first charge lands: 7 for a 7-day trial.
        public let totalDays: Int
        /// `trial` until the trial's end, `ended` from then on.
        public let ended: Bool
        /// Epoch milliseconds, as RevenueCat's dates are carried in the web layer.
        public let startedAt: Double
        public let endsAt: Double
        public let reminderDayIndex: Int?
        public let reminderAt: Double?
        public let reminder: Reminder
        public let startDay: String
        public let reminderDay: String?
        /// The trial's last full day. Not a cancellation deadline.
        public let lastTrialDay: String
        public let billedDay: String
        /// The latest moment a cancellation is sure to avoid the charge: the end minus `cancelNoticeMs`.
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

    /// The local `YYYY-MM-DD` of an instant.
    static func day(_ ms: Double, _ timeZone: TimeZone) -> String {
        TelemetryBuckets.localDay(date(ms), timeZone: timeZone)
    }

    /// Local midnight-free components of a `YYYY-MM-DD` day, at `hour`.
    private static func localTime(on day: String, hour: Int, _ timeZone: TimeZone) -> Double? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        let components = DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: hour, minute: 0, second: 0)
        return calendar(timeZone).date(from: components).map(ms)
    }

    /// `YYYY-MM-DD` plus whole days. Noon keeps a one-day step clear of daylight-saving shifts.
    private static func plusDays(_ day: String, _ count: Int, _ timeZone: TimeZone) -> String {
        guard let noon = localTime(on: day, hour: 12, timeZone),
              let later = calendar(timeZone).date(byAdding: .day, value: count, to: date(noon)) else { return day }
        return TelemetryBuckets.localDay(later, timeZone: timeZone)
    }

    /// When a trial of `trialDays` whole days that starts at `startedAt` ends:
    /// the same local time of day, `trialDays` calendar days later.
    public static func trialEndsAt(startedAt: Double, trialDays: Int, timeZone: TimeZone = .current) -> Double {
        guard let end = calendar(timeZone).date(byAdding: .day, value: trialDays, to: date(startedAt)) else {
            return startedAt + Double(trialDays) * dayMs
        }
        return ms(end)
    }

    /// The timeline of one trial, seen at `now`. A trial under a day long has no
    /// days to show and no reminder; `now` before `startedAt` reads as day 1.
    /// `daysBefore` is how many days before the billing day the reminder fires:
    /// the user's choice on the paywall (P3-23, `TrialReminderLead`), three when
    /// none was made (D17).
    public static func timeline(startedAt: Double, endsAt: Double, now: Double, reminderHour hour: Int = reminderHour, daysBefore: Int = reminderDaysBeforeBilling, timeZone: TimeZone = .current) -> Timeline {
        let startDay = day(startedAt, timeZone)
        let today = day(now, timeZone)
        let billedDay = day(endsAt, timeZone)
        let dayIndex = max(0, TelemetryBuckets.daysBetween(from: startDay, to: today) ?? 0)
        let totalDays = max(0, TelemetryBuckets.daysBetween(from: startDay, to: billedDay) ?? 0)
        let ended = now >= endsAt

        // Never on the day the trial started: the user has only just seen the offer.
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

    /// The timeline the paywall shows before a purchase, for a trial of `trialDays` that starts now.
    public static func prospective(now: Double, trialDays: Int, reminderHour hour: Int = reminderHour, daysBefore: Int = reminderDaysBeforeBilling, timeZone: TimeZone = .current) -> Timeline {
        timeline(startedAt: now, endsAt: trialEndsAt(startedAt: now, trialDays: trialDays, timeZone: timeZone), now: now, reminderHour: hour, daysBefore: daysBefore, timeZone: timeZone)
    }

    // MARK: Whether a trial may be described (trialDaysFromIntro and trialOffer of the TypeScript)

    public enum TrialOffer: Equatable, Sendable {
        /// A free trial this Apple ID can still get. `days` is nil when its length is a month or a year.
        case freeTrial(days: Int?)
        /// The plain price: no trial, one already used, or one that can't be confirmed.
        case none
    }

    /// Whole days of a free trial, read from the store's introductory price. `DAY` and `WEEK` units have a fixed length; a month or a year has none, so those answer nil and get no day-by-day timeline.
    public static func trialDays(fromIntro intro: PaywallIntroPrice?) -> Int? {
        guard let intro, intro.periodNumberOfUnits > 0 else { return nil }
        // An introductory price can cover several periods (`cycles`); a free trial covers one.
        let units = intro.periodNumberOfUnits * (intro.cycles > 0 ? intro.cycles : 1)
        switch intro.periodUnit.uppercased() {
        case "DAY": return units
        case "WEEK": return units * 7
        default: return nil
        }
    }

    /// Whether the paywall may describe a free trial for `product` to this Apple ID (the P1-02 rule, the same decision `SubscriptionCopy.offerCopy` makes): only for a definite `eligible`, and only for an introductory price of zero. A paid introductory price is not a free trial, so it gets no timeline; its copy is the offer note. `ineligible`, `unknown` and not-checked-yet all answer `none`, because a trial that can't be confirmed must never be promised.
    public static func trialOffer(_ product: PaywallProduct, _ eligibility: IntroOfferEligibility?) -> TrialOffer {
        guard eligibility == .eligible, let intro = product.introPrice, intro.price == 0 else { return .none }
        return .freeTrial(days: trialDays(fromIntro: intro))
    }
}
