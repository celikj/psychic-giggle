import CoreHaptics
import SwiftUI
import UIKit
import TaskLockKit
#if canImport(FamilyControls)
import FamilyControls
#endif

// The native onboarding (roadmap P2-04b3): the screens of
// docs/research/native-onboarding-plan.md, driven by `OnboardingFlow`. P3-16
// gave it the other app's structure, screen for screen, in this app's own
// words and visuals: one question or one idea per screen, Premium in the
// middle, then reminders, the apps and the first item.
//
// Since P3-08 (Capacitor and React gone) the model carries out its writes
// itself, through the same writers the web layer used, so the keys keep one
// writer and the events keep their props: the first item through
// `OnboardingFlow.planFirstItem` + `TaskRules`/`ItemsBridge`, Try Now through
// `BlockerBridge`, and the end natively as it has been since P3-02b
// (`FirstRunFinish` below, over `FirstRunCompletion` in the kit):
// `onboarding_completed`, `tl_onboarded`, the landing tab or the native
// routine builder (`StarterPresenter`), and the RevenueCat milestones into
// `tl_rc_attributes`. The events the plan's checklist marks "native" are
// sent here, through `Telemetry.shared`, with the props React sent.
//
// `NativeOnboardingPresenter.present` shows it, at launch
// (`FirstRunLaunch`) for a first run and as a replay from settings.


// MARK: - English source copy (keys for P2-07's String Catalog)

enum OnboardingText {
    static var appName: String { AppBrand.displayName }

    static let continueLabel = String(localized: "onboarding.continue", defaultValue: "Continue")
    static let skip = String(localized: "onboarding.skip", defaultValue: "Skip")
    static let notNow = String(localized: "onboarding.not_now", defaultValue: "Not now")
    static let setupLater = String(localized: "onboarding.setup_later", defaultValue: "Set up later")
    static let back = String(localized: "onboarding.back", defaultValue: "Back")
    static let skipQuestion = String(localized: "onboarding.skip_question", defaultValue: "Skip this question")

    enum Welcome {
        static let title = String(localized: "onboarding.welcome.title", defaultValue: "Finish first. Then scroll.")
        static var body: String {
            String(localized: "onboarding.welcome.body", defaultValue: "\(appName) keeps your distracting apps locked until the things you planned are done.")
        }
        static let start = String(localized: "onboarding.welcome.start", defaultValue: "Get started")
    }

    enum Restore {
        static let action = String(localized: "onboarding.restore.action", defaultValue: "Already subscribed? Restore purchases")
        static let restored = String(localized: "onboarding.restore.restored", defaultValue: "Your subscription is active again.")
        static let nothing = String(localized: "onboarding.restore.nothing", defaultValue: "No purchase was found for this Apple ID.")
        static let failed = String(localized: "onboarding.restore.failed", defaultValue: "The App Store couldn't be reached. Try again in a moment.")
    }

    enum Attribution {
        static var title: String { String(localized: "onboarding.attribution.title", defaultValue: "Where did you hear about \(appName)?") }
        static func label(_ choice: OnboardingAttribution) -> String {
            switch choice {
            case .appStore: return String(localized: "onboarding.attribution.app_store", defaultValue: "Browsing the App Store")
            case .social: return String(localized: "onboarding.attribution.social", defaultValue: "Instagram, TikTok or another social app")
            case .video: return String(localized: "onboarding.attribution.video", defaultValue: "YouTube")
            case .friend: return String(localized: "onboarding.attribution.friend", defaultValue: "A friend or family member")
            case .search: return String(localized: "onboarding.attribution.search", defaultValue: "A web search")
            case .article: return String(localized: "onboarding.attribution.article", defaultValue: "An article, podcast or newsletter")
            case .other: return String(localized: "onboarding.attribution.other", defaultValue: "Somewhere else")
            }
        }
    }

    enum InstallReason {
        static var title: String { String(localized: "onboarding.install_reason.title", defaultValue: "What made you download \(appName)?") }
        static func label(_ choice: OnboardingInstallReason) -> String {
            switch choice {
            case .scrollLess: return String(localized: "onboarding.install_reason.scroll_less", defaultValue: "I scroll more than I'd like")
            case .getThingsDone: return String(localized: "onboarding.install_reason.get_things_done", defaultValue: "I want to get my tasks done")
            case .sleepBetter: return String(localized: "onboarding.install_reason.sleep_better", defaultValue: "I want to sleep better")
            case .beMorePresent: return String(localized: "onboarding.install_reason.be_more_present", defaultValue: "I want to be more present")
            case .other: return String(localized: "onboarding.install_reason.other", defaultValue: "Something else")
            }
        }
    }

    enum Age {
        static let title = String(localized: "onboarding.age.title", defaultValue: "How old are you?")
        static let body = String(localized: "onboarding.age.body", defaultValue: "Only used to work out your numbers. It stays on this phone.")
        static func label(_ choice: OnboardingAge) -> String {
            switch choice {
            case .under18: return String(localized: "onboarding.age.under_18", defaultValue: "Under 18")
            case .from18To24: return String(localized: "onboarding.age.18_24", defaultValue: "18 to 24")
            case .from25To34: return String(localized: "onboarding.age.25_34", defaultValue: "25 to 34")
            case .from35To44: return String(localized: "onboarding.age.35_44", defaultValue: "35 to 44")
            case .from45To54: return String(localized: "onboarding.age.45_54", defaultValue: "45 to 54")
            case .over55: return String(localized: "onboarding.age.55_plus", defaultValue: "55 or older")
            }
        }
    }

    enum Estimate {
        static let title = String(localized: "onboarding.estimate.title", defaultValue: "How much time do you spend on your phone each day?")
        static let body = String(localized: "onboarding.estimate.body_range", defaultValue: "A rough guess is fine.")
        static let unknown = String(localized: "onboarding.estimate.unknown", defaultValue: "I'm not sure")
        static func label(_ range: NativeOnboardingModel.EstimateRange) -> String {
            switch range {
            case .under1: return String(localized: "onboarding.estimate.under_1", defaultValue: "Less than 1 hour")
            case .from1To2: return String(localized: "onboarding.estimate.1_2", defaultValue: "1 to 2 hours")
            case .from2To4: return String(localized: "onboarding.estimate.2_4", defaultValue: "2 to 4 hours")
            case .from4To6: return String(localized: "onboarding.estimate.4_6", defaultValue: "4 to 6 hours")
            case .from6To8: return String(localized: "onboarding.estimate.6_8", defaultValue: "6 to 8 hours")
            case .over8: return String(localized: "onboarding.estimate.over_8", defaultValue: "More than 8 hours")
            }
        }
    }

    enum Permission {
        static let title = String(localized: "onboarding.permission.title", defaultValue: "Allow Screen Time access")
        static var body: String {
            String(localized: "onboarding.permission.body", defaultValue: "\(appName) locks apps through Apple's Screen Time. We never see which apps you use or what you do in them.")
        }
        static let allow = String(localized: "onboarding.permission.allow", defaultValue: "Allow access")
        static let retry = String(localized: "onboarding.setup.retry", defaultValue: "Try again")
    }

    enum Calculating {
        static let title = String(localized: "onboarding.calculating.title", defaultValue: "Working out your numbers")
    }

    enum GoodNews {
        static let title = String(localized: "onboarding.good_news.title", defaultValue: "The bad news first. Then the good news.")
        static let badLabel = String(localized: "onboarding.good_news.bad_label", defaultValue: "The bad news")
        static func bad(_ duration: String) -> String {
            String(localized: "onboarding.good_news.bad", defaultValue: "At \(duration) a day, your phone takes a large share of every waking day, and it adds up quietly.")
        }
        static let badUnknown = String(localized: "onboarding.good_news.bad_unknown", defaultValue: "Quick checks add up quietly: a few minutes at a time becomes hours every week.")
        static let goodLabel = String(localized: "onboarding.good_news.good_label", defaultValue: "The good news")
        static let good = String(localized: "onboarding.good_news.good", defaultValue: "You don't have to give up your phone. Taking back the first half hour a day is a realistic start, and a lock that opens after a task makes it automatic.")
    }

