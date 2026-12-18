import Foundation

/// The native onboarding's decisions (roadmap P2-04b), ported from
/// `src/lib/nativeOnboardingPlan.ts` (P2-04a, P2-04a2). The screens hold one
/// `OnboardingState` and move it only through `OnboardingFlow.advance`.
///
/// `src/lib/__fixtures__/onboarding-flow.json` began as a frozen snapshot of
/// what the web build's TypeScript module answered and is kept by hand since;
/// the XCTest suite alone reads it: `OnboardingFlowTests` holds this port to
/// it. Change a rule and its cases in the fixture together.
///
/// One answer leaves the device: where the user heard of the app, as the
/// person property `acquisition_channel`. The rest (the reason, distractions,
/// the priority, the self description, the age, the estimate, the goal and
/// the commitment) only shape what is shown on screen.
///
/// The flow follows the category's established structure (an opening, a quiz
/// with a reply to each answer, the projection with its bad and good news and
/// facts, a short "building your plan" beat, the plan, a commitment, how it
/// works, the permission with its explainer, a first schedule and a sleep
/// lock, streaks and the first milestone, reminders, the widget, then the
/// first proof of blocking); every sentence and visual is this app's own.
public enum OnboardingMode: String, Equatable, Hashable, CaseIterable {
    case firstRun = "first_run"
    case replay
}

/// The steps in their analytics positions (`onboarding_step_viewed.step` is the index plus one).
/// The opening-structure release (P3-12) added every step but `distractions`, `screen_time_estimate`, `goal`,
/// `projection`, `personal_plan`, `setup`, `first_item` and `try_now`, which moved those steps' positions;
/// their `name`s are unchanged, so funnels compare by `name`.
public enum OnboardingStep: String, Equatable, Hashable, CaseIterable {
    case welcome
    /// Where the user heard of the app.
    case attribution
    /// Why the app was installed.
    case installReason = "install_reason"
    case distractions
    case priority
    case identity
    /// An age range, for the years-of-life projection only.
    case age
    case screenTimeEstimate = "screen_time_estimate"
    case goal
    case projection
    /// The bad news (the user's own figure) and the good news (how little is needed back).
    case goodNews = "good_news"
    /// A few facts worked out from the user's estimate.
    case facts
    /// A short beat that plays the answers back while the plan is "put together"; it moves on by itself.
    case building
    case personalPlan = "personal_plan"
    /// How far the user means to go.
    case commitment
    /// How locking works, in three pages.
    case howItWorks = "how_it_works"
    /// What the Screen Time permission is for, before Apple's prompt.
    case screenTimeIntro = "screen_time_intro"
    case setup
    /// First runs with apps chosen only: a first scheduled block, from a preset or the user's own times.
    case blockWizard = "block_wizard"
    /// First runs with apps chosen only: a nightly lock from bedtime to wake-up.
    case sleep
    /// First runs only: how streaks work.
    case streaks
    /// First runs only: the first milestone, revealed.
    case milestone
    /// First runs only: the reminders.
    case notifications
    /// First runs only: how to add the widget.
    case widget
    case firstItem = "first_item"
    case tryNow = "try_now"

    static let plan: [OnboardingStep] = [.welcome, .attribution, .installReason, .distractions, .priority, .identity, .age, .screenTimeEstimate, .goal, .projection, .goodNews, .facts, .building, .personalPlan, .commitment, .howItWorks, .screenTimeIntro]

    /// The steps between setup and the first item, in order. `blockWizard` and `sleep` write blocks, so a deferred setup passes over them.
    static let afterSetup: [OnboardingStep] = [.blockWizard, .sleep, .streaks, .milestone, .notifications, .widget]

    /// The steps that need the apps chosen in setup.
    static let needsApps: Set<OnboardingStep> = [.blockWizard, .sleep]

    /// The 1-based position sent as `step`.
    public var position: Int { (Self.allCases.firstIndex(of: self) ?? 0) + 1 }
}

