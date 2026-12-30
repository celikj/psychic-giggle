import Foundation

public enum OnboardingMode: String, Equatable, Hashable, CaseIterable, Sendable {
    case firstRun = "first_run"
    case replay
}

public enum OnboardingStep: String, Equatable, Hashable, CaseIterable, Sendable {
    case welcome
    case getDone = "get_done"
    case questions
    case projection
    case attribution
    case screenTimePermission = "screen_time_permission"
    case paywall
    case howItWorks = "how_it_works"
    case appSelection = "app_selection"
    case firstItem = "first_item"
    case firstLockCheck = "first_lock_check"
    case notifications
    case widget
    case sleep
    case uninstallLock = "uninstall_lock"

    public static let plan: [OnboardingStep] = [.welcome, .getDone, .questions, .projection, .attribution, .howItWorks, .screenTimePermission]

    public static let resumable: [OnboardingStep] = plan + [.paywall, .appSelection, .firstItem, .firstLockCheck, .sleep, .uninstallLock, .notifications, .widget]

    public static let runOrder: [OnboardingStep] = plan + [.paywall, .appSelection, .firstItem, .firstLockCheck, .sleep, .uninstallLock, .notifications, .widget]

    public var position: Int { (Self.allCases.firstIndex(of: self) ?? 0) + 1 }
}

public enum OnboardingAttribution: String, Equatable, Hashable, CaseIterable, Sendable {
    case appStore = "app_store"
    case social
    case video
    case friend
    case search
    case article
    case other
}

public enum OnboardingGoal: String, Equatable, Hashable, CaseIterable, Sendable {
    case study
    case work
    case workout
    case sleep
    case chores
    case lessScrolling = "less_scrolling"
    case reading
    case other

    public var unitMinutes: Double? {
        switch self {
        case .study: return 120
        case .work: return 90
        case .workout, .reading: return 60
        case .sleep: return 480
        case .chores: return 45
        case .lessScrolling, .other: return nil
        }
    }
}

public enum OnboardingUnfinished: String, Equatable, Hashable, CaseIterable, Sendable {
    case noneOrOne = "none_or_one"
    case twoToFive = "two_to_five"
    case sixToTen = "six_to_ten"
    case moreThanTen = "more_than_ten"

    public var putsThingsOff: Bool { self != .noneOrOne }
}

public enum OnboardingScreenTime: String, Equatable, Hashable, CaseIterable, Sendable {
    case underOne = "under_one"
    case oneToThree = "one_to_three"
    case threeToFour = "three_to_four"
    case fourToFive = "four_to_five"
    case fiveToSeven = "five_to_seven"
    case overSeven = "over_seven"

    public var minutes: Double {
        switch self {
        case .underOne: return 45
        case .oneToThree: return 120
        case .threeToFour: return 210
        case .fourToFive: return 270
        case .fiveToSeven: return 360
        case .overSeven: return 480
        }
    }

    public static func range(of minutes: Double?) -> OnboardingScreenTime? {
        guard let minutes, minutes.isFinite, minutes >= 0 else { return nil }
        switch minutes {
        case ..<60: return .underOne
        case ..<180: return .oneToThree
        case ..<240: return .threeToFour
        case ..<300: return .fourToFive
        case ..<420: return .fiveToSeven
        default: return .overSeven
        }
    }
}

public enum OnboardingAge: String, Equatable, Hashable, CaseIterable, Sendable {
    case under18 = "under_18"
    case from18 = "18_24"
    case from25 = "25_34"
    case from35 = "35_44"
    case from45 = "45_54"
    case from55 = "55_64"
    case over64 = "65_plus"

    public var typicalAge: Double {
        switch self {
        case .under18: return 16
        case .from18: return 21
        case .from25: return 30
        case .from35: return 40
        case .from45: return 50
        case .from55: return 60
        case .over64: return 70
        }
    }

    public var yearsAhead: Double { max(10, OnboardingFlow.projectionLifeYears - typicalAge) }
}

