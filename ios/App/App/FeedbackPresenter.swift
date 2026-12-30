import SwiftUI
import TaskLockKit
import UIKit
import UserNotifications

@MainActor
final class FeedbackPresenter {
    static let shared = FeedbackPresenter()

    private static let firstCheckDelay = Duration.seconds(3)
    private static let checkInterval = Duration.seconds(60)

    private var messaging: PostHogMessaging?
    private var pushToken: String?
    private var loop: Task<Void, Never>?
    private weak var host: UIViewController?
    private var sheetDelegate: SheetDismissDelegate?

    private init() {}

    func configure(apiKey: String, host: String) {
        guard messaging == nil, !apiKey.isEmpty, let appId = Bundle.main.bundleIdentifier else { return }
        messaging = PostHogMessaging(
            config: PostHogMessaging.Config(apiKey: apiKey, host: host, appId: appId),
            defaults: .standard,
            transport: MessagingURLTransport(),
            personId: { Telemetry.shared.postHogPersonId }
        )
    }

    func received(pushToken data: Data) {
        pushToken = PostHogMessaging.hexToken(data)
    }

    func start() {
        guard loop == nil else { return }
        loop = Task { [weak self] in
            try? await Task.sleep(for: Self.firstCheckDelay)
            while !Task.isCancelled {
                await self?.check()
                try? await Task.sleep(for: Self.checkInterval)
            }
        }
    }

    func stop() {
        loop?.cancel()
        loop = nil
    }

    private func check() async {
        guard let messaging else { return }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        let allowed = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
        await messaging.syncPush(token: pushToken, allowed: allowed)
        guard canPresent, let prompt = await messaging.nextPrompt(), canPresent, !Task.isCancelled else { return }
        present(prompt, messaging: messaging)
    }

    private var canPresent: Bool {
        guard let shell = NativeRouter.shell else { return false }
        return UIApplication.shared.applicationState == .active
            && shell.presentedViewController == nil
            && !NativeRouter.isPresented
            && !NativeOnboardingPresenter.isPresented
            && !StarterPresenter.isPresented
            && FirstRunFlags.read(.onboarded, in: .shared) == true
    }

    private func present(_ prompt: FeedbackPrompt, messaging: PostHogMessaging) {
        let model = FeedbackPromptModel(
            prompt: prompt,
            appName: AppBrand.displayName,
            version: AppVersion.current,
            openURL: { UIApplication.shared.open($0) },
            close: { [weak self] in self?.close() }
        )
        let host = UIHostingController(rootView: FeedbackPromptSheet(model: model))
        host.modalPresentationStyle = .pageSheet
        if let sheet = host.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
            sheet.preferredCornerRadius = 24
        }
        self.host = host
        let delegate = SheetDismissDelegate { [weak self] in
            MainActor.assumeIsolated { self?.gone() }
        }
        sheetDelegate = delegate
        ReviewPrompter.shared.setQuestionOpen(true)
        NativeRouter.present(host, from: NativeRouter.shell) { [weak self] shown in
            guard shown else {
                self?.gone()
                return
            }
            host.presentationController?.delegate = delegate
            messaging.markSeen(prompt.id)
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
