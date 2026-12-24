import Foundation
import Observation

// The first run's model (roadmap P3-22). The screens (`OnboardingScreens.swift`)
// show one `OnboardingModel` and move it only through its methods; the
// decisions are the pure `OnboardingFlow`. What only the app can do (Screen
// Time, the app picker, the paywall and its restore, the reminders, the
// review request, the end of a first run) is behind `OnboardingServices`,
// which the App target implements in `NativeOnboarding.swift`, so the kit
// imports no Screen Time framework.
//
// The model also keeps the saved run (`tl_onboarding_progress`): a first run
// saves where it stands at every screen, and returns there after a kill.

/// What only the app can do for the first run.
@MainActor
public protocol OnboardingServices: AnyObject {
    var appName: String { get }
    /// The app's version, for the feedback mail.
    var version: String { get }
    /// The iPad app on a Mac, where Screen Time cannot block.
    var isMac: Bool { get }
    /// `approved`, `denied`, `notDetermined` or `unavailable`.
    var authorization: ScreenTimeAuthorization { get }
    /// How many apps, categories and sites the selection holds.
    var selectionCount: Int { get }
    /// The task lock is shielding apps now.
    var taskShieldUp: Bool { get }
    /// Whether Premium is to be offered now: not a subscriber, and the store has answered.
    var paywallApplies: Bool { get }
    /// Known to have Premium. Not the opposite of `paywallApplies`: both are false until the store has answered.
    var isSubscriber: Bool { get }
    /// Whether the reminders step has something to ask.
    var canAskForReminders: Bool { get }

    /// Asks Apple for Screen Time access and classifies the answer. Sends its own events.
    func requestAccess() async -> ScreenTimeAuthResult
    /// Opens the app picker. The selection's size once it closed. Sends its own events and turns blocking on after a first selection.
    func chooseApps() async -> Int
    /// Shows Premium once and returns when its cover is gone, or at once when none appeared.
    func showPaywall() async
    /// The paywall's restore.
    func restorePurchases() async -> PurchaseRules.RestoreResult
    /// Turns the reminders on and asks iOS. Returns when it is done.
    func turnOnReminders() async
    /// Saves the first locking item through the rules and the one writer of its key. Throws when nothing was written.
    func saveFirstItem(title: String, daily: Bool, time: String, fromSuggestion: Bool) async throws
    /// Asks for the P1-17 milestones in RevenueCat (the first value wins).
    func setMilestones(_ attributes: [String: String])
    /// Carries the end of a first run out: `onboarding_completed`, the flags, what follows, and the cover gone.
    func finish(_ result: FirstRunCompletion.Result)
    /// Takes the cover down with no event and no flag (a replay).
    func close()
    /// Asks iOS for its App Store review prompt, records the request and reports it. Whether the request was made.
    @discardableResult func requestReview() -> Bool
    /// Opens a link (the feedback mail).
    func open(_ url: URL)
}

/// The rating ask of the first run (P3-22), as the reference has it: one
/// question, then the App Store or a note to the developer. It follows the
/// moment the lock was seen working, and comes once per first run.
@MainActor
@Observable
public final class OnboardingRatingModel {
    public private(set) var step: OnboardingRatingStep = .enjoying
    public var feedback = ""
    @ObservationIgnored private var answered = false

    /// The app's display name, for the question.
    public let appName: String
    private let version: String
    private let telemetry: Telemetry
    private let requestReview: @MainActor () -> Bool
    private let openURL: @MainActor (URL) -> Void
    private let close: @MainActor () -> Void

    public init(
        appName: String,
        version: String,
        telemetry: Telemetry = .shared,
        requestReview: @escaping @MainActor () -> Bool,
        openURL: @escaping @MainActor (URL) -> Void,
        close: @escaping @MainActor () -> Void
    ) {
        self.appName = appName
        self.version = version
        self.telemetry = telemetry
        self.requestReview = requestReview
        self.openURL = openURL
        self.close = close
    }