public enum OnboardingOccupation: String, Equatable, Hashable, CaseIterable, Sendable {
    case tech
    case business
    case remote
    case finance
    case creative
    case student
    case caregiver
    case retired
    case other
    case unsaid

    public var hintedGoal: OnboardingGoal? {
        switch self {
        case .student: return .study
        case .tech, .business, .remote, .finance: return .work
        case .creative, .caregiver, .retired, .other, .unsaid: return nil
        }
    }
}

public struct OnboardingAnswers: Equatable, Hashable, Codable, Sendable {
    public var goals: [OnboardingGoal]
    public var unfinished: OnboardingUnfinished?
    public var estimatedDailyMinutes: Double?
    public var occupation: String
    public var attribution: OnboardingAttribution?
    public var age: OnboardingAge?

    public init(goals: [OnboardingGoal] = [], unfinished: OnboardingUnfinished? = nil, estimatedDailyMinutes: Double? = nil, occupation: String = "", attribution: OnboardingAttribution? = nil, age: OnboardingAge? = nil) {
        self.age = age
        self.goals = goals
        self.unfinished = unfinished
        self.estimatedDailyMinutes = estimatedDailyMinutes
        self.occupation = occupation
        self.attribution = attribution
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        var goals: [OnboardingGoal] = []
        for element in try c.optional("goals", as: [Lenient.Text].self) ?? [] {
            if case .text(let raw) = element, let goal = OnboardingGoal(rawValue: raw), !goals.contains(goal) { goals.append(goal) }
        }
        self.goals = goals
        unfinished = Lenient.string(c, AnyKey("unfinished")).flatMap(OnboardingUnfinished.init(rawValue:))
        estimatedDailyMinutes = Lenient.number(c, AnyKey("estimatedDailyMinutes")).flatMap { $0 >= 0 && $0 <= OnboardingFlow.minutesPerDay ? $0 : nil }
        occupation = String((Lenient.string(c, AnyKey("occupation")) ?? "").prefix(OnboardingFlow.occupationLimit))
        attribution = Lenient.string(c, AnyKey("attribution")).flatMap(OnboardingAttribution.init(rawValue:))
        age = Lenient.string(c, AnyKey("age")).flatMap(OnboardingAge.init(rawValue:))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: AnyKey.self)
        try c.put(goals.map(\.rawValue), "goals")
        try c.putIfPresent(unfinished?.rawValue, "unfinished")
        try c.putIfPresent(estimatedDailyMinutes, "estimatedDailyMinutes")
        if !occupation.isEmpty { try c.put(occupation, "occupation") }
        try c.putIfPresent(attribution?.rawValue, "attribution")
        try c.putIfPresent(age?.rawValue, "age")
    }
}

public enum ScreenTimeAuthorization: String, Equatable, Hashable, CaseIterable {
    case approved, denied, notDetermined, unavailable
}

public struct ScreenTimeAuthResult: Equatable, Hashable {
    public enum Outcome: String, Equatable, Hashable, CaseIterable {
        case granted, denied, failed, unavailable
    }

    public var outcome: Outcome
    public var code: String?
    public var message: String?

    public init(outcome: Outcome, code: String? = nil, message: String? = nil) {
        self.outcome = outcome
        self.code = code
        self.message = message
    }
}

public typealias TryNowOutcome = FirstRunRecord.TryNow

public struct OnboardingState: Equatable, Hashable {
    public enum Phase: Equatable, Hashable {
        case plan(OnboardingStep)
        case paywall
        case howItWorks
        case firstItem(result: ScreenTimeAuthResult?)
        case firstLockCheck
        case sleep
        case uninstallLock
        case notifications
        case widget
        case done(tryNow: TryNowOutcome)
    }

    public let mode: OnboardingMode
    public let skippedPlan: Bool
    public let phase: Phase

    init(mode: OnboardingMode, skippedPlan: Bool, phase: Phase) {
        self.mode = mode
        self.skippedPlan = skippedPlan
        self.phase = phase
    }

