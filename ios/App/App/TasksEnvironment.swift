import TaskLockKit
import UIKit
import UserNotifications

#if canImport(FamilyControls)
import FamilyControls
#endif

// The native tabs' models, wired to the app around them (roadmap P3-01b for
// Tasks, P3-02 for Dailies and Habits, P3-04b for Blocker). The models in
// the kit ask for what they need through protocols, so they have no UIKit or
// SwiftUI: the paywall, the shell's tabs, the haptics, for the Dailies tab
// the scanner and the reminders, and for the Blocker tab Screen Time and
// the shield coordinator. This is the App target's one implementation of
// each, over the native paywall of P2-05b (`PaywallPresenter`), the shell
// (`ShellModel`), the web layer for what it still owns (`WebRelay`),
// `ScreenTimeAccess`, `ShieldCoordinator` and UIKit.

/// The native tabs' models: one each for the app.
@MainActor
struct ShellModels {
    /// The Tasks tab's model; the shell's badge reads the lock state from it.
    let tasks: TasksModel
    let dailies: DailiesModel
    let habits: HabitsModel
    /// The Blocker tab's model (P3-04b).
    let blocker: BlockerModel
    /// The first-unlock offer's driver (D11, P3-02b), over the same paywall and throttle.
    let firstUnlock: FirstUnlockWatch
}

@MainActor
enum TasksEnvironment {
    /// The app's one model of each native tab. They share one paywall and one paywall throttle: the web layer has one throttle per session (`usePaywall`), whichever tab asks.
    static func makeModels(shell: ShellModel) -> ShellModels {
        let paywall = ShellPaywall()
        let throttle = TasksPaywallThrottle()
        let haptics = UIKitHaptics()
        let tasks = makeTasksModel(shell: shell, paywall: paywall, throttle: throttle, haptics: haptics)
        let dailies = DailiesModel(
            paywall: paywall,
            scanner: WebBarcodeScanner(),
            notifications: ShellReminders.shared,
            haptics: haptics,
            templates: DailiesText.templates,
            throttle: throttle,
            isPremium: { PurchaseService.shared.isPremium },
            withoutLockingLabel: { DailiesText.withoutLockingLabel(editing: $0) },
            templateWithoutLockingLabel: { DailiesText.templateWithoutLocking($0) }
        )
        let habits = HabitsModel(paywall: paywall, throttle: throttle, isPremium: { PurchaseService.shared.isPremium }, haptics: haptics, templates: HabitsText.templates)
        let blocker = BlockerModel(screenTime: ShellBlockerScreenTime.shared, haptics: haptics, appName: AppBrand.displayName)
        let firstUnlock = makeFirstUnlockWatch(shell: shell, paywall: paywall, throttle: throttle)
        return ShellModels(tasks: tasks, dailies: dailies, habits: habits, blocker: blocker, firstUnlock: firstUnlock)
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
            // The onboarding or the routine builder is up, or the web layer has a sheet in front (the React intro, when it is the onboarding's fallback, among them).
            onboardingVisible: { NativeOnboardingPresenter.isPresented || StarterPresenter.isPresented || shell.webFront },
            offer: { opened in
                // One cover at a time: the shown flag waits for the next unlock.
                guard !NativeRouter.isPresented, !NativeOnboardingPresenter.isPresented else { return opened(false) }
                let now = Date().timeIntervalSince1970 * 1000
                guard case let .open(throttled, sessionViews) = throttle.request(.firstUnlock, trigger: .proactive, now: now) else { return opened(false) }
                paywall.presentFirstUnlock(throttled: throttled, sessionViews: sessionViews, onShown: opened) { outcome in
                    if case .dismissed = outcome { throttle.dismissed(.firstUnlock, now: Date().timeIntervalSince1970 * 1000) }
                }
            }
        )
    }

    private static func makeTasksModel(shell: ShellModel, paywall: ShellPaywall, throttle: TasksPaywallThrottle, haptics: UIKitHaptics) -> TasksModel {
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
            throttle: throttle
        )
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
        // The web layer's two rules about a paywall having been open (the review prompt, the dismiss-reason question, P1-17) are told, as they were of their own.
        ShellPlugin.paywallOpened(source: payload["source"] as? String ?? "", trigger: payload["trigger"] as? String ?? "", itemType: payload["itemType"] as? String)
        PaywallPresenter.present(payload: payload, from: NativeRouter.shell, onShown: onShown) { resolution in
            ShellPlugin.paywallClosed(resolution)
            completion(Self.outcome(resolution))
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
        shell.navigate(to: .blocker)
    }

    /// The web's stats live in the Settings tab until P3-03 makes them native.
    func openStats() {
        shell.navigate(to: .settings)
    }
}

