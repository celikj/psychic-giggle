import SwiftUI
import TaskLockKit
import UIKit
import UIKit.UIGestureRecognizerSubclass
import UserNotifications

@MainActor
final class FeedbackPresenter {
    static let shared = FeedbackPresenter()

    private static let firstCheckDelay = Duration.seconds(3)
    private static let momentInterval = Duration.seconds(1)

    var isBusy: @MainActor () -> Bool = { false }

    private var messaging: PostHogMessaging?
    private var question: FeedbackQuestion?
    private var pushToken: String?
    private var pushChecked = false
    private var invited = false
    private var opening: Task<Void, Never>?
    private var touches: TouchWatch?
    private weak var host: UIViewController?
    private var sheetDelegate: SheetDismissDelegate?

    private init() {}

    func configure(apiKey: String, host: String) {
        guard messaging == nil, !apiKey.isEmpty, let appId = Bundle.main.bundleIdentifier else { return }
        let messaging = PostHogMessaging(
            config: PostHogMessaging.Config(apiKey: apiKey, host: host, appId: appId),
            defaults: .standard,
            transport: MessagingURLTransport(),
            personId: { Telemetry.shared.postHogPersonId }
        )
        self.messaging = messaging
        question = FeedbackQuestion(messaging: messaging)
    }

    func received(pushToken data: Data) {
        pushToken = PostHogMessaging.hexToken(data)
        guard pushChecked else { return }
        Task { await syncPush() }
    }

    func notificationTapped() {
        invited = true
        guard opening != nil, question?.waiting == nil else { return }
        opening?.cancel()
        opening = nil
        start()
    }

    func start() {
        guard opening == nil else { return }
        opening = Task { [weak self] in
            try? await Task.sleep(for: Self.firstCheckDelay)
            guard !Task.isCancelled else { return }
            await self?.syncPush()
            await self?.askAndShow()
        }
    }

    func stop() {
        opening?.cancel()
        opening = nil
        pushChecked = false
        invited = false
        forgetTouches()
    }

    private func syncPush() async {
        guard let messaging else { return }
        pushChecked = true
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        let allowed = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
        await messaging.syncPush(token: pushToken, allowed: allowed)
    }

    private func askAndShow() async {
        guard let question, !Task.isCancelled else { return }
        question.appOpened()
        await question.askOnce()
        while !Task.isCancelled, let prompt = question.waiting {
            watchTouches()
            if prompt.canShow(giftUntil: giftUntil), isRightMoment(touches: touches, invited: invited) { present(prompt, question: question) }
            try? await Task.sleep(for: Self.momentInterval)
        }
        if !Task.isCancelled { forgetTouches() }
    }

    var isQuiet: Bool {
        guard let shell = NativeRouter.shell, UIApplication.shared.applicationState == .active else { return false }
        return !AccessGate.shared.closed && !isCovered(shell) && !shell.view.holdsTextFocus && !isLocked && !ReviewPrompter.shared.askedRecently
    }

    private func isCovered(_ shell: UIViewController) -> Bool {
        shell.presentedViewController != nil
            || NativeRouter.isPresented
            || NativeOnboardingPresenter.isPresented
            || StarterPresenter.isPresented
            || ReviewPrompter.shared.isAsking
            || isBusy()
    }

    func isRightMoment(touches: TouchWatch?, invited: Bool) -> Bool {
        guard let shell = NativeRouter.shell, let touches, UIApplication.shared.applicationState == .active else { return false }
        return FeedbackMoment.isRight(FeedbackMoment.Signals(
            firstRunDone: FirstRunFlags.read(.onboarded, in: .shared) == true,
            covered: isCovered(shell),
            editing: shell.view.holdsTextFocus,
            touching: touches.isTouching,
            secondsSinceTouch: touches.secondsSinceTouch,
            locked: isLocked,
            askedRecently: ReviewPrompter.shared.askedRecently,
            invited: invited
        ))
    }

    private var isLocked: Bool {
        let now = Date()
        let store = PersistedStore.shared
        return ShieldCoordinator.anyShieldUp()
            || BlockerRules.isFocusActive(store.value(FocusSession.self, for: .focus), now: now)
            || BlockerRules.emergencyActive(store.value(EmergencyPass.self, for: .emergencyPass), nowMs: now.timeIntervalSince1970 * 1000)
    }

    private var giftUntil: Date? {
        guard PurchaseService.shared.isPremium, case let .gift(until, _) = PurchaseService.shared.premiumSource else { return nil }
        return until
    }

    private func watchTouches() {
        guard touches == nil, let window = NativeRouter.shell?.view.window else { return }
        let watch = TouchWatch(target: nil, action: nil)
        window.addGestureRecognizer(watch)
        touches = watch
    }

    private func forgetTouches() {
        if let touches { touches.view?.removeGestureRecognizer(touches) }
        touches = nil
    }

    private func present(_ prompt: FeedbackPrompt, question: FeedbackQuestion) {
        let model = FeedbackPromptModel(
            prompt: prompt,
            giftUntil: giftUntil,
            appName: AppBrand.displayName,
            version: AppVersion.current,
            openURL: { await UIApplication.shared.open($0) },
            copyText: { UIPasteboard.general.string = $0 },
            close: { [weak self] in self?.close() }
        )
        let host = FeedbackPromptHost(model: model, wear: ReviewPrompter.shared.wear())
        self.host = host
        let delegate = SheetDismissDelegate { [weak self] in
            MainActor.assumeIsolated { self?.gone() }
        }
        sheetDelegate = delegate
        NativeRouter.present(host, from: NativeRouter.shell) { [weak self] shown in
            guard shown else {
                self?.gone()
                return
            }
            host.presentationController?.delegate = delegate
            ReviewPrompter.shared.setQuestionOpen(true)
            question.shown()
            model.shown()
        }
    }

    private func close() {
        let going = host
        gone()
        going?.dismiss(animated: true)
    }

    private func gone() {
        if let host { NativeRouter.didDismiss(host) }
        host = nil
        sheetDelegate = nil
        ReviewPrompter.shared.setQuestionOpen(false)
    }
}

final class TouchWatch: UIGestureRecognizer {
    private var fingers = 0
    private var lastTouch = ProcessInfo.processInfo.systemUptime

    var isTouching: Bool { fingers > 0 }
    var secondsSinceTouch: TimeInterval { ProcessInfo.processInfo.systemUptime - lastTouch }

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        cancelsTouchesInView = false
        delaysTouchesEnded = false
        NotificationCenter.default.addObserver(self, selector: #selector(focusMoved), name: UIAccessibility.elementFocusedNotification, object: nil)
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        fingers += touches.count
        note()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        note()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        lifted(touches.count)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        lifted(touches.count)
    }

    override func reset() {
        super.reset()
        fingers = 0
    }

    private func lifted(_ count: Int) {
        fingers = max(0, fingers - count)
        note()
        if fingers == 0 { state = .failed }
    }

    private func note() {
        lastTouch = ProcessInfo.processInfo.systemUptime
    }

    @objc private func focusMoved() {
        note()
    }
}

private extension UIView {
    var holdsTextFocus: Bool {
        (isFirstResponder && self is UITextInput) || subviews.contains { $0.holdsTextFocus }
    }
}