    /// Whether the note can be sent: something written.
    public var canSend: Bool {
        !feedback.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The question was answered. One event per ask.
    public func answer(_ answer: OnboardingRatingAnswer) {
        guard step == .enjoying else { return close() }
        if !answered {
            answered = true
            telemetry.track(.onboardingRatingAnswered, ["answer": .string(answer.rawValue)])
        }
        if let next = OnboardingRatingRules.step(after: answer) { step = next } else { close() }
    }

    /// "Rate on the App Store": iOS is asked now, then the ask is over.
    public func rate() {
        guard step == .appStore else { return }
        requestReview()
        close()
    }

    /// "Send": the mail app opens with the note, addressed to support; the ask is over.
    public func sendFeedback() {
        guard step == .feedback, canSend else { return }
        let subject = OnboardingText.Rating.mailSubject(appName)
        let url = PreRatingRules.mailURL(
            to: PreRatingRules.supportEmail,
            subject: subject,
            body: PreRatingRules.mailBody(feedback: feedback, rating: nil, version: version)
        )
        if let url { openURL(url) }
        close()
    }

    /// "Not now", or the sheet swiped away: the question counts as unanswered.
    public func skip() {
        guard step == .enjoying else { return close() }
        answer(.notNow)
    }
}

@MainActor
@Observable
public final class OnboardingModel {
    public let mode: OnboardingMode
    public private(set) var state: OnboardingState

    // The answers
    /// In the order chosen; the first one leads.
    public private(set) var goals: [OnboardingGoal] = []
    public var unfinished: OnboardingUnfinished?
    public var estimateMinutes = OnboardingModel.defaultEstimate
    public var estimateUnknown = false
    public var occupation = ""
    public var attribution: OnboardingAttribution?
    /// P3-25: the age band, for the projection.
    public var age: OnboardingAge?

    /// The questions step's pages (P3-24), one question each, as the reference asks them: the tasks left unfinished, the screen time, what describes the user.
    public enum QuestionPage: Int, CaseIterable, Sendable {
        case unfinished
        case screenTime
        /// P3-25, as Opal asks it after the screen time.
        case age
        case occupation
    }

    /// The page of the questions step on screen. Not saved: a resumed run opens the step on its first page, with its answers.
    public private(set) var questionPage: QuestionPage = .unfinished

    // Screen Time and the picker
    public private(set) var authorization: ScreenTimeAuthorization = .notDetermined
    public private(set) var selectionCount = 0
    public private(set) var requesting = false
    /// The Screen Time screen's answer; the first task's screen shows it too when it has none of its own.
    public private(set) var earlyAuthResult: ScreenTimeAuthResult?

    // The first locking task
    public var itemTitle = ""
    public var itemDaily = false
    public var itemTime: Date
    public private(set) var itemFromSuggestion = false
    public private(set) var saving = false
    public private(set) var saveFailed = false

    // The lock check and the rating ask
    /// The estimate was answered (moved, or "I'm not sure"), so the lock can take light for it.
    public private(set) var estimateAnswered = false
    /// The demo on "How locking works" showed a task checked off, and the room took light.
    public private(set) var roomLit = false
    /// The lock was found up when its screen appeared.
    public private(set) var lockVerified = false
    /// The user left the app to try a blocked app.
    public private(set) var leftToTry = false
    /// And came back.
    public private(set) var returnedFromTry = false
    /// The rating ask, while it is up.
    public private(set) var rating: OnboardingRatingModel?

    // The paywall's restore link, and the reminders
    public private(set) var restoring = false
    public private(set) var restoreNote: String?
    public private(set) var askingReminders = false

    @ObservationIgnored private let services: any OnboardingServices
    @ObservationIgnored private let store: PersistedStore
    @ObservationIgnored private let telemetry: Telemetry
    @ObservationIgnored private var started = false
    @ObservationIgnored private var finished = false
    @ObservationIgnored private var resumed = false
    @ObservationIgnored private var attributionSent = false
    @ObservationIgnored private var paywallShowing = false
    @ObservationIgnored private var firstItem: FirstRunRecord.FirstItem = .none
    @ObservationIgnored private var firstItemKind: FirstRunRecord.ItemKind?
    @ObservationIgnored private var lockUp = false

