import Foundation

/// The first run's decisions (roadmap P2-04b; P3-16, then P3-22 for Opal
/// 3.145's onboarding structure). The screens hold one `OnboardingState` and
/// move it only through `OnboardingFlow.advance`.
///
/// The flow teaches one thing, task, lock, unlocked when done, in twelve
/// screens: the welcome, what the user wants to get done, three questions,
/// the time they could win back, where they heard of the app, Screen Time
/// access, Premium, how locking works, the first locking task, a check that
/// the lock is real, the reminders and the widget. Ali's rule for the
/// reference (2026-12-20): its buttons' placement and style and the lengths
/// of its texts are resembled, never copied; every sentence is this app's.
///
/// `src/lib/__fixtures__/onboarding-flow.json` began as a frozen snapshot of
/// what the web build's TypeScript module answered and is kept by hand since;
/// the XCTest suite alone reads it: `OnboardingFlowTests` holds this port to
/// it. Change a rule and its cases in the fixture together.
///
/// One answer leaves the device: where the user heard of the app, as the
/// person property `acquisition_channel`. The rest (the goal, the tasks left
/// unfinished, the estimate and the occupation) only shape what is shown.
///
/// P3-22 also saves where a first run stands (`tl_onboarding_progress`,
/// `OnboardingProgress`), so an interrupted one returns to its screen.
public enum OnboardingMode: String, Equatable, Hashable, CaseIterable, Sendable {
    case firstRun = "first_run"
    case replay
}

/// The screens in their analytics positions (`onboarding_step_viewed.step` is the index plus one).
/// P3-22 rebuilt the flow in Opal 3.145's structure (twelve screens, from 17); funnels compare by `name`.
/// `get_done`, `questions`, `first_lock_check` and `widget` are names since P3-22. `app_selection` is no screen: it is the app picker's own view, sent when the picker opens.
/// Gone with P3-22: `install_reason`, `age`, `screen_time_estimate` (asked inside `questions` now), `building`, `good_news`, `saving`, `commitment` and `facts`.
public enum OnboardingStep: String, Equatable, Hashable, CaseIterable, Sendable {
    case welcome
    /// What the user would like to get done.
    case getDone = "get_done"
    /// Three questions, one page each since P3-24 (`OnboardingModel.QuestionPage`): the tasks left unfinished in a week, the screen time as a range, what describes the user.
    case questions
    /// The time the user could win back this year.
    case projection
    /// Where the user heard of the app.
    case attribution
    /// Screen Time access.
    case screenTimePermission = "screen_time_permission"
    /// First runs only: Premium, once; it can be closed.
    case paywall
    /// How locking works, with a demo of a task checked off.
    case howItWorks = "how_it_works"
    /// The app picker's own view, sent when the picker opens.
    case appSelection = "app_selection"
    /// The first locking task, with the picker.
    case firstItem = "first_item"
    /// First runs only: the user tries a blocked app and finds it shut.
    case firstLockCheck = "first_lock_check"
    /// First runs only: the reminders.
    case notifications
    /// First runs only: the widget.
    case widget
    /// First runs that can lock (P3-24): the nightly sleep lock, offered after the lock check. Its place in the run is before the reminders; its analytics position is after the widget, so the positions before it keep their numbers.
    case sleep
    /// First runs that can lock (P3-24): "Prevent uninstall while blocking", after the sleep lock.
    case uninstallLock = "uninstall_lock"

    /// The questions, in order. Skip leaves them for the first locking task.
    public static let plan: [OnboardingStep] = [.welcome, .getDone, .questions, .projection, .attribution, .screenTimePermission]

    /// The screens a saved first run can name.
    public static let resumable: [OnboardingStep] = plan + [.paywall, .howItWorks, .appSelection, .firstItem, .firstLockCheck, .sleep, .uninstallLock, .notifications, .widget]

    /// Every screen in the order a first run shows them (P3-24): the analytics positions no longer follow it, as the two screens added then were numbered last.
    public static let runOrder: [OnboardingStep] = plan + [.paywall, .howItWorks, .appSelection, .firstItem, .firstLockCheck, .sleep, .uninstallLock, .notifications, .widget]

