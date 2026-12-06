import Foundation

/// The weekly report's pure decisions (roadmap P2-06b): a port of
/// src/lib/nativeWeeklyReportPlan.ts (P2-06a), held to
/// `src/lib/__fixtures__/weekly-report.json`, generated from the TypeScript.
/// Days are local `YYYY-MM-DD` keys and day numbers, so no time zone or
/// daylight saving change can move one.
///
/// The week's completions and best streak (`computeWeeklyStats`) are computed
/// here from the items, with the streak rules of `ItemRules` (P3-02): the
/// number the shield shows as the current streak and the stats card calls
/// "Best streak".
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

    /// The tiles' numbers, over the same seven days as the bars: the week's completions (a to-do done and dated that day, a daily or a habit checked off that day), the days with at least one, and the best current streak over all dailies and habits. These are exact counts of the app's own records and carry no "about".
    public static func completions(tasks: [ToDo], dailies: [Daily], habits: [Habit], today: String) -> Completions {
        var total = 0
        var activeDays = 0
        for date in last7Days(today: today) {
            let doneToday = tasks.filter { $0.date == date && $0.completed }.count
                + dailies.filter { ($0.completedDates ?? []).contains(date) }.count
                + habits.filter { ($0.completedDates ?? []).contains(date) }.count
            total += doneToday
            if doneToday > 0 { activeDays += 1 }
        }
        let streaks = dailies.map { ItemRules.dailyStreak($0, today: today) } + habits.map { ItemRules.habitStreak($0, today: today) }
        return Completions(total: total, activeDays: activeDays, bestStreak: streaks.max() ?? 0)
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

    /// The paywall trigger of the report's button: `proactive` on day 7, `user` from Settings.
    public static func paywallTrigger(_ entry: Entry) -> String {
        entry == .day7 ? "proactive" : "user"
    }

    /// The paywall the report asks for: the payload of `Shell.present('paywall', …)` without its function.
    public struct PaywallRequest: Equatable {
        public let source: String
        public let trigger: String

        public init(source: String, trigger: String) {
            self.source = source
            self.trigger = trigger
        }
    }

    public static func paywallRequest(_ entry: Entry) -> PaywallRequest {
        PaywallRequest(source: paywallSource, trigger: paywallTrigger(entry))
    }

    // MARK: The event

    /// The props of `weekly_report_viewed`: the entry, the headline's count as a bucket (`TelemetryBuckets.weeklyAttempts`) and the offer, never a raw count or a day.
    public static func viewedProps(report: Report, offer: Offer, entry: Entry) -> [String: TelemetryProp] {
        ["trigger": .string(entry.rawValue), "attempts": .string(TelemetryBuckets.weeklyAttempts(Double(report.week.weekCount))), "offer": .string(offer.kind)]
    }

    // MARK: One presentation

    /// Everything one showing of the report needs, whichever way it was opened.
    public struct Presentation: Equatable {
        public let entry: Entry
        public let report: Report
        public let offer: Offer
        /// Nil when there is no button to press: a subscriber's report.
        public let paywall: PaywallRequest?
        /// The properties of `weekly_report_viewed`, sent as the cover appears.
        public let viewed: [String: TelemetryProp]

        public init(entry: Entry, report: Report, offer: Offer, paywall: PaywallRequest?, viewed: [String: TelemetryProp]) {
            self.entry = entry
            self.report = report
            self.offer = offer
            self.paywall = paywall
            self.viewed = viewed
        }
    }

    /// The report of one presentation: the week from the counter's days, the tiles from the items, the offer from the entitlement and the plans, and the event's properties. `today` is the caller's one reading of the day.
    public static func presentation(
        entry: Entry,
        isPremium: Bool,
        attempts: [(date: String, count: Int)],
        tasks: [ToDo],
        dailies: [Daily],
        habits: [Habit],
        plans: [Plan],
        today: String,
        resolve: (PaywallMessage) -> String = PaywallCopy.englishText
    ) -> Presentation {
        let weekOfBlocks = week(attempts: attempts, today: today)
        let done = completions(tasks: tasks, dailies: dailies, habits: habits, today: today)
        let shown = report(week: weekOfBlocks, completions: done, isPremium: isPremium)
        let ask = offer(entry: entry, isPremium: isPremium, plans: plans, resolve: resolve)
        return Presentation(
            entry: entry,
            report: shown,
            offer: ask,
            paywall: ask == .none ? nil : paywallRequest(entry),
            viewed: viewedProps(report: shown, offer: ask, entry: entry)
        )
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
        case webSheet = "web_sheet"
    }

    /// Why the day-7 report is not shown now, or nil when it is due. The first three are final for the day; the rest are moments, so the check runs again when the app next comes to the foreground.
    public static func day7BlockedBy(installDate: String, today: String, isPremium: Bool?, shown: Bool, onboardingVisible: Bool, paywallOpen: Bool, webSheetVisible: Bool) -> Block? {
        guard let day = TelemetryBuckets.daysBetween(from: installDate, to: today), day >= firstDay, day <= lastDay else { return .notDay7 }
        if shown { return .alreadyShown }
        if isPremium == true { return .subscriber }
        if isPremium == nil { return .planUnknown }
        if onboardingVisible { return .onboarding }
        if paywallOpen { return .paywall }
        if webSheetVisible { return .webSheet }
        return nil
    }

    /// Everything the day-7 check reads. The app fills it in once, on the main thread, from the store, the App Group and RevenueCat.
    public struct Day7Input {
        /// The stored install date: a local `YYYY-MM-DD`, or `pre` or `unknown` when it was never recorded.
        public let installDate: String
        /// Today, local `YYYY-MM-DD`. Read once, so the rule and the report's seven days cannot disagree.
        public let today: String
        /// Nil until the entitlement is known (RevenueCat has answered in this process); a trial counts as Premium.
        public let isPremium: Bool?
        /// The persisted flag: the day-7 report was already shown on this install.
        public let shown: Bool
        /// The intro or the routine builder is on screen, a replay included.
        public let onboardingVisible: Bool
        /// A paywall is open, or on its way.
        public let paywallOpen: Bool
        /// A sheet of the web layer is on screen (the shell's `webFront`).
        public let webSheetVisible: Bool
        /// The counter's days (`days`, never `rawDays`), already clamped.
        public let attempts: [(date: String, count: Int)]
        public let tasks: [ToDo]
        public let dailies: [Daily]
        public let habits: [Habit]
        /// The paywall's packages with RevenueCat's eligibility answer; empty until the offerings load.
        public let plans: [Plan]

        public init(
            installDate: String,
            today: String,
            isPremium: Bool?,
            shown: Bool,
            onboardingVisible: Bool,
            paywallOpen: Bool,
            webSheetVisible: Bool,
            attempts: [(date: String, count: Int)],
            tasks: [ToDo],
            dailies: [Daily],
            habits: [Habit],
            plans: [Plan]
        ) {
            self.installDate = installDate
            self.today = today
            self.isPremium = isPremium
            self.shown = shown
            self.onboardingVisible = onboardingVisible
            self.paywallOpen = paywallOpen
            self.webSheetVisible = webSheetVisible
            self.attempts = attempts
            self.tasks = tasks
            self.dailies = dailies
            self.habits = habits
            self.plans = plans
        }
    }

    /// What the app does when the day-7 report is due. Both run at once, on the caller's thread.
    public struct Day7Effects {
        /// Stores the flag, before anything is shown. A throw means it is not stored: nothing is shown then.
        public let storeFlag: () throws -> Void
        /// Presents the cover with everything to show. It sends `weekly_report_viewed` as it appears.
        public let present: (Presentation) -> Void

        public init(storeFlag: @escaping () throws -> Void, present: @escaping (Presentation) -> Void) {
            self.storeFlag = storeFlag
            self.present = present
        }
    }

    /// How the day-7 check ended.
    public enum Day7Outcome: Equatable {
        /// Not due now: the first rule that applies.
        case blocked(Block)
        /// Due, but the flag could not be stored: nothing was shown, so the report is not spent and the check runs again when the app next comes to the foreground.
        case flagNotStored
        /// Shown: the flag is stored and the cover was asked for.
        case shown(Presentation)
    }

    /// The check the app runs each time it comes to the foreground, as one call (plan section "The day-7 report"): decide, store the flag, present. The event is the cover's, as it appears. Nothing at all happens while a rule blocks the report: there is nothing to count.
    public static func day7WeeklyReport(
        _ input: Day7Input,
        resolve: (PaywallMessage) -> String = PaywallCopy.englishText,
        effects: Day7Effects
    ) -> Day7Outcome {
        if let block = day7BlockedBy(
            installDate: input.installDate, today: input.today, isPremium: input.isPremium, shown: input.shown,
            onboardingVisible: input.onboardingVisible, paywallOpen: input.paywallOpen, webSheetVisible: input.webSheetVisible
        ) {
            return .blocked(block)
        }
        // The rule above has settled it: this is a free user in the day 7 to 13 window, with nothing else on screen.
        let toShow = presentation(
            entry: .day7, isPremium: false, attempts: input.attempts, tasks: input.tasks, dailies: input.dailies,
            habits: input.habits, plans: input.plans, today: input.today, resolve: resolve
        )
        do {
            try effects.storeFlag()
        } catch {
            return .flagNotStored
        }
        effects.present(toShow)
        return .shown(toShow)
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