/// The Blocker tab's one way to Screen Time and to the shield coordinator (P3-04b; `BlockerScreenTime` in the kit): what the web layer had in `useScreenTime` and the `ScreenTime` plugin, over `ScreenTimeAccess` and `ShieldCoordinator`. One for the app: the screen's model and the `Blocker` bridge's forwarders share it.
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
                code = ScreenTimePlugin.authorizationErrorCode(error)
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

    /// At launch: each runs once now, then at every foreground; the freezes also whenever Premium changes (it may land after launch, and a subscriber has more freezes), the taps whenever the widget's intent queued one while the app was alive.
    func start() {
        runFreezes()
        drainWidgetTaps()
        // The first-unlock watch (P3-02b) steps on every change of the to-dos or the dailies by itself, and here on every shield change this process makes, every foreground and the clock's tick: the shields a monitor extension changes are read then.
        firstUnlock.start()
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.runFreezes()
                self?.drainWidgetTaps()
                self?.firstUnlock.step()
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

    /// The taps the App Group queue held (`WidgetDrain`): taking them empties the queue, so a tap read twice is applied once, with one `widget_mark_done` each. The app lands on the list the item is on, and a daily that needs its barcode opens the scanner, as its checkbox would.
    private func drainWidgetTaps() {
        let taps = TaskLockShared.takeWidgetCompletions().map { WidgetCompletionRules.Tap(itemId: $0.itemId, at: $0.at) }
        guard !taps.isEmpty else { return }
        let outcome = WidgetDrain.apply(taps)
        if let raw = outcome.landingTab, let tab = ShellTab(rawValue: raw) {
            shell.navigate(to: tab)
        }
        if let id = outcome.scanDailyId {
            dailies.openScanner(forDailyId: id)
        }
    }
}

/// The web's `BarcodeScanner` (camera through zxing, the typed fallback), shown by the web layer in front of the Dailies tab. It answers with the code read; for `.verify` only the expected one, which the model checks again.
@MainActor
private final class WebBarcodeScanner: DailiesScanner {
    func scan(_ purpose: DailyScanPurpose, completion: @escaping @MainActor (String?) -> Void) {
        switch purpose {
        case .register:
            WebRelay.ask("scan", ["mode": "register"], reply: completion)
        case let .verify(title, expected):
            // The title and the code stay on the device: the bridge is in-process.
            WebRelay.ask("scan", ["mode": "verify", "title": title, "expectedCode": expected], reply: completion)
        }
    }
}

/// The notification prompt's way to the reminders, which stay the web layer's until P3-06 (`useNotifications`). Worth asking when the reminders are off (`tl_notifications_enabled`) and the permission is not denied, as DailiesView.tsx judges; the permission is read at launch and at every foreground, so the answer is at hand when a daily is saved.
@MainActor
final class ShellReminders: DailiesNotifications {
    static let shared = ShellReminders()

    private var denied = false

    private init() {
        refresh()
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { ShellReminders.shared.refresh() }
        }
    }

    private func refresh() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            let denied = settings.authorizationStatus == .denied
            DispatchQueue.main.async {
                MainActor.assumeIsolated { ShellReminders.shared.denied = denied }
            }
        }
    }

    var canAskForReminders: Bool {
        !denied && !(PersistedStore.shared.value(Bool.self, for: .notificationsEnabled) ?? false)
    }

    /// "Remind me": the web layer turns the reminders on (`notif.setEnabled(true, 'prompt')`), asks for the permission and sends `notification_permission_result`, as from its own prompt.
    func enableReminders() {
        WebRelay.ask("reminders")
    }
}

/// The web's `hapticTick` and `hapticDelete` (src/lib/haptics.ts): the two Capacitor's Haptics plugin makes for `ImpactStyle.Light` and `.Medium`. The Blocker tab's warning (P3-04b) is `hapticWarning`: Capacitor's notification haptic of the warning type.
@MainActor
private final class UIKitHaptics: TasksHaptics, BlockerHaptics {
    func tick() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func delete() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    func hapticTick() {
        tick()
    }

    /// Before the emergency pass unlocks the apps.
    func hapticWarning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}
