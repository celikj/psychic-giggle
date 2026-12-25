import UIKit
import TaskLockKit
import UserNotifications
import WidgetKit

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?
    /// Applies the Appearance setting (`tl_appearance`, P3-10) whenever it changes, a reset included.
    private var appearanceObservation: PersistedStore.Observation?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // The one writer of the persisted tl_* keys (P2-02b), ready before any native screen asks for it. It holds no copy of the data, so creating it reads and writes nothing.
        _ = PersistedStore.shared
        // The Appearance setting (P3-10), before the window shows: the storyboard made the window already. Every sheet,
        // cover and alert presented in it inherits the style; the system's Light or Dark Mode unless the user picked one.
        applyAppearance()
        appearanceObservation = PersistedStore.shared.observe { [weak self] change in
            guard change.key == StoredKey.appearance.rawKey else { return }
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.applyAppearance() }
            } else {
                Task { @MainActor in self?.applyAppearance() }
            }
        }
        // iCloud sync of the tasks, dailies and habits (CloudSync in the kit): it follows the store, so it starts right
        // after it. It fetches at launch and on each foregrounding. CloudKit's silent pushes tell it sooner: they need
        // no permission from the user, only the registration below and the push entitlement (signing makes it `production`).
        CloudSync.shared.start()
        application.registerForRemoteNotifications()
        // The app's notification delegate (P3-06), before anything can present a reminder: a reminder
        // shows while the app is frontmost too, as a banner with its sound.
        UNUserNotificationCenter.current().delegate = AppNotificationDelegate.shared
        // Native telemetry (P2-08b). Only UIKit can tell an iPad from an iPhone, which is
        // all it needs from here: both providers are clients in the kit.
        let telemetry = Telemetry.shared
        telemetry.device = TelemetryDevice.current(isTablet: UIDevice.current.userInterfaceIdiom == .pad)
        // The keys come from Info.plist (ADR 0001, section 10, criterion 3): the web layer
        // handed them over at page load until P3-08 removed it. An empty key leaves both
        // providers off, exactly as a build without a key always has; whether this runs
        // before or after the launch is on record, `appLaunched` is the first event sent
        // (queued until the configure, sent first by it).
        _ = telemetry.configure(Self.telemetryConfig())
        // From P2-08b native owns the launch: `appLaunched` once per process, the
        // install date, the usage counters and the opens. A launch into the
        // background is no open; the next foregrounding is, as a resume.
        telemetry.processLaunched(inForeground: application.applicationState != .background)
        // Crashes of earlier launches, as iOS reports them (P3-29).
        CrashReports.shared.start()
        // RevenueCat, once per process (P2-05b, ADR section 3): the web layer's page-load
        // configure went with it; the key is an Info.plist entry the same way. An empty key
        // leaves purchases off and the app on the free tier, as a build without a key always has.
        // The subscriber attributes of P1-17 (the install week, and what was asked for while
        // RevenueCat was not configured yet) are written once the configure answered or is
        // known to be off, as the web layer's `connect` did at page load.
        Task { @MainActor in
            _ = PurchaseService.shared.configure(apiKey: Self.infoPlistString("RevenueCatAPIKey"))
            RevenueAttributes.connect()
        }
        // The day-7 weekly report (P2-06b): the check runs at launch and on each foregrounding, once the
        // store is read (it is, above) and the entitlement is known. RevenueCat has not answered yet at a
        // launch, so this first check only starts waiting for the answer; the listener runs it when it comes.
        Task { @MainActor in
            WeeklyReportPresenter.start()
            WeeklyReportPresenter.checkDay7()
        }
        return true
    }

    // No `applicationWillResignActive`: the review prompt's wait is kept when the app resigns active (Control Center, a call, a permission sheet, the App Store sheet itself). P1-17 dropped it there; the web's timers were cleared only on unmount, which never happened in the shipped app, so they fired late on resume and the rules were considered then with fresh inputs (the final audit's F4). Natively the work fires after a suspension, the rules read everything again at that moment, and a request is made only through a foreground-active scene (`ReviewPrompter.requestStoreReview`).

    func applicationDidEnterBackground(_ application: UIApplication) {
        Telemetry.shared.processEnteredBackground()
        // Use this method to release shared resources, save user data, invalidate timers, and store enough application state information to restore your application to its current state in case it is terminated later.
        // If your application supports background execution, this method is called instead of applicationWillTerminate: when the user quits the application and it enters the background state.
    }

    func applicationWillEnterForeground(_ application: UIApplication) {
        Telemetry.shared.processEnteredForeground()
        // The paywall's store (P2-05b) reads the customer info and the notification permission again: an approval, a
        // cancellation or a permission change that happened while the app was away shows at this read.
        Task { await PurchaseService.shared.appEnteredForeground() }
        // The day-7 weekly report (P2-06b) checks its rules again: the entitlement may have become known
        // since the last time, and a cover that held the report back may be gone. After it: a routine
        // builder whose presentation was refused (a cover was up) is presented now, if the first run
        // still asks for it (review 6215581983, note 5).
        Task { @MainActor in
            WeeklyReportPresenter.checkDay7()
            StarterPresenter.presentIfDue()
            // The first run's onboarding (P3-06), when its presentation was refused (a cover was up).
            if let shell = NativeRouter.shell {
                FirstRunLaunch.presentDueOnboarding(from: shell)
            }
            // A dismiss-reason question that a cover held back (P1-17) shows when there is room again.
            DismissReasonPresenter.shared.presentPendingIfDue()
        }
        // Called as part of the transition from the background to the active state; here you can undo many of the changes made on entering the background.
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        // Restart any tasks that were paused (or not yet started) while the application was inactive. If the application was previously in the background, optionally refresh the user interface.
    }

    func applicationWillTerminate(_ application: UIApplication) {
        // Called when the application is about to terminate. Save data if appropriate. See also applicationDidEnterBackground:.
    }

    // MARK: Appearance

    /// The saved Appearance on the window (`.unspecified` follows the system). Info.plist no longer forces Dark (P3-10).
    /// Also mirrored into the App Group for the widget (P3-10b), at launch and at every change, a "Reset app data"
    /// included (its removal of `tl_appearance` reads as System here, and System is mirrored as no value); the
    /// widget's timelines are reloaded when what it reads changed.
    private func applyAppearance() {
        let choice = AppearanceChoice.read(in: .shared)
        window?.overrideUserInterfaceStyle = choice.interfaceStyle
        if WidgetAppearance.mirror(choice.rawValue) {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    // MARK: Configuration from Info.plist

    /// The telemetry configuration from the Info.plist entries
    /// (`AptabaseAppKey`, `PostHogKey`, `PostHogHost`), with the context the
    /// web layer read from the BuildInfo plugin until P3-08 inlined it: the
    /// build number, the iOS major and the distribution channel.
    /// `isDebug` is the build configuration: PostHog never runs in one, as it
    /// never ran in the web dev server.
    static func telemetryConfig() -> Telemetry.Config {
        Telemetry.Config(
            aptabaseKey: infoPlistString("AptabaseAppKey") ?? "",
            isDebug: isDebugBuild,
            // Three parts (`1.1` → `1.1.0`), the web build's label for the same store version (the final audit's F12).
            appVersion: AppVersion.current,
            // PostHog keeps the merge base's behaviour: its project key is a
            // *public* client key, meant to ship in apps (it can only send
            // events, not read them), so — as `POSTHOG_PROJECT_KEY` in the
            // web layer's src/lib/telemetry.ts until P3-08 — it is committed
            // here, and PostHog runs in every non-debug build without any
            // secret. An `Info.plist` entry still overrides it.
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

    /// `POSTHOG_PROJECT_KEY` (src/lib/telemetry.ts, until P3-08): PostHog's
    /// public client key for the EU cloud, safe to commit — it can only send
    /// events, not read them. The `PostHogKey` Info.plist entry overrides it
    /// when a build carries one.
    private static let postHogCommittedKey = "phc_wmf3DvLyLeJoV8QgpMydnZ2W9wFxkgdaNCfdcD8VgzmN"

    /// The entry's text, nil when absent or empty: the keys ship as empty
    /// strings (the values are the owner's), and an empty key means the same
    /// as no key everywhere it is read.
    private static func infoPlistString(_ key: String) -> String? {
        let value = Bundle.main.object(forInfoDictionaryKey: key) as? String
        return value?.isEmpty == true ? nil : value
    }

    /// The distribution channel: `testflight`, `sandbox` (Xcode, Ad Hoc and
    /// simulator builds) or `appstore`. Inlined from `plugins/build-info`
    /// (P3-08): the local Capacitor plugin that served it went with the web
    /// layer, and its Swift side imported Capacitor for the plugin shell it
    /// no longer needs.
    ///
    /// - Development and Ad Hoc builds carry their provisioning profile
    ///   (embedded.mobileprovision); App Store Connect strips it from
    ///   TestFlight and App Store builds.
    /// - Of those two, TestFlight builds get a sandbox receipt URL
    ///   ("sandboxReceipt"), App Store builds a production one ("receipt").
    ///   The URL's name is set by the install even before the file exists.
    ///
    /// `appStoreReceiptURL` is deprecated from iOS 18 in favour of StoreKit 2's
    /// AppTransaction, but AppTransaction is async, may go to the network and
    /// reports TestFlight as plain "sandbox" anyway, so it wouldn't remove the
    /// provisioning-profile check. The URL is still populated on iOS 26.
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
