import UIKit
import Capacitor
import TaskLockKit
import UserNotifications

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // The one writer of the persisted tl_* keys (P2-02b), ready before the
        // web view or any native screen asks for it. It holds no copy of the
        // data, so creating it reads and writes nothing.
        _ = PersistedStore.shared
        // The app's notification delegate (P3-06), before anything can present a reminder: a reminder
        // shows while the app is frontmost too, as a banner with its sound.
        UNUserNotificationCenter.current().delegate = AppNotificationDelegate.shared
        // Native telemetry (P2-08b). Only UIKit can tell an iPad from an iPhone, which is
        // all it needs from here: both providers are clients in the kit.
        let telemetry = Telemetry.shared
        telemetry.device = TelemetryDevice.current(isTablet: UIDevice.current.userInterfaceIdiom == .pad)
        // From P2-08b native owns the launch: `appLaunched` once per process, the
        // install date, the usage counters and the opens. A launch into the
        // background is no open; the next foregrounding is, as a resume.
        telemetry.processLaunched(inForeground: application.applicationState != .background)
        // The day-7 weekly report (P2-06b): the check runs at launch and on each foregrounding, once the
        // store is read (it is, above) and the entitlement is known. RevenueCat has not answered yet at a
        // launch, so this first check only starts waiting for the answer; the listener runs it when it comes.
        Task { @MainActor in
            WeeklyReportPresenter.start()
            WeeklyReportPresenter.checkDay7()
        }
        return true
    }

    func applicationWillResignActive(_ application: UIApplication) {
        // Sent when the application is about to move from active to inactive state. This can occur for certain types of temporary interruptions (such as an incoming phone call or SMS message) or when the user quits the application and it begins the transition to the background state.
        // Use this method to pause ongoing tasks, disable timers, and invalidate graphics rendering callbacks. Games should use this method to pause the game.
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        Telemetry.shared.processEnteredBackground()
        // Use this method to release shared resources, save user data, invalidate timers, and store enough application state information to restore your application to its current state in case it is terminated later.
        // If your application supports background execution, this method is called instead of applicationWillTerminate: when the user quits.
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
        }
        // Called as part of the transition from the background to the active state; here you can undo many of the changes made on entering the background.
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        // Restart any tasks that were paused (or not yet started) while the application was inactive. If the application was previously in the background, optionally refresh the user interface.
    }

    func applicationWillTerminate(_ application: UIApplication) {
        // Called when the application is about to terminate. Save data if appropriate. See also applicationDidEnterBackground:.
    }

    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        // Called when the app was launched with a url. Feel free to add additional processing here,
        // but if you want the App API to support tracking app url opens, make sure to keep this call
        return ApplicationDelegateProxy.shared.application(app, open: url, options: options)
    }

    func application(_ application: UIApplication, continue userActivity: NSUserActivity, restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void) -> Bool {
        // Called when the app was launched with an activity, including Universal Links.
        // Feel free to add additional processing here, but if you want the App API to support
        // tracking app url opens, make sure to keep this call
        return ApplicationDelegateProxy.shared.application(application, continue: userActivity, restorationHandler: restorationHandler)
    }

}