    enum Projection {
        static let title = String(localized: "onboarding.projection.lifetime_title", defaultValue: "Your phone, over a lifetime")
        static let unknown = String(localized: "onboarding.projection.unknown", defaultValue: "You can make a plan without a screen time estimate.")
        static let daysUnit = String(localized: "onboarding.projection.days_unit", defaultValue: "days a year")
        static let yearsUnit = String(localized: "onboarding.projection.years_unit", defaultValue: "years")
        static let ofLife = String(localized: "onboarding.projection.of_life", defaultValue: "of the rest of your life on your phone at this pace, counting to 80, from your own estimate.")
        static let onPhone = String(localized: "onboarding.projection.on_phone", defaultValue: "on your phone at this pace, from your own estimate.")
    }

    enum Saving {
        static var title: String { String(localized: "onboarding.saving.title", defaultValue: "What \(appName) gives you back") }
        static func caption(_ duration: String) -> String {
            String(localized: "onboarding.saving.caption", defaultValue: "back for what matters, by taking back \(duration) a day.")
        }
        static let assumption = String(localized: "onboarding.projection.assumption", defaultValue: "This estimate assumes you redirect one tenth of your guessed daily screen time, up to 30 minutes a day.")
        static let zero = String(localized: "onboarding.projection.zero", defaultValue: "Your estimate is too low for a useful time projection.")
    }

    enum Commitment {
        static let title = String(localized: "onboarding.commitment.title", defaultValue: "How ready are you for a change?")
        static func label(_ choice: OnboardingCommitment) -> String {
            switch choice {
            case .tryingIt: return String(localized: "onboarding.commitment.trying_it", defaultValue: "Just trying it out")
            case .ready: return String(localized: "onboarding.commitment.ready", defaultValue: "Ready for a change")
            case .allIn: return String(localized: "onboarding.commitment.all_in", defaultValue: "All in")
            }
        }
    }

    enum HowItWorks {
        static var title: String { String(localized: "onboarding.how_it_works.title", defaultValue: "How \(appName) works") }
        static let taskTitle = String(localized: "onboarding.how_it_works.task_title", defaultValue: "Add what you need to do")
        static let taskBody = String(localized: "onboarding.how_it_works.task_body", defaultValue: "A to-do for today, or a routine that comes back on the days you pick.")
        static let appsTitle = String(localized: "onboarding.how_it_works.apps_title", defaultValue: "Choose the apps that pull you in")
        static let appsBody = String(localized: "onboarding.how_it_works.apps_body", defaultValue: "While a locking task is open, they stay locked.")
        static let doneTitle = String(localized: "onboarding.how_it_works.done_title", defaultValue: "Finish it, and they open")
        static let doneBody = String(localized: "onboarding.how_it_works.done_body", defaultValue: "Tick the task off and your apps unlock by themselves. No timers to argue with.")
        static func page(_ step: Int, _ total: Int) -> String {
            String(localized: "onboarding.how_it_works.page", defaultValue: "\(step) of \(total)")
        }
    }

    enum Facts {
        static let title = String(localized: "onboarding.facts.title", defaultValue: "Your time, in numbers")
        static let body = String(localized: "onboarding.facts.body", defaultValue: "Worked out from your own estimate.")
        static func week(_ hours: String) -> String { String(localized: "onboarding.facts.week", defaultValue: "\(hours) hours a week on your phone") }
        static func year(_ days: String) -> String { String(localized: "onboarding.facts.year", defaultValue: "\(days) full days a year") }
        static func decade(_ months: String) -> String { String(localized: "onboarding.facts.decade", defaultValue: "\(months) months over the next ten years") }
        static let unknown = String(localized: "onboarding.facts.unknown", defaultValue: "Without an estimate there are no numbers to show. You can go back and add one, or carry on.")
    }

    enum Notifications {
        static let title = String(localized: "onboarding.notifications.title", defaultValue: "Get a heads up before a lock")
        static let body = String(localized: "onboarding.notifications.body", defaultValue: "A reminder when a timed routine starts, so a lock never catches you off guard.")
        static let turnOn = String(localized: "onboarding.notifications.turn_on", defaultValue: "Turn on reminders")
    }

    enum Setup {
        static let title = String(localized: "onboarding.setup.picker_title", defaultValue: "Choose apps to lock")
        static let body = String(localized: "onboarding.setup.picker_body", defaultValue: "Pick the apps that pull you away most. You can change them anytime on the Blocker tab.")
        static let access = String(localized: "onboarding.setup.access", defaultValue: "Allow Screen Time access")
        static let retry = String(localized: "onboarding.setup.retry", defaultValue: "Try again")
        static let pickerAction = String(localized: "onboarding.setup.picker_action", defaultValue: "Choose apps")
        static let changeApps = String(localized: "onboarding.setup.change_apps", defaultValue: "Change apps")
        static func selected(_ count: Int) -> String {
            String(localized: "onboarding.setup.selected", defaultValue: "Selected apps and categories: \(count)")
        }
    }

    enum FirstItem {
        static let title = String(localized: "onboarding.first_item.title", defaultValue: "What will you finish first?")
        static let body = String(localized: "onboarding.first_item.body", defaultValue: "Your chosen apps stay locked until this is done when blocking is set up.")
        static let deferred = String(localized: "onboarding.first_item.deferred", defaultValue: "You can finish setting up app blocking later from the Blocker tab.")
        static let placeholder = String(localized: "onboarding.first_item.placeholder", defaultValue: "Something you want done")
        static let when = String(localized: "onboarding.first_item.when", defaultValue: "When")
        static let today = String(localized: "onboarding.first_item.today", defaultValue: "Today")
        static let daily = String(localized: "onboarding.first_item.daily", defaultValue: "Every day")
        static let startsAt = String(localized: "onboarding.first_item.starts_at", defaultValue: "Locks from")
        static let save = String(localized: "onboarding.first_item.save", defaultValue: "Lock until it’s done")
        static let failed = String(localized: "onboarding.first_item.failed", defaultValue: "That couldn't be saved. Please try again.")
    }

    /// The Screen Time authorization messages, localized: the same keys and
    /// translations the web layer used (src/lib/screenTimeAuth.ts, until
    /// P3-08), chosen as `ScreenTimeAuthClassifier` chooses its English text
    /// (P2-07).
    enum Auth {
        static var denied: String {
            String(localized: "screen.time.access.wasn.t.allowed.so", defaultValue: "Screen Time access wasn't allowed, so \(appName) can't block apps yet. Tap “Try again” to allow it. If no prompt appears, check Settings › Screen Time.")
        }

        static func failure(_ code: String?) -> String {
            switch code {
            case "noPasscode":
                return String(localized: "apple.requires.a.device.passcode.before.granting", defaultValue: "Apple requires a device passcode before granting Screen Time access. Set one in Settings › Face ID & Passcode, then try again.")
            case "unauthorized":
                return String(localized: "screen.time.hasn.t.authorized.on.this", defaultValue: "Screen Time hasn't authorized \(appName) on this device. Tap “Try again”, or check Settings › Screen Time.")
            case "restricted":
                return String(localized: "screen.time.access.is.restricted.on.this", defaultValue: "Screen Time access is restricted on this device, for example by a parent or a device management profile.")
            case "conflict":
                return String(localized: "screen.time.is.already.being.managed.by", defaultValue: "Screen Time is already being managed by another app or by Family Sharing on this device.")
            case "invalidAccountType":
                return String(localized: "screen.time.access.needs.you.to.be", defaultValue: "Screen Time access needs you to be signed in to iCloud. Check Settings › [your name], then try again.")
            case "network":
                return String(localized: "couldn.t.reach.apple.to.confirm.screen", defaultValue: "Couldn't reach Apple to confirm Screen Time access. Check your connection and try again.")
            case "unavailable":
                return String(localized: "screen.time.isn.t.available.on.this", defaultValue: "Screen Time isn't available on this device right now. Please try again later.")
            default:
                return String(localized: "something.went.wrong.while.asking.for.screen", defaultValue: "Something went wrong while asking for Screen Time access. Please try again.")
            }
        }

        /// The text for a classified result; nil for a grant.
        static func message(_ result: ScreenTimeAuthResult) -> String? {
            switch result.outcome {
            case .granted: return nil
            case .denied: return denied
            case .unavailable: return failure("unavailable")
            case .failed: return failure(result.code)
            }
        }
    }

    /// "1 hr 45 min", locale-aware.
    static func duration(minutes: Int) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = minutes >= 60 ? [.hour, .minute] : [.minute]
        formatter.unitsStyle = .short
        return formatter.string(from: TimeInterval(minutes * 60)) ?? "\(minutes) min"
    }
}

/// P1-14's suggestions (`FIRST_ITEM_SUGGESTIONS` in src/lib/firstSession.ts).
struct FirstItemIdea: Identifiable {
    let id: String
    let title: String
    let daily: Bool
    /// "HH:mm", for a daily.
    let time: String?

