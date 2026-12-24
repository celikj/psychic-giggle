import TaskLockKit
import UIKit

#if canImport(FamilyControls)
import FamilyControls
#endif

// The native tabs' models, wired to the app around them (roadmap P3-01b for
// Tasks, P3-02 for Dailies, P3-04b for Blocker, P3-06 for Settings; P3-19
// laid them out as the Today, Blocks, Stats, Sleep and Profile tabs and
// removed Habits). The models in the kit ask for what they need through protocols,
// so they have no UIKit or SwiftUI: the paywall, the shell's tabs, the
// haptics, for the Dailies tab the reminders (the scanner has its own file
// since P3-05, BarcodeScanner.swift), for the Blocker tab Screen Time and the
// shield coordinator, and for the Settings tab the reminders again, the
// backup's two sheets and the About rows' links. This is the App target's one
// implementation of each, over the native paywall of P2-05b
// (`PaywallPresenter`), the shell (`ShellModel`), the reminder scheduler of
// P3-06 (`ShellReminders.scheduler`), the backup sheets (`SettingsBackup`,
// BackupFiles.swift), `ScreenTimeAccess`, `ShieldCoordinator` and UIKit.

/// The native tabs' models: one each for the app.
@MainActor
struct ShellModels {
    /// The Tasks tab's model; the shell's badge reads the lock state from it.
    let tasks: TasksModel
    let dailies: DailiesModel
    /// The Blocker tab's model (P3-04b).
    let blocker: BlockerModel
    /// The first-unlock offer's driver (D11, P3-02b), over the same paywall and throttle.
    let firstUnlock: FirstUnlockWatch
    /// The Settings tab's model (P3-06), over the same scheduler, paywall and throttle.
    let settings: SettingsModel
    /// The engagement pack's model (P3-14): milestones, statistics, the calendar lock and the waiting room.
    let engagement: EngagementModel
    /// The one-time streak introduction's driver (P3-21).
    let streakIntro: StreakIntroModel
}

@MainActor
enum TasksEnvironment {
    /// The app's one haptics instance (`UIKitHaptics`): the tabs' models, the scanner cover's warning and the routine builder's two effects all go through it, for the tabs. The app's other taps go through the kit's `Haptic` (P3-18).
    static let haptics = UIKitHaptics()
    /// Keeps the uninstall lock's row at the store's answer (P3-27).
    private static var uninstallLockListener: PurchaseService.Listener?