    /// The 1-based position sent as `step`.
    public var position: Int { (Self.allCases.firstIndex(of: self) ?? 0) + 1 }
}

/// Where the user heard of the app. Sent once, as the person property `acquisition_channel`.
public enum OnboardingAttribution: String, Equatable, Hashable, CaseIterable, Sendable {
    case appStore = "app_store"
    case social
    case video
    case friend
    case search
    case article
    case other
}

/// What the user would like to get done (P3-22). The first one chosen names the suggested first task and what the time won back is counted in. It stays on the device.
public enum OnboardingGoal: String, Equatable, Hashable, CaseIterable, Sendable {
    case study
    case work
    case workout
    case sleep
    case chores
    case lessScrolling = "less_scrolling"
    case reading
    case other

    /// How long one of these takes, when the time won back reads better counted in them than in hours ("about 180 workouts").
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

/// How many tasks the user leaves unfinished in a week (P3-22). It stays on the device.
public enum OnboardingUnfinished: String, Equatable, Hashable, CaseIterable, Sendable {
    case noneOrOne = "none_or_one"
    case twoToFive = "two_to_five"
    case sixToTen = "six_to_ten"
    case moreThanTen = "more_than_ten"

    /// Whether the first task offered should be one the user has been putting off.
    public var putsThingsOff: Bool { self != .noneOrOne }
}

/// The daily screen time, as a range picked on the questions step (P3-24). Each range stands for the minutes it is saved as (`estimatedDailyMinutes`, unchanged in format), so the projection and a saved run read it as before.
public enum OnboardingScreenTime: String, Equatable, Hashable, CaseIterable, Sendable {
    case underOne = "under_one"
    case oneToThree = "one_to_three"
    case threeToFour = "three_to_four"
    case fourToFive = "four_to_five"
    case fiveToSeven = "five_to_seven"
    case overSeven = "over_seven"

    /// The minutes the range is saved as: about its middle.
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

    /// The range a saved estimate falls in (a run saved by the slider before P3-24 included). Nil for none.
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

/// The user's age, as a band (P3-25, as Opal asks it): it sets how many years the projection runs over. It stays on the device.
public enum OnboardingAge: String, Equatable, Hashable, CaseIterable, Sendable {
    case under18 = "under_18"
    case from18 = "18_24"
    case from25 = "25_34"
    case from35 = "35_44"
    case from45 = "45_54"
    case from55 = "55_64"
    case over64 = "65_plus"

    /// About the band's middle.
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

    /// The years ahead to `OnboardingFlow.projectionLifeYears`, at least ten.
    public var yearsAhead: Double { max(10, OnboardingFlow.projectionLifeYears - typicalAge) }
}

/// What best describes the user (P3-24), picked from a list in place of the typed occupation. Saved as its raw value in `occupation`, the same string field, so a saved run keeps its shape; it stays on the device.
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

    /// The goal it suggests for the first task, when the user picked none.
    public var hintedGoal: OnboardingGoal? {
        switch self {
        case .student: return .study
        case .tech, .business, .remote, .finance: return .work
        case .creative, .caregiver, .retired, .other, .unsaid: return nil
        }
    }
}

/// The answers of a run. Only `attribution` leaves the device.
/// Read leniently, as the saved progress is untrusted: a goal this build does not know is dropped, an estimate outside a day is none.
public struct OnboardingAnswers: Equatable, Hashable, Codable, Sendable {
    /// In the order chosen; the first one leads.
    public var goals: [OnboardingGoal]
    public var unfinished: OnboardingUnfinished?
    /// The daily screen time estimate; nil when the user does not know.
    public var estimatedDailyMinutes: Double?
    /// Typed, and optional. It stays on the device, and is saved only while the run is unfinished.
    public var occupation: String
    public var attribution: OnboardingAttribution?
    /// P3-25; absent in a run saved before, which reads as not answered.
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

/// Screen Time authorization as the web adapter reported it (`src/native/screenTime.ts`).
public enum ScreenTimeAuthorization: String, Equatable, Hashable, CaseIterable {
    case approved, denied, notDetermined, unavailable
}

/// One authorization request's result (`AuthResult` in `src/lib/screenTimeAuth.ts`).
public struct ScreenTimeAuthResult: Equatable, Hashable {
    public enum Outcome: String, Equatable, Hashable, CaseIterable {
        case granted, denied, failed, unavailable
    }