    static let all: [FirstItemIdea] = [
        FirstItemIdea(id: "homework", title: String(localized: "onboarding.first_item.homework", defaultValue: "Finish my homework"), daily: false, time: nil),
        FirstItemIdea(id: "project", title: String(localized: "onboarding.first_item.project", defaultValue: "Work on my project for an hour"), daily: false, time: nil),
        FirstItemIdea(id: "kitchen", title: String(localized: "onboarding.first_item.kitchen", defaultValue: "Clean up the kitchen"), daily: false, time: nil),
        FirstItemIdea(id: "routine", title: String(localized: "onboarding.first_item.routine", defaultValue: "Morning routine"), daily: true, time: "07:30"),
        FirstItemIdea(id: "wind_down", title: String(localized: "onboarding.first_item.wind_down", defaultValue: "Get ready for bed"), daily: true, time: "22:00"),
        FirstItemIdea(id: "call", title: String(localized: "onboarding.first_item.call", defaultValue: "Call someone I care about"), daily: false, time: nil),
    ]

}

// MARK: - Model

@MainActor
final class NativeOnboardingModel: ObservableObject {
    @Published private(set) var state: OnboardingState
    @Published var estimate: EstimateRange?
    @Published var estimateUnknown = false
    @Published var age: OnboardingAge?
    @Published var attribution: OnboardingAttribution?
    @Published var installReason: OnboardingInstallReason?
    @Published var commitment: OnboardingCommitment?
    @Published private(set) var restoring = false
    @Published private(set) var restoreNote: String?
    @Published private(set) var askingReminders = false
    @Published private(set) var authorization: ScreenTimeAuthorization = .notDetermined
    @Published private(set) var selectionCount = 0
    @Published private(set) var requesting = false
    /// The early permission step's answer; the setup step keeps its own in the state.
    @Published private(set) var earlyAuthResult: ScreenTimeAuthResult?
    @Published var itemTitle = ""
    @Published var itemDaily = false
    @Published var itemTime = NativeOnboardingModel.time(from: "09:00")
    @Published private(set) var itemFromSuggestion = false
    @Published private(set) var saving = false
    @Published private(set) var saveFailed = false

    let mode: OnboardingMode
    weak var presenter: UIViewController?
    /// Takes the cover down, then runs `then` (on the main thread) once it is gone.
    var onClose: (_ then: @escaping () -> Void) -> Void = { $0() }

    private let telemetry: Telemetry
    private var firstItem: FirstRunRecord.FirstItem = .none
    private var firstItemKind: FirstRunRecord.ItemKind?
    private var started = false
    private var finished = false
    private var attributionSent = false
    private var paywallShowing = false

    init(mode: OnboardingMode, telemetry: Telemetry = .shared) {
        self.mode = mode
        self.telemetry = telemetry
        self.state = OnboardingFlow.start(mode)
    }

    private var replay: Bool { mode == .replay }

    // MARK: Answers

    /// The daily screen time ranges; each counts as its middle.
    enum EstimateRange: String, CaseIterable {
        case under1, from1To2, from2To4, from4To6, from6To8, over8

        var minutes: Double {
            switch self {
            case .under1: return 45
            case .from1To2: return 90
            case .from2To4: return 180
            case .from4To6: return 300
            case .from6To8: return 420
            case .over8: return 540
            }
        }
    }

    var answers: OnboardingAnswers {
        OnboardingAnswers(estimatedDailyMinutes: estimateUnknown ? nil : estimate?.minutes, age: age, attribution: attribution, installReason: installReason, commitment: commitment)
    }

    var estimatedDailyMinutes: Double? { answers.estimatedDailyMinutes }
    var projection: ReclaimedTime? { OnboardingFlow.projectReclaimedTime(estimatedDailyMinutes) }

    // MARK: Moving through the steps

    func appear() {
        guard !started else { return }
        started = true
        refreshStatus()
        if !replay { telemetry.track(.onboardingStarted) }
        reportStep()
    }

    // `@_optimize(none)`: Swift 6.3.3 (Xcode 26.6) crashes in the optimizer's
    // CopyPropagation pass on this function in Release builds ("Found ownership
    // error", a borrow of `OnboardingState` used by the `switch_enum` on
    // `phase`), which made the TestFlight archive fail. Debug builds were fine.
    // The function runs once per onboarding step, so skipping optimization
    // costs nothing measurable. Remove once a toolchain fixes the bug; CI's
    // Release build will show whether it still crashes.
    @_optimize(none)
    private func apply(_ action: OnboardingAction) {
        let before = state
        var next = OnboardingFlow.advance(state, action)
        guard next != before else { return }
        // A subscriber, or a store that has not answered yet (a subscriber who reinstalled reads as free until then): the paywall is passed over unseen.
        if case .beforeSetup(.paywall) = next.phase, PurchaseService.shared.isPremium || !PurchaseService.shared.answered {
            next = OnboardingFlow.advance(next, .paywallDone)
        }
        // Nothing to ask (reminders already on, or turned down in iOS Settings): the reminders step is passed over unseen.
        if case .beforeSetup(.notifications) = next.phase, !ShellReminders.shared.canAskForReminders {
            next = OnboardingFlow.advance(next, .notificationsDone)
        }
        state = next
        if next.step != before.step { reportStep() }
        if case .done = next.phase { finish() }
    }

    private func reportStep() {
        guard let step = state.step else { return }
        telemetry.track(.onboardingStepViewed, [
            "step": .number(Double(step.position)),
            "name": .string(step.rawValue),
            "replay": .bool(replay),
        ])
    }

    func next() {
        // The one answer that leaves the device: where the user heard of the app, once, on a first run.
        if state.phase == .plan(.attribution), let attribution, !replay, !attributionSent {
            attributionSent = true
            telemetry.setPersonProperties(["acquisition_channel": attribution.rawValue], once: true)
        }
        apply(.next)
    }
    func back() { apply(.back) }

    /// The calculating beat is over; only while it is still on screen.
    func buildingDone() {
        guard state.phase == .plan(.building) else { return }
        apply(.next)
    }

    var canGoBack: Bool { OnboardingFlow.advance(state, .back) != state }

    func skip() {
        guard let step = state.step else { return }
        telemetry.track(.onboardingSkipped, ["from": .string(step.rawValue), "replay": .bool(replay)])
        // P1-17's RevenueCat milestone, recorded here since P3-08 (the web layer's `revenueAttributes.setOnce` was): first value wins, and a replay never touches it.
        if !replay { RevenueAttributes.setOnce(["tl_onboarding": "skipped"]) }
        apply(.skip)
    }

    // MARK: Screen Time

    func refreshStatus() {
        #if canImport(FamilyControls)
        authorization = ScreenTimeAuthorization(rawValue: ScreenTimeAccess.authorization) ?? .notDetermined
        selectionCount = ScreenTimeAccess.mainSelectionCount
        #else
        authorization = .unavailable
        selectionCount = 0
        #endif
    }

    /// The setup step's answer, or the early step's when the setup step has none yet.
    var authResult: ScreenTimeAuthResult? {
        if case .setup(let result) = state.phase { return result ?? earlyAuthResult }
        return earlyAuthResult
    }