    /// The app's one model of each native tab. They share one paywall and one paywall throttle: the web layer has one throttle per session (`usePaywall`), whichever tab asks.
    static func makeModels(shell: ShellModel) -> ShellModels {
        let paywall = ShellPaywall()
        let throttle = TasksPaywallThrottle()
        let haptics = Self.haptics
        // The alert of a list this build cannot read (`SaveRefusal`, in the kit) offers the Profile tab, where its two ways out are.
        let openSettings = { shell.navigate(to: .profile) }
        let tasks = makeTasksModel(shell: shell, paywall: paywall, throttle: throttle, haptics: haptics, openSettings: openSettings)
        let dailies = DailiesModel(
            paywall: paywall,
            // VisionKit's data scanner under the kit's screen (P3-05): nothing goes through the web layer for a scan any more. The cover's wrong-code haptic is this file's one `UIKitHaptics` (P3-07), as the models' haptics are.
            scanner: NativeBarcodeScanner(hapticWarning: { haptics.hapticWarning() }),
            notifications: ShellReminders.shared,
            haptics: haptics,
            templates: DailiesText.templates,
            throttle: throttle,
            isPremium: { PurchaseService.shared.isPremium },
            withoutLockingLabel: { DailiesText.withoutLockingLabel(editing: $0) },
            templateWithoutLockingLabel: { DailiesText.templateWithoutLocking($0) },
            openSettings: openSettings
        )
        // The Blocker tab's Screen Time warning box shows the onboarding's messages, from the catalog (`ScreenTimeAuthClassifier.messageKey` names a result's key).
        let blocker = BlockerModel(
            screenTime: ShellBlockerScreenTime.shared, haptics: haptics, appName: AppBrand.displayName, openSettings: openSettings,
            authMessage: { OnboardingText.Auth.message($0, appName: AppBrand.displayName) ?? $0.message ?? "" },
            isPremium: { PurchaseService.shared.isPremium }
        )
        let firstUnlock = makeFirstUnlockWatch(shell: shell, paywall: paywall, throttle: throttle)
        let settings = makeSettingsModel(paywall: paywall, throttle: throttle)
        // The streak introduction and a milestone's sheet never show together: each waits while the other is up.
        var streakIntroRef: StreakIntroModel?
        let engagement = makeEngagementModel(introShowing: { streakIntroRef?.presented != nil })
        settings.engagement = engagement
        // P3-20: "Prevent uninstall while blocking", over the shield stores as the coordinator reads them.
        // P3-27: Premium only; the store's every update is read again below.
        let uninstallLock = UninstallLockModel(
            premium: { PurchaseService.shared.premiumIfAnswered },
            showPaywall: { [weak settings] in settings?.showPaywall() },
            shieldUp: { ShieldCoordinator.anyShieldUp() }
        )
        settings.uninstallLock = uninstallLock
        uninstallLockListener = PurchaseService.shared.listen { [weak uninstallLock] in uninstallLock?.refresh() }
        let streakIntro = StreakIntroModel(canPresent: { [weak tasks, weak firstUnlock, weak engagement] in
            // Nothing else on screen or on its way: no cover (a paywall, the weekly report, the dismiss-reason question), no onboarding or routine builder, no unlock celebration, no first-unlock offer waiting for it, no milestone sheet.
            !NativeRouter.isPresented && !NativeOnboardingPresenter.isPresented && !StarterPresenter.isPresented
                && tasks?.celebrating != true && firstUnlock?.pending != true && engagement?.celebration.isEmpty != false
        })
        streakIntroRef = streakIntro
        return ShellModels(tasks: tasks, dailies: dailies, blocker: blocker, firstUnlock: firstUnlock, settings: settings, engagement: engagement, streakIntro: streakIntro)
    }

