import TaskLockKit
import UIKit

#if canImport(FamilyControls)
import FamilyControls
#endif

@MainActor
struct ShellModels {
    let tasks: TasksModel
    let dailies: DailiesModel
    let blocker: BlockerModel
    let firstUnlock: FirstUnlockWatch
    let settings: SettingsModel
    let engagement: EngagementModel
    let streakIntro: StreakIntroModel
    let reminderOffer: ReminderOffer
}

@MainActor
enum TasksEnvironment {
    static let haptics = UIKitHaptics()
    static let paywallThrottle = TasksPaywallThrottle()
    private static var uninstallLockListener: PurchaseService.Listener?
    private static var premiumListener: PurchaseService.Listener?
    private static var headerPaywall: @MainActor () -> Void = {}

    static func makeModels(shell: ShellModel) -> ShellModels {
        _ = AccessGate.shared
        let paywall = ShellPaywall()
        let throttle = paywallThrottle
        let haptics = Self.haptics
        let openSettings = { shell.openProfile() }
        headerPaywall = { openPaywall(.header, paywall: paywall, throttle: throttle) }
        shell.showsPremium = PurchaseService.shared.premiumIfAnswered == false
        premiumListener = PurchaseService.shared.listen { shell.showsPremium = PurchaseService.shared.premiumIfAnswered == false }
        let tasks = makeTasksModel(shell: shell, paywall: paywall, throttle: throttle, haptics: haptics, openSettings: openSettings)
        let dailies = DailiesModel(
            paywall: paywall,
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
        let blocker = BlockerModel(
            screenTime: ShellBlockerScreenTime.shared, haptics: haptics, appName: AppBrand.displayName, openSettings: openSettings,
            authMessage: { OnboardingText.Auth.message($0, appName: AppBrand.displayName) ?? $0.message ?? "" },
            isPremium: { PurchaseService.shared.isPremium }
        )
        NativeOnboardingPresenter.keepsApps = { [weak blocker] in blocker?.keepsApps ?? false }
        let firstUnlock = makeFirstUnlockWatch(shell: shell, paywall: paywall, throttle: throttle)
        let settings = makeSettingsModel(shell: shell, paywall: paywall, throttle: throttle, introGone: { [weak tasks] in tasks?.refreshSetupStatus() })
        var streakIntroRef: StreakIntroModel?
        let engagement = makeEngagementModel(introShowing: { streakIntroRef?.presented != nil || shell.profileShown })
        settings.engagement = engagement
        NativeOnboardingPresenter.engagement = engagement
        settings.accessGate = AccessGate.shared
        let uninstallLock = UninstallLockModel(
            premium: { PurchaseService.shared.premiumIfAnswered },
            showPaywall: { [weak settings] in settings?.showPaywall() },
            shieldUp: { ShieldCoordinator.anyShieldUp() }
        )
        settings.uninstallLock = uninstallLock
        uninstallLockListener = PurchaseService.shared.listen { [weak uninstallLock] in uninstallLock?.refresh() }
        let streakIntro = StreakIntroModel(canPresent: { [weak tasks, weak firstUnlock, weak engagement] in
            !NativeRouter.isPresented && !NativeOnboardingPresenter.isPresented && !StarterPresenter.isPresented && !shell.profileShown
                && tasks?.celebrating != true && firstUnlock?.pending != true && engagement?.celebration.isEmpty != false
        })
        streakIntroRef = streakIntro
        ReviewPrompter.shared.wear = { [weak engagement] in engagement?.wear ?? .nothing }
        FeedbackPresenter.shared.isBusy = { [weak tasks, weak dailies, weak blocker, weak firstUnlock, weak engagement, weak streakIntro] in
            if shell.profileShown || shell.streakSaved != nil { return true }
            if let tasks, tasks.editor != nil || tasks.pendingUndo != nil || tasks.celebrating { return true }
            if let dailies, dailies.editor != nil || dailies.pendingUndo != nil { return true }
            if blocker?.scheduleForm != nil || firstUnlock?.pending == true || streakIntro?.presented != nil { return true }
            return engagement?.celebration.isEmpty == false
        }
        return ShellModels(
            tasks: tasks, dailies: dailies, blocker: blocker, firstUnlock: firstUnlock, settings: settings, engagement: engagement,
            streakIntro: streakIntro, reminderOffer: ReminderOffer(reminders: ShellReminders.scheduler)
        )
    }

    private static func makeEngagementModel(introShowing: @escaping @MainActor () -> Bool) -> EngagementModel {
        EngagementModel(
            calendarAccess: EventKitCalendarAccess(),
            readBlockedDays: { TaskLockShared.loadBlockedAttempts()?.days ?? [:] },
            canCelebrate: { !NativeRouter.isPresented && !NativeOnboardingPresenter.isPresented && !StarterPresenter.isPresented && !introShowing() },
            isQuiet: { FeedbackPresenter.shared.isQuiet },
            openSystemSettings: {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
        )
    }

    static func openHeaderPaywall() {
        headerPaywall()
    }

    private static func openPaywall(_ source: TasksPaywallThrottle.Source, paywall: ShellPaywall, throttle: TasksPaywallThrottle) {
        let decision = throttle.request(source, trigger: .user, now: Date().timeIntervalSince1970 * 1000)
        guard case let .open(throttled) = decision else { return }
        paywall.presentUserPaywall(source: source, throttled: throttled) { outcome in
            if case .dismissed = outcome { throttle.dismissed(source, now: Date().timeIntervalSince1970 * 1000) }
        }
    }

    private static func makeSettingsModel(shell: ShellModel, paywall: ShellPaywall, throttle: TasksPaywallThrottle, introGone: @escaping @MainActor () -> Void) -> SettingsModel {
        SettingsModel(
            reminders: ShellReminders.scheduler,
            appName: AppBrand.displayName,
            premiumName: PaywallText.premiumName,
            version: AppVersion.current,
            links: SettingsLinks(privacyPolicy: PaywallLinks.privacyPolicy, termsOfUse: PaywallLinks.termsOfUse, manageSubscription: PaywallLinks.manageSubscriptions, updatePayment: SettingsLinks.applePaymentMethod),
            isPremium: { PurchaseService.shared.isPremium },
            billingIssue: { PurchaseService.shared.billingIssue },
            premiumSource: { PurchaseService.shared.premiumSource },
            onShowPaywall: { openPaywall(.settings, paywall: paywall, throttle: throttle) },
            onShowIntro: {
                guard let shell = NativeRouter.shell else { return }
                NativeOnboardingPresenter.present(mode: .replay, from: shell, onGone: introGone)
            },
            onOpenWeeklyReport: { WeeklyReportPresenter.presentFromSettings(from: NativeRouter.shell) { _ in } },
            onReset: {
                ReviewPrompter.shared.appDataReset()
                guard let presenter = NativeRouter.shell else { return }
                shell.whenProfileCloses { FirstRunLaunch.presentOnboardingAfterReset(from: presenter) }
                let subscription = PurchaseService.shared.subscription
                Task { await PurchaseService.shared.reminders.reconcile(subscription: subscription) }
            },
            openURL: { UIApplication.shared.open($0) },
            export: { text, fileName in try await SettingsBackup.share(text, fileName: fileName) },
            pickBackup: { try? await SettingsBackup.pick() }
        )
    }

    private static func makeFirstUnlockWatch(shell: ShellModel, paywall: ShellPaywall, throttle: TasksPaywallThrottle) -> FirstUnlockWatch {
        FirstUnlockWatch(
            shields: {
                #if canImport(FamilyControls)
                return FirstUnlockWatch.Shields(task: TaskLockShared.isShielding(.tasks), other: TaskLockShared.isShielding(.schedule) || TaskLockShared.isShielding(.focus))
                #else
                return FirstUnlockWatch.Shields(task: false, other: false)
                #endif
            },
            isPremium: { PurchaseService.shared.isPremium || AccessGate.shared.isHard },
            onboardingVisible: { NativeOnboardingPresenter.isPresented || StarterPresenter.isPresented },
            isActive: { UIApplication.shared.applicationState == .active },
            offer: { opened in
                guard !NativeRouter.isPresented, !NativeOnboardingPresenter.isPresented else { return opened(false) }
                let now = Date().timeIntervalSince1970 * 1000
                let decision = throttle.request(.firstUnlock, trigger: .proactive, now: now)
                guard case let .open(throttled) = decision else { return opened(false) }
                paywall.presentFirstUnlock(throttled: throttled, onShown: { shown in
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
        model.onUnlockDay = { ReviewPrompter.shared.noteUnlock() }
        return model
    }
}

@MainActor
private final class ShellPaywall: TasksPaywall, ItemsPaywall {
    func presentLimitPaywall(trigger: TasksPaywallThrottle.Trigger, throttled: Int, withoutLockingLabel: String?, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void) {
        presentLimitPaywall(source: .locking, trigger: trigger, throttled: throttled, withoutLockingLabel: withoutLockingLabel, completion: completion)
    }

    func presentLimitPaywall(source: TasksPaywallThrottle.Source, trigger: TasksPaywallThrottle.Trigger, throttled: Int, withoutLockingLabel: String?, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void) {
        var payload: [String: Any] = [
            "source": source.rawValue,
            "trigger": trigger.rawValue,
            "throttled": throttled,
        ]
        if let withoutLockingLabel {
            payload["withoutLocking"] = ["label": withoutLockingLabel]
        }
        present(payload, completion: completion)
    }

    func presentFirstUnlock(throttled: Int, onShown: @escaping @MainActor (Bool) -> Void, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void) {
        let payload: [String: Any] = [
            "source": TasksPaywallThrottle.Source.firstUnlock.rawValue,
            "trigger": TasksPaywallThrottle.Trigger.proactive.rawValue,
            "throttled": throttled,
        ]
        present(payload, onShown: onShown, completion: completion)
    }

    func presentUserPaywall(source: TasksPaywallThrottle.Source, throttled: Int, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void) {
        let payload: [String: Any] = [
            "source": source.rawValue,
            "trigger": TasksPaywallThrottle.Trigger.user.rawValue,
            "throttled": throttled,
        ]
        present(payload, completion: completion)
    }

    func presentStatsPaywall(itemType: String, throttled: Int, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void) {
        let payload: [String: Any] = [
            "source": TasksPaywallThrottle.Source.stats.rawValue,
            "trigger": TasksPaywallThrottle.Trigger.user.rawValue,
            "itemType": itemType,
            "throttled": throttled,
        ]
        present(payload, completion: completion)
    }

    private func present(_ payload: [String: Any], onShown: @escaping @MainActor (Bool) -> Void = { _ in }, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void) {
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

    private static func outcome(_ resolution: PaywallActions.Resolution) -> TasksModel.PaywallOutcome? {
        switch resolution.outcome {
        case .failed: return nil
        case .converted: return .converted
        case .dismissed: return .dismissed(resolution.via == .withoutLocking ? .withoutLocking : .close)
        }
    }
}

@MainActor
private final class ShellTasksShell: TasksShell {
    let shell: ShellModel

    init(shell: ShellModel) {
        self.shell = shell
    }

    func openBlockerTab() {
        shell.navigate(to: .blocks)
    }
}

@MainActor
final class ShellBlockerScreenTime: BlockerScreenTime {
    static let shared = ShellBlockerScreenTime()

    private init() {}

    func status() -> ShieldSync.Status {
        ShieldCoordinator.status()
    }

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

    func chooseApps(type: BlockerRules.PickerType, addsOnly: Bool, completion: @escaping @MainActor (Int) -> Void) {
        #if canImport(FamilyControls)
        let key = type == .focus ? TaskLockShared.focusSelectionKey : TaskLockShared.selectionKey
        ScreenTimeAccess.presentPicker(key: key, addsOnly: addsOnly, from: NativeRouter.shell) { count in
            MainActor.assumeIsolated { completion(count) }
        }
        #else
        completion(0)
        #endif
    }

    func setEnabled(_ value: Bool) {
        if !value { ShieldCoordinator.shared.stopBlocking() }
    }

    func startEmergencyPass(minutes: Int) {
        ShieldCoordinator.shared.startEmergencyPass(minutes: minutes)
    }

    func startFocus(id: String, endsAt: String, tryNow: Bool) -> BlockerFocusStart {
        do {
            try ShieldCoordinator.shared.startFocus(id: id, endsAt: endsAt, seedFromMain: tryNow)
            return .started
        } catch ShieldCoordinatorFailure.focusEndRefused("full") {
            return .noRoom
        } catch {
            return .needsApps
        }
    }

    func cancelFocus(id: String) {
        ShieldCoordinator.shared.cancelFocus()
    }
}

@MainActor
final class ItemsDrivers {
    private let shell: ShellModel
    private let dailies: DailiesModel
    private let firstUnlock: FirstUnlockWatch
    private var premiumListener: PurchaseService.Listener?
    private var lastPremium: Bool
    private var observers: [NSObjectProtocol] = []
    private static let syncWaitSeconds = 10.0
    private var freezeDay = ""
    private var freezeCheck: Task<Void, Never>?
    private var dayClock: Timer?

    init(shell: ShellModel, dailies: DailiesModel, firstUnlock: FirstUnlockWatch) {
        self.shell = shell
        self.dailies = dailies
        self.firstUnlock = firstUnlock
        lastPremium = PurchaseService.shared.isPremium
    }

    func start() {
        runFreezes()
        firstUnlock.start()
        drainWidgetTaps()
        ShellReminders.scheduler.start()
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.runFreezes()
                self?.drainWidgetTaps()
                self?.firstUnlock.step()
                Task { await ShellReminders.scheduler.appBecameActive() }
            }
        })
        observers.append(center.addObserver(forName: .tasklockShieldsChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.firstUnlock.step() }
        })
        observers.append(center.addObserver(forName: UIApplication.significantTimeChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.runFreezesIfNewDay() }
        })
        dayClock = Timer.scheduledTimer(withTimeInterval: TasksModel.clockTickSeconds, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.runFreezesIfNewDay()
                self?.firstUnlock.step()
            }
        }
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

    private func runFreezes() {
        let today = TasksFormat.localDay(Date())
        freezeDay = today
        guard freezeCheck == nil, !AccessGate.shared.closed, FreezeDriver.isDue(today: today, isPremium: PurchaseService.shared.isPremium) else { return }
        freezeCheck = Task { [weak self] in
            await CloudSync.shared.fetchLatest(within: Self.syncWaitSeconds)
            self?.freezeCheck = nil
            self?.spendFreezes()
        }
    }

    private func spendFreezes() {
        let today = TasksFormat.localDay(Date())
        freezeDay = today
        let outcome = FreezeDriver.run(today: today, isPremium: PurchaseService.shared.isPremium)
        guard outcome.announces else { return }
        let note = StreakSavedText.note(count: outcome.applied.count, freezesLeft: outcome.freezesLeft)
        shell.streakSaved = StreakSavedNote(title: note.title, body: note.body)
    }

    private func runFreezesIfNewDay() {
        guard TasksFormat.localDay(Date()) != freezeDay else { return }
        runFreezes()
    }

    private func drainWidgetTaps() {
        let taps = TaskLockShared.takeWidgetCompletions().map { WidgetCompletionRules.Tap(itemId: $0.itemId, at: $0.at) }
        guard !taps.isEmpty else { return }
        let outcome = WidgetDrain.apply(taps)
        if let raw = outcome.landingTab, TodaySection(rawValue: raw) != nil {
            shell.openToday()
        }
        if let id = outcome.scanDailyId {
            shell.whenProfileCloses { [dailies] in dailies.openScanner(forDailyId: id) }
        }
    }
}

@MainActor
final class ShellReminders: DailiesNotifications {
    static let shared = ShellReminders()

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

    func enableReminders() {
        Task { await Self.scheduler.setEnabled(true, source: .prompt) }
    }
}

@MainActor
final class UIKitHaptics: TasksHaptics, BlockerHaptics {
    func tick() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func delete() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    func hapticWarning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}