    /// Asks Apple for access, on the early permission step or on setup. On the early step the answer stays with the model and the flow moves on whatever it is; on setup it goes into the state.
    func requestAccess() async {
        #if canImport(FamilyControls)
        guard !requesting else { return }
        requesting = true
        defer { requesting = false }
        let early = state.phase == .plan(.screenTimePermission)
        telemetry.track(.screenTimeAuthRequested, ["source": "onboarding"])
        var approved = false
        var code: String?
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            approved = true
        } catch {
            code = ScreenTimeAccess.authorizationErrorCode(error)
        }
        refreshStatus()
        // The answer may be new (P3-04b): the schedules waited for a definite
        // one (step 4) and the shields for an approval (step 5).
        ShieldCoordinator.shared.authorizationAnswered()
        let result = ScreenTimeAuthClassifier.classify(approved: approved, errorCode: code, statusAfter: authorization, appName: OnboardingText.appName)
        switch result.outcome {
        case .granted:
            telemetry.track(.screenTimeAuthGranted, ["source": "onboarding"])
            OnboardingHaptics.shared.success()
        case .denied:
            telemetry.track(.screenTimeAuthDenied, ["source": "onboarding", "code": result.code.map(TelemetryProp.string)])
        case .failed, .unavailable:
            telemetry.track(.screenTimeAuthFailed, ["source": "onboarding", "code": .string(result.code ?? result.outcome.rawValue)])
        }
        if early {
            earlyAuthResult = result
            // A grant moves on by itself; a refusal stays to show why, with Continue.
            if result.outcome == .granted { apply(.next) }
        } else {
            apply(.authResult(result))
        }
        #endif
    }

    func chooseApps() {
        #if canImport(FamilyControls)
        let hadSelection = ScreenTimeAccess.mainSelectionCount > 0
        ScreenTimeAccess.presentPicker(key: TaskLockShared.selectionKey, from: presenter) { [weak self] count in
            Task { @MainActor in
                guard let self else { return }
                if count > 0 {
                    self.telemetry.track(.screenTimeAppsSelected, ["source": "onboarding", "type": "tasks", "count": .number(Double(count))])
                } else {
                    self.telemetry.track(.screenTimeAppsPickerDismissed, ["source": "onboarding", "type": "tasks"])
                }
                self.refreshStatus()
                // Blocking turns on after a first selection (P3-04b's Blocker bridge owns tl_screentime_enabled).
                Task { @MainActor in
                    _ = try? BlockerBridge.carryOut(.appsChosen(count: count, hadSelection: hadSelection), shield: ShellBlockerScreenTime.shared)
                }
            }
        }
        #endif
    }

    /// Continue on setup: the status read again after the picker closed.
    func finishSetup() {
        refreshStatus()
        if authorization == .approved, selectionCount > 0 { OnboardingHaptics.shared.success() }
        apply(.setupDone(authorization: authorization, selectionCount: selectionCount))
    }

    func setupLater() { apply(.setupLater) }

    /// The Mac notice took the access request's place: `mac_notice_viewed` with `source` onboarding, once per session (shared with the Blocker tab's).
    func macNoticeAppeared() {
        SessionOnce.shared.track(.macNoticeViewed, ["source": "onboarding"], with: telemetry)
    }

    // MARK: Paywall

    /// P3-16, Ali's call of 2026-12-19: Premium is offered in the middle of a first run, after the facts, as the other app does. It replaces the offer at the end (2026-12-11). The source stays `onboarding` and the trigger `proactive`, so funnels compare and no dismiss-reason question follows. Presented by the onboarding's own cover; closed or bought, the flow goes on.
    func showPaywall() {
        guard state.phase == .beforeSetup(.paywall), !paywallShowing else { return }
        guard let presenter else { return apply(.paywallDone) }
        paywallShowing = true
        let payload: [String: Any] = ["source": "onboarding", "trigger": "proactive", "throttled": 0, "sessionViews": 0]
        PaywallPresenter.presentOverReport(payload: payload, from: presenter, onGone: { [weak self] in
            MainActor.assumeIsolated {
                self?.paywallShowing = false
                self?.apply(.paywallDone)
            }
        }, completion: { [weak self] resolution in
            // No cover appeared: on at once (`onGone` never runs for it).
            guard resolution.outcome == .failed, let self else { return }
            self.paywallShowing = false
            self.apply(.paywallDone)
        })
    }

    // MARK: Restore

    /// The opening's restore link: the paywall's restore, through the same service (`restore_started`, then its own events).
    func restorePurchases() {
        guard !restoring else { return }
        restoring = true
        restoreNote = nil
        telemetry.track(.restoreStarted)
        Task { @MainActor [weak self] in
            let result = await PurchaseService.shared.restore()
            guard let self else { return }
            self.restoring = false
            switch result.outcome {
            case .restored: self.restoreNote = OnboardingText.Restore.restored
            case .nothingToRestore: self.restoreNote = OnboardingText.Restore.nothing
            case .failed: self.restoreNote = OnboardingText.Restore.failed
            }
        }
    }

    // MARK: Reminders

    /// Turn on reminders: the app's one scheduler turns them on, asks iOS and sends `notification_permission_result` (`source: onboarding`). The step ends whatever iOS answers.
    func turnOnReminders() {
        guard !askingReminders else { return }
        askingReminders = true
        Task { @MainActor [weak self] in
            _ = await ShellReminders.scheduler.setEnabled(true, source: .onboarding)
            guard let self else { return }
            self.askingReminders = false
            self.apply(.notificationsDone)
        }
    }

    func remindersLater() {
        guard !askingReminders else { return }
        apply(.notificationsDone)
    }

    // MARK: First item

    /// P1-14's FIRST_ITEM_MAX_LENGTH, enforced again by `OnboardingFlow.planFirstItem` at the write.
    static let titleLimit = 80

    var itemReady: Bool { !itemTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !saving }

    func use(_ idea: FirstItemIdea) {
        itemTitle = idea.title
        itemDaily = idea.daily
        if let time = idea.time { itemTime = Self.time(from: time) }
        itemFromSuggestion = true
    }

    /// Typing makes it the user's own item again.
    func titleEdited() { itemFromSuggestion = false }

    /// The first item, through the same rules and the one writer of its key, with the same `source` and `user_set` as before. The events the write causes are sent once, by the writer.
    func saveItem() {
        guard itemReady else { return }
        saving = true
        saveFailed = false
        let daily = itemDaily
        let suggestion = itemFromSuggestion
        guard let plan = OnboardingFlow.planFirstItem(title: itemTitle, daily: daily, time: Self.text(from: itemTime)) else {
            saving = false
            saveFailed = true
            return
        }
        let id = UUID().uuidString
        let store = PersistedStore.shared
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                if daily {
                    let dailyJSON: [String: Any] = [
                        "type": "add", "id": id,
                        "daily": ["title": plan.title, "emoji": "🎯", "targetDays": [0, 1, 2, 3, 4, 5, 6], "time": plan.time, "isLocking": true],
                        "source": suggestion ? "chip" : "form", "userSet": true,
                    ]
                    let request = try ItemsBridge.request(kind: "daily", action: JSONSerialization.data(withJSONObject: dailyJSON))
                    try ItemsBridge.carryOut(request)
                } else {
                    let today = TasksFormat.localDay(Date())
                    let result = try TaskRules.apply(.add(id: id, title: plan.title, isLocking: true, date: today, source: suggestion ? "chip" : "form", userSet: true), to: store)
                    Telemetry.shared.track(result)
                }
                self.saving = false
                self.firstItem = suggestion ? .suggestion : .typed
                self.firstItemKind = daily ? .daily : .task
                OnboardingHaptics.shared.success()
                self.apply(.firstItemDone)
            } catch {
                // Nothing written, nothing sent.
                self.saving = false
                self.saveFailed = true
            }
        }
    }

    func skipItem() {
        guard !saving else { return }
        apply(.firstItemDone)
    }

    // MARK: The end

    private func finish() {
        guard !finished, case .done(let tryNow) = state.phase else { return }
        finished = true
        guard !replay else {
            // A replay ends with no event, no milestone and no flag.
            onClose {}
            return
        }
        // P1-17's milestones, into `tl_rc_attributes` (first value wins).
        RevenueAttributes.setOnce(["tl_onboarding": "completed", "tl_first_item": firstItem.rawValue, "tl_try_now": tryNow.rawValue])
        // The event and the flags, written now, followed once the cover is gone. Premium was offered mid-flow (P3-16), so nothing is offered here.
        let next = FirstRunFinish.complete(.init(firstItem: firstItem.rawValue, firstItemKind: firstItemKind?.rawValue, tryNow: tryNow.rawValue))
        onClose {
            MainActor.assumeIsolated { FirstRunFinish.follow(next) }
        }
    }

    // MARK: Times

    nonisolated static func time(from text: String) -> Date {
        let parts = text.split(separator: ":").compactMap { Int($0) }
        var components = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        components.hour = parts.first ?? 9
        components.minute = parts.count > 1 ? parts[1] : 0
        return Calendar.current.date(from: components) ?? Date()
    }

    nonisolated static func text(from date: Date) -> String {
        let components = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", components.hour ?? 9, components.minute ?? 0)
    }
}

// MARK: - Views