    public static let estimateRange = 60.0...600.0
    public static let estimateStep = 30.0
    /// Where the slider starts: three hours.
    public static let defaultEstimate = 180.0
    /// P1-14's `FIRST_ITEM_MAX_LENGTH`, enforced again by `OnboardingFlow.planFirstItem` at the write.
    public static let titleLimit = OnboardingFlow.firstItemTitleLimit

    /// A first run returns to its saved screen, with its answers; a replay always starts at the beginning.
    public init(mode: OnboardingMode, services: any OnboardingServices, store: PersistedStore = .shared, telemetry: Telemetry = .shared) {
        self.mode = mode
        self.services = services
        self.store = store
        self.telemetry = telemetry
        itemTime = OnboardingModel.time(from: OnboardingFlow.firstItemDefaultTime)
        if mode == .firstRun, let saved = OnboardingProgress.read(in: store) {
            state = OnboardingFlow.resume(saved)
            goals = saved.answers.goals
            unfinished = saved.answers.unfinished
            estimateUnknown = saved.answers.estimatedDailyMinutes == nil
            estimateMinutes = saved.answers.estimatedDailyMinutes ?? Self.defaultEstimate
            // Past the questions, the estimate was answered (or given up on).
            estimateAnswered = saved.step.position > OnboardingStep.questions.position
            occupation = saved.answers.occupation
            age = saved.answers.age
            attribution = saved.answers.attribution
            resumed = true
        } else {
            state = OnboardingFlow.start(mode)
        }
    }

    public var replay: Bool { mode == .replay }

    /// The app's display name, for the screens' sentences.
    public var appName: String { services.appName }

    public var isMac: Bool { services.isMac }

    // MARK: The answers

    public var estimatedDailyMinutes: Double? { estimateUnknown ? nil : estimateMinutes }

    /// The time won back this year, from the estimate and the leading goal.
    /// The projection screen's figures (P3-25).
    public var lifeProjection: LifeProjection? {
        OnboardingFlow.lifeProjection(dailyMinutes: estimatedDailyMinutes, age: age)
    }

    public var timeWonBack: TimeWonBack? {
        OnboardingFlow.timeWonBack(dailyMinutes: estimatedDailyMinutes, goal: goals.first)
    }

    /// The first tasks offered, best first.
    public var firstTaskIdeas: [FirstTaskIdea] {
        OnboardingFlow.firstTaskIdeas(goal: goals.first, unfinished: unfinished, occupation: occupation)
    }

    /// The question can be left once its first answer is given.
    public var questionsAnswered: Bool { unfinished != nil }

    /// The slider's steps so far, for a selection tick at each.
    public var sliderSteps: Int { Int(estimateMinutes / Self.estimateStep) }

    public func toggleGoal(_ goal: OnboardingGoal) {
        if let index = goals.firstIndex(of: goal) {
            goals.remove(at: index)
        } else {
            goals.append(goal)
        }
        answersChanged()
    }

    /// The estimate moved: it is known again, and answered.
    public func setEstimate(_ minutes: Double) {
        estimateMinutes = minutes
        estimateUnknown = false
        estimateAnswered = true
    }

    /// A row of the questions step was tapped: the answer is kept, and the step moves to its next page, or on to the next screen after the last.
    public func chooseUnfinished(_ answer: OnboardingUnfinished) {
        unfinished = answer
        answersChanged()
    }

    /// A screen time range, or nil for "Not sure".
    public func chooseScreenTime(_ range: OnboardingScreenTime?) {
        if let range {
            setEstimate(range.minutes)
        } else {
            estimateUnknown = true
            estimateAnswered = true
        }
        answersChanged()
    }

    public func chooseAge(_ answer: OnboardingAge) {
        age = answer
        answersChanged()
    }

    public func chooseOccupation(_ answer: OnboardingOccupation) {
        occupation = answer.rawValue
        answersChanged()
    }