/// Where the user heard of the app. Sent once, as the person property `acquisition_channel`.
public enum OnboardingAttribution: String, Equatable, Hashable, CaseIterable {
    case appStore = "app_store"
    case social
    case video
    case friend
    case search
    case article
    case other
}

/// Why the app was installed.
public enum OnboardingInstallReason: String, Equatable, Hashable, CaseIterable {
    case scrollLess = "scroll_less"
    case getThingsDone = "get_things_done"
    case sleepBetter = "sleep_better"
    case beMorePresent = "be_more_present"
    case other
}

/// How far the user means to go.
public enum OnboardingCommitment: String, Equatable, Hashable, CaseIterable {
    case tryingIt = "trying_it"
    case ready
    case allIn = "all_in"
}

public enum OnboardingDistraction: String, Equatable, Hashable, CaseIterable {
    case social, video, games, news, other
}

/// What the user wants their time back for.
public enum OnboardingPriority: String, Equatable, Hashable, CaseIterable {
    case focus, sleep, presence, calm
}

/// How the user describes themselves.
public enum OnboardingIdentity: String, Equatable, Hashable, CaseIterable {
    case student, working, creative, caregiver, other
}

/// An age range. Only the projection reads it, through `midpointAge`; it never leaves the device.
public enum OnboardingAge: String, Equatable, Hashable, CaseIterable {
    case under18 = "under_18"
    case from18To24 = "18_24"
    case from25To34 = "25_34"
    case from35To44 = "35_44"
    case from45To54 = "45_54"
    case over55 = "55_plus"

    /// The age the projection counts from: about the middle of the range.
    public var midpointAge: Double {
        switch self {
        case .under18: return 15
        case .from18To24: return 21
        case .from25To34: return 30
        case .from35To44: return 40
        case .from45To54: return 50
        case .over55: return 62
        }
    }
}

public enum OnboardingGoal: String, Equatable, Hashable, CaseIterable {
    case finishTask = "finish_task"
    case buildRoutine = "build_routine"
    case makeFocusTime = "make_focus_time"
}

/// Screen Time authorization as the web adapter reports it (`src/native/screenTime.ts`).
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

/// P1-14's live Try Now eligibility (`tryNowState` in `src/lib/firstSession.ts`).
/// Careful with `.none` where the value is optional: there it means nil. Write `TryNowEligibility.none`.
public enum TryNowEligibility: String, Equatable, Hashable, CaseIterable {
    case running, locked, offer, none
}

public typealias TryNowOutcome = FirstRunRecord.TryNow

public enum OnboardingSetup: String, Equatable, Hashable, CaseIterable {
    case configured, deferred
}

public struct OnboardingState: Equatable, Hashable {
    public enum Phase: Equatable, Hashable {
        /// One of the plan steps (`OnboardingStep.plan`).
        case plan(OnboardingStep)
        case setup(result: ScreenTimeAuthResult?)
        /// First runs only: one of `OnboardingStep.afterSetup`. Carries how setup ended on to the first item.
        case afterSetup(OnboardingStep, setup: OnboardingSetup)
        /// First runs only.
        case firstItem(setup: OnboardingSetup)
        /// First runs only. `preset` is the outcome until the user acts.
        case tryNow(preset: TryNowOutcome)
        case done(tryNow: TryNowOutcome)
    }

    public let mode: OnboardingMode
    public let skippedPlan: Bool
    public let phase: Phase

    /// Internal: a state comes from `OnboardingFlow.start` and `advance`
    /// only, so a replay never holds an after-setup, first-item or Try Now
    /// phase, `.plan` only holds one of the plan steps and `.afterSetup` one of
    /// the after-setup steps.
    init(mode: OnboardingMode, skippedPlan: Bool, phase: Phase) {
        self.mode = mode
        self.skippedPlan = skippedPlan
        self.phase = phase
    }

    /// The step on screen; nil once onboarding is done.
    public var step: OnboardingStep? {
        switch phase {
        case .plan(let step): return step
        case .setup: return .setup
        case .afterSetup(let step, _): return step
        case .firstItem: return .firstItem
        case .tryNow: return .tryNow
        case .done: return nil
        }
    }
}

