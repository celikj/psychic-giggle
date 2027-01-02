import SwiftUI
import UIKit
import TaskLockKit
#if canImport(FamilyControls)
import FamilyControls
#endif

@MainActor
final class AppOnboardingServices: OnboardingServices {
    let appName = AppBrand.displayName

    weak var presenter: UIViewController?
    var onClose: (_ then: @escaping () -> Void) -> Void = { $0() }

    private let telemetry = Telemetry.shared

    var version: String { AppVersion.current }
    var isMac: Bool { DeviceKind.isMac }

    var authorization: ScreenTimeAuthorization {
        #if canImport(FamilyControls)
        ScreenTimeAuthorization(rawValue: ScreenTimeAccess.authorization) ?? .notDetermined
        #else
        .unavailable
        #endif
    }

    var selectionCount: Int {
        #if canImport(FamilyControls)
        ScreenTimeAccess.mainSelectionCount
        #else
        0
        #endif
    }

    var taskShieldUp: Bool {
        #if canImport(FamilyControls)
        TaskLockShared.isShielding(.tasks)
        #else
        false
        #endif
    }

    var paywallApplies: Bool {
        !PurchaseService.shared.isPremium && PurchaseService.shared.answered && !AccessGate.shared.isHard
    }

    var isSubscriber: Bool { PurchaseService.shared.isPremium }

    var canAskForReminders: Bool {
        ShellReminders.shared.canAskForReminders
    }

    var canOfferCalendarLock: Bool {
        guard let engagement = NativeOnboardingPresenter.engagement, !engagement.calendar.enabled else { return false }
        return engagement.calendarState == .notDetermined || engagement.calendarState == .granted
    }

    var calendarEvents: [CalendarLockEvent] { NativeOnboardingPresenter.engagement?.calendarEvents ?? [] }

    func turnOnCalendarLock() async -> Bool {
        guard let engagement = NativeOnboardingPresenter.engagement else { return false }
        await engagement.setCalendarLock(true, source: "onboarding")
        return engagement.calendar.enabled
    }