    /// P3-14: the calendar through EventKit, the shield's day counts from the App Group, and a celebration only while nothing else covers the shell.
    private static func makeEngagementModel(introShowing: @escaping @MainActor () -> Bool) -> EngagementModel {
        EngagementModel(
            calendarAccess: EventKitCalendarAccess(),
            readBlockedDays: { TaskLockShared.loadBlockedAttempts()?.days ?? [:] },
            canCelebrate: { !NativeRouter.isPresented && !NativeOnboardingPresenter.isPresented && !StarterPresenter.isPresented && !introShowing() },
            openSystemSettings: {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
        )
    }

    /// The web's Settings tab (P3-06) over what the app has around it: the shell's root presents the intro and the weekly report, UIKit opens the links and shows the share sheet and the document picker, and the paywall is the one the tabs share.
    private static func makeSettingsModel(paywall: ShellPaywall, throttle: TasksPaywallThrottle) -> SettingsModel {
        SettingsModel(
            reminders: ShellReminders.scheduler,
            appName: AppBrand.displayName,
            premiumName: PaywallText.premiumName,
            version: AppVersion.current,
            links: SettingsLinks(privacyPolicy: PaywallLinks.privacyPolicy, termsOfUse: PaywallLinks.termsOfUse, manageSubscription: URL(string: "https://apps.apple.com/account/subscriptions")!, updatePayment: SettingsLinks.applePaymentMethod),
            isPremium: { PurchaseService.shared.isPremium },
            billingIssue: { PurchaseService.shared.billingIssue },
            onShowPaywall: {
                // The tab's own row (source `settings`), a user's ask, so the throttle never holds it back; the view is counted as the stats' "See Premium" is.
                let decision = throttle.request(.settings, trigger: .user, now: Date().timeIntervalSince1970 * 1000)
                guard case let .open(throttled, sessionViews) = decision else { return }
                paywall.presentSettingsPaywall(throttled: throttled, sessionViews: sessionViews) { outcome in
                    if case .dismissed = outcome { throttle.dismissed(.settings, now: Date().timeIntervalSince1970 * 1000) }
                }
            },
            onShowIntro: {
                guard let shell = NativeRouter.shell else { return }
                NativeOnboardingPresenter.present(mode: .replay, from: shell)
            },
            onOpenWeeklyReport: { WeeklyReportPresenter.presentFromSettings(from: NativeRouter.shell) { _ in } },
            // "Reset app data" emptied the store (`SettingsModel.resetAppData`): the app stands where a fresh launch of an empty install stands. What reads the store follows by itself, each observer told of every removed key: the tabs' models, `ShieldCoordinator` (the two snapshots, the schedules given to the monitor, the shields: a task shield that was up lifts, as when the last locking item is deleted), `ReminderScheduler`, the automatic backup. Two things do not follow by itself: the onboarding (`FirstRunLaunch`), and the day-5 reminder, whose record is gone while its notification may still be pending: its decision runs again now, on the subscription as last read. The Screen Time app selection is the App Group's and stays, as it did through the web error screen's "Clear data".
            onReset: {
                guard let shell = NativeRouter.shell else { return }
                FirstRunLaunch.presentOnboardingAfterReset(from: shell)
                let subscription = PurchaseService.shared.subscription
                Task { await PurchaseService.shared.reminders.reconcile(subscription: subscription) }
            },
            openURL: { UIApplication.shared.open($0) },
            export: { text, fileName in try await SettingsBackup.share(text, fileName: fileName) },
            // A picker that could not be shown is no file picked (the row then says the import failed).
            pickBackup: { try? await SettingsBackup.pick() }
        )
    }

    /// `useFirstUnlockOffer` natively (P3-02b): the shields as the Screen Time stores read them, the paywall the tabs share, and the shared throttle, which holds the offer back like any proactive one.
    private static func makeFirstUnlockWatch(shell: ShellModel, paywall: ShellPaywall, throttle: TasksPaywallThrottle) -> FirstUnlockWatch {
        FirstUnlockWatch(
            shields: {
                #if canImport(FamilyControls)
                return FirstUnlockWatch.Shields(task: TaskLockShared.isShielding(.tasks), other: TaskLockShared.isShielding(.schedule) || TaskLockShared.isShielding(.focus))
                #else
                // No shield off device: the offer never fires there, as on the web.
                return FirstUnlockWatch.Shields(task: false, other: false)
                #endif
            },
            isPremium: { PurchaseService.shared.isPremium },
            // The onboarding or the routine builder is up.
            onboardingVisible: { NativeOnboardingPresenter.isPresented || StarterPresenter.isPresented },
            offer: { opened in
                // One cover at a time: the shown flag waits for the next unlock.
                guard !NativeRouter.isPresented, !NativeOnboardingPresenter.isPresented else { return opened(false) }
                let now = Date().timeIntervalSince1970 * 1000
                let decision = throttle.request(.firstUnlock, trigger: .proactive, now: now)
                guard case let .open(throttled, sessionViews) = decision else { return opened(false) }
                paywall.presentFirstUnlock(throttled: throttled, sessionViews: sessionViews, onShown: { shown in
                    // The router refused the cover after all (a presentation under way, iOS saying no): the view the throttle counted is given back, so it is no session view (review 6215913513, finding 8).
                    if !shown { throttle.uncount(decision, for: .firstUnlock) }
                    opened(shown)
                }) { outcome in
                    if case .dismissed = outcome { throttle.dismissed(.firstUnlock, now: Date().timeIntervalSince1970 * 1000) }
                }
            }
        )
    }

    private static func makeTasksModel(shell: ShellModel, paywall: ShellPaywall, throttle: TasksPaywallThrottle, haptics: UIKitHaptics, openSettings: @escaping @MainActor () -> Void) -> TasksModel {
        let model = TasksModel(
            paywall: paywall,
            shell: ShellTasksShell(shell: shell),
            haptics: haptics,
            isPremium: { PurchaseService.shared.isPremium },
            setupStatus: {
                #if canImport(FamilyControls)
                return TasksModel.SetupStatus(approved: ScreenTimeAccess.authorization == "approved", selectionCount: ScreenTimeAccess.mainSelectionCount)
                #else
                return TasksModel.SetupStatus(approved: false, selectionCount: 0)
                #endif
            },
            withoutLockingLabel: { TasksText.withoutLockingLabel(editing: $0) },
            throttle: throttle,
            openSettings: openSettings
        )
        // The unlock celebration's beginning is the review prompt's moment (P1-17): the day is counted and a request considered once the celebration and a first-unlock offer have had their turn.
        model.onUnlockDay = { ReviewPrompter.shared.noteUnlock() }
        return model
    }
}

/// The paywall: the cover of P2-05b, presented over the shell's root, as the router presents from P3-01 on. The Tasks tab's limit (source `locking`), the Dailies tab's (source `daily`), and the item stats' "See Premium" (source `stats`, P3-03).
@MainActor
private final class ShellPaywall: TasksPaywall, ItemsPaywall {
    func presentLimitPaywall(trigger: TasksPaywallThrottle.Trigger, throttled: Int, sessionViews: Int, withoutLockingLabel: String?, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void) {
        presentLimitPaywall(source: .locking, trigger: trigger, throttled: throttled, sessionViews: sessionViews, withoutLockingLabel: withoutLockingLabel, completion: completion)
    }