public enum OnboardingAction: Equatable, Hashable {
    case next
    case back
    case skip
    case authResult(ScreenTimeAuthResult)
    /// The picker closed; the status read again after it.
    case setupDone(authorization: ScreenTimeAuthorization, selectionCount: Int)
    case setupLater
    /// The reminders step was answered (turned on, Not now, or nothing to ask).
    case notificationsDone
    /// The first item was saved, or Not now was chosen; the live eligibility read after that.
    case firstItemDone(tryNow: TryNowEligibility)
    case tryNowDone(TryNowOutcome)
}

/// What a first run does at launch once the web layer's iCloud backup check has resolved (`firstRunEntry`).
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

public struct OnboardingAnswers: Equatable, Hashable {
    public var distractions: [OnboardingDistraction]
    public var estimatedDailyMinutes: Double?
    public var goal: OnboardingGoal?
    public var priority: OnboardingPriority?
    public var identity: OnboardingIdentity?
    public var age: OnboardingAge?
    public var attribution: OnboardingAttribution?
    public var installReason: OnboardingInstallReason?
    public var commitment: OnboardingCommitment?

    public init(distractions: [OnboardingDistraction] = [], estimatedDailyMinutes: Double? = nil, goal: OnboardingGoal? = nil, priority: OnboardingPriority? = nil, identity: OnboardingIdentity? = nil, age: OnboardingAge? = nil, attribution: OnboardingAttribution? = nil, installReason: OnboardingInstallReason? = nil, commitment: OnboardingCommitment? = nil) {
        self.attribution = attribution
        self.installReason = installReason
        self.commitment = commitment
        self.distractions = distractions
        self.estimatedDailyMinutes = estimatedDailyMinutes
        self.goal = goal
        self.priority = priority
        self.identity = identity
        self.age = age
    }
}

public struct PersonalPlan: Equatable, Hashable {
    /// Unique choices in the order they were picked.
    public var pickerHints: [OnboardingDistraction]
    /// Nil when the estimate is missing or unusable.
    public var estimatedDailyMinutes: Double?
    public var goal: OnboardingGoal?
    public var priority: OnboardingPriority?
    public var identity: OnboardingIdentity?
    public var age: OnboardingAge?
    public var installReason: OnboardingInstallReason?
    public var projection: ReclaimedTime?
    /// `daily` for a routine goal, `task` (Today) otherwise.
    public var firstItemKind: FirstRunRecord.ItemKind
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

public enum OnboardingFlow {
    private static let minutesPerDay = 24.0 * 60
    private static let projectionIncrement = 5.0
    private static let maxProjectedDailyMinutes = 30.0

    public static func start(_ mode: OnboardingMode) -> OnboardingState {
        OnboardingState(mode: mode, skippedPlan: false, phase: .plan(.welcome))
    }