    func requestAccess() async -> ScreenTimeAuthResult {
        #if canImport(FamilyControls)
        telemetry.track(.screenTimeAuthRequested, ["source": "onboarding"])
        var approved = false
        var code: String?
        let asked = Date()
        let prompt = PromptClock()
        let observer = NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { _ in
            if prompt.ms == nil { prompt.ms = (Date().timeIntervalSince(asked) * 1000).rounded() }
        }
        let back = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            if prompt.ms != nil { prompt.back = Date() }
        }
        defer {
            NotificationCenter.default.removeObserver(observer)
            NotificationCenter.default.removeObserver(back)
        }
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            approved = true
        } catch {
            code = ScreenTimeAccess.authorizationErrorCode(error)
        }
        let waited: TelemetryProp? = prompt.ms.map { .number($0) }
        let answered: TelemetryProp? = prompt.back.map { .number((Date().timeIntervalSince($0) * 1000).rounded()) }
        let statusAfter = ScreenTimeAuthorization(rawValue: ScreenTimeAccess.authorization) ?? .notDetermined
        ShieldCoordinator.shared.authorizationAnswered()
        let result = ScreenTimeAuthClassifier.classify(approved: approved, errorCode: code, statusAfter: statusAfter, appName: appName)
        switch result.outcome {
        case .granted:
            telemetry.track(.screenTimeAuthGranted, ["source": "onboarding", "prompt_ms": waited, "answer_ms": answered])
        case .denied:
            telemetry.track(.screenTimeAuthDenied, ["source": "onboarding", "code": result.code.map(TelemetryProp.string), "prompt_ms": waited, "answer_ms": answered])
        case .failed, .unavailable:
            telemetry.track(.screenTimeAuthFailed, ["source": "onboarding", "code": .string(result.code ?? result.outcome.rawValue), "prompt_ms": waited, "answer_ms": answered])
        }
        return result
        #else
        return ScreenTimeAuthResult(outcome: .unavailable, code: "unavailable")
        #endif
    }

    func chooseApps() async -> Int {
        #if canImport(FamilyControls)
        let hadSelection = ScreenTimeAccess.mainSelectionCount > 0
        let count: Int = await withCheckedContinuation { continuation in
            ScreenTimeAccess.presentPicker(key: TaskLockShared.selectionKey, addsOnly: NativeOnboardingPresenter.keepsApps(), from: presenter) { count in
                continuation.resume(returning: count)
            }
        }
        if count > 0 {
            telemetry.track(.screenTimeAppsSelected, ["source": "onboarding", "type": "tasks", "count": .number(Double(count))])
        } else {
            telemetry.track(.screenTimeAppsPickerDismissed, ["source": "onboarding", "type": "tasks"])
        }
        _ = try? BlockerBridge.carryOut(.appsChosen(count: count, hadSelection: hadSelection), shield: ShellBlockerScreenTime.shared)
        return count
        #else
        return 0
        #endif
    }

    func showPaywall() async {
        guard let presenter else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            var resumed = false
            let done: @MainActor () -> Void = {
                guard !resumed else { return }
                resumed = true
                continuation.resume()
            }
            PaywallPresenter.presentOverReport(
                payload: ["source": "onboarding", "trigger": "proactive", "throttled": 0],
                from: presenter,
                onGone: {
                    MainActor.assumeIsolated {
                        TasksEnvironment.paywallThrottle.pauseOffers(now: Date().timeIntervalSince1970 * 1000)
                        done()
                    }
                },
                completion: { resolution in
                    guard resolution.outcome == .failed else { return }
                    done()
                }
            )
        }
    }

    func restorePurchases() async -> PurchaseRules.RestoreResult {
        await PurchaseService.shared.restore()
    }

    func turnOnReminders() async {
        _ = await ShellReminders.scheduler.setEnabled(true, source: .onboarding)
    }

    func saveFirstItem(title: String, daily: Bool, time: String, fromSuggestion suggestion: Bool) async throws {
        let id = UUID().uuidString
        let store = PersistedStore.shared
        if daily {
            let dailyJSON: [String: Any] = [
                "type": "add", "id": id,
                "daily": ["title": title, "emoji": "🎯", "targetDays": [0, 1, 2, 3, 4, 5, 6], "time": time, "isLocking": true],
                "source": suggestion ? "chip" : "form", "userSet": true,
            ]
            let request = try ItemsBridge.request(kind: "daily", action: JSONSerialization.data(withJSONObject: dailyJSON))
            try ItemsBridge.carryOut(request)
        } else {
            let today = TasksFormat.localDay(Date())
            let result = try TaskRules.apply(.add(id: id, title: title, isLocking: true, date: today, source: suggestion ? "chip" : "form", userSet: true), to: store)
            Telemetry.shared.track(result)
        }
        Telemetry.shared.track(try? BlockerRules.enableForFirstItem(selectionCount: selectionCount, in: store))
    }

    func setMilestones(_ attributes: [String: String]) {
        RevenueAttributes.setOnce(attributes)
    }

    func askToTrack() {
        AdAttribution.shared.askInSetup()
    }

    func finish(_ result: FirstRunCompletion.Result) {
        let next = FirstRunFinish.complete(result)
        let leave: @MainActor () -> Void = { [onClose = self.onClose] in
            onClose {
                MainActor.assumeIsolated { FirstRunFinish.follow(next) }
            }
        }
        let gate = AccessGate.shared
        gate.refresh()
        guard gate.closed, let presenter else {
            if gate.group == nil || gate.isHard { Task { await PurchaseService.shared.refresh() } }
            leave()
            return
        }
        AccessWall.presentAfterSetup(over: presenter, then: leave)
    }

    func close() {
        onClose {}
    }

    func requestReview() -> Bool {
        ReviewPrompter.shared.requestFromOnboarding()
    }

    func open(_ url: URL) {
        UIApplication.shared.open(url)
    }
}

@MainActor
enum NativeOnboardingPresenter {
    private static weak var current: UIViewController?
    static var keepsApps: @MainActor () -> Bool = { false }
    static weak var engagement: EngagementModel?

    static var isPresented: Bool { current != nil }

