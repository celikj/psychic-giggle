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
/// person property `acquisition_channel`. The rest (the reason, the age, the
/// estimate and the commitment) only shape what is shown on screen.
///
/// P3-16 follows the other app's onboarding structure screen for screen (Ali,
/// 2026-12-19): an opening, three short questions, the estimate, Screen Time
/// access early, a calculating beat, the bad and good news, the years-of-life
/// projection, what the app gives back, a commitment, how it works, the facts,
/// the paywall, reminders, the apps to block and the first item. One question
/// per screen, no reply under the answers; every sentence and visual is this
/// app's own.
public enum OnboardingMode: String, Equatable, Hashable, CaseIterable {
    case firstRun = "first_run"
    case replay
}

/// The steps in their analytics positions (`onboarding_step_viewed.step` is the index plus one).
/// P3-16 reordered and trimmed the flow (17 steps, from 26); funnels compare by `name`. `screen_time_permission`,
/// `saving` and `paywall` are new; `app_selection` is the old `setup` without the permission, which moved forward.
public enum OnboardingStep: String, Equatable, Hashable, CaseIterable {
    case welcome
    /// Where the user heard of the app.
    case attribution
    /// Why the app was installed.
    case installReason = "install_reason"
    /// An age range, for the years-of-life projection only.
    case age
    case screenTimeEstimate = "screen_time_estimate"
    /// Screen Time access, asked early; it can be passed and is asked again with the apps.
    case screenTimePermission = "screen_time_permission"
    /// A short calculating beat; it moves on by itself.
    case building
    /// The bad news (the user's own figure) and the good news (how little is needed back).
    case goodNews = "good_news"
    case projection
    /// What the app gives back a day, a week and a year.
    case saving
    /// How far the user means to go.
    case commitment
    /// How locking works, in pages.
    case howItWorks = "how_it_works"
    /// A few facts worked out from the user's estimate.
    case facts
    /// First runs only: Premium, once; it can be closed.
    case paywall
    /// First runs only: the reminders.
    case notifications
    /// The apps to block (and access, when it is still missing).
    case setup = "app_selection"
    case firstItem = "first_item"

    static let plan: [OnboardingStep] = [.welcome, .attribution, .installReason, .age, .screenTimeEstimate, .screenTimePermission, .building, .goodNews, .projection, .saving, .commitment, .howItWorks, .facts]

    /// First runs only: between the plan and the apps.
    static let beforeSetup: [OnboardingStep] = [.paywall, .notifications]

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

public typealias TryNowOutcome = FirstRunRecord.TryNow

public enum OnboardingSetup: String, Equatable, Hashable, CaseIterable {
    case configured, deferred
}

public struct OnboardingState: Equatable, Hashable {
    public enum Phase: Equatable, Hashable {
        /// One of the plan steps (`OnboardingStep.plan`).
        case plan(OnboardingStep)
        /// First runs only: one of `OnboardingStep.beforeSetup`.
        case beforeSetup(OnboardingStep)
        case setup(result: ScreenTimeAuthResult?)
        /// First runs only.
        case firstItem(setup: OnboardingSetup)
        /// P3-16 left Try Now out of the onboarding; the outcome is kept for the milestones, `unavailable` on every new run.
        case done(tryNow: TryNowOutcome)
    }

    public let mode: OnboardingMode
    public let skippedPlan: Bool
    public let phase: Phase

    /// Internal: a state comes from `OnboardingFlow.start` and `advance`
    /// only, so a replay never holds a before-setup or first-item phase,
    /// `.plan` only holds one of the plan steps and `.beforeSetup` one of the
    /// before-setup steps.
    init(mode: OnboardingMode, skippedPlan: Bool, phase: Phase) {
        self.mode = mode
        self.skippedPlan = skippedPlan
        self.phase = phase
    }