    func presentLimitPaywall(source: TasksPaywallThrottle.Source, trigger: TasksPaywallThrottle.Trigger, throttled: Int, sessionViews: Int, withoutLockingLabel: String?, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void) {
        // The web layer's request without its function (the payload of `Shell.present`).
        var payload: [String: Any] = [
            "source": source.rawValue,
            "trigger": trigger.rawValue,
            "throttled": throttled,
            "sessionViews": sessionViews,
        ]
        if let withoutLockingLabel {
            payload["withoutLocking"] = ["label": withoutLockingLabel]
        }
        present(payload, completion: completion)
    }

    /// The first-unlock offer (D11, P3-02b): `first_unlock`, `proactive`. `onShown` says whether the cover got on screen.
    func presentFirstUnlock(throttled: Int, sessionViews: Int, onShown: @escaping @MainActor (Bool) -> Void, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void) {
        let payload: [String: Any] = [
            "source": TasksPaywallThrottle.Source.firstUnlock.rawValue,
            "trigger": TasksPaywallThrottle.Trigger.proactive.rawValue,
            "throttled": throttled,
            "sessionViews": sessionViews,
        ]
        present(payload, onShown: onShown, completion: completion)
    }

    /// The Settings tab's "Upgrade" rows (P3-06): source `settings`, a user's ask.
    func presentSettingsPaywall(throttled: Int, sessionViews: Int, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void) {
        let payload: [String: Any] = [
            "source": TasksPaywallThrottle.Source.settings.rawValue,
            "trigger": TasksPaywallThrottle.Trigger.user.rawValue,
            "throttled": throttled,
            "sessionViews": sessionViews,
        ]
        present(payload, completion: completion)
    }

    func presentStatsPaywall(itemType: String, throttled: Int, sessionViews: Int, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void) {
        let payload: [String: Any] = [
            "source": TasksPaywallThrottle.Source.stats.rawValue,
            "trigger": TasksPaywallThrottle.Trigger.user.rawValue,
            "itemType": itemType,
            "throttled": throttled,
            "sessionViews": sessionViews,
        ]
        present(payload, completion: completion)
    }