    static func present(mode: OnboardingMode, from presenter: UIViewController, onGone: @escaping @MainActor () -> Void = {}, completion: @escaping (Bool) -> Void = { _ in }) {
        guard current == nil else { return completion(true) }
        let services = AppOnboardingServices()
        let model = OnboardingModel(mode: mode, services: services)
        let host: UIViewController
        if mode == .replay {
            host = PullDownHost(OnboardingScreen(model: model)) { [weak model] in model?.leaveReplay() }
        } else {
            host = UIHostingController(rootView: OnboardingScreen(model: model))
            host.modalPresentationStyle = .fullScreen
            host.isModalInPresentation = true
        }
        host.overrideUserInterfaceStyle = .dark
        services.presenter = host
        var left = false
        services.onClose = { [weak host] then in
            guard !left else { return }
            left = true
            current = nil
            ReviewPrompter.shared.setOnboardingOpen(false)
            onGone()
            let next = {
                then()
                NativeBarcodeScanner.presentKept()
                DismissReasonPresenter.shared.presentPendingIfDue()
            }
            guard let host, (host as? PullDownHost)?.isPulledDown != true else { return next() }
            host.dismiss(animated: true, completion: next)
        }
        current = host
        var top = presenter
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        var answered = false
        let answer: (Bool) -> Void = { shown in
            guard !answered else { return }
            answered = true
            if shown {
                ReviewPrompter.shared.setOnboardingOpen(true)
            } else {
                current = nil
            }
            completion(shown)
        }
        top.present(host, animated: true) {
            answer(host.presentingViewController != nil)
        }
        if top.presentedViewController !== host { answer(false) }
    }
}

@MainActor
enum FirstRunFinish {
    static func liveStatus() -> FirstRunCompletion.Status {
        #if canImport(FamilyControls)
        let screenTime = ScreenTimeAccess.authorization
        let appsSelected = ScreenTimeAccess.mainSelectionCount > 0
        #else
        let screenTime = "unavailable"
        let appsSelected = false
        #endif
        return FirstRunCompletion.Status(screenTime: screenTime, appsSelected: appsSelected, blockingOn: PersistedStore.shared.value(Bool.self, for: .screenTimeEnabled) ?? false)
    }

    static func complete(_ result: FirstRunCompletion.Result) -> FirstRunCompletion.Next {
        let next = FirstRunCompletion.complete(result, status: liveStatus())
        if next != .alreadyDone { AdAttribution.shared.reached(.setupFinished) }
        return next
    }

    static func follow(_ next: FirstRunCompletion.Next) {
        switch next {
        case .land:
            ShellModel.shared.openToday()
        case .starter:
            StarterPresenter.present()
        case .stay, .alreadyDone:
            break
        }
        AdAttribution.shared.setupClosed()
    }
}

@MainActor
enum StarterPresenter {
    private(set) static var isPresented = false
    private static var due = false

    static func present() {
        guard !isPresented else { return }
        isPresented = true
        let model = StarterModel(questions: StarterText.questions, isPremium: { PurchaseService.shared.isPremium }, haptics: TasksEnvironment.haptics)
        weak var shown: UIViewController?
        let done: @MainActor () -> Void = {
            let section = FirstRunCompletion.finishStarter()
            isPresented = false
            ReviewPrompter.shared.setOnboardingOpen(false)
            guard let host = shown else {
                DismissReasonPresenter.shared.presentPendingIfDue()
                return
            }
            NativeRouter.didDismiss(host)
            host.dismiss(animated: true) {
                DismissReasonPresenter.shared.presentPendingIfDue()
            }
            if section != nil { ShellModel.shared.openToday() }
        }
        let host = UIHostingController(rootView: StarterScreen(model: model, onDone: done).environment(\.wideLayout, UIDevice.current.userInterfaceIdiom == .pad))
        host.modalPresentationStyle = .fullScreen
        host.isModalInPresentation = true
        shown = host
        NativeRouter.present(host, from: NativeRouter.shell) { presented in
            guard !presented else {
                due = false
                ReviewPrompter.shared.setOnboardingOpen(true)
                return
            }
            isPresented = false
            due = true
        }
    }

    static func presentIfDue() {
        guard due else { return }
        guard !isPresented else { return }
        let store = PersistedStore.shared
        let dailies = store.list(Daily.self, for: .dailies).map { $0.items.count + $0.unreadableCount } ?? 0
        let wanted = FirstRunFlags.read(.onboarded, in: store) == true
            && !(FirstRunFlags.read(.starterDone, in: store) ?? false)
            && dailies == 0
        guard wanted else {
            due = false
            return
        }
        present()
    }
}

private final class PromptClock: @unchecked Sendable {
    var ms: Double?
    var back: Date?
}
