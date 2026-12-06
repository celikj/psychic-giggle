import Foundation

/// The weekly report's pure decisions (roadmap P2-06b): a port of
/// src/lib/nativeWeeklyReportPlan.ts (P2-06a), held to
/// `src/lib/__fixtures__/weekly-report.json`, generated from the TypeScript.
/// Days are local `YYYY-MM-DD` keys and day numbers, so no time zone or
/// daylight saving change can move one.
///
/// The week's completions and best streak (`computeWeeklyStats`) come in as
/// `Completions`: the screen computes them from the items with the streak
/// rules of `ItemRules` (P3-02), so this file does not depend on them.
public enum WeeklyReportRules {
    public enum Entry: String, Equatable {
        case day7
        case user
    }

    public struct Bar: Equatable {
        public let date: String
        /// 0 for Sunday.
        public let weekday: Int
        public let count: Int
        public let isToday: Bool
    }

    public enum Headline: Equatable {
        case zero
        case count(Int)
    }

    public static func headline(_ weekCount: Int) -> Headline {
        weekCount > 0 ? .count(weekCount) : .zero
    }

    /// The last seven local days, oldest first, ending today.
    public static func last7Days(today: String) -> [String] {
        guard let t = dayNumber(today) else { return [] }
        return (0..<7).reversed().map { dayKey(t - $0) }
    }

    public struct Week: Equatable {
        public let days: [String]
        public let bars: [Bar]
        public let weekCount: Int
        public let headline: Headline
    }

    /// The block screens of the last seven days. `attempts` is the App Group's
    /// per-day record, already read leniently (`parseBlockedAttempts`); a day
    /// listed twice adds up.
    public static func week(attempts: [(date: String, count: Int)], today: String) -> Week {
        var counts: [String: Int] = [:]
        for day in attempts where day.count > 0 { counts[day.date, default: 0] += day.count }
        let days = last7Days(today: today)
        let bars = days.enumerated().map { index, date in
            Bar(date: date, weekday: dayNumber(date).map(weekday) ?? 0, count: counts[date] ?? 0, isToday: index == days.count - 1)
        }
        let total = bars.reduce(0) { $0 + $1.count }
        return Week(days: days, bars: bars, weekCount: total, headline: headline(total))
    }

    /// What `computeWeeklyStats` adds to the report.
    public struct Completions: Equatable {
        public let total: Int
        public let activeDays: Int
        public let bestStreak: Int

        public init(total: Int, activeDays: Int, bestStreak: Int) {
            self.total = total
            self.activeDays = activeDays
            self.bestStreak = bestStreak
        }
    }

    public struct Report: Equatable {
        public let week: Week
        /// The per-day breakdown is Premium (D4).
        public let breakdownUnlocked: Bool
        public let completions: Completions
    }

    public static func report(week: Week, completions: Completions, isPremium: Bool) -> Report {
        Report(week: week, breakdownUnlocked: isPremium, completions: completions)
    }

    // MARK: The offer

    public enum Offer: Equatable {
        case none
        case teaser
        case freeTrial(note: String)
        case plans

        public var kind: String {
            switch self {
            case .none: return "none"
            case .teaser: return "teaser"
            case .freeTrial: return "free_trial"
            case .plans: return "plans"
            }
        }
    }

    public struct Plan: Equatable {
        public let product: PaywallProduct
        public let eligibility: IntroOfferEligibility?

        public init(product: PaywallProduct, eligibility: IntroOfferEligibility?) {
            self.product = product
            self.eligibility = eligibility
        }
    }

    private static func hasFreeTrial(_ product: PaywallProduct) -> Bool {
        guard let intro = product.introPrice else { return false }
        return intro.price == 0 && intro.periodNumberOfUnits > 0
    }

    /// No offer to a subscriber; a teaser from Settings; on day 7 the trial when one is confirmed, else the plans.
    public static func offer(entry: Entry, isPremium: Bool, plans: [Plan], resolve: (PaywallMessage) -> String = PaywallCopy.englishText) -> Offer {
        if isPremium { return .none }
        if entry != .day7 { return .teaser }
        guard let trial = plans.first(where: { hasFreeTrial($0.product) }),
              let note = SubscriptionCopy.offerCopy(trial.product, trial.eligibility, resolve: resolve).offerNote else { return .plans }
        return .freeTrial(note: note)
    }

    public static let paywallSource = "weekly_report"

    /// The paywall request of the report's button: `proactive` on day 7, `user` from Settings.
    public static func paywallTrigger(_ entry: Entry) -> String {
        entry == .day7 ? "proactive" : "user"
    }

    /// `weekly_report_viewed.attempts`: the headline's count as a bucket.
    public static func bucket(_ n: Double) -> String {
        guard n.isFinite, n >= 0 else { return "unknown" }
        for (upper, label) in [(1.0, "0"), (3, "1-2"), (6, "3-5"), (11, "6-10"), (21, "11-20")] where n < upper {
            return label
        }
        return "21+"
    }

    /// The props of `weekly_report_viewed`: the entry, the bucket and the offer, never a raw count or a day.
    public static func viewedProps(report: Report, offer: Offer, entry: Entry) -> [String: TelemetryProp] {
        ["trigger": .string(entry.rawValue), "attempts": .string(bucket(Double(report.week.weekCount))), "offer": .string(offer.kind)]
    }

    // MARK: The day-7 report

    public static let firstDay = 7
    public static let lastDay = 13

    public enum Block: String, Equatable {
        case notDay7 = "not_day_7"
        case alreadyShown = "already_shown"
        case subscriber
        case planUnknown = "plan_unknown"
        case onboarding
        case paywall
    }

    /// Why the day-7 report is not shown now, or nil when it is due.
    public static func day7BlockedBy(installDate: String, today: String, isPremium: Bool?, shown: Bool, onboardingVisible: Bool, paywallOpen: Bool) -> Block? {
        guard let day = TelemetryBuckets.daysBetween(from: installDate, to: today), day >= firstDay, day <= lastDay else { return .notDay7 }
        if shown { return .alreadyShown }
        if isPremium == true { return .subscriber }
        if isPremium == nil { return .planUnknown }
        if onboardingVisible { return .onboarding }
        if paywallOpen { return .paywall }
        return nil
    }

    // MARK: Days

    static func dayNumber(_ day: String) -> Int? {
        TelemetryBuckets.daysBetween(from: "1970-01-01", to: day)
    }

    static func dayKey(_ number: Int) -> String {
        TelemetryBuckets.localDay(Date(timeIntervalSince1970: Double(number) * 86_400), timeZone: TimeZone(identifier: "UTC")!)
    }

    static func weekday(_ number: Int) -> Int {
        ((number + 4) % 7 + 7) % 7
    }
}