    public var outcome: Outcome
    /// The native error code, when the request was rejected.
    public var code: String?
    /// What to tell the user; absent on success.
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
        /// One of the questions (`OnboardingStep.plan`).
        case plan(OnboardingStep)
        /// First runs only: Premium, once.
        case paywall
        case howItWorks
        /// The first locking task, with the picker. `result` is the answer of an access request made on this screen.
        case firstItem(result: ScreenTimeAuthResult?)
        /// First runs only: the chosen apps are locked, and the user is asked to see it.
        case firstLockCheck
        /// First runs that can lock (P3-24): the nightly sleep lock.
        case sleep
        /// First runs that can lock (P3-24): "Prevent uninstall while blocking".
        case uninstallLock
        /// First runs only.
        case notifications
        /// First runs only.
        case widget
        case done(tryNow: TryNowOutcome)
    }

    public let mode: OnboardingMode
    /// Skip was tapped on the questions: the run goes on from Premium (from how locking works on a replay), and the milestone says `skipped`.
    public let skippedPlan: Bool
    public let phase: Phase

    /// Internal: a state comes from `OnboardingFlow.start`, `resume` and `advance` only.
    init(mode: OnboardingMode, skippedPlan: Bool, phase: Phase) {
        self.mode = mode
        self.skippedPlan = skippedPlan
        self.phase = phase
    }

    /// The screen on show; nil once onboarding is done.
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
    /// Leaves the questions. On the questions only.
    case skip
    /// An access request made on the first locking task's screen.
    case authResult(ScreenTimeAuthResult)
    /// A replay: the picker closed and the screen was confirmed, the status read again after it.
    case setupDone(authorization: ScreenTimeAuthorization, selectionCount: Int)
    /// The paywall closed, bought or not.
    case paywallDone
    /// The reminders step was answered (turned on, Not now, or nothing to ask).
    case notificationsDone
    /// The first locking task's screen was left. `saved`: an item was written. `lockUp`: its apps are locked now, so the lock can be tried.
    case firstItemDone(saved: Bool, lockUp: Bool)
    /// The user has tried a blocked app.
    case lockCheckDone
    /// The sleep lock was answered (turned on, Not now, or passed over).
    case sleepDone
    /// "Prevent uninstall while blocking" was answered (turned on, Not now, or passed over).
    case uninstallLockDone
}

/// What a first run does at launch once the iCloud backup check has resolved (`firstRunEntry`).
/// Careful with `.none` where the value is optional: there it means nil. Write `BackupCheck.none`.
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

/// The time the user could win back this year (P3-22), from the screen time answer.
public struct TimeWonBack: Equatable, Hashable, Sendable {
    /// The same time counted in what the user wants to get done.
    public struct Equivalent: Equatable, Hashable, Sendable {
        /// "About N" of them.
        public var count: Int
        public var goal: OnboardingGoal
    }

    public var dailyMinutes: Int
    /// Whole days a year, rounded.
    public var daysAYear: Int
    public var hoursAYear: Double
    /// Nil when the goal has no length of its own; the hours are said then.
    public var equivalent: Equivalent?
}

/// The projection screen's figures (P3-25), in the reference's way: the screen time estimate as a share of 16 waking hours, over this year and over the years ahead, and the part of it the app can win back.
public struct LifeProjection: Equatable, Hashable, Sendable {
    /// Whole days of this year on the phone.
    public var daysThisYear: Int
    /// Whole years of the years ahead on the phone.
    public var yearsOfLife: Int
    /// Whole years the app can win back.
    public var yearsBack: Int

    public init(daysThisYear: Int, yearsOfLife: Int, yearsBack: Int) {
        self.daysThisYear = daysThisYear
        self.yearsOfLife = yearsOfLife
        self.yearsBack = yearsBack
    }
}

/// A first locking task offered on its screen.
public struct FirstTaskIdea: Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public let daily: Bool
    /// "HH:MM", for a daily.
    public let time: String?

    private init(_ id: String, daily: Bool = false, time: String? = nil) {
        self.id = id
        self.daily = daily
        self.time = time
    }

