@testable import TaskLockKit
import AppTrackingTransparency
import SwiftUI
import UIKit

private let env = ProcessInfo.processInfo.environment

@main
final class HostApp: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        UserDefaults.standard.removePersistentDomain(forName: Bundle.main.bundleIdentifier!)
        let store = PersistedStore.shared
        let day = env["INSTALL"] == "old" ? "2026-11-01" : TelemetryBuckets.localDay(Date())
        try? store.setText(StoredJSON.encode(day), forKey: StoredKey.installDate.rawKey, origin: .native)
        if let step = env["STEP"].flatMap(OnboardingStep.init(rawValue:)) {
            OnboardingProgress.write(OnboardingProgress(mode: .firstRun, skippedPlan: env["SKIPPED"] == "1", step: step, answers: OnboardingAnswers()), in: store)
        }
        if env["GROUP"] == "hard" {
            try? store.setText(StoredJSON.encode(AccessRecord(group: .hard)), forKey: StoredKey.paywallGroup.rawKey, origin: .native)
        }
        _ = AccessGate.shared
        let window = UIWindow(frame: UIScreen.main.bounds)
        let root = Root()
        NativeRouter.shell = root
        window.rootViewController = root
        window.makeKeyAndVisible()
        self.window = window
        if env["KEY"] != "none" { AdAttribution.shared.start(sdkKey: "ABCDEFGH12345678ABCDEFGH12345678") }
        return true
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        AdAttribution.shared.appBecameActive()
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        AdAttribution.shared.appEnteredBackground()
    }
}

@MainActor
enum Fake {
    static var premium = false
}

extension AccessGate {
    static let shared = AccessGate(
        facts: {
            AccessRules.Facts(configured: true, premium: Fake.premium, confirmed: true, plansReady: true, setUp: FirstRunFlags.read(.onboarded, in: .shared) == true)
        },
        origin: { .unknown }
    )
}

@MainActor
enum NativeRouter {
    static weak var shell: UIViewController?
    static var isPresented = false
}

@MainActor
enum NativeOnboardingPresenter {
    static var isPresented = false
}

@MainActor
enum StarterPresenter {
    static var isPresented = false
}

@MainActor
final class ReviewPrompter {
    static let shared = ReviewPrompter()
    private var open = false
    var isAsking: Bool { open }
    var askedRecently: Bool { true }
    func setQuestionOpen(_ open: Bool) { self.open = open }
}

final class Cover: UIViewController {
    private let name: String
    private let onPress: () -> Void

    init(_ name: String, onPress: @escaping () -> Void) {
        self.name = name
        self.onPress = onPress
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .darkGray
        let button = UIButton(type: .system, primaryAction: UIAction(title: name) { [weak self] _ in self?.onPress() })
        button.frame = CGRect(x: 40, y: 300, width: 280, height: 60)
        view.addSubview(button)
    }
}

final class Root: UIViewController {
    private let label = UILabel()
    private var shown = false
    private let services = Services()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PaletteToken.groupedPage.uiColor
        label.frame = CGRect(x: 20, y: 120, width: 320, height: 40)
        label.accessibilityIdentifier = "shell"
        view.addSubview(label)
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.label.text = "Today, tracking \(ATTrackingManager.trackingAuthorizationStatus.rawValue)" }
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !shown else { return }
        shown = true
        let model = OnboardingModel(mode: .firstRun, services: services)
        let host = UIHostingController(rootView: OnboardingScreen(model: model))
        host.modalPresentationStyle = .fullScreen
        host.overrideUserInterfaceStyle = .dark
        services.presenter = host
        NativeOnboardingPresenter.isPresented = true
        present(host, animated: false)
    }
}

@MainActor
final class Services: OnboardingServices {
    weak var presenter: UIViewController?
    let appName = "Steadlock"
    let version = "1.3.0"
    let isMac = false
    let authorization = ScreenTimeAuthorization.approved
    let selectionCount = 2
    let taskShieldUp = true
    var paywallApplies: Bool { env["GROUP"] != "hard" }
    let isSubscriber = false
    let canAskForReminders = false

    func requestAccess() async -> ScreenTimeAuthResult { ScreenTimeAuthResult(outcome: .granted) }
    func chooseApps() async -> Int { 2 }

    func showPaywall() async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            presenter?.present(Cover("Close paywall") { [weak self] in self?.presenter?.dismiss(animated: true) { done.resume() } }, animated: true)
        }
    }

    func restorePurchases() async -> PurchaseRules.RestoreResult { PurchaseRules.RestoreResult(outcome: .nothingToRestore) }
    func turnOnReminders() async {}
    func saveFirstItem(title: String, daily: Bool, time: String, fromSuggestion: Bool) async throws {}
    func setMilestones(_ attributes: [String: String]) {}
    func askToTrack() { AdAttribution.shared.askInSetup() }

    func finish(_ result: FirstRunCompletion.Result) {
        let next = FirstRunCompletion.complete(result, status: .init(screenTime: "approved", appsSelected: true, blockingOn: true))
        if next != .alreadyDone { AdAttribution.shared.reached(.setupFinished) }
        AccessGate.shared.refresh()
        print("[host] gate closed \(AccessGate.shared.closed)")
        let leave: () -> Void = { [weak self] in
            NativeOnboardingPresenter.isPresented = false
            self?.presenter?.dismiss(animated: true) {
                if env["STARTER"] == "1" {
                    StarterPresenter.isPresented = true
                    NativeRouter.shell?.present(Cover("Finish starter") {
                        NativeRouter.shell?.dismiss(animated: true) { StarterPresenter.isPresented = false }
                    }, animated: true)
                }
                AdAttribution.shared.setupClosed()
            }
        }
        guard AccessGate.shared.closed else { return leave() }
        presenter?.present(Cover("Start trial") { [weak self] in
            Fake.premium = true
            AccessGate.shared.refresh()
            self?.presenter?.dismiss(animated: true, completion: leave)
        }, animated: true)
    }

    func close() {}
    func requestReview() -> Bool { false }
    func open(_ url: URL) {}
}