    public var step: OnboardingStep? {
        switch phase {
        case .plan(let step): return step
        case .paywall: return .paywall
        case .howItWorks: return .howItWorks
        case .firstItem: return .firstItem
        case .firstLockCheck: return .firstLockCheck
        case .sleep: return .sleep
        case .uninstallLock: return .uninstallLock
        case .notifications: return .notifications
        case .widget: return .widget
        case .done: return nil
        }
    }
}

public enum OnboardingAction: Equatable, Hashable {
    case next
    case back
    case skip
    case authResult(ScreenTimeAuthResult)
    case setupDone(authorization: ScreenTimeAuthorization, selectionCount: Int)
    case paywallDone
    case notificationsDone
    case firstItemDone(saved: Bool, lockUp: Bool)
    case lockCheckDone
    case sleepDone
    case uninstallLockDone
}

public enum BackupCheck: String, Equatable, Hashable, CaseIterable {
    case pending, none, declined, restored
    case restoreFailed = "restore_failed"
}

public enum FirstRunEntry: String, Equatable, Hashable, CaseIterable {
    case home, wait, onboarding
}

public struct ReclaimedTime: Equatable, Hashable {
    public var dailyMinutes: Int
    public var weeklyMinutes: Int
}

public struct TimeWonBack: Equatable, Hashable, Sendable {
    public struct Equivalent: Equatable, Hashable, Sendable {
        public var count: Int
        public var goal: OnboardingGoal
    }

    public var dailyMinutes: Int
    public var daysAYear: Int
    public var hoursAYear: Double
    public var equivalent: Equivalent?
}

public struct LifeProjection: Equatable, Hashable, Sendable {
    public var daysThisYear: Int
    public var yearsOfLife: Int
    public var yearsBack: Int

    public init(daysThisYear: Int, yearsOfLife: Int, yearsBack: Int) {
        self.daysThisYear = daysThisYear
        self.yearsOfLife = yearsOfLife
        self.yearsBack = yearsBack
    }
}

public struct FirstTaskIdea: Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public let daily: Bool
    public let time: String?

    private init(_ id: String, daily: Bool = false, time: String? = nil) {
        self.id = id
        self.daily = daily
        self.time = time
    }

    public static let puttingOff = FirstTaskIdea("putting_off")
    public static let study = FirstTaskIdea("study")
    public static let work = FirstTaskIdea("work")
    public static let workout = FirstTaskIdea("workout")
    public static let sleep = FirstTaskIdea("sleep", daily: true, time: "22:00")
    public static let chores = FirstTaskIdea("chores")
    public static let read = FirstTaskIdea("read")
    public static let routine = FirstTaskIdea("routine", daily: true, time: "07:30")
    public static let call = FirstTaskIdea("call")

    public static func suggested(for goal: OnboardingGoal) -> FirstTaskIdea {
        switch goal {
        case .study: return .study
        case .work: return .work
        case .workout: return .workout
        case .sleep: return .sleep
        case .chores: return .chores
        case .lessScrolling, .reading: return .read
        case .other: return .routine
        }
    }
}

public struct OnboardingMilestones: Equatable, Hashable {
    public enum Onboarding: String, Equatable, Hashable, CaseIterable {
        case completed, skipped
    }

    public var onboarding: Onboarding
    public var firstItem: FirstRunRecord.FirstItem
    public var tryNow: TryNowOutcome
}

public struct OnboardingProgress: Codable, Equatable, Hashable, Sendable {
    public static let version = 1
    static let fieldNames = ["v", "mode", "skippedPlan", "step", "answers", "item"]

    public struct Item: Codable, Equatable, Hashable, Sendable {
        public var source: String
        public var kind: String
        public var title: String
        public var locked: Bool

        public init(source: String, kind: String, title: String, locked: Bool) {
            self.source = source
            self.kind = kind
            self.title = title
            self.locked = locked
        }
    }

    public var mode: OnboardingMode
    public var skippedPlan: Bool
    public var step: OnboardingStep
    public var answers: OnboardingAnswers
    public var item: Item?
    public var unknownFields: [String: JSONValue]