    public static func advance(_ state: OnboardingState, _ action: OnboardingAction) -> OnboardingState {
        let mode = state.mode
        let skippedPlan = state.skippedPlan
        func at(_ phase: OnboardingState.Phase, skipped: Bool? = nil) -> OnboardingState {
            OnboardingState(mode: mode, skippedPlan: skipped ?? skippedPlan, phase: phase)
        }

        switch state.phase {
        case .done:
            return state

        case .setup:
            switch action {
            case .back:
                // There is no earlier screen after Skip.
                return skippedPlan ? state : at(.plan(OnboardingStep.plan[OnboardingStep.plan.count - 1]))
            case .authResult(let result):
                return at(.setup(result: result))
            case .setupDone(let authorization, let selectionCount) where authorization == .approved && selectionCount > 0:
                return afterSetup(state, .configured)
            case .setupLater:
                return afterSetup(state, .deferred)
            default:
                return state
            }

        case .afterSetup(let step, let setup):
            // No Back: setup's writes (authorization, the picker), and the wizards' blocks, are already done.
            // The reminders move on with their answer; every other step with Next.
            guard action == (step == .notifications ? OnboardingAction.notificationsDone : OnboardingAction.next) else { return state }
            return at(afterSetupPhase(following: step, setup))

        case .firstItem:
            guard case .firstItemDone(let eligibility) = action else { return state }
            // Live eligibility decides, even after Set up later, as in React.
            if eligibility == .none { return at(.done(tryNow: .unavailable)) }
            return at(.tryNow(preset: initialTryNowOutcome(eligibility)))

        case .tryNow:
            guard case .tryNowDone(let outcome) = action else { return state }
            return at(.done(tryNow: outcome))

        case .plan(let step):
            let plan = OnboardingStep.plan
            let index = plan.firstIndex(of: step) ?? 0
            switch action {
            case .skip:
                return at(.setup(result: nil), skipped: true)
            case .back:
                guard index > 0 else { return state }
                // `building` moves on by itself, so Back passes over it.
                let previous = plan[index - 1] == .building ? index - 2 : index - 1
                return at(.plan(plan[previous]))
            case .next:
                return index + 1 < plan.count ? at(.plan(plan[index + 1])) : at(.setup(result: nil))
            default:
                return state
            }
        }
    }

    private static func afterSetup(_ state: OnboardingState, _ setup: OnboardingSetup) -> OnboardingState {
        switch state.mode {
        case .replay:
            return OnboardingState(mode: .replay, skippedPlan: state.skippedPlan, phase: .done(tryNow: .unavailable))
        case .firstRun:
            return OnboardingState(mode: .firstRun, skippedPlan: state.skippedPlan, phase: afterSetupPhase(following: nil, setup))
        }
    }

    /// The after-setup step that follows `step` (the first when nil), passing over the ones that need apps after a deferred setup; the first item after the last.
    private static func afterSetupPhase(following step: OnboardingStep?, _ setup: OnboardingSetup) -> OnboardingState.Phase {
        let steps = OnboardingStep.afterSetup
        var index = step.flatMap { steps.firstIndex(of: $0) }.map { $0 + 1 } ?? 0
        while index < steps.count, setup == .deferred, OnboardingStep.needsApps.contains(steps[index]) { index += 1 }
        return index < steps.count ? .afterSetup(steps[index], setup: setup) : .firstItem(setup: setup)
    }

    /// The facts screen's figures at `dailyMinutes` a day: hours a week, days a year, months a decade (30.44-day months). Nil outside 0...1440.
    public static func facts(dailyMinutes: Double?) -> (hoursPerWeek: Double, daysPerYear: Double, monthsPerDecade: Double)? {
        guard let minutes = dailyMinutes, minutes.isFinite, minutes >= 0, minutes <= minutesPerDay else { return nil }
        let days = minutes * 365 / minutesPerDay
        return (minutes * 7 / 60, days, days * 10 / 30.44)
    }

    /// The Try Now outcome as the step first looks: a running lock counts as started, an item that already blocks as locked_by_item, an untaken offer as declined. `none` never reaches the step.
    public static func initialTryNowOutcome(_ eligibility: TryNowEligibility) -> TryNowOutcome {
        switch eligibility {
        case .running: return .started
        case .locked: return .lockedByItem
        case .offer, .none: return .declined
        }
    }

    /// What the intro's last step shows (`try_now`), from live state, so it is right again after the app was away (`tryNowState` in src/lib/firstSession.ts, ported in P3-08 when the web layer that answered the question went):
    /// - `running`: the try-it-now lock is on.
    /// - `locked`: the first item already locks apps now, so a timed lock on top would block nothing more; the step says the apps are locked instead.
    /// - `offer`: blocking is set up and nothing is locked: offer the lock.
    /// - `none`: no block is possible here (no Screen Time access, no apps chosen). The step is left out.
    ///
    /// Never offered without approved access: native refuses to shield then, and a "not determined" reading must not look like a working block.
    public static func tryNowState(authorization: String, selectionCount: Int, enabled: Bool, focusActive: Bool, lockingNow: Bool) -> TryNowEligibility {
        if authorization != "approved" || selectionCount == 0 { return .none }
        if focusActive { return .running }
        if lockingNow && enabled { return .locked }
        return .offer
    }

