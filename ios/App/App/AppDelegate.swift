import UIKit
import TaskLockKit
import UserNotifications
import WidgetKit

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?
    private var appearanceObservation: PersistedStore.Observation?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        application.registerForRemoteNotifications()
        UNUserNotificationCenter.current().delegate = AppNotificationDelegate.shared
        StorageGate.shared.whenOpen { [weak self] in self?.start(application) }
        return true
    }

    private func start(_ application: UIApplication) {
        _ = PersistedStore.shared
        _ = AccessGate.shared
        applyAppearance()
        appearanceObservation = PersistedStore.shared.observe { [weak self] change in
            guard change.key == StoredKey.appearance.rawKey else { return }
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.applyAppearance() }
            } else {
                Task { @MainActor in self?.applyAppearance() }
            }
        }
        CloudSync.shared.start()
        let telemetry = Telemetry.shared
        telemetry.device = TelemetryDevice.current(isTablet: UIDevice.current.userInterfaceIdiom == .pad)
        _ = telemetry.configure(Self.telemetryConfig())
        FeedbackPresenter.shared.configure(
            apiKey: Self.infoPlistString("PostHogKey") ?? Self.postHogCommittedKey,
            host: Self.infoPlistString("PostHogHost") ?? PostHogClient.defaultHost
        )
        AccessWall.start()
        telemetry.processLaunched(inForeground: application.applicationState != .background)
        CrashReports.shared.start()
        Task { @MainActor in
            AdAttribution.shared.start(sdkKey: Self.infoPlistString("TenjinSDKKey"))
            _ = PurchaseService.shared.configure(apiKey: Self.infoPlistString("RevenueCatAPIKey"))
            RevenueAttributes.connect()
        }
        Task { @MainActor in
            WeeklyReportPresenter.start()
            WeeklyReportPresenter.checkDay7()
        }
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        FeedbackPresenter.shared.stop()
        AdAttribution.shared.appEnteredBackground()
        guard StorageGate.shared.isOpen else { return }
        Telemetry.shared.processEnteredBackground()
    }

    func applicationWillEnterForeground(_ application: UIApplication) {
        guard StorageGate.shared.check() else { return }
        Telemetry.shared.processEnteredForeground()
        Task { await PurchaseService.shared.appEnteredForeground() }
        Task { @MainActor in
            StarterPresenter.presentIfDue()
            if let shell = NativeRouter.shell {
                FirstRunLaunch.presentDueOnboarding(from: shell)
            }
            DismissReasonPresenter.shared.presentPendingIfDue()
        }
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        FeedbackPresenter.shared.start()
        AdAttribution.shared.appBecameActive()
        if TaskLockShared.takeOpenRequest() { ShellModel.shared.openToday() }
        guard StorageGate.shared.check() else { return }
        AccessGate.shared.appBecameActive()
        AccessWall.presentIfDue()
        Task { @MainActor in WeeklyReportPresenter.checkDay7() }
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        FeedbackPresenter.shared.received(pushToken: deviceToken)
    }

    func applicationWillTerminate(_ application: UIApplication) {
    }

    private func applyAppearance() {
        let choice = AppearanceChoice.read(in: .shared)
        window?.overrideUserInterfaceStyle = choice.interfaceStyle
        if WidgetAppearance.mirror(choice.rawValue) {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    static func telemetryConfig() -> Telemetry.Config {
        Telemetry.Config(
            aptabaseKey: infoPlistString("AptabaseAppKey") ?? "",
            isDebug: isDebugBuild,
            appVersion: AppVersion.current,
            postHogKey: infoPlistString("PostHogKey") ?? Self.postHogCommittedKey,
            postHogHost: infoPlistString("PostHogHost") ?? PostHogClient.defaultHost,
            context: TelemetryContext(
                build: infoPlistString("CFBundleVersion") ?? "",
                iosMajor: String(ProcessInfo.processInfo.operatingSystemVersion.majorVersion),
                distribution: TelemetryDistribution.named(distribution())
            )
        )
    }

    private static var isDebugBuild: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }

    private static let postHogCommittedKey = "phc_wmf3DvLyLeJoV8QgpMydnZ2W9wFxkgdaNCfdcD8VgzmN"

    private static func infoPlistString(_ key: String) -> String? {
        let value = Bundle.main.object(forInfoDictionaryKey: key) as? String
        return value?.isEmpty == true ? nil : value
    }

    static func distribution() -> String {
        #if targetEnvironment(simulator)
        return "sandbox"
        #else
        if Bundle.main.path(forResource: "embedded", ofType: "mobileprovision") != nil {
            return "sandbox"
        }
        if Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" {
            return "testflight"
        }
        return "appstore"
        #endif
    }
}