    /// The range the screen time answer shows as picked; nil before an answer and for "Not sure".
    public var screenTimeRange: OnboardingScreenTime? {
        estimateAnswered && !estimateUnknown ? OnboardingScreenTime.range(of: estimateMinutes) : nil
    }

    /// The occupation answer as picked; nil before one, and for a typed one saved before P3-24.
    public var occupationAnswer: OnboardingOccupation? { OnboardingOccupation(rawValue: occupation) }

    /// Whether the page on screen has its answer.
    public var questionPageAnswered: Bool {
        switch questionPage {
        case .unfinished: return unfinished != nil
        case .screenTime: return estimateAnswered
        case .age: return age != nil
        case .occupation: return !occupation.isEmpty
        }
    }

    /// On to the questions step's next page; after the last, on to the next screen.
    public func nextQuestion() {
        guard state.phase == .plan(.questions) else { return }
        if let following = QuestionPage(rawValue: questionPage.rawValue + 1) {
            questionPage = following
        } else {
            next()
        }
    }

    /// "I'm not sure": there is no estimate, and the questions are left.
    public func dontKnowEstimate() {
        estimateUnknown = true
        estimateAnswered = true
        next()
    }

    /// An answer changed while the screen stayed (the occupation typed, the estimate let go): the saved run follows.
    public func answerChanged() {
        answersChanged()
    }

    // MARK: Moving through the screens

    public func appear() {
        guard !started else { return }
        started = true
        refreshStatus()
        if resumed { state = settle(state) }
        if !replay { telemetry.track(.onboardingStarted) }
        reportStep(afterAResume: resumed)
        resumed = false
    }

    // `@_optimize(none)`: the previous flow's method here crashed the Swift 6.3.3 Release optimizer's CopyPropagation pass (a borrow of `OnboardingState` used by the `switch_enum` on `phase`), which made a TestFlight archive fail. It runs once per screen, so skipping optimization costs nothing. Remove once a toolchain fixes the bug; CI's Release build will show whether it still crashes.
    @_optimize(none)
    private func apply(_ action: OnboardingAction) {
        let before = state
        var next = OnboardingFlow.advance(state, action)
        guard next != before else { return }
        next = settle(next)
        state = next
        // Into the questions step from before it: its first page.
        if next.phase == .plan(.questions), before.phase != .plan(.questions) { questionPage = .unfinished }
        if next.step != before.step { reportStep() }
        saveProgress()
        if case .done = next.phase { finish() }
    }

    /// The screens that are passed over unseen.
    private func settle(_ input: OnboardingState) -> OnboardingState {
        var next = input
        // A subscriber, or a store that has not answered yet (a subscriber who reinstalled reads as free until then): Premium is passed over unseen.
        if case .paywall = next.phase, !services.paywallApplies {
            next = OnboardingFlow.advance(next, .paywallDone)
        }
        // No estimate: there is no figure to show.
        if next.phase == .plan(.projection), estimatedDailyMinutes == nil {
            next = OnboardingFlow.advance(next, .next)
        }
        // Nothing to lock (a Mac, no access, no apps), or already on: the sleep lock and the uninstall lock are passed over unseen.
        if next.phase == .sleep, !canLockNow || (store.value(SleepSettings.self, for: .sleep)?.enabled ?? false) {
            next = OnboardingFlow.advance(next, .sleepDone)
        }
        // The uninstall lock is Premium's (P3-27): shown to a subscriber only. The others were offered Premium earlier in the run and find the switch in Profile.
        if next.phase == .uninstallLock, !canLockNow || !services.isSubscriber || UninstallLock.read(in: store) {
            next = OnboardingFlow.advance(next, .uninstallLockDone)
        }
        // Nothing to ask (reminders already on, or turned down in iOS Settings): the reminders are passed over unseen.
        if case .notifications = next.phase, !services.canAskForReminders {
            next = OnboardingFlow.advance(next, .notificationsDone)
        }
        return next
    }