    public init(mode: OnboardingMode, skippedPlan: Bool, step: OnboardingStep, answers: OnboardingAnswers, item: Item? = nil) {
        self.mode = mode
        self.skippedPlan = skippedPlan
        self.step = step
        self.answers = answers
        self.item = item
        unknownFields = [:]
    }

    private struct NotASavedRun: Error {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        let version = try c.required("v", as: Int.self)
        let modeText = try c.required("mode", as: String.self)
        let stepText = try c.required("step", as: String.self)
        guard version == Self.version,
              let savedMode = OnboardingMode(rawValue: modeText), savedMode == .firstRun,
              let savedStep = OnboardingStep(rawValue: stepText), OnboardingStep.resumable.contains(savedStep) else {
            throw NotASavedRun()
        }
        mode = savedMode
        skippedPlan = Lenient.boolean(c, AnyKey("skippedPlan")) ?? false
        step = savedStep
        answers = try c.optional("answers", as: OnboardingAnswers.self) ?? OnboardingAnswers()
        item = try? c.optional("item", as: Item.self)
        unknownFields = try c.unknownMembers(excluding: Self.fieldNames)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: AnyKey.self)
        try c.put(Self.version, "v")
        try c.put(mode.rawValue, "mode")
        try c.put(skippedPlan, "skippedPlan")
        try c.put(step.rawValue, "step")
        try c.put(answers, "answers")
        try c.putIfPresent(item, "item")
        try c.putUnknownMembers(unknownFields, excluding: Self.fieldNames)
    }

    public static func read(in store: PersistedStore) -> OnboardingProgress? {
        store.value(OnboardingProgress.self, for: .onboardingProgress)
    }

    public static func write(_ progress: OnboardingProgress, in store: PersistedStore) {
        try? store.write(progress, for: .onboardingProgress)
    }

    public static func clear(in store: PersistedStore) {
        try? store.removeValue(forKey: StoredKey.onboardingProgress.rawKey, origin: .native)
    }
}

public enum OnboardingRatingStep: String, Equatable, CaseIterable, Sendable {
    case enjoying
    case appStore = "app_store"
    case feedback
}

public enum OnboardingRatingAnswer: String, Equatable, CaseIterable, Sendable {
    case yes
    case notReally = "not_really"
    case notNow = "not_now"
}

public enum OnboardingRatingOutcome: String, Equatable, CaseIterable, Sendable {
    case rated
    case notNow = "not_now"
    case closed
    case requestFailed = "request_failed"
}

public enum OnboardingRatingRules {
    public static func step(after answer: OnboardingRatingAnswer) -> OnboardingRatingStep? {
        switch answer {
        case .yes: return .appStore
        case .notReally: return .feedback
        case .notNow: return nil
        }
    }
}

public enum OnboardingFlow {
    public static let minutesPerDay = 24.0 * 60
    private static let projectionIncrement = 5.0
    private static let maxProjectedDailyMinutes = 30.0
    public static let occupationLimit = 80

    public static func start(_ mode: OnboardingMode) -> OnboardingState {
        OnboardingState(mode: mode, skippedPlan: false, phase: .plan(.welcome))
    }

    public static func resume(_ progress: OnboardingProgress) -> OnboardingState {
        let phase: OnboardingState.Phase
        switch progress.step {
        case .welcome, .getDone, .questions, .projection, .attribution, .screenTimePermission:
            phase = .plan(progress.step)
        case .howItWorks:
            phase = progress.skippedPlan ? .howItWorks : .plan(.howItWorks)
        case .paywall:
            phase = afterPaywall(skipped: progress.skippedPlan)
        case .appSelection, .firstItem:
            phase = .firstItem(result: nil)
        case .notifications:
            phase = .notifications
        case .firstLockCheck, .sleep:
            phase = .sleep
        case .uninstallLock:
            phase = .uninstallLock
        case .widget:
            phase = .widget
        }
        return OnboardingState(mode: .firstRun, skippedPlan: progress.skippedPlan, phase: phase)
    }