    private func present(_ payload: [String: Any], onShown: @escaping @MainActor (Bool) -> Void = { _ in }, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void) {
        // The dismiss-reason question is decided when the cover is gone (P1-17): the request and the resolution are the rules' inputs.
        let request = PaywallModel.Request(payload: payload)
        var resolution: PaywallActions.Resolution?
        PaywallPresenter.present(payload: payload, from: NativeRouter.shell, onShown: onShown, onGone: {
            if let request, let resolution {
                DismissReasonPresenter.shared.afterDismiss(request: request, resolution: resolution)
            }
        }) { outcome in
            resolution = outcome
            completion(Self.outcome(outcome))
        }
    }

    /// The resolution as the screen cares: nil when no cover appeared, which is not a close.
    private static func outcome(_ resolution: PaywallActions.Resolution) -> TasksModel.PaywallOutcome? {
        switch resolution.outcome {
        case .failed: return nil
        case .converted: return .converted
        case .dismissed: return .dismissed(resolution.via == .withoutLocking ? .withoutLocking : .close)
        }
    }
}

/// The two places the Tasks tab leaves itself, through the shell.
@MainActor
private final class ShellTasksShell: TasksShell {
    let shell: ShellModel

    init(shell: ShellModel) {
        self.shell = shell
    }

    func openBlockerTab() {
        shell.navigate(to: .blocks)
    }

    /// The stats are the Stats tab's (P3-19; the Settings tab's until then).
    func openStats() {
        shell.navigate(to: .stats)
    }
}

/// The Blocker tab's one way to Screen Time and to the shield coordinator (P3-04b; `BlockerScreenTime` in the kit), over `ScreenTimeAccess` and `ShieldCoordinator`. One for the app: the screen's model and the onboarding's blocker requests share it (until P3-08 the `Blocker` bridge's forwarders shared it too).
@MainActor
final class ShellBlockerScreenTime: BlockerScreenTime {
    static let shared = ShellBlockerScreenTime()

    private init() {}

    /// `ScreenTime.getStatus` as the web hook held it, read from the OS now.
    func status() -> ShieldSync.Status {
        ShieldCoordinator.status()
    }

    /// Asks for access and reads the status again, as the plugin's `requestAuthorization` and the hook's `refresh` did. The schedules waited for a definite answer (P3-04b, step 4) and the shields for an approval (step 5).
    func requestAccess(completion: @escaping @MainActor (BlockerAuthAnswer) -> Void) {
        #if canImport(FamilyControls)
        Task { @MainActor in
            var approved = false
            var code: String?
            do {
                try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
                approved = true
            } catch {
                code = ScreenTimeAccess.authorizationErrorCode(error)
            }
            ShieldCoordinator.shared.authorizationAnswered()
            completion(BlockerAuthAnswer(approved: approved, errorCode: code, statusAfter: status().authorization))
        }
        #else
        completion(BlockerAuthAnswer(approved: false, errorCode: "unavailable", statusAfter: .unavailable))
        #endif
    }

    /// Apple's picker for the main selection (the task lock and the blocks) or the focus one (`selectApps`). The picker saves what Done kept and tells the coordinator; `completion` gets the selection's size.
    func chooseApps(type: BlockerRules.PickerType, completion: @escaping @MainActor (Int) -> Void) {
        #if canImport(FamilyControls)
        let key = type == .focus ? TaskLockShared.focusSelectionKey : TaskLockShared.selectionKey
        ScreenTimeAccess.presentPicker(key: key, from: NativeRouter.shell) { count in
            MainActor.assumeIsolated { completion(count) }
        }
        #else
        completion(0)
        #endif
    }

    /// Turning the switch off releases the task lock and the blocks at once: the key was written first (the screen's model), and the next sync reads it off and lifts what it left. Turning it on needs nothing.
    func setEnabled(_ value: Bool) {
        if !value { ShieldCoordinator.shared.stopBlocking() }
    }