    private func reportStep(afterAResume: Bool = false) {
        guard let step = state.step else { return }
        var props: [String: TelemetryProp?] = [
            "step": .number(Double(step.position)),
            "name": .string(step.rawValue),
            "replay": .bool(replay),
        ]
        if afterAResume { props["resumed"] = .bool(true) }
        telemetry.track(.onboardingStepViewed, props)
    }

    public func next() {
        // The Screen Time screen is left only with access, when it is required.
        if state.phase == .plan(.screenTimePermission), accessRequired {
            refreshStatus()
            guard authorization == .approved else { return }
        }
        sendAttribution()
        apply(.next)
    }

    public func back() {
        guard canGoBack else { return }
        // Back inside the questions step: its page before.
        if state.phase == .plan(.questions), let previous = QuestionPage(rawValue: questionPage.rawValue - 1) {
            questionPage = previous
            return
        }
        sendAttribution()
        var target = OnboardingFlow.advance(state, .back)
        // A question that is passed over unseen is passed by Back too.
        if target.phase == .plan(.projection), estimatedDailyMinutes == nil {
            target = OnboardingFlow.advance(target, .back)
        }
        guard target != state else { return }
        // Back into the questions step from after it: its last page.
        if target.phase == .plan(.questions) { questionPage = .occupation }
        state = target
        reportStep()
        saveProgress()
    }

    public var canGoBack: Bool {
        if state.phase == .plan(.questions), questionPage != .unfinished { return true }
        return OnboardingFlow.advance(state, .back) != state
    }

    /// The questions, the welcome included, can be left for the first task.
    public var canSkip: Bool {
        if case .plan = state.phase { return true }
        return false
    }

    public func skip() {
        guard let step = state.step, canSkip else { return }
        sendAttribution()
        telemetry.track(.onboardingSkipped, ["from": .string(step.rawValue), "replay": .bool(replay)])
        // P1-17's RevenueCat milestone, first value wins; a replay never touches it.
        if !replay { services.setMilestones(["tl_onboarding": "skipped"]) }
        apply(.skip)
    }

    /// The one answer that leaves the device: where the user heard of the app, once, on a first run, as the question is left.
    private func sendAttribution() {
        guard state.phase == .plan(.attribution), let attribution, !replay, !attributionSent else { return }
        attributionSent = true
        telemetry.setPersonProperties(["acquisition_channel": attribution.rawValue], once: true)
    }

    // MARK: The saved run

    private func saveProgress() {
        guard !replay else { return }
        guard let step = state.step else {
            OnboardingProgress.clear(in: store)
            return
        }
        OnboardingProgress.write(OnboardingProgress(mode: .firstRun, skippedPlan: state.skippedPlan, step: step, answers: answers), in: store)
    }

    private var answers: OnboardingAnswers {
        OnboardingAnswers(goals: goals, unfinished: unfinished, estimatedDailyMinutes: estimatedDailyMinutes, occupation: occupation, attribution: attribution, age: age)
    }

    /// An answer changed while the screen stayed: the saved run follows.
    private func answersChanged() {
        guard started, !replay else { return }
        saveProgress()
    }

    // MARK: Screen Time

    private func refreshStatus() {
        authorization = services.authorization
        selectionCount = services.selectionCount
    }

    /// Asks Apple for access, on the Screen Time screen or on the first task's. A grant on the Screen Time screen moves on by itself; a refusal stays to show why, and can be passed.
    public func requestAccess() async {
        guard !requesting else { return }
        requesting = true
        defer { requesting = false }
        let early = state.phase == .plan(.screenTimePermission)
        let result = await services.requestAccess()
        refreshStatus()
        if early {
            earlyAuthResult = result
            if result.outcome == .granted { apply(.next) }
        } else {
            apply(.authResult(result))
        }
    }

    /// The answer the first task's screen explains: its own, or the Screen Time screen's.
    public var authResult: ScreenTimeAuthResult? {
        if case .firstItem(let result) = state.phase { return result ?? earlyAuthResult }
        return earlyAuthResult
    }