    private static func afterPaywall(skipped: Bool) -> OnboardingState.Phase {
        skipped ? .howItWorks : .firstItem(result: nil)
    }

    public static func advance(_ state: OnboardingState, _ action: OnboardingAction) -> OnboardingState {
        let mode = state.mode
        let skippedPlan = state.skippedPlan
        func at(_ phase: OnboardingState.Phase, skipped: Bool? = nil) -> OnboardingState {
            OnboardingState(mode: mode, skippedPlan: skipped ?? skippedPlan, phase: phase)
        }
        func afterPlan(skipped: Bool? = nil) -> OnboardingState {
            mode == .firstRun ? at(.paywall, skipped: skipped) : at(afterPaywall(skipped: skipped ?? skippedPlan), skipped: skipped)
        }

        switch state.phase {
        case .done:
            return state

        case .paywall:
            guard action == .paywallDone else { return state }
            return at(afterPaywall(skipped: skippedPlan))

        case .notifications:
            guard action == .notificationsDone else { return state }
            return at(.widget)

        case .widget:
            guard action == .next else { return state }
            return at(.done(tryNow: .unavailable))

        case .howItWorks:
            switch action {
            case .next:
                return at(.firstItem(result: nil))
            default:
                return state
            }

        case .firstLockCheck:
            guard action == .lockCheckDone else { return state }
            return at(.sleep)

        case .sleep:
            guard action == .sleepDone else { return state }
            return at(.uninstallLock)

        case .uninstallLock:
            guard action == .uninstallLockDone else { return state }
            return at(.notifications)

        case .firstItem:
            switch action {
            case .back:
                if skippedPlan { return at(.howItWorks) }
                return mode == .replay ? at(.plan(.screenTimePermission)) : state
            case .authResult(let answer):
                return at(.firstItem(result: answer))
            case .setupDone(let authorization, let selectionCount) where mode == .replay && authorization == .approved && selectionCount > 0:
                return at(.done(tryNow: .unavailable))
            case .firstItemDone(_, let lockUp):
                return mode == .firstRun ? at(lockUp ? .firstLockCheck : .notifications) : at(.done(tryNow: .unavailable))
            default:
                return state
            }

        case .plan(let step):
            let plan = OnboardingStep.plan
            let index = plan.firstIndex(of: step) ?? 0
            switch action {
            case .skip:
                let access = plan.firstIndex(of: .screenTimePermission) ?? index
                return mode == .firstRun && index < access ? at(.plan(.screenTimePermission), skipped: true) : afterPlan(skipped: true)
            case .back:
                guard index > 0, !state.skippedPlan else { return state }
                return at(.plan(plan[index - 1]))
            case .next:
                return index + 1 < plan.count ? at(.plan(plan[index + 1])) : afterPlan()
            default:
                return state
            }
        }
    }

    public static let firstItemTitleLimit = 80

    public static let firstItemDefaultTime = "09:00"

    public static func planFirstItem(title: String, daily: Bool, time: String) -> (title: String, time: String)? {
        let trimmed = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(firstItemTitleLimit))
        guard !trimmed.isEmpty else { return nil }
        guard daily else { return (trimmed, "") }
        let valid = time.range(of: #"^([01]\d|2[0-3]):[0-5]\d$"#, options: .regularExpression) != nil
        return (trimmed, valid ? time : firstItemDefaultTime)
    }

    public static func firstRunEntry(onboarded: Bool, backup: BackupCheck) -> FirstRunEntry {
        if onboarded || backup == .restored { return .home }
        return backup == .pending ? .wait : .onboarding
    }

    public static func projectReclaimedTime(_ estimate: Double?) -> ReclaimedTime? {
        guard let estimate, estimate.isFinite, estimate >= 0, estimate <= minutesPerDay else { return nil }
        let daily = min(maxProjectedDailyMinutes, ((estimate / 10) / projectionIncrement).rounded(.down) * projectionIncrement)
        return ReclaimedTime(dailyMinutes: Int(daily), weeklyMinutes: Int(daily) * 7)
    }