struct NativeOnboardingView: View {
    @ObservedObject var model: NativeOnboardingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    content
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
                // A form's width on an iPad, centred; an iPhone is unchanged.
                .padColumn()
            }
        }
        .background(Palette.groupedPage)
        .tint(Palette.accent)
        .onAppear { model.appear() }
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: model.state)
    }

    /// Back, the bar and Skip: one thin line, as the other app has it. No step count in words.
    private var header: some View {
        HStack(spacing: 16) {
            Button {
                model.back()
            } label: {
                Image(systemName: "chevron.left").font(.body.weight(.semibold))
            }
            .accessibilityLabel(OnboardingText.back)
            .opacity(model.canGoBack ? 1 : 0)
            .disabled(!model.canGoBack)
            if let step = model.state.step {
                ProgressView(value: Double(step.position), total: Double(stepCount))
                    .tint(Palette.accent)
                    .accessibilityHidden(true)
            } else {
                Spacer()
            }
            Button(OnboardingText.skip) { model.skip() }
                .font(.subheadline)
                .opacity(canSkip ? 1 : 0)
                .disabled(!canSkip)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
    }

    private var canSkip: Bool {
        if case .plan(let step) = model.state.phase { return step != .welcome && step != .building }
        return false
    }

    private var stepCount: Int {
        model.mode == .replay ? OnboardingStep.setup.position : OnboardingStep.allCases.count
    }

    @ViewBuilder private var content: some View {
        switch model.state.phase {
        case .plan(let step):
            switch step {
            case .welcome: WelcomeStep(model: model)
            case .attribution: AttributionStep(model: model)
            case .installReason: InstallReasonStep(model: model)
            case .age: AgeStep(model: model)
            case .screenTimeEstimate: EstimateStep(model: model)
            case .screenTimePermission: PermissionStep(model: model)
            case .building: BuildingStep(model: model)
            case .goodNews: GoodNewsStep(model: model)
            case .projection: ProjectionStep(model: model)
            case .saving: SavingStep(model: model)
            case .commitment: CommitmentStep(model: model)
            case .howItWorks: HowItWorksStep(model: model)
            case .facts: FactsStep(model: model)
            default: EmptyView()
            }
        case .beforeSetup(let step):
            if step == .paywall {
                PaywallStep(model: model)
            } else {
                NotificationsStep(model: model)
            }
        case .setup:
            SetupStep(model: model)
        case .firstItem(let setup):
            FirstItemStep(model: model, deferred: setup == .deferred)
        case .done:
            ProgressView()
        }
    }
}

private struct StepTitle: View {
    let title: String
    let detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TypedText(text: title)
                .font(.title.bold())
                .accessibilityAddTraits(.isHeader)
            if let detail {
                Text(detail)
                    .font(.body)
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.bottom, 4)
    }
}

/// A group of rows on one card, as the system's grouped lists. Each row is
/// wrapped in `onboardingRow(last:)`, which draws the hairline under every row
/// but the last.
private struct OnboardingGroup<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.card))
    }
}

private extension View {
    func onboardingRow(last: Bool = false) -> some View {
        VStack(spacing: 0) {
            self
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            if !last { Divider().padding(.leading, 16) }
        }
    }
}

/// A row in a group that picks: its label, and a checkmark in the accent when chosen.
private struct OnboardingChoiceRow: View {
    let title: String
    let chosen: Bool
    let action: () -> Void

    var body: some View {
        Button {
            if !chosen { OnboardingHaptics.shared.select() }
            action()
        } label: {
            HStack {
                Text(title).foregroundStyle(.primary)
                Spacer(minLength: 8)
                if chosen {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Palette.accent)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// A quiet way out of a step ("Not now", "Set up later"): plain text, centered, under the main button.
private struct SecondaryButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderless)
        .padding(.vertical, 4)
    }
}

private struct PrimaryButton: View {
    let title: String
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button {
            OnboardingHaptics.shared.tap()
            action()
        } label: {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
        }
        .prominentButtonStyle()
        .buttonBorderShape(.roundedRectangle(radius: 12))
        .controlSize(.large)
        .disabled(disabled)
        .padding(.top, 8)
    }
}

/// The opening: what the app does, in one line, over a lock that opens.
private struct WelcomeStep: View {
    @ObservedObject var model: NativeOnboardingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var open = false

    var body: some View {
        VStack(spacing: 24) {
            ZStack {
                Circle()
                    .fill(Palette.accent.opacity(0.12))
                    .frame(width: 168, height: 168)
                    .scaleEffect(open ? 1 : 0.86)
                Image(systemName: open ? "lock.open.fill" : "lock.fill")
                    .font(.system(size: 64, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                    .contentTransition(.symbolEffect(.replace))
            }
            .padding(.top, 32)
            .accessibilityHidden(true)
            VStack(spacing: 10) {
                TypedText(text: OnboardingText.Welcome.title)
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text(OnboardingText.Welcome.body)
                    .font(.body)
                    .foregroundStyle(Palette.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .task {
            if !reduceMotion { try? await Task.sleep(for: .milliseconds(900)) }
            withAnimation(reduceMotion ? nil : Animation.spring(duration: 0.6, bounce: 0.35)) { open = true }
            OnboardingHaptics.shared.pop()
        }
        PrimaryButton(title: OnboardingText.Welcome.start) { model.next() }
        if model.mode == .firstRun {
            SecondaryButton(title: OnboardingText.Restore.action) { model.restorePurchases() }
                .disabled(model.restoring)
            if let note = model.restoreNote {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(Palette.textSecondary)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
            }
        }
    }
}

/// One choice per row; the only answer that ends the question is Continue.
private struct SingleChoiceStep<Choice: Hashable>: View {
    let title: String
    var detail: String?
    let choices: [Choice]
    let label: (Choice) -> String
    @Binding var selection: Choice?
    let onContinue: () -> Void
    var secondary: (title: String, action: () -> Void)?

    var body: some View {
        StepTitle(title: title, detail: detail)
        OnboardingGroup {
            ForEach(choices, id: \.self) { choice in
                OnboardingChoiceRow(title: label(choice), chosen: selection == choice) { selection = choice }
                    .onboardingRow(last: choice == choices.last)
            }
        }
        PrimaryButton(title: OnboardingText.continueLabel, disabled: selection == nil, action: onContinue)
        if let secondary {
            SecondaryButton(title: secondary.title, action: secondary.action)
        }
    }
}

private struct AttributionStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        SingleChoiceStep(title: OnboardingText.Attribution.title, choices: OnboardingAttribution.allCases, label: OnboardingText.Attribution.label, selection: $model.attribution, onContinue: { model.next() })
    }
}

private struct InstallReasonStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        SingleChoiceStep(title: OnboardingText.InstallReason.title, choices: OnboardingInstallReason.allCases, label: OnboardingText.InstallReason.label, selection: $model.installReason, onContinue: { model.next() })
    }
}

private struct AgeStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        SingleChoiceStep(title: OnboardingText.Age.title, detail: OnboardingText.Age.body, choices: OnboardingAge.allCases, label: OnboardingText.Age.label, selection: $model.age, onContinue: { model.next() })
    }
}

private struct EstimateStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        SingleChoiceStep(
            title: OnboardingText.Estimate.title,
            detail: OnboardingText.Estimate.body,
            choices: NativeOnboardingModel.EstimateRange.allCases,
            label: OnboardingText.Estimate.label,
            selection: Binding(get: { model.estimate }, set: { model.estimate = $0; model.estimateUnknown = false }),
            onContinue: { model.next() },
            secondary: (title: OnboardingText.Estimate.unknown, action: {
                model.estimateUnknown = true
                model.next()
            })
        )
    }
}

private struct CommitmentStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        SingleChoiceStep(title: OnboardingText.Commitment.title, choices: OnboardingCommitment.allCases, label: OnboardingText.Commitment.label, selection: $model.commitment, onContinue: { model.next() })
    }
}

/// Screen Time access, early: what it is for, a picture of Apple's prompt, and the button. A refusal shows why and lets the user go on; access is asked again with the apps.
private struct PermissionStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        StepTitle(title: OnboardingText.Permission.title, detail: OnboardingText.Permission.body)
        PromptPreview()
            .padding(.vertical, 8)
        if DeviceKind.isMac {
            MacNoticeCard { model.macNoticeAppeared() }
            PrimaryButton(title: OnboardingText.continueLabel) { model.next() }
        } else if model.authorization == .approved {
            PrimaryButton(title: OnboardingText.continueLabel) { model.next() }
        } else if let result = model.earlyAuthResult, let message = OnboardingText.Auth.message(result) {
            Text(message).foregroundStyle(Palette.alert).font(.footnote)
            PrimaryButton(title: OnboardingText.Permission.retry, disabled: model.requesting) {
                Task { await model.requestAccess() }
            }
            SecondaryButton(title: OnboardingText.continueLabel) { model.next() }
        } else {
            PrimaryButton(title: OnboardingText.Permission.allow, disabled: model.requesting) {
                Task { await model.requestAccess() }
            }
        }
    }
}