    /// Whether this run cannot be finished without Screen Time access and chosen apps (P3-24, Ali 2026-12-21): a first run on a device that can block. A Mac cannot block, so it is let through; so is a device where Apple's answer says asking again cannot help (Screen Time restricted by a parent or a profile, or managed by another app), which would otherwise be stuck for good. A replay keeps its own way out.
    public var accessRequired: Bool {
        mode == .firstRun && !services.isMac && !accessOutOfReach && !accessDeclined
    }

    /// The user said no to Apple's prompt (or it failed): the run asks again and explains why, but no longer holds them, so nobody is stuck in the first run without a way out (App Review, 2026-12-22: reviewers who declined went back and forth between the last two screens).
    public var accessDeclined: Bool {
        guard let result = authResult, authorization != .approved else { return false }
        return result.outcome == .denied || result.outcome == .failed
    }

    /// Whether the privacy card explains a refusal: a first run on a device that can block.
    public var explainsPrivacy: Bool {
        mode == .firstRun && !services.isMac
    }

    /// Apple's last answer says asking again cannot help.
    public var accessOutOfReach: Bool {
        guard let result = authResult, result.outcome == .failed else { return false }
        return result.code == "restricted" || result.code == "conflict"
    }

    /// Whether the first task's screen may be left: without the requirement always, with it once access is granted and apps are chosen.
    public var setupComplete: Bool {
        !accessRequired || (authorization == .approved && selectionCount > 0)
    }

    /// Opens the app picker.
    public func chooseApps() async {
        let picker = OnboardingStep.appSelection
        telemetry.track(.onboardingStepViewed, [
            "step": .number(Double(picker.position)),
            "name": .string(picker.rawValue),
            "replay": .bool(replay),
        ])
        selectionCount = await services.chooseApps()
        refreshStatus()
    }

    /// A replay: the apps were confirmed.
    public func finishSetup() {
        refreshStatus()
        apply(.setupDone(authorization: authorization, selectionCount: selectionCount))
    }

    /// The Mac notice took the access request's place: `mac_notice_viewed` with `source` onboarding, once per session (shared with the Blocks tab's).
    public func macNoticeAppeared() {
        SessionOnce.shared.track(.macNoticeViewed, ["source": "onboarding"], with: telemetry)
    }

    // MARK: Premium

    /// On the paywall's screen: the cover goes up, and the flow goes on when it is gone.
    public func showPaywallIfNeeded() async {
        guard state.phase == .paywall, !paywallShowing else { return }
        paywallShowing = true
        await services.showPaywall()
        paywallShowing = false
        apply(.paywallDone)
    }

    /// The opening's restore link: the paywall's restore, through the same service (`restore_started`, then its own events).
    public func restorePurchases() async {
        guard !restoring else { return }
        restoring = true
        restoreNote = nil
        telemetry.track(.restoreStarted)
        let result = await services.restorePurchases()
        restoring = false
        switch result.outcome {
        case .restored: restoreNote = OnboardingText.Restore.restored
        case .nothingToRestore: restoreNote = OnboardingText.Restore.nothing
        case .failed: restoreNote = OnboardingText.Restore.failed
        }
    }

    // MARK: The first locking task

    public var itemReady: Bool {
        !itemTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !saving
    }

    /// Whether the first task can lock apps once saved: not on a Mac, with access granted and apps chosen.
    public var canLock: Bool {
        !services.isMac && authorization == .approved && selectionCount > 0
    }

    public func use(_ idea: FirstTaskIdea) {
        itemTitle = OnboardingText.FirstItem.idea(idea)
        itemDaily = idea.daily
        if let time = idea.time { itemTime = Self.time(from: time) }
        itemFromSuggestion = true
    }

    /// Typing makes it the user's own item again.
    public func titleEdited() {
        itemFromSuggestion = false
    }