    /// The step on screen; nil once onboarding is done.
    public var step: OnboardingStep? {
        switch phase {
        case .plan(let step): return step
        case .beforeSetup(let step): return step
        case .setup: return .setup
        case .firstItem: return .firstItem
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
    /// The paywall closed, bought or not.
    case paywallDone
    /// The reminders step was answered (turned on, Not now, or nothing to ask).
    case notificationsDone
    /// The first item was saved, or Not now was chosen.
    case firstItemDone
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
    public var estimatedDailyMinutes: Double?
    public var age: OnboardingAge?
    public var attribution: OnboardingAttribution?
    public var installReason: OnboardingInstallReason?
    public var commitment: OnboardingCommitment?

    public init(estimatedDailyMinutes: Double? = nil, age: OnboardingAge? = nil, attribution: OnboardingAttribution? = nil, installReason: OnboardingInstallReason? = nil, commitment: OnboardingCommitment? = nil) {
        self.estimatedDailyMinutes = estimatedDailyMinutes
        self.age = age
        self.attribution = attribution
        self.installReason = installReason
        self.commitment = commitment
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
        /// What follows the plan: the paywall on a first run, the apps on a replay.
        func afterPlan(skipped: Bool? = nil) -> OnboardingState {
            mode == .firstRun ? at(.beforeSetup(OnboardingStep.beforeSetup[0]), skipped: skipped) : at(.setup(result: nil), skipped: skipped)
        }

        switch state.phase {
        case .done:
            return state

        case .beforeSetup(let step):
            // No Back: the paywall and the reminders are answered once.
            guard action == (step == .paywall ? OnboardingAction.paywallDone : OnboardingAction.notificationsDone) else { return state }
            let steps = OnboardingStep.beforeSetup
            let index = (steps.firstIndex(of: step) ?? 0) + 1
            return index < steps.count ? at(.beforeSetup(steps[index])) : at(.setup(result: nil))

        case .setup:
            switch action {
            case .back:
                // A replay goes back to the facts; a first run has the paywall behind it, and Skip leaves nothing to go back to.
                return mode == .replay && !skippedPlan ? at(.plan(OnboardingStep.plan[OnboardingStep.plan.count - 1])) : state
            case .authResult(let result):
                return at(.setup(result: result))
            case .setupDone(let authorization, let selectionCount) where authorization == .approved && selectionCount > 0:
                return afterSetup(state, .configured)
            case .setupLater:
                return afterSetup(state, .deferred)
            default:
                return state
            }

        case .firstItem:
            guard action == .firstItemDone else { return state }
            return at(.done(tryNow: .unavailable))

        case .plan(let step):
            let plan = OnboardingStep.plan
            let index = plan.firstIndex(of: step) ?? 0
            switch action {
            case .skip:
                return afterPlan(skipped: true)
            case .back:
                guard index > 0 else { return state }
                // `building` moves on by itself, so Back passes over it.
                let previous = plan[index - 1] == .building ? index - 2 : index - 1
                return at(.plan(plan[previous]))
            case .next:
                return index + 1 < plan.count ? at(.plan(plan[index + 1])) : afterPlan()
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
            return OnboardingState(mode: .firstRun, skippedPlan: state.skippedPlan, phase: .firstItem(setup: setup))
        }
    }

    /// The facts screen's figures at `dailyMinutes` a day: hours a week, days a year, months a decade (30.44-day months). Nil outside 0...1440.
    public static func facts(dailyMinutes: Double?) -> (hoursPerWeek: Double, daysPerYear: Double, monthsPerDecade: Double)? {
        guard let minutes = dailyMinutes, minutes.isFinite, minutes >= 0, minutes <= minutesPerDay else { return nil }
        let days = minutes * 365 / minutesPerDay
        return (minutes * 7 / 60, days, days * 10 / 30.44)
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

    /// Nil for a replay or an unfinished run: they write no milestone.
    public static func milestones(_ state: OnboardingState, firstItem: FirstRunRecord.FirstItem) -> OnboardingMilestones? {
        guard state.mode == .firstRun, case .done(let tryNow) = state.phase else { return nil }
        return OnboardingMilestones(onboarding: state.skippedPlan ? .skipped : .completed, firstItem: firstItem, tryNow: tryNow)
    }
}
