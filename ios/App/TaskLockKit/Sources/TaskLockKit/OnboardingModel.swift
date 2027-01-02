import Foundation
import Observation

@MainActor
public protocol OnboardingServices: AnyObject {
    var appName: String { get }
    var version: String { get }
    var isMac: Bool { get }
    var authorization: ScreenTimeAuthorization { get }
    var selectionCount: Int { get }
    var taskShieldUp: Bool { get }
    var paywallApplies: Bool { get }
    var isSubscriber: Bool { get }
    var canAskForReminders: Bool { get }
    var canOfferCalendarLock: Bool { get }
    var calendarEvents: [CalendarLockEvent] { get }

    func requestAccess() async -> ScreenTimeAuthResult
    func chooseApps() async -> Int
    func showPaywall() async
    func restorePurchases() async -> PurchaseRules.RestoreResult
    func turnOnReminders() async
    func turnOnCalendarLock() async -> Bool
    func saveFirstItem(title: String, daily: Bool, time: String, fromSuggestion: Bool) async throws
    func setMilestones(_ attributes: [String: String])
    func askToTrack()
    func finish(_ result: FirstRunCompletion.Result)
    func close()
    @discardableResult func requestReview() -> Bool
    func open(_ url: URL)
}

@MainActor
@Observable
public final class OnboardingRatingModel {
    public private(set) var step: OnboardingRatingStep = .enjoying
    public var feedback = ""
    @ObservationIgnored private var answered = false
    @ObservationIgnored private var outcomeSent = false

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

    public var canSend: Bool {
        !feedback.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func answer(_ answer: OnboardingRatingAnswer) {
        guard step == .enjoying else { return close() }
        if !answered {
            answered = true
            telemetry.track(.onboardingRatingAnswered, ["answer": .string(answer.rawValue)])
        }
        if let next = OnboardingRatingRules.step(after: answer) { step = next } else { close() }
    }

    public func rate() {
        guard step == .appStore, !outcomeSent else { return }
        send(requestReview() ? .rated : .requestFailed)
        close()
    }

    private func send(_ outcome: OnboardingRatingOutcome) {
        guard step == .appStore, !outcomeSent else { return }
        outcomeSent = true
        telemetry.track(.onboardingRatingOutcome, ["outcome": .string(outcome.rawValue)])
    }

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

    public func skip() {
        leave(.notNow)
    }

    public func disappeared() {
        leave(.closed)
    }

    private func leave(_ outcome: OnboardingRatingOutcome) {
        guard step != .enjoying else { return answer(.notNow) }
        send(outcome)
        close()
    }
}

@MainActor
@Observable
public final class OnboardingModel {
    public let mode: OnboardingMode
    public private(set) var state: OnboardingState

    public private(set) var goals: [OnboardingGoal] = []
    public var unfinished: OnboardingUnfinished?
    public var estimateMinutes = OnboardingModel.defaultEstimate
    public var estimateUnknown = false
    public var occupation = ""
    public var attribution: OnboardingAttribution?
    public var age: OnboardingAge?

    public enum QuestionPage: Int, CaseIterable, Sendable {
        case unfinished
        case screenTime
        case age
        case occupation
    }

    public private(set) var questionPage: QuestionPage = .unfinished

    public private(set) var authorization: ScreenTimeAuthorization = .notDetermined
    public private(set) var selectionCount = 0
    public private(set) var requesting = false
    public private(set) var earlyAuthResult: ScreenTimeAuthResult?
    public private(set) var accessUnanswered = false

    public var itemTitle = ""
    public var itemDaily = false
    public var itemTime: Date
    public private(set) var itemFromSuggestion = false
    public private(set) var saving = false
    public private(set) var saveFailed = false

    public private(set) var estimateAnswered = false
    public private(set) var closingFrom: OnboardingState.Phase?
    public private(set) var movesBack = false
    public private(set) var lockVerified = false
    public private(set) var leftToTry = false
    public private(set) var returnedFromTry = false
    public private(set) var rating: OnboardingRatingModel?