    /// The first item, through the same rules and the one writer of its key, with the same `source` and `user_set` as before. The events the write causes are sent once, by the writer.
    public func saveItem() {
        guard itemReady else { return }
        // Required: nothing is saved until it can lock.
        if accessRequired {
            refreshStatus()
            guard setupComplete else { return }
        }
        saving = true
        saveFailed = false
        let daily = itemDaily
        let suggestion = itemFromSuggestion
        guard let plan = OnboardingFlow.planFirstItem(title: itemTitle, daily: daily, time: Self.text(from: itemTime)) else {
            saving = false
            saveFailed = true
            return
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await self.services.saveFirstItem(title: plan.title, daily: daily, time: plan.time, fromSuggestion: suggestion)
                self.saving = false
                self.firstItem = suggestion ? .suggestion : .typed
                self.firstItemKind = daily ? .daily : .task
                // Read again now: access may have been granted without this model hearing of it (a run that skipped the Screen Time screen).
                self.refreshStatus()
                self.lockUp = self.canLock
                self.apply(.firstItemDone(saved: true, lockUp: self.lockUp))
            } catch {
                // Nothing written, nothing sent.
                self.saving = false
                self.saveFailed = true
            }
        }
    }

    /// "Not now": no first task.
    public func skipItem() {
        guard !saving, !accessRequired else { return }
        apply(.firstItemDone(saved: false, lockUp: false))
    }

    // MARK: The lock check

    /// How long the lock's screen waits for the lock before giving up on the check: at once, then a little later.
    public static var lockCheckWaits: [TimeInterval] = [0, 0.8, 2]

    /// The lock's screen appeared: the lock is looked for, shortly, and the check is passed over without it.
    public func verifyLock() async {
        guard state.phase == .firstLockCheck else { return }
        for delay in Self.lockCheckWaits {
            if delay > 0 {
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled, state.phase == .firstLockCheck else { return }
            }
            if services.taskShieldUp {
                lockVerified = true
                return
            }
        }
        apply(.lockCheckDone)
    }

    /// The app went to the background while the lock was to be tried.
    public func leftToTryTheLock() {
        guard state.phase == .firstLockCheck else { return }
        leftToTry = true
    }

    /// And came back.
    public func returnedFromTheTry() {
        guard leftToTry, state.phase == .firstLockCheck, !returnedFromTry else { return }
        returnedFromTry = true
        Haptic.success()
    }

    /// "I tried it". With the lock seen up, the rating ask follows; then the reminders.
    public func finishTry() {
        guard state.phase == .firstLockCheck else { return }
        guard lockVerified else {
            apply(.lockCheckDone)
            return
        }
        if rating == nil {
            rating = OnboardingRatingModel(
                appName: services.appName,
                version: services.version,
                telemetry: telemetry,
                requestReview: { [services] in services.requestReview() },
                openURL: { [services] in services.open($0) },
                close: { [weak self] in self?.ratingEnded() }
            )
        }
    }

    private func ratingEnded() {
        rating = nil
        apply(.lockCheckDone)
    }

    // MARK: The sleep lock and the uninstall lock (P3-24)

    /// Whether the chosen apps can be locked now, read from the services.
    private var canLockNow: Bool {
        !services.isMac && services.authorization == .approved && services.selectionCount > 0
    }

    /// The sleep lock's night, as `HH:MM`, from the Sleep tab's defaults.
    public var sleepBedtime = SleepSettings().bedtime
    public var sleepWake = SleepSettings().wake

    /// A night of at least a minute: the same bedtime and wake-up is none.
    public var sleepNightValid: Bool { SleepRules.minutes(bedtime: sleepBedtime, wake: sleepWake) > 0 }

    /// The write of the sleep lock or the uninstall lock was refused; the screen says so and stays.
    public private(set) var settingFailed = false

