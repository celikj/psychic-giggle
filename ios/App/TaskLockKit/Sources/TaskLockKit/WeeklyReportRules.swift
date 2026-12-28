import Foundation

public enum WeeklyReportRules {
    public enum Entry: String, Equatable {
        case day7
        case user
    }

    public struct DayCount: Equatable, Sendable {
        public let date: String
        public let count: Int

        public init(date: String, count: Int) {
            self.date = date
            self.count = count
        }
    }

    public static let maxDayCount = 1_000_000

    public struct Bar: Equatable {
        public let date: String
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

    public static func last7Days(today: String) -> [String] {
        StatsRules.last7Days(today: today)
    }

    public struct Week: Equatable {
        public let days: [String]
        public let bars: [Bar]
        public let weekCount: Int
        public let headline: Headline
    }

    public static func week(attempts: [DayCount], today: String) -> Week {
        var counts: [String: Int] = [:]
        for day in attempts {
            let count = min(max(day.count, 0), maxDayCount)
            if count > 0 { counts[day.date, default: 0] += count }
        }
        let days = last7Days(today: today)
        let bars = days.enumerated().map { index, date in
            Bar(date: date, weekday: ItemRules.dayNumber(date).map(ItemRules.weekday) ?? 0, count: counts[date] ?? 0, isToday: index == days.count - 1)
        }
        let total = bars.reduce(0) { $0 + $1.count }
        return Week(days: days, bars: bars, weekCount: total, headline: headline(total))
    }

    public static let minimumBarFraction: Double = 0.08

    public static func barFraction(count: Int, tallest: Int) -> Double {
        guard let percent = StatsRules.barHeightPercent(total: count, max: tallest) else { return 0 }
        return min(percent, 100) / 100
    }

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

    public static func completions(tasks: [ToDo], dailies: [Daily], habits: [Habit], today: String) -> Completions {
        let weekly = StatsRules.weekly(tasks: tasks, dailies: dailies, habits: habits, today: today)
        return Completions(total: weekly.totalCompletions, activeDays: weekly.activeDays, bestStreak: weekly.bestStreak)
    }

    public struct Report: Equatable {
        public let week: Week
        public let breakdownUnlocked: Bool
        public let completions: Completions
    }

    public static func report(week: Week, completions: Completions, isPremium: Bool) -> Report {
        Report(week: week, breakdownUnlocked: isPremium, completions: completions)
    }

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

    public static func hasFreeTrial(_ product: PaywallProduct) -> Bool {
        guard let intro = product.introPrice else { return false }
        return intro.price == 0 && intro.periodNumberOfUnits > 0
    }

    public static func offer(entry: Entry, isPremium: Bool, plans: [Plan], resolve: (PaywallMessage) -> String = PaywallCopy.englishText) -> Offer {
        if isPremium { return .none }
        if entry != .day7 { return .teaser }
        guard let trial = plans.first(where: { hasFreeTrial($0.product) }),
              let note = SubscriptionCopy.offerCopy(trial.product, trial.eligibility, resolve: resolve).offerNote else { return .plans }
        return .freeTrial(note: note)
    }

    public static let paywallSource = "weekly_report"

    public static func paywallTrigger(_ entry: Entry) -> String {
        entry == .day7 ? "proactive" : "user"
    }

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

    public static func viewedProps(report: Report, offer: Offer, entry: Entry) -> [String: TelemetryProp] {
        ["trigger": .string(entry.rawValue), "attempts": .string(TelemetryBuckets.weeklyAttempts(Double(report.week.weekCount))), "offer": .string(offer.kind)]
    }

    public struct ReportInput {
        public let attempts: [DayCount]
        public let tasks: [ToDo]
        public let dailies: [Daily]
        public let habits: [Habit]
        public let plans: [Plan]
        public let today: String

        public init(attempts: [DayCount], tasks: [ToDo], dailies: [Daily], habits: [Habit], plans: [Plan], today: String) {
            self.attempts = attempts
            self.tasks = tasks
            self.dailies = dailies
            self.habits = habits
            self.plans = plans
            self.today = today
        }
    }

    public struct Presentation: Equatable {
        public let entry: Entry
        public let report: Report
        public let offer: Offer
        public let paywall: PaywallRequest?
        public let viewed: [String: TelemetryProp]

        public init(entry: Entry, report: Report, offer: Offer, paywall: PaywallRequest?, viewed: [String: TelemetryProp]) {
            self.entry = entry
            self.report = report
            self.offer = offer
            self.paywall = paywall
            self.viewed = viewed
        }
    }

    public static func presentation(
        entry: Entry,
        isPremium: Bool,
        input: ReportInput,
        resolve: (PaywallMessage) -> String = PaywallCopy.englishText
    ) -> Presentation {
        let weekOfBlocks = week(attempts: input.attempts, today: input.today)
        let done = completions(tasks: input.tasks, dailies: input.dailies, habits: input.habits, today: input.today)
        let shown = report(week: weekOfBlocks, completions: done, isPremium: isPremium)
        let ask = offer(entry: entry, isPremium: isPremium, plans: input.plans, resolve: resolve)
        return Presentation(
            entry: entry,
            report: shown,
            offer: ask,
            paywall: ask == .none ? nil : paywallRequest(entry),
            viewed: viewedProps(report: shown, offer: ask, entry: entry)
        )
    }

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

    public struct Day7Input {
        public let installDate: String
        public let isPremium: Bool?
        public let shown: Bool
        public let onboardingVisible: Bool
        public let paywallOpen: Bool
        public let webSheetVisible: Bool
        public let report: ReportInput

        public init(installDate: String, isPremium: Bool?, shown: Bool, onboardingVisible: Bool, paywallOpen: Bool, webSheetVisible: Bool, report: ReportInput) {
            self.installDate = installDate
            self.isPremium = isPremium
            self.shown = shown
            self.onboardingVisible = onboardingVisible
            self.paywallOpen = paywallOpen
            self.webSheetVisible = webSheetVisible
            self.report = report
        }
    }

    public struct Day7Effects {
        public let storeFlag: () throws -> Void
        public let present: (Presentation) -> Void

        public init(storeFlag: @escaping () throws -> Void, present: @escaping (Presentation) -> Void) {
            self.storeFlag = storeFlag
            self.present = present
        }
    }

    public enum Day7Outcome: Equatable {
        case blocked(Block)
        case flagNotStored
        case shown(Presentation)
    }

    public static func day7WeeklyReport(
        _ input: Day7Input,
        resolve: (PaywallMessage) -> String = PaywallCopy.englishText,
        effects: Day7Effects
    ) -> Day7Outcome {
        if let block = day7BlockedBy(
            installDate: input.installDate, today: input.report.today, isPremium: input.isPremium, shown: input.shown,
            onboardingVisible: input.onboardingVisible, paywallOpen: input.paywallOpen, webSheetVisible: input.webSheetVisible
        ) {
            return .blocked(block)
        }
        let toShow = presentation(entry: .day7, isPremium: false, input: input.report, resolve: resolve)
        do {
            try effects.storeFlag()
        } catch {
            return .flagNotStored
        }
        effects.present(toShow)
        return .shown(toShow)
    }
}