    /// P1-14's cap on the first item's title (`FIRST_ITEM_MAX_LENGTH`).
    public static let firstItemTitleLimit = 80

    /// The time a first daily gets when its typed time does not read as `HH:MM` (`FIRST_ITEM_DEFAULT_TIME`).
    public static let firstItemDefaultTime = "09:00"

    /// The first item's plan from the draft step's answer (`planFirstItem` in src/lib/firstSession.ts, ported in P3-08): the title trimmed and capped, a `today` answer a task, a `daily` answer a daily whose time is kept when it reads as `HH:MM` and the default otherwise. Nil when no usable title remains; the step then shows its failure the way an unreadable store did (`saveFailed`).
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

    /// Minutes a day as whole days a year (365 of them), rounded: the projection screen's "days a year" figures. Nil outside 0...1440.
    public static func daysPerYear(dailyMinutes: Double?) -> Int? {
        guard let minutes = dailyMinutes, minutes.isFinite, minutes >= 0, minutes <= minutesPerDay else { return nil }
        return Int((minutes * 365 / minutesPerDay).rounded())
    }

    /// The lifespan the years-of-life projection assumes, stated on screen.
    public static let projectedLifespan = 80.0

    /// Years of the rest of a life spent at `dailyMinutes` a day: the years left to `projectedLifespan` from the age range's middle, times the share of each day. Nil without an age or with minutes outside 0...1440; zero past the lifespan.
    public static func lifeYears(dailyMinutes: Double?, age: OnboardingAge?) -> Double? {
        guard let age, let minutes = dailyMinutes, minutes.isFinite, minutes >= 0, minutes <= minutesPerDay else { return nil }
        return max(0, projectedLifespan - age.midpointAge) * minutes / minutesPerDay
    }

    public static func personalPlan(_ answers: OnboardingAnswers) -> PersonalPlan {
        var seen = Set<OnboardingDistraction>()
        let hints = answers.distractions.filter { seen.insert($0).inserted }
        let projection = projectReclaimedTime(answers.estimatedDailyMinutes)
        return PersonalPlan(
            pickerHints: hints,
            estimatedDailyMinutes: projection == nil ? nil : answers.estimatedDailyMinutes,
            goal: answers.goal,
            priority: answers.priority,
            identity: answers.identity,
            age: answers.age,
            installReason: answers.installReason,
            projection: projection,
            firstItemKind: answers.goal == .buildRoutine ? .daily : .task
        )
    }

    /// The first-item ideas' ids, the most fitting first: the priority's idea, then the self description's, then the
    /// rest in the order given. Ids the list does not hold are left out; nothing is dropped from it.
    public static func orderIdeas(_ ids: [String], priority: OnboardingPriority?, identity: OnboardingIdentity?) -> [String] {
        let byPriority: [OnboardingPriority: String] = [.focus: "project", .sleep: "wind_down", .presence: "call", .calm: "routine"]
        let byIdentity: [OnboardingIdentity: String] = [.student: "homework", .working: "project", .creative: "project", .caregiver: "kitchen"]
        let fitting: [String?] = [priority.flatMap({ byPriority[$0] }), identity.flatMap({ byIdentity[$0] })]
        var front: [String] = []
        for case let id? in fitting where ids.contains(id) && !front.contains(id) {
            front.append(id)
        }
        return front + ids.filter { !front.contains($0) }
    }

    /// Nil for a replay or an unfinished run: they write no milestone.
    public static func milestones(_ state: OnboardingState, firstItem: FirstRunRecord.FirstItem) -> OnboardingMilestones? {
        guard state.mode == .firstRun, case .done(let tryNow) = state.phase else { return nil }
        return OnboardingMilestones(onboarding: state.skippedPlan ? .skipped : .completed, firstItem: firstItem, tryNow: tryNow)
    }
}