    /// Turns the sleep lock on through the Sleep tab's own rules (its block in `tl_schedules`, then `tl_sleep`), with `sleep_lock_changed` (`source: onboarding`), and moves on.
    public func turnOnSleepLock(label: String) {
        guard state.phase == .sleep, sleepNightValid else { return }
        let old = store.value(SleepSettings.self, for: .sleep) ?? SleepSettings()
        var new = old
        new.enabled = true
        new.bedtime = sleepBedtime
        new.wake = sleepWake
        do {
            telemetry.track(try SleepRules.apply(new, in: store, newId: UUID().uuidString.lowercased(), label: label))
            if let change = SleepRules.event(from: old, to: new, source: "onboarding") { telemetry.track(change.0, change.1) }
        } catch {
            settingFailed = true
            SaveRefusal.report(error, to: telemetry)
            return
        }
        settingFailed = false
        apply(.sleepDone)
    }

    public func sleepLater() {
        guard state.phase == .sleep else { return }
        settingFailed = false
        apply(.sleepDone)
    }

    /// Turns "Prevent uninstall while blocking" on, with `uninstall_lock_changed`, and moves on. The step is shown to a subscriber only.
    public func turnOnUninstallLock() {
        guard state.phase == .uninstallLock else { return }
        do {
            telemetry.track(try UninstallLock.set(true, in: store))
        } catch {
            settingFailed = true
            SaveRefusal.report(error, to: telemetry)
            return
        }
        settingFailed = false
        apply(.uninstallLockDone)
    }

    public func uninstallLockLater() {
        guard state.phase == .uninstallLock else { return }
        settingFailed = false
        apply(.uninstallLockDone)
    }

    // MARK: The reminders

    /// Turn the reminders on: the app's one scheduler turns them on, asks iOS and sends `notification_permission_result` (`source: onboarding`). The screen ends whatever iOS answers.
    public func turnOnReminders() async {
        guard !askingReminders else { return }
        askingReminders = true
        await services.turnOnReminders()
        askingReminders = false
        apply(.notificationsDone)
    }

    public func remindersLater() {
        guard !askingReminders else { return }
        apply(.notificationsDone)
    }

    // MARK: The light in the lock

    /// How far the run has let light into the lock, 0 to 1: the screens behind it, and the answers of the questions, so that each one reaches the keyhole.
    public var light: Double {
        guard let step = state.step else { return 1 }
        let order = OnboardingStep.runOrder
        let screens = Double(order.firstIndex(of: step) ?? 0) / Double(order.count - 1)
        return min(1, 0.8 * screens + 0.2 * answersGiven)
    }

    /// The answers of the questions that are given: a goal, the tasks left unfinished, the estimate, the occupation, and where the user heard of the app.
    public var answersGiven: Double {
        var given = 0.0
        if !goals.isEmpty { given += 1 }
        if unfinished != nil { given += 1 }
        if estimateAnswered { given += 1 }
        if !occupation.isEmpty { given += 1 }
        if attribution != nil { given += 1 }
        return given / 5
    }

    /// The demo on "How locking works" checks its task off, and the room takes light; the demo starts over, and the light goes.
    public func lightTheRoom(_ lit: Bool) {
        roomLit = lit
    }

    // MARK: The end

    private func finish() {
        guard !finished, case .done(let tryNow) = state.phase else { return }
        finished = true
        OnboardingProgress.clear(in: store)
        // A replay ends with no event, no milestone and no flag.
        guard !replay else {
            services.close()
            return
        }
        // P1-17's milestones, into `tl_rc_attributes` (first value wins): a run that used Skip stays `skipped`.
        services.setMilestones(["tl_onboarding": state.skippedPlan ? "skipped" : "completed", "tl_first_item": firstItem.rawValue, "tl_try_now": tryNow.rawValue])
        services.finish(.init(firstItem: firstItem.rawValue, firstItemKind: firstItemKind?.rawValue, tryNow: tryNow.rawValue))
    }

    // MARK: Times

    nonisolated public static func time(from text: String) -> Date {
        let parts = text.split(separator: ":").compactMap { Int($0) }
        var components = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        components.hour = parts.first ?? 9
        components.minute = parts.count > 1 ? parts[1] : 0
        return Calendar.current.date(from: components) ?? Date()
    }

    nonisolated public static func text(from date: Date) -> String {
        let components = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", components.hour ?? 9, components.minute ?? 0)
    }
}