/// A drawn stand-in for Apple's prompt, so the real one is no surprise: our own shapes, no Apple text.
private struct PromptPreview: View {
    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                Image(systemName: "hourglass")
                    .font(.title)
                    .foregroundStyle(Palette.accent)
                RoundedRectangle(cornerRadius: 3).fill(Palette.textSecondary.opacity(0.35)).frame(width: 150, height: 10)
                RoundedRectangle(cornerRadius: 3).fill(Palette.textSecondary.opacity(0.2)).frame(width: 190, height: 8)
                RoundedRectangle(cornerRadius: 3).fill(Palette.textSecondary.opacity(0.2)).frame(width: 120, height: 8)
            }
            .padding(.vertical, 20)
            Divider()
            HStack(spacing: 0) {
                RoundedRectangle(cornerRadius: 3).fill(Palette.textSecondary.opacity(0.25)).frame(width: 60, height: 10)
                    .frame(maxWidth: .infinity)
                Divider().frame(height: 44)
                RoundedRectangle(cornerRadius: 3).fill(Palette.accent).frame(width: 60, height: 10)
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .bottom) {
                        Image(systemName: "arrow.up")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(Palette.accent)
                            .offset(y: 34)
                    }
            }
        }
        .frame(width: 270)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.card))
        .frame(maxWidth: .infinity)
        .padding(.bottom, 24)
        .accessibilityHidden(true)
    }
}

/// A short calculating beat over a ring that fills; it moves on by itself.
private struct BuildingStep: View {
    @ObservedObject var model: NativeOnboardingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress = 0.0

    var body: some View {
        VStack(spacing: 28) {
            ZStack {
                Circle().stroke(Palette.accent.opacity(0.15), lineWidth: 12)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(Palette.accent, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(verbatim: (progress).formatted(.percent.precision(.fractionLength(0))))
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: progress))
            }
            .frame(width: 168, height: 168)
            .accessibilityHidden(true)
            Text(OnboardingText.Calculating.title)
                .font(.title2.bold())
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 48)
        .task {
            withAnimation(reduceMotion ? nil : Animation.easeInOut(duration: 2.2)) { progress = 1 }
            if !reduceMotion { OnboardingHaptics.shared.progress(duration: 2.2) }
            try? await Task.sleep(for: reduceMotion ? .milliseconds(400) : .milliseconds(2600))
            guard !Task.isCancelled else { return }
            model.buildingDone()
        }
    }
}

/// The years of life at this pace, counted up: one big figure.
private struct ProjectionStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        StepTitle(title: OnboardingText.Projection.title, detail: nil)
        if let estimate = model.estimatedDailyMinutes,
           let years = OnboardingFlow.lifeYears(dailyMinutes: estimate, age: model.age), years >= 0.1 {
            BigFigure(value: years, fractionDigits: 1, unit: OnboardingText.Projection.yearsUnit, caption: OnboardingText.Projection.ofLife)
        } else if let estimate = model.estimatedDailyMinutes, let days = OnboardingFlow.daysPerYear(dailyMinutes: estimate), days > 0 {
            BigFigure(value: Double(days), fractionDigits: 0, unit: OnboardingText.Projection.daysUnit, caption: OnboardingText.Projection.onPhone)
        } else {
            Text(OnboardingText.Projection.unknown).foregroundStyle(Palette.textSecondary)
        }
        PrimaryButton(title: OnboardingText.continueLabel) { model.next() }
    }
}

/// What the app gives back: the years (or days a year) won back, as one figure.
private struct SavingStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        StepTitle(title: OnboardingText.Saving.title, detail: nil)
        if let projection = model.projection, projection.dailyMinutes > 0 {
            let duration = OnboardingText.duration(minutes: projection.dailyMinutes)
            if let back = OnboardingFlow.lifeYears(dailyMinutes: Double(projection.dailyMinutes), age: model.age), back >= 0.1 {
                BigFigure(value: back, fractionDigits: 1, unit: OnboardingText.Projection.yearsUnit, caption: OnboardingText.Saving.caption(duration))
            } else if let days = OnboardingFlow.daysPerYear(dailyMinutes: Double(projection.dailyMinutes)), days > 0 {
                BigFigure(value: Double(days), fractionDigits: 0, unit: OnboardingText.Projection.daysUnit, caption: OnboardingText.Saving.caption(duration))
            }
            Text(OnboardingText.Saving.assumption).font(.footnote).foregroundStyle(Palette.textSecondary)
        } else if model.projection != nil {
            Text(OnboardingText.Saving.zero).foregroundStyle(Palette.textSecondary)
        } else {
            Text(OnboardingText.Projection.unknown).foregroundStyle(Palette.textSecondary)
        }
        PrimaryButton(title: OnboardingText.continueLabel) { model.next() }
    }
}

/// The paywall's place in the flow: the cover is presented as the step appears, and the flow goes on when it closes.
private struct PaywallStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        ProgressView()
            .frame(maxWidth: .infinity)
            .padding(.top, 48)
            .task { model.showPaywall() }
    }
}

private struct NotificationsStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        Image(systemName: "bell.badge.fill")
            .font(.system(size: 64))
            .foregroundStyle(Palette.accent)
            .frame(maxWidth: .infinity)
            .padding(.top, 24)
            .accessibilityHidden(true)
        StepTitle(title: OnboardingText.Notifications.title, detail: OnboardingText.Notifications.body)
        PrimaryButton(title: OnboardingText.Notifications.turnOn, disabled: model.askingReminders) { model.turnOnReminders() }
        SecondaryButton(title: OnboardingText.notNow) { model.remindersLater() }.disabled(model.askingReminders)
    }
}

/// The apps to block. Access was asked early; when it is still missing it is asked here.
private struct SetupStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        StepTitle(title: OnboardingText.Setup.title, detail: OnboardingText.Setup.body)
        if DeviceKind.isMac {
            // The iPad app on a Mac: Screen Time cannot block apps here. The notice, and on: the same way out as "Set up later".
            MacNoticeCard { model.macNoticeAppeared() }
            PrimaryButton(title: OnboardingText.continueLabel) { model.setupLater() }
        } else if model.authorization == .approved {
            Button(model.selectionCount > 0 ? OnboardingText.Setup.changeApps : OnboardingText.Setup.pickerAction) { model.chooseApps() }
                .secondaryButtonStyle()
            if model.selectionCount > 0 {
                Text(OnboardingText.Setup.selected(model.selectionCount)).font(.footnote)
            }
            PrimaryButton(title: OnboardingText.continueLabel, disabled: model.selectionCount == 0) { model.finishSetup() }
        } else {
            // Access refused before (the early step, Settings, an earlier run) shows why.
            let message = model.authResult.flatMap(OnboardingText.Auth.message)
                ?? (model.authorization == .denied ? OnboardingText.Auth.denied : nil)
            if let message {
                Text(message).foregroundStyle(Palette.alert).font(.footnote)
            }
            PrimaryButton(title: message == nil ? OnboardingText.Setup.access : OnboardingText.Setup.retry, disabled: model.requesting) {
                Task { await model.requestAccess() }
            }
        }
        if !DeviceKind.isMac {
            SecondaryButton(title: OnboardingText.setupLater) { model.setupLater() }
        }
    }
}

private struct FirstItemStep: View {
    @ObservedObject var model: NativeOnboardingModel
    let deferred: Bool

    var body: some View {
        StepTitle(title: OnboardingText.FirstItem.title, detail: deferred ? OnboardingText.FirstItem.deferred : OnboardingText.FirstItem.body)
        OnboardingGroup {
            TextField(OnboardingText.FirstItem.placeholder, text: Binding(get: { model.itemTitle }, set: { model.itemTitle = String($0.prefix(NativeOnboardingModel.titleLimit)); model.titleEdited() }))
                .onboardingRow(last: true)
        }
        OnboardingGroup {
            let ideas = FirstItemIdea.all
            ForEach(ideas) { idea in
                OnboardingChoiceRow(title: idea.title, chosen: model.itemTitle == idea.title) { model.use(idea) }
                    .onboardingRow(last: idea.id == ideas.last?.id)
            }
        }
        Picker(OnboardingText.FirstItem.when, selection: $model.itemDaily) {
            Text(OnboardingText.FirstItem.today).tag(false)
            Text(OnboardingText.FirstItem.daily).tag(true)
        }
        .pickerStyle(.segmented)
        if model.itemDaily {
            DatePicker(OnboardingText.FirstItem.startsAt, selection: $model.itemTime, displayedComponents: .hourAndMinute)
        }
        if model.saveFailed {
            Text(OnboardingText.FirstItem.failed).foregroundStyle(Palette.alert).font(.footnote)
        }
        PrimaryButton(title: OnboardingText.FirstItem.save, disabled: !model.itemReady) { model.saveItem() }
        SecondaryButton(title: OnboardingText.notNow) { model.skipItem() }.disabled(model.saving)
    }
}