    /// Lifts the task lock and the blocks for the pass's minutes, armed exactly once.
    func startEmergencyPass(minutes: Int) {
        ShieldCoordinator.shared.startEmergencyPass(minutes: minutes)
    }

    /// Starts the focus shield; false when the coordinator refused it (no focus apps chosen).
    func startFocus(id: String, endsAt: String, tryNow: Bool) -> Bool {
        (try? ShieldCoordinator.shared.startFocus(id: id, endsAt: endsAt, seedFromMain: tryNow)) != nil
    }

    /// Ends the focus shield of the session.
    func cancelFocus(id: String) {
        ShieldCoordinator.shared.cancelFocus()
    }
}

/// The Dailies side's drivers that are not a screen (P3-02), run natively and only here on iOS: the automatic streak freezes (the web's effect in App.tsx returns early there) and the widgets' "mark done" taps (the web's `useWidgetCompletion` does not drain there). One for the app, owned by `RootViewController`.
@MainActor
final class ItemsDrivers {
    private let shell: ShellModel
    private let dailies: DailiesModel
    private let firstUnlock: FirstUnlockWatch
    private var premiumListener: PurchaseService.Listener?
    private var lastPremium: Bool
    private var observers: [NSObjectProtocol] = []
    /// The local day the freezes last ran for, and the clock that notices a new one while the app stays open.
    private var freezeDay = ""
    private var dayClock: Timer?

    init(shell: ShellModel, dailies: DailiesModel, firstUnlock: FirstUnlockWatch) {
        self.shell = shell
        self.dailies = dailies
        self.firstUnlock = firstUnlock
        lastPremium = PurchaseService.shared.isPremium
    }

    /// At launch: each runs once now, then at every foreground; the freezes also whenever Premium changes (it may land after launch, and a subscriber has more freezes), the taps whenever the widget's intent queued one while the app was alive. The reminders (P3-06) are read and the device synced now and at every foreground, and by the scheduler itself at every change of a key the plan reads.
    func start() {
        runFreezes()
        // The first-unlock watch (P3-02b) steps on every change of the to-dos or the dailies by itself, and here on every shield change this process makes, every foreground and the clock's tick: the shields a monitor extension changes are read then.
        // It starts before the widget's taps are drained, as the web layer ran its first reading before `useWidgetCompletion`'s drain answered: a tap that completes the only open locking item at a cold start is then an unlock the watch saw armed, and the one-time offer is not skipped (the final audit's F2).
        firstUnlock.start()
        drainWidgetTaps()
        ShellReminders.scheduler.start()
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.runFreezes()
                self?.drainWidgetTaps()
                self?.firstUnlock.step()
                // iOS Settings may have changed the notification permission while the app was away.
                Task { await ShellReminders.scheduler.appBecameActive() }
            }
        })
        observers.append(center.addObserver(forName: .tasklockShieldsChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.firstUnlock.step() }
        })
        // The day changes while the app stays open (App.tsx's effect re-ran on `store.today`): at midnight, or a time zone or clock change. The clock ticks as the tabs' clocks do (`TasksModel.clockTickSeconds`).
        observers.append(center.addObserver(forName: UIApplication.significantTimeChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.runFreezesIfNewDay() }
        })
        dayClock = Timer.scheduledTimer(withTimeInterval: TasksModel.clockTickSeconds, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.runFreezesIfNewDay()
                self?.firstUnlock.step()
            }
        }
        // Posted by MarkLockingItemDoneIntent in this process, on whichever thread ran it.
        observers.append(center.addObserver(forName: .tasklockWidgetMarkDone, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.drainWidgetTaps() }
        })
        premiumListener = PurchaseService.shared.listen { [weak self] in
            guard let self else { return }
            let premium = PurchaseService.shared.isPremium
            guard premium != self.lastPremium else { return }
            self.lastPremium = premium
            self.runFreezes()
        }
    }

    /// The day's freezes (`FreezeDriver`): safe to run again, a day already kept or frozen is never planned twice. When something was rescued now, the note is shown once.
    private func runFreezes() {
        let today = TasksFormat.localDay(Date())
        freezeDay = today
        let outcome = FreezeDriver.run(today: today, isPremium: PurchaseService.shared.isPremium)
        guard outcome.announces else { return }
        let note = StreakSavedText.note(count: outcome.applied.count, freezesLeft: outcome.freezesLeft)
        shell.streakSaved = StreakSavedNote(title: note.title, body: note.body)
    }

    /// Runs the freezes when the local day is not the one they last ran for.
    private func runFreezesIfNewDay() {
        guard TasksFormat.localDay(Date()) != freezeDay else { return }
        runFreezes()
    }

    /// The taps the App Group queue held (`WidgetDrain`): taking them empties the queue, so a tap read twice is applied once, with one `widget_mark_done` each. The app lands on the list the item is on, and a daily that needs its barcode opens the scanner, as its checkbox would. At a cold start this runs before the shell's view is in a window: the scanner keeps that request and presents it from `RootViewController.viewDidAppear` (`NativeBarcodeScanner.presentKept()`).
    private func drainWidgetTaps() {
        let taps = TaskLockShared.takeWidgetCompletions().map { WidgetCompletionRules.Tap(itemId: $0.itemId, at: $0.at) }
        guard !taps.isEmpty else { return }
        let outcome = WidgetDrain.apply(taps)
        if let raw = outcome.landingTab, let section = TodaySection(rawValue: raw) {
            shell.open(section)
        }
        if let id = outcome.scanDailyId {
            dailies.openScanner(forDailyId: id)
        }
    }
}