    public private(set) var restoring = false
    public private(set) var restoreNote: String?
    public private(set) var askingReminders = false
    public private(set) var connectingCalendar = false
    public private(set) var calendarConnected = false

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
    @ObservationIgnored private var accessRequest = 0
    @ObservationIgnored private var choosing = false

    public static let defaultEstimate = 180.0
    public static let titleLimit = OnboardingFlow.firstItemTitleLimit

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
            estimateAnswered = saved.step.position > OnboardingStep.questions.position
            occupation = saved.answers.occupation
            age = saved.answers.age
            attribution = saved.answers.attribution
            if let item = saved.item, let source = FirstRunRecord.FirstItem(rawValue: item.source) {
                firstItem = source
                firstItemKind = FirstRunRecord.ItemKind(rawValue: item.kind)
                itemTitle = item.title
                lockVerified = item.locked
            }
            resumed = true
        } else {
            state = OnboardingFlow.start(mode)
        }
    }

    public var replay: Bool { mode == .replay }

    public var appName: String { services.appName }

    public var isMac: Bool { services.isMac }

    public var estimatedDailyMinutes: Double? { estimateUnknown ? nil : estimateMinutes }

    public var lifeProjection: LifeProjection? {
        OnboardingFlow.lifeProjection(dailyMinutes: estimatedDailyMinutes, age: age)
    }

    public var firstTaskIdeas: [FirstTaskIdea] {
        OnboardingFlow.firstTaskIdeas(goal: goals.first, unfinished: unfinished, occupation: occupation)
    }

    public func toggleGoal(_ goal: OnboardingGoal) {
        if let index = goals.firstIndex(of: goal) {
            goals.remove(at: index)
        } else {
            goals.append(goal)
        }
        answersChanged()
    }

    public func setEstimate(_ minutes: Double) {
        estimateMinutes = minutes
        estimateUnknown = false
        estimateAnswered = true
    }

    public func chooseUnfinished(_ answer: OnboardingUnfinished) {
        unfinished = answer
        answersChanged()
    }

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

    public var screenTimeRange: OnboardingScreenTime? {
        estimateAnswered && !estimateUnknown ? OnboardingScreenTime.range(of: estimateMinutes) : nil
    }

    public var occupationAnswer: OnboardingOccupation? { OnboardingOccupation(rawValue: occupation) }

    public func nextQuestion() {
        guard state.phase == .plan(.questions) else { return }
        if let following = QuestionPage(rawValue: questionPage.rawValue + 1) {
            movesBack = false
            questionPage = following
        } else {
            next()
        }
    }

    public func answerChanged() {
        answersChanged()
    }

    public func appear() {
        guard !started else { return }
        started = true
        refreshStatus()
        if resumed { state = settle(state) }
        if !replay { telemetry.track(.onboardingStarted) }
        reportStep(afterAResume: resumed)
        resumed = false
    }

    @_optimize(none)
    private func apply(_ action: OnboardingAction) {
        let before = state
        var next = OnboardingFlow.advance(state, action)
        guard next != before else { return }
        next = settle(next)
        if case .done = next.phase { closingFrom = before.phase }
        movesBack = false
        state = next
        if next.phase == .plan(.questions), before.phase != .plan(.questions) { questionPage = .unfinished }
        if next.step != before.step { reportStep() }
        saveProgress()
        if case .done = next.phase { finish() }
    }

    private func settle(_ input: OnboardingState) -> OnboardingState {
        var next = input
        if next.skippedPlan, next.phase == .plan(.screenTimePermission), services.isMac || services.authorization == .approved {
            next = OnboardingFlow.advance(next, .next)
        }
        if case .paywall = next.phase, !services.paywallApplies || refusedAccess {
            next = OnboardingFlow.advance(next, .paywallDone)
        }
        if next.phase == .plan(.projection), estimatedDailyMinutes == nil {
            next = OnboardingFlow.advance(next, .next)
        }
        if next.phase == .sleep, !canLockNow || (store.value(SleepSettings.self, for: .sleep)?.enabled ?? false) {
            next = OnboardingFlow.advance(next, .sleepDone)
        }
        if next.phase == .calendar, !canLockNow || calendarGoal == nil || !services.canOfferCalendarLock {
            next = OnboardingFlow.advance(next, .calendarDone)
        }
        if next.phase == .uninstallLock, !canLockNow || !services.isSubscriber || UninstallLock.read(in: store) {
            next = OnboardingFlow.advance(next, .uninstallLockDone)
        }
        if case .notifications = next.phase, !services.canAskForReminders {
            next = OnboardingFlow.advance(next, .notificationsDone)
        }
        return next
    }

    private var refusedAccess: Bool {
        !services.isMac && services.authorization != .approved && earlyAuthResult?.outcome == .denied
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
        if state.phase == .plan(.screenTimePermission), accessRequired {
            refreshStatus()
            guard authorization == .approved else { return }
        }
        let asksToTrack = state.phase == .plan(.attribution) && !replay
        sendAttribution()
        apply(.next)
        if asksToTrack { services.askToTrack() }
    }

    public func back() {
        guard canGoBack else { return }
        movesBack = true
        if state.phase == .plan(.questions), let previous = QuestionPage(rawValue: questionPage.rawValue - 1) {
            questionPage = previous
            return
        }
        sendAttribution()
        var target = OnboardingFlow.advance(state, .back)
        if target.phase == .plan(.projection), estimatedDailyMinutes == nil {
            target = OnboardingFlow.advance(target, .back)
        }
        guard target != state else { return }
        if target.phase == .plan(.questions) { questionPage = .occupation }
        state = target
        reportStep()
        saveProgress()
    }

    public var shownPhase: OnboardingState.Phase {
        if case .done = state.phase, let closingFrom { return closingFrom }
        return state.phase
    }

    public var shownStep: OnboardingStep? {
        OnboardingState(mode: state.mode, skippedPlan: state.skippedPlan, phase: shownPhase).step
    }

    public var canGoBack: Bool {
        if state.phase == .plan(.questions), questionPage != .unfinished { return true }
        return OnboardingFlow.advance(state, .back) != state
    }

    public var canLeave: Bool { replay || canSkip }

    public var canSkip: Bool {
        guard case .plan(let step) = state.phase else { return false }
        return step != .howItWorks && (replay || step != .screenTimePermission)
    }

    public func skip() {
        guard let step = state.step, canSkip else { return }
        sendAttribution()
        telemetry.track(.onboardingSkipped, ["from": .string(step.rawValue), "replay": .bool(replay)])
        if !replay { services.setMilestones(["tl_onboarding": "skipped"]) }
        apply(.skip)
    }

    public func leaveReplay() {
        guard replay, !finished, let step = state.step else { return }
        finished = true
        telemetry.track(.onboardingSkipped, ["from": .string(step.rawValue), "replay": .bool(true)])
        services.close()
    }

    private func sendAttribution() {
        guard state.phase == .plan(.attribution), let attribution, !replay, !attributionSent else { return }
        attributionSent = true
        telemetry.setPersonProperties(["acquisition_channel": attribution.rawValue], once: true)
        services.setMilestones(["tl_acquisition_channel": attribution.rawValue])
    }

    private func saveProgress() {
        guard !replay else { return }
        guard let step = state.step else {
            OnboardingProgress.clear(in: store)
            return
        }
        OnboardingProgress.write(OnboardingProgress(mode: .firstRun, skippedPlan: state.skippedPlan, step: step, answers: answers, item: savedItem), in: store)
    }

    private var savedItem: OnboardingProgress.Item? {
        guard firstItem != .none, let firstItemKind else { return nil }
        return OnboardingProgress.Item(source: firstItem.rawValue, kind: firstItemKind.rawValue, title: itemTitle, locked: lockVerified)
    }

    private var answers: OnboardingAnswers {
        OnboardingAnswers(goals: goals, unfinished: unfinished, estimatedDailyMinutes: estimatedDailyMinutes, occupation: occupation, attribution: attribution, age: age)
    }

    private func answersChanged() {
        guard started, !replay else { return }
        saveProgress()
    }

    private func refreshStatus() {
        authorization = services.authorization
        selectionCount = services.selectionCount
        if authorization == .approved { accessUnanswered = false }
    }

    public func becameActive() {
        guard started, state.step != nil else { return }
        refreshStatus()
    }

    public static var accessAnswerLimit: TimeInterval = 45

    public func requestAccess() async {
        guard !requesting else { return }
        accessRequest += 1
        let request = accessRequest
        let askedAt = state.step
        requesting = true
        accessUnanswered = false
        let limit = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(Self.accessAnswerLimit))
            guard !Task.isCancelled else { return }
            self?.stopWaiting(for: request)
        }
        let result = await services.requestAccess()
        limit.cancel()
        accessAnswered(result, request: request, askedAt: askedAt)
    }

    private func stopWaiting(for request: Int) {
        guard requesting, request == accessRequest else { return }
        requesting = false
        accessUnanswered = true
    }

    private func accessAnswered(_ result: ScreenTimeAuthResult, request: Int, askedAt: OnboardingStep?) {
        refreshStatus()
        let newest = request == accessRequest
        guard newest || result.outcome == .granted else { return }
        accessRequest += newest ? 0 : 1
        requesting = false
        accessUnanswered = false
        let onItsScreen = state.step == askedAt
        if onItsScreen, case .firstItem = state.phase {
            apply(.authResult(result))
            return
        }
        earlyAuthResult = result
        if onItsScreen, state.phase == .plan(.screenTimePermission), result.outcome == .granted { apply(.next) }
    }

    public var authResult: ScreenTimeAuthResult? {
        if case .firstItem(let result) = state.phase { return result ?? earlyAuthResult }
        return earlyAuthResult
    }

    public var accessRequired: Bool {
        mode == .firstRun && !services.isMac && !accessOutOfReach && !accessDeclined && !accessUnanswered
    }

    public var accessDeclined: Bool {
        guard let result = authResult, authorization != .approved else { return false }
        return result.outcome == .denied || result.outcome == .failed
    }

    public var explainsPrivacy: Bool {
        mode == .firstRun && !services.isMac
    }

    public var accessOutOfReach: Bool {
        guard let result = authResult, authorization != .approved, result.outcome == .failed else { return false }
        return result.code == "restricted" || result.code == "conflict"
    }

    public var setupComplete: Bool {
        !accessRequired || (authorization == .approved && selectionCount > 0)
    }

    public var refusedResult: ScreenTimeAuthResult? {
        authorization == .approved ? nil : authResult
    }

    public func chooseApps() async {
        guard !choosing else { return }
        choosing = true
        defer { choosing = false }
        let picker = OnboardingStep.appSelection
        telemetry.track(.onboardingStepViewed, [
            "step": .number(Double(picker.position)),
            "name": .string(picker.rawValue),
            "replay": .bool(replay),
        ])
        selectionCount = await services.chooseApps()
        refreshStatus()
    }

    public func finishSetup() {
        refreshStatus()
        apply(.setupDone(authorization: authorization, selectionCount: selectionCount))
    }

    public func macNoticeAppeared() {
        SessionOnce.shared.track(.macNoticeViewed, ["source": "onboarding"], with: telemetry)
    }

    public func showPaywallIfNeeded() async {
        guard state.phase == .paywall, !paywallShowing else { return }
        paywallShowing = true
        await services.showPaywall()
        paywallShowing = false
        apply(.paywallDone)
    }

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

    public var itemReady: Bool {
        !itemTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !saving
    }

    public var canLock: Bool {
        !services.isMac && authorization == .approved && selectionCount > 0
    }

    public func use(_ idea: FirstTaskIdea) {
        itemTitle = OnboardingText.FirstItem.idea(idea)
        itemDaily = idea.daily
        if let time = idea.time { itemTime = Self.time(from: time) }
        itemFromSuggestion = true
    }

    public func titleEdited() {
        itemFromSuggestion = false
    }

    public func saveItem() {
        guard itemReady else { return }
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
                self.refreshStatus()
                self.lockUp = self.canLock
                self.apply(.firstItemDone(saved: true, lockUp: self.lockUp))
            } catch {
                self.saving = false
                self.saveFailed = true
            }
        }
    }

    public func skipItem() {
        guard !saving, !accessRequired else { return }
        apply(.firstItemDone(saved: false, lockUp: false))
    }

    public static var lockCheckWaits: [TimeInterval] = [0, 0.8, 2]

    public func verifyLock() async {
        guard state.phase == .firstLockCheck else { return }
        for delay in Self.lockCheckWaits {
            if delay > 0 {
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled, state.phase == .firstLockCheck else { return }
            }
            if services.taskShieldUp {
                lockVerified = true
                saveProgress()
                return
            }
        }
        apply(.lockCheckDone)
    }

    public func leftToTryTheLock() {
        guard state.phase == .firstLockCheck else { return }
        leftToTry = true
    }

    public func returnedFromTheTry() {
        guard leftToTry, state.phase == .firstLockCheck, !returnedFromTry else { return }
        returnedFromTry = true
        Haptic.success()
    }

    public enum Closing: Equatable, Sendable {
        case locked(title: String)
        case listed(title: String)
        case noItem
        case needsSetup(chooseApps: Bool)
    }

    public var closing: Closing {
        if !services.isMac, !canLockNow { return .needsSetup(chooseApps: services.authorization == .approved) }
        let title = itemTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard firstItem != .none, !title.isEmpty else { return .noItem }
        return lockVerified ? .locked(title: title) : .listed(title: title)
    }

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

    private var canLockNow: Bool {
        !services.isMac && services.authorization == .approved && services.selectionCount > 0
    }

    public var sleepBedtime = SleepSettings().bedtime
    public var sleepWake = SleepSettings().wake

    public var sleepNightValid: Bool { SleepRules.minutes(bedtime: sleepBedtime, wake: sleepWake) > 0 }

    public private(set) var settingFailed = false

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

    public var calendarGoal: OnboardingGoal? { OnboardingFlow.calendarGoal(goals: goals, occupation: occupation) }

    public var calendarEvents: [CalendarLockEvent] { services.calendarEvents }

    public func connectCalendar() async {
        guard state.phase == .calendar, !connectingCalendar, !calendarConnected else { return }
        connectingCalendar = true
        let on = await services.turnOnCalendarLock()
        connectingCalendar = false
        if on { calendarConnected = true } else { apply(.calendarDone) }
    }

    public func calendarStepDone() {
        guard state.phase == .calendar, !connectingCalendar else { return }
        apply(.calendarDone)
    }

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

    public func turnOnReminders() async {
        guard !askingReminders else { return }
        askingReminders = true
        await services.turnOnReminders()
        askingReminders = false
        apply(.notificationsDone)
    }

    public func remindersLater() {
        guard !askingReminders else { return }
        ReminderOffer.close(in: store)
        apply(.notificationsDone)
    }

    public var light: Double {
        guard let step = state.step else { return 1 }
        let order = OnboardingStep.runOrder
        let screens = Double(order.firstIndex(of: step) ?? 0) / Double(order.count - 1)
        return min(1, 0.8 * screens + 0.2 * answersGiven)
    }

    public var answersGiven: Double {
        var given = 0.0
        if !goals.isEmpty { given += 1 }
        if unfinished != nil { given += 1 }
        if estimateAnswered { given += 1 }
        if !occupation.isEmpty { given += 1 }
        if attribution != nil { given += 1 }
        return given / 5
    }

    private func finish() {
        guard !finished, case .done(let tryNow) = state.phase else { return }
        finished = true
        OnboardingProgress.clear(in: store)
        guard !replay else {
            services.close()
            return
        }
        services.setMilestones(["tl_onboarding": state.skippedPlan ? "skipped" : "completed", "tl_first_item": firstItem.rawValue, "tl_try_now": tryNow.rawValue])
        services.finish(.init(firstItem: firstItem.rawValue, firstItemKind: firstItemKind?.rawValue, tryNow: tryNow.rawValue))
    }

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