/// Two cards: the user's own figure as the bad news, then what little is needed back.
private struct GoodNewsStep: View {
    @ObservedObject var model: NativeOnboardingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showGood = false

    var body: some View {
        StepTitle(title: OnboardingText.GoodNews.title, detail: nil)
        NewsCard(
            label: OnboardingText.GoodNews.badLabel,
            text: model.estimatedDailyMinutes.map { OnboardingText.GoodNews.bad(OnboardingText.duration(minutes: Int($0))) } ?? OnboardingText.GoodNews.badUnknown,
            symbol: "hourglass.bottomhalf.filled",
            tint: Palette.alert
        )
        if showGood {
            NewsCard(label: OnboardingText.GoodNews.goodLabel, text: OnboardingText.GoodNews.good, symbol: "sun.max.fill", tint: Palette.accent)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom)))
        }
        PrimaryButton(title: OnboardingText.continueLabel) { model.next() }
            .task {
                if !reduceMotion { try? await Task.sleep(for: .milliseconds(700)) }
                withAnimation(reduceMotion ? nil : Animation.spring(duration: 0.5)) { showGood = true }
                OnboardingHaptics.shared.pop()
            }
    }
}

private struct NewsCard: View {
    let label: String
    let text: String
    let symbol: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(label, systemImage: symbol)
                .font(.headline)
                .foregroundStyle(tint)
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(tint.opacity(0.1)))
        .accessibilityElement(children: .combine)
    }
}

/// Three figures worked out from the estimate, one after another.
private struct FactsStep: View {
    @ObservedObject var model: NativeOnboardingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0

    private var rows: [(symbol: String, text: String)] {
        guard let facts = OnboardingFlow.facts(dailyMinutes: model.estimatedDailyMinutes) else { return [] }
        let oneDigit: FloatingPointFormatStyle<Double> = .number.precision(.fractionLength(0...1))
        return [
            ("calendar.badge.clock", OnboardingText.Facts.week(facts.hoursPerWeek.formatted(oneDigit))),
            ("sun.horizon", OnboardingText.Facts.year(facts.daysPerYear.formatted(oneDigit))),
            ("hourglass", OnboardingText.Facts.decade(facts.monthsPerDecade.formatted(oneDigit))),
        ]
    }

    var body: some View {
        StepTitle(title: OnboardingText.Facts.title, detail: rows.isEmpty ? nil : OnboardingText.Facts.body)
        if rows.isEmpty {
            Text(OnboardingText.Facts.unknown).foregroundStyle(Palette.textSecondary)
        } else {
            OnboardingGroup {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    Label { Text(row.text).font(.headline) } icon: { Image(systemName: row.symbol).foregroundStyle(Palette.accent) }
                        .opacity(index < shown ? 1 : 0)
                        .onboardingRow(last: index == rows.count - 1)
                }
            }
            .task {
                for index in 1...rows.count {
                    if !reduceMotion { try? await Task.sleep(for: .milliseconds(450)) }
                    withAnimation(reduceMotion ? nil : Animation.easeOut(duration: 0.3)) { shown = index }
                    if !reduceMotion { OnboardingHaptics.shared.pop() }
                }
            }
        }
        PrimaryButton(title: OnboardingText.continueLabel) { model.next() }
    }
}

/// Three pages, one idea each; Continue turns the page, then moves on.
private struct HowItWorksStep: View {
    @ObservedObject var model: NativeOnboardingModel
    @State private var page = 0

    private let pages: [(symbol: String, title: String, body: String)] = [
        ("checklist", OnboardingText.HowItWorks.taskTitle, OnboardingText.HowItWorks.taskBody),
        ("lock.app.dashed", OnboardingText.HowItWorks.appsTitle, OnboardingText.HowItWorks.appsBody),
        ("lock.open.fill", OnboardingText.HowItWorks.doneTitle, OnboardingText.HowItWorks.doneBody),
    ]

    var body: some View {
        StepTitle(title: OnboardingText.HowItWorks.title, detail: nil)
        TabView(selection: $page) {
            ForEach(Array(pages.enumerated()), id: \.offset) { index, item in
                VStack(spacing: 16) {
                    Image(systemName: item.symbol)
                        .font(.system(size: 56, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                        .frame(width: 120, height: 120)
                        .background(Circle().fill(Palette.accent.opacity(0.12)))
                        .accessibilityHidden(true)
                    Text(item.title).font(.title3.bold()).multilineTextAlignment(.center)
                    Text(item.body)
                        .foregroundStyle(Palette.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 8)
                .tag(index)
                .accessibilityElement(children: .combine)
                .accessibilityHint(OnboardingText.HowItWorks.page(index + 1, pages.count))
            }
        }
        .onChange(of: page) { OnboardingHaptics.shared.select() }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .indexViewStyle(.page(backgroundDisplayMode: .always))
        .frame(height: 340)
        PrimaryButton(title: OnboardingText.continueLabel) {
            if page < pages.count - 1 { withAnimation { page += 1 } } else { model.next() }
        }
    }
}

/// A projection figure counted up from zero when the step appears (at once with Reduce Motion), with its unit and what it means.
private struct BigFigure: View {
    let value: Double
    let fractionDigits: Int
    let unit: String
    let caption: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0.0

    private func text(_ number: Double) -> String { number.formatted(.number.precision(.fractionLength(fractionDigits))) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: text(shown))
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: shown))
                    .foregroundStyle(Palette.accent)
                Text(unit)
                    .font(.title3.weight(.semibold))
            }
            Text(caption)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [text(value), unit, caption].joined(separator: " ")))
        .task {
            guard !reduceMotion else { shown = value; return }
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(Animation.easeOut(duration: 1.2)) { shown = value }
            OnboardingHaptics.shared.progress(duration: 1.2)
        }
    }
}

// MARK: - Haptics (P3-17)

/// The onboarding's own haptics, on Core Haptics: a faint tick for each typed letter, a rising hum under the
/// calculating ring that ends in a pop, a pop when a figure lands, a selection tick on a choice and a tap on
/// Continue. The tabs keep their UIKit generators (`UIKitHaptics`); these patterns need the engine. A device
/// without haptics (an iPad, a Mac) plays nothing.
@MainActor
final class OnboardingHaptics {
    static let shared = OnboardingHaptics()

    private let supported = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    private var engine: CHHapticEngine?
    private var lastLetter = Date.distantPast
    private let selection = UISelectionFeedbackGenerator()

    private func readyEngine() -> CHHapticEngine? {
        guard supported else { return nil }
        if engine == nil {
            guard let made = try? CHHapticEngine() else { return nil }
            made.isAutoShutdownEnabled = true
            made.playsHapticsOnly = true
            engine = made
        }
        // Started again each time: the engine shuts itself down when idle, and after an interruption.
        try? engine?.start()
        return engine
    }

    private func play(_ events: [CHHapticEvent], curves: [CHHapticParameterCurve] = []) {
        guard let engine = readyEngine(),
              let pattern = try? CHHapticPattern(events: events, parameterCurves: curves),
              let player = try? engine.makePlayer(with: pattern) else { return }
        try? player.start(atTime: CHHapticTimeImmediate)
    }