    /// One the user has been putting off, as they leave tasks unfinished.
    public static let puttingOff = FirstTaskIdea("putting_off")
    public static let study = FirstTaskIdea("study")
    public static let work = FirstTaskIdea("work")
    public static let workout = FirstTaskIdea("workout")
    public static let sleep = FirstTaskIdea("sleep", daily: true, time: "22:00")
    public static let chores = FirstTaskIdea("chores")
    public static let read = FirstTaskIdea("read")
    public static let routine = FirstTaskIdea("routine", daily: true, time: "07:30")
    public static let call = FirstTaskIdea("call")

    /// The task a goal suggests.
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

/// The P1-17 RevenueCat values for a finished first run.
public struct OnboardingMilestones: Equatable, Hashable {
    public enum Onboarding: String, Equatable, Hashable, CaseIterable {
        case completed, skipped
    }

    public var onboarding: Onboarding
    public var firstItem: FirstRunRecord.FirstItem
    public var tryNow: TryNowOutcome
}

/// `tl_onboarding_progress` (P3-22): where an unfinished first run stands, so an interrupted one returns to its screen with its answers. Native alone writes and reads it. It is removed when the run ends, however it ended, and by "Reset app data" with every `tl_` key; a backup never holds it.
/// Absent, unreadable, of another version or naming a replay: there is no run to return to.
public struct OnboardingProgress: Codable, Equatable, Hashable, Sendable {
    public static let version = 1
    static let fieldNames = ["v", "mode", "skippedPlan", "step", "answers"]

    public var mode: OnboardingMode
    public var skippedPlan: Bool
    /// The screen to return to.
    public var step: OnboardingStep
    public var answers: OnboardingAnswers
    /// Members this build does not know: kept as stored and written back.
    public var unknownFields: [String: JSONValue]

    public init(mode: OnboardingMode, skippedPlan: Bool, step: OnboardingStep, answers: OnboardingAnswers) {
        self.mode = mode
        self.skippedPlan = skippedPlan
        self.step = step
        self.answers = answers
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
        unknownFields = try c.unknownMembers(excluding: Self.fieldNames)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: AnyKey.self)
        try c.put(Self.version, "v")
        try c.put(mode.rawValue, "mode")
        try c.put(skippedPlan, "skippedPlan")
        try c.put(step.rawValue, "step")
        try c.put(answers, "answers")
        try c.putUnknownMembers(unknownFields, excluding: Self.fieldNames)
    }

    /// The saved run, or nil when there is none this build can read.
    public static func read(in store: PersistedStore) -> OnboardingProgress? {
        store.value(OnboardingProgress.self, for: .onboardingProgress)
    }

    /// Saves where the run stands. Nothing is at stake if the store refuses: the run then starts over after a kill.
    public static func write(_ progress: OnboardingProgress, in store: PersistedStore) {
        try? store.write(progress, for: .onboardingProgress)
    }

    /// Forgets the saved run.
    public static func clear(in store: PersistedStore) {
        try? store.removeValue(forKey: StoredKey.onboardingProgress.rawKey, origin: .native)
    }
}

/// The rating ask of the first run (P3-22), as the reference has it: a yes-or-no question first, then the App Store or a note to the developer. It comes right after the user has seen the lock work.
public enum OnboardingRatingStep: String, Equatable, CaseIterable, Sendable {
    /// "Are you enjoying Steadlock so far?"
    case enjoying
    /// After yes: the App Store.
    case appStore = "app_store"
    /// After not really: what could be better, by mail.
    case feedback
}

/// The answer to the question. The raw values are `onboarding_rating_answered.answer`.
public enum OnboardingRatingAnswer: String, Equatable, CaseIterable, Sendable {
    case yes
    case notReally = "not_really"
    case notNow = "not_now"
}

public enum OnboardingRatingRules {
    /// The screen an answer leads to; nil when the ask is over.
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
    /// The most letters of the occupation that are kept.
    public static let occupationLimit = 80

    public static func start(_ mode: OnboardingMode) -> OnboardingState {
        OnboardingState(mode: mode, skippedPlan: false, phase: .plan(.welcome))
    }