    public static func daysPerYear(dailyMinutes: Double?) -> Int? {
        guard let minutes = dailyMinutes, minutes.isFinite, minutes >= 0, minutes <= minutesPerDay else { return nil }
        return Int((minutes * 365 / minutesPerDay).rounded())
    }

    public static func timeWonBack(dailyMinutes: Double?, goal: OnboardingGoal?) -> TimeWonBack? {
        guard let minutes = dailyMinutes, let reclaimed = projectReclaimedTime(minutes), reclaimed.dailyMinutes > 0,
              let days = daysPerYear(dailyMinutes: Double(reclaimed.dailyMinutes)) else { return nil }
        let hours = Double(reclaimed.dailyMinutes) * 365 / 60
        var equivalent: TimeWonBack.Equivalent?
        if let goal, let unit = goal.unitMinutes {
            equivalent = TimeWonBack.Equivalent(count: about(hours * 60 / unit), goal: goal)
        }
        return TimeWonBack(dailyMinutes: reclaimed.dailyMinutes, daysAYear: days, hoursAYear: hours, equivalent: equivalent)
    }

    public static let wakingHoursPerDay = 16.0
    public static let projectionYears = 60.0
    public static let projectionLifeYears = 90.0
    public static let winBackShare = 0.3

    public static func lifeProjection(dailyMinutes: Double?, age: OnboardingAge? = nil) -> LifeProjection? {
        guard let minutes = dailyMinutes, minutes.isFinite, minutes > 0, minutes <= minutesPerDay else { return nil }
        let share = min(1, minutes / 60 / wakingHoursPerDay)
        let years = share * (age?.yearsAhead ?? projectionYears)
        return LifeProjection(
            daysThisYear: Int((share * 365).rounded()),
            yearsOfLife: Int(years.rounded()),
            yearsBack: max(1, Int((years * winBackShare).rounded()))
        )
    }

    public static func about(_ value: Double) -> Int {
        guard value.isFinite, value >= 0.5 else { return 0 }
        return value >= 100 ? Int((value / 10).rounded() * 10) : Int(value.rounded())
    }

    public static func firstTaskIdeas(goal: OnboardingGoal?, unfinished: OnboardingUnfinished?, occupation: String) -> [FirstTaskIdea] {
        var ideas: [FirstTaskIdea] = []
        if unfinished?.putsThingsOff == true { ideas.append(.puttingOff) }
        if let lead = goal ?? goalHinted(by: occupation) { ideas.append(FirstTaskIdea.suggested(for: lead)) }
        for fallback in [FirstTaskIdea.routine, .call] where ideas.count < 3 {
            ideas.append(fallback)
        }
        var unique: [FirstTaskIdea] = []
        for idea in ideas where !unique.contains(idea) { unique.append(idea) }
        return Array(unique.prefix(3))
    }

    public static func goalHinted(by occupation: String) -> OnboardingGoal? {
        if let picked = OnboardingOccupation(rawValue: occupation) { return picked.hintedGoal }
        let text = occupation.lowercased()
        let study = ["student", "school", "univers", "college", "exam", "pupil", "öğrenc", "élève", "schüler", "estudiante"]
        let work = ["founder", "ceo", "manage", "director", "engineer", "develop", "consult", "offic", "remote", "employ", "sales", "finance", "teacher"]
        if study.contains(where: { text.contains($0) }) { return .study }
        if work.contains(where: { text.contains($0) }) { return .work }
        return nil
    }

    public static func milestones(_ state: OnboardingState, firstItem: FirstRunRecord.FirstItem) -> OnboardingMilestones? {
        guard state.mode == .firstRun, case .done(let tryNow) = state.phase else { return nil }
        return OnboardingMilestones(onboarding: state.skippedPlan ? .skipped : .completed, firstItem: firstItem, tryNow: tryNow)
    }
}