    private func transient(_ intensity: Float, _ sharpness: Float, at time: TimeInterval = 0) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
        ], relativeTime: time)
    }

    /// One typed letter: faint and crisp, at most one every 45 ms so fast typing does not blur into a buzz.
    func letter() {
        let now = Date()
        guard now.timeIntervalSince(lastLetter) >= 0.045 else { return }
        lastLetter = now
        play([transient(0.32, 0.85)])
    }

    /// A choice was picked.
    func select() {
        selection.selectionChanged()
    }

    /// Continue, or another main button.
    func tap() {
        play([transient(0.55, 0.45)])
    }

    /// A rising hum over `duration`, then a pop: under the calculating ring and a counted-up figure.
    func progress(duration: TimeInterval) {
        let hum = CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: 1),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.25),
        ], relativeTime: 0, duration: duration)
        let rise = CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [
            .init(relativeTime: 0, value: 0.08),
            .init(relativeTime: duration * 0.7, value: 0.4),
            .init(relativeTime: duration, value: 0.65),
        ], relativeTime: 0)
        play([hum, transient(1, 0.7, at: duration), transient(0.45, 0.3, at: duration + 0.09)], curves: [rise])
    }

    /// Something revealed: a firm pop with a soft echo.
    func pop(delay: TimeInterval = 0) {
        play([transient(0.9, 0.6, at: delay), transient(0.4, 0.3, at: delay + 0.08)])
    }

    /// Access granted, apps chosen, the first item saved.
    func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

/// A line that types itself out, a letter at a time with a tick for each, as the step appears. The whole text
/// holds its place from the start, so nothing below it moves. With Reduce Motion it is all there at once, silent.
private struct TypedText: View {
    let text: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.multilineTextAlignment) private var textAlignment
    @State private var shown = 0

    var body: some View {
        Text(text)
            .hidden()
            .overlay(alignment: textAlignment == .center ? .top : textAlignment == .trailing ? .topTrailing : .topLeading) {
                Text(String(text.prefix(shown)))
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(text))
            .task(id: text) {
                let letters = Array(text)
                guard !reduceMotion else { shown = letters.count; return }
                shown = 0
                for index in letters.indices {
                    try? await Task.sleep(for: .milliseconds(letters[index] == " " ? 18 : 26))
                    guard !Task.isCancelled else { shown = letters.count; return }
                    shown = index + 1
                    if !letters[index].isWhitespace { OnboardingHaptics.shared.letter() }
                }
            }
    }
}

// MARK: - Presentation

/// Shows the native onboarding full screen over the app. Called at launch
/// when a first run is due (`FirstRunLaunch`, once the backup check says
/// onboarding may start) and for a replay from settings.
@MainActor
enum NativeOnboardingPresenter {
    private static weak var current: UIViewController?

    /// On screen, or on its way there.
    static var isPresented: Bool { current != nil }

    /// `completion` says whether it is on screen: false if iOS refused to present it.
    static func present(mode: OnboardingMode, from presenter: UIViewController, completion: @escaping (Bool) -> Void = { _ in }) {
        guard current == nil else { return completion(true) }
        let model = NativeOnboardingModel(mode: mode)
        let host = UIHostingController(rootView: NativeOnboardingView(model: model))
        host.modalPresentationStyle = .fullScreen
        host.isModalInPresentation = true
        model.presenter = host
        model.onClose = { [weak host] then in
            current = nil
            ReviewPrompter.shared.setOnboardingOpen(false)
            guard let host else {
                then()
                DismissReasonPresenter.shared.presentPendingIfDue()
                return
            }
            host.dismiss(animated: true) {
                then()
                // A dismiss-reason question that waited behind the onboarding is asked for now that it is gone, as after the weekly report. Asked for before, it was presented from the onboarding still on screen and went with it, back to the next foreground (the final audit's F7).
                DismissReasonPresenter.shared.presentPendingIfDue()
            }
        }
        current = host
        // Over whatever the app has on screen (an alert, a sheet).
        var top = presenter
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        var answered = false
        let answer: (Bool) -> Void = { shown in
            guard !answered else { return }
            answered = true
            if shown {
                ReviewPrompter.shared.setOnboardingOpen(true)
            } else {
                current = nil
            }
            completion(shown)
        }
        top.present(host, animated: true) {
            answer(host.presentingViewController != nil)
        }
        // UIKit sets this at once when it accepts; a refusal (another
        // presentation under way) may never call the completion above.
        if top.presentedViewController !== host { answer(false) }
    }
}

// MARK: - The end of a first run (P3-02b)

/// What follows a first run, natively: `FirstRunCompletion` with the live Screen Time readings, then the landing tab or the routine builder.
@MainActor
enum FirstRunFinish {
    /// `onboarding_completed`'s live readings, as the web layer read them at the end: the authorization, whether apps are chosen, and the blocking switch (`tl_screentime_enabled`, `BlockerWriters`' to write).
    static func liveStatus() -> FirstRunCompletion.Status {
        #if canImport(FamilyControls)
        let screenTime = ScreenTimeAccess.authorization
        let appsSelected = ScreenTimeAccess.mainSelectionCount > 0
        #else
        let screenTime = "unavailable"
        let appsSelected = false
        #endif
        return FirstRunCompletion.Status(screenTime: screenTime, appsSelected: appsSelected, blockingOn: PersistedStore.shared.value(Bool.self, for: .screenTimeEnabled) ?? false)
    }

    /// The event and the flags, now.
    static func complete(_ result: FirstRunCompletion.Result) -> FirstRunCompletion.Next {
        FirstRunCompletion.complete(result, status: liveStatus())
    }

    /// Once the onboarding is off screen: the landing tab, or the routine builder, which keeps `onboardingVisible` true (`TasksEnvironment`) so the first-unlock offer and the day-7 report hold back until it closes.
    static func follow(_ next: FirstRunCompletion.Next) {
        switch next {
        case .land(let tab):
            ShellModel.shared.navigate(to: tab)
        case .starter:
            StarterPresenter.present()
        case .stay, .alreadyDone:
            break
        }
    }
}

/// Shows the first-run routine builder (`StarterScreen`, P3-02b) full screen over the shell: in place of the web `StarterSetup`, after a first run without a first item.
@MainActor
enum StarterPresenter {
    /// On screen, or on its way there.
    private(set) static var isPresented = false
    /// A builder whose presentation was refused (a cover was up): due at the next foreground, as long as the first run still asks for it (`presentIfDue`). In memory only: a kill drops it, as it dropped the builder before (review 6215581983, note 5).
    private static var due = false

    static func present() {
        guard !isPresented else { return }
        isPresented = true
        // Its tick and success haptics go through the app's one haptics, as the tabs' do (the final audit's F20).
        let model = StarterModel(questions: StarterText.questions, isPremium: { PurchaseService.shared.isPremium }, haptics: TasksEnvironment.haptics)
        weak var shown: UIViewController?
        let done: @MainActor () -> Void = {
            // `finishStarter`: the flag, then the landing tab once the dailies are there.
            let tab = FirstRunCompletion.finishStarter()
            isPresented = false
            ReviewPrompter.shared.setOnboardingOpen(false)
            guard let host = shown else {
                DismissReasonPresenter.shared.presentPendingIfDue()
                return
            }
            // The router is told first, so that the question below can be presented; it waits for the builder's dismissal to be over (the final audit's F7).
            NativeRouter.didDismiss(host)
            host.dismiss(animated: true) {
                DismissReasonPresenter.shared.presentPendingIfDue()
            }
            if let tab { ShellModel.shared.navigate(to: tab) }
        }
        let host = UIHostingController(rootView: StarterScreen(model: model, onDone: done).environment(\.wideLayout, UIDevice.current.userInterfaceIdiom == .pad))
        host.modalPresentationStyle = .fullScreen
        host.isModalInPresentation = true
        shown = host
        NativeRouter.present(host, from: NativeRouter.shell) { presented in
            guard !presented else {
                // On screen, however it came here: nothing is due any more.
                due = false
                ReviewPrompter.shared.setOnboardingOpen(true)
                return
            }
            // Another cover is up: no builder this time, and nothing recorded (`tl_starter_done` stays unset). It is due at the next foreground.
            isPresented = false
            due = true
        }
    }

    /// The app came to the foreground: a builder that was refused is presented now, while the first run still asks for it. That rule is restated here from `FirstRunCompletion.complete` (`tl_onboarded` set, `tl_starter_done` not set and no daily) and must be kept in step with it — a kit call would be the cleaner shape, but it is documented, not wired (review 6236089994, finding 5). A cover up or the onboarding wait as they do for a first presentation: the builder stays due. The first run no longer asking for it clears the debt, so a builder is never shown that the user was not owed.
    static func presentIfDue() {
        guard due else { return }
        guard !isPresented else { return }
        let store = PersistedStore.shared
        let dailies = store.list(Daily.self, for: .dailies).map { $0.items.count + $0.unreadableCount } ?? 0
        let wanted = FirstRunFlags.read(.onboarded, in: store) == true
            && !(FirstRunFlags.read(.starterDone, in: store) ?? false)
            && dailies == 0
        guard wanted else {
            due = false
            return
        }
        present()
    }
}