    /// Where a saved first run returns to. Never the paywall: it is offered once, and its cover is gone after a kill. Never the lock check: the user may have tried the lock already. A replay never saves, so a record can only be a first run's.
    public static func resume(_ progress: OnboardingProgress) -> OnboardingState {
        let phase: OnboardingState.Phase
        switch progress.step {
        case .welcome, .getDone, .questions, .projection, .attribution, .screenTimePermission:
            phase = .plan(progress.step)
        case .paywall, .howItWorks:
            phase = .howItWorks
        case .appSelection, .firstItem:
            phase = .firstItem(result: nil)
        case .firstLockCheck, .notifications:
            phase = .notifications
        case .sleep:
            phase = .sleep
        case .uninstallLock:
            phase = .uninstallLock
        case .widget:
            phase = .widget
        }
        return OnboardingState(mode: .firstRun, skippedPlan: progress.skippedPlan, phase: phase)
    }

    public static func advance(_ state: OnboardingState, _ action: OnboardingAction) -> OnboardingState {
        let mode = state.mode
        let skippedPlan = state.skippedPlan
        func at(_ phase: OnboardingState.Phase, skipped: Bool? = nil) -> OnboardingState {
            OnboardingState(mode: mode, skippedPlan: skipped ?? skippedPlan, phase: phase)
        }
        /// What follows the questions: the paywall on a first run, how locking works on a replay.
        func afterPlan(skipped: Bool? = nil) -> OnboardingState {
            mode == .firstRun ? at(.paywall, skipped: skipped) : at(.howItWorks, skipped: skipped)
        }

        switch state.phase {
        case .done:
            return state

        // No Back: the paywall and the reminders are answered once.
        case .paywall:
            guard action == .paywallDone else { return state }
            return at(.howItWorks)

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
            case .back:
                // A replay goes back to the last question; a first run has the paywall behind it.
                return mode == .replay && !skippedPlan ? at(.plan(.screenTimePermission)) : state
            default:
                return state
            }

        case .firstLockCheck:
            guard action == .lockCheckDone else { return state }
            return at(.sleep)

        // No Back: each is answered once, like the reminders.
        case .sleep:
            guard action == .sleepDone else { return state }
            return at(.uninstallLock)

        case .uninstallLock:
            guard action == .uninstallLockDone else { return state }
            return at(.notifications)

        case .firstItem:
            switch action {
            case .back:
                return at(.howItWorks)
            case .authResult(let answer):
                return at(.firstItem(result: answer))
            case .setupDone(let authorization, let selectionCount) where mode == .replay && authorization == .approved && selectionCount > 0:
                return at(.done(tryNow: .unavailable))
            case .firstItemDone(_, let lockUp):
                // No Back after this: a first item is never created twice.
                return mode == .firstRun ? at(lockUp ? .firstLockCheck : .notifications) : at(.done(tryNow: .unavailable))
            default:
                return state
            }

        case .plan(let step):
            let plan = OnboardingStep.plan
            let index = plan.firstIndex(of: step) ?? 0
            switch action {
            case .skip:
                return afterPlan(skipped: true)
            case .back:
                guard index > 0 else { return state }
                return at(.plan(plan[index - 1]))
            case .next:
                return index + 1 < plan.count ? at(.plan(plan[index + 1])) : afterPlan()
            default:
                return state
            }
        }
    }

    /// P1-14's cap on the first item's title (`FIRST_ITEM_MAX_LENGTH`).
    public static let firstItemTitleLimit = 80

    /// The time a first daily gets when its typed time does not read as `HH:MM` (`FIRST_ITEM_DEFAULT_TIME`).
    public static let firstItemDefaultTime = "09:00"

    /// The first item's plan from what was typed (`planFirstItem` in src/lib/firstSession.ts, ported in P3-08): the title trimmed and capped, a `today` answer a task, a `daily` answer a daily whose time is kept when it reads as `HH:MM` and the default otherwise. Nil when no usable title remains; the screen then shows its failure the way an unreadable store did (`saveFailed`).
    public static func planFirstItem(title: String, daily: Bool, time: String) -> (title: String, time: String)? {
        let trimmed = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(firstItemTitleLimit))
        guard !trimmed.isEmpty else { return nil }
        guard daily else { return (trimmed, "") }
        let valid = time.range(of: #"^([01]\d|2[0-3]):[0-5]\d$"#, options: .regularExpression) != nil
        return (trimmed, valid ? time : firstItemDefaultTime)
    }

    /// Never presents onboarding before the backup check resolves: the first item would start the auto-backup, which overwrites the backup the user was about to restore.
    public static func firstRunEntry(onboarded: Bool, backup: BackupCheck) -> FirstRunEntry {
        if onboarded || backup == .restored { return .home }
        return backup == .pending ? .wait : .onboarding
    }

    /// A tenth of the estimate, rounded down to five minutes, at most 30 minutes a day. Nil outside 0...1440.
    public static func projectReclaimedTime(_ estimate: Double?) -> ReclaimedTime? {
        guard let estimate, estimate.isFinite, estimate >= 0, estimate <= minutesPerDay else { return nil }
        let daily = min(maxProjectedDailyMinutes, ((estimate / 10) / projectionIncrement).rounded(.down) * projectionIncrement)
        return ReclaimedTime(dailyMinutes: Int(daily), weeklyMinutes: Int(daily) * 7)
    }

    /// Minutes a day as whole days a year (365 of them), rounded: the figure of the time won back. Nil outside 0...1440.
    public static func daysPerYear(dailyMinutes: Double?) -> Int? {
        guard let minutes = dailyMinutes, minutes.isFinite, minutes >= 0, minutes <= minutesPerDay else { return nil }
        return Int((minutes * 365 / minutesPerDay).rounded())
    }

    /// The time the user could win back this year (P3-22): the projected minutes of `projectReclaimedTime`, as whole days a year and as hours, and counted in the goal's own unit when it has one ("about 180 workouts"). Nil without an estimate, or when a tenth of it is nothing.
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

    /// The waking hours of a day the projection counts in, as the reference does.
    public static let wakingHoursPerDay = 16.0
    /// The years ahead the projection runs over when the age is not known.
    public static let projectionYears = 60.0
    /// The age the years ahead are counted to, with an age band: 90, as Opal's figures imply (Ali, 2026-12-21).
    public static let projectionLifeYears = 90.0
    /// The share of the phone time the app is said to win back.
    public static let winBackShare = 0.3

    /// The projection screen's figures (P3-25) from the daily estimate: its share of 16 waking hours, over 365 days and over the years ahead (to 90 from the age band, `projectionYears` without one), and `winBackShare` of the years. Nil without an estimate or outside 0...1440; an estimate past the waking hours counts as all of them.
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

    /// "About N": the digits that matter, so 183 workouts read as 180 and 23 nights as 23. Zero when there is not half of one.
    public static func about(_ value: Double) -> Int {
        guard value.isFinite, value >= 0.5 else { return 0 }
        return value >= 100 ? Int((value / 10).rounded() * 10) : Int(value.rounded())
    }

    /// The first tasks offered on the first locking task's screen, best first: one the user has been putting off when they leave tasks unfinished, the one the goal suggests, and two of the app's own to fill three places. An occupation that says student or office work stands in for a goal that suggests nothing.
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

    /// The goal an occupation suggests. Nil when it suggests none.
    public static func goalHinted(by occupation: String) -> OnboardingGoal? {
        // A picked answer (P3-24) says it plainly; a typed one, from a run saved before, is read for its words.
        if let picked = OnboardingOccupation(rawValue: occupation) { return picked.hintedGoal }
        let text = occupation.lowercased()
        let study = ["student", "school", "univers", "college", "exam", "pupil", "öğrenc", "élève", "schüler", "estudiante"]
        let work = ["founder", "ceo", "manage", "director", "engineer", "develop", "consult", "offic", "remote", "employ", "sales", "finance", "teacher"]
        if study.contains(where: { text.contains($0) }) { return .study }
        if work.contains(where: { text.contains($0) }) { return .work }
        return nil
    }

    /// Nil for a replay or an unfinished run: they write no milestone.
    public static func milestones(_ state: OnboardingState, firstItem: FirstRunRecord.FirstItem) -> OnboardingMilestones? {
        guard state.mode == .firstRun, case .done(let tryNow) = state.phase else { return nil }
        return OnboardingMilestones(onboarding: state.skippedPlan ? .skipped : .completed, firstItem: firstItem, tryNow: tryNow)
    }
}
