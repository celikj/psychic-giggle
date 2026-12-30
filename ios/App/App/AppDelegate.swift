import UIKit
import TaskLockKit
import UserNotifications
import WidgetKit

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?
    private var appearanceObservation: PersistedStore.Observation?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        _ = PersistedStore.shared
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
        application.registerForRemoteNotifications()
        UNUserNotificationCenter.current().delegate = AppNotificationDelegate.shared
        let telemetry = Telemetry.shared
        telemetry.device = TelemetryDevice.current(isTablet: UIDevice.current.userInterfaceIdiom == .pad)
        _ = telemetry.configure(Self.telemetryConfig())
        FeedbackPresenter.shared.configure(
            apiKey: Self.infoPlistString("PostHogKey") ?? Self.postHogCommittedKey,
            host: Self.infoPlistString("PostHogHost") ?? PostHogClient.defaultHost
        )
        telemetry.processLaunched(inForeground: application.applicationState != .background)
        CrashReports.shared.start()
        Task { @MainActor in
            _ = PurchaseService.shared.configure(apiKey: Self.infoPlistString("RevenueCatAPIKey"))
            RevenueAttributes.connect()
        }
        Task { @MainActor in
            WeeklyReportPresenter.start()
            WeeklyReportPresenter.checkDay7()
        }
        return true
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        Telemetry.shared.processEnteredBackground()
        FeedbackPresenter.shared.stop()
    }

    func applicationWillEnterForeground(_ application: UIApplication) {
        Telemetry.shared.processEnteredForeground()
        Task { await PurchaseService.shared.appEnteredForeground() }
        Task { @MainActor in
            WeeklyReportPresenter.checkDay7()
            StarterPresenter.presentIfDue()
            if let shell = NativeRouter.shell {
                FirstRunLaunch.presentDueOnboarding(from: shell)
            }
            DismissReasonPresenter.shared.presentPendingIfDue()
        }
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        FeedbackPresenter.shared.start()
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