/// The notification prompt's way to the reminders, native since P3-06 (`ReminderScheduler` over `UNUserNotificationCenter`; before it the web layer's `useNotifications`, asked over the relay). Worth asking when the reminders are off (`tl_notifications_enabled`) and the permission is not denied, as DailiesView.tsx judges; the permission is read at launch and at every foreground, so the answer is at hand when a daily is saved.
@MainActor
final class ShellReminders: DailiesNotifications {
    static let shared = ShellReminders()

    /// The app's one scheduler: the Dailies tab's prompt and the Settings tab's switch both go through it, so the flag, the permission and what is pending are one truth.
    static let scheduler = ReminderScheduler(center: NotificationReminderCenter())

    private init() {
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { ShellReminders.shared.refresh() }
        }
    }

    private func refresh() {
        Task { await Self.scheduler.refreshPermission() }
    }

    var canAskForReminders: Bool {
        Self.scheduler.permission != .denied && !Self.scheduler.enabled
    }

    /// "Remind me": the scheduler turns the reminders on (`setEnabled(true, source: .prompt)`), asks for the permission and sends `notification_permission_result`, as the web layer's prompt did.
    func enableReminders() {
        Task { await Self.scheduler.setEnabled(true, source: .prompt) }
    }
}

/// The web's `hapticTick`, `hapticDelete`, `hapticSuccess` (the unlock celebration, P3-07) and, for the Blocker tab, `hapticWarning`: Capacitor's Haptics plugin made with UIKit's generators, the light and medium impacts and the warning and success notifications. The app's one implementation: the tabs' models ask it through the kit's protocols, the scanner cover's wrong-code haptic goes through it too from P3-07 (the environment builds `NativeBarcodeScanner`'s `hapticWarning` over this one instance), and so does the routine builder's tick and success (the final audit's F20), for the tabs. The app's other taps go through the kit's `Haptic` (P3-18).
@MainActor
final class UIKitHaptics: TasksHaptics, BlockerHaptics {
    func tick() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func delete() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    /// The unlock celebration's beginning (`hapticSuccess`).
    func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    func hapticTick() {
        tick()
    }

    /// Before the emergency pass unlocks the apps.
    func hapticWarning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}
