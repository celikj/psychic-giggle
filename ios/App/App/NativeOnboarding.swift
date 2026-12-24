import SwiftUI
import UIKit
import TaskLockKit
#if canImport(FamilyControls)
import FamilyControls
#endif

// The native onboarding's app side (roadmap P2-04b3; P3-22). The screens and
// their model are the kit's (`OnboardingScreens.swift`, `OnboardingModel.swift`,
// over the rules of `OnboardingFlow`), and this file is what only the app can
// do for them (`AppOnboardingServices`, the kit's `OnboardingServices`):
// Screen Time, the app picker, the paywall and its restore, the reminders,
// the review request, and the end of a first run. The events are sent here,
// through `Telemetry.shared`, with the props React sent.
//
// `NativeOnboardingPresenter.present` shows it, at launch (`FirstRunLaunch`)
// for a first run and as a replay from settings.

/// What only the app can do for the first run (P3-22). The kit's model asks; this does.
@MainActor
final class AppOnboardingServices: OnboardingServices {
    let appName = AppBrand.displayName

    /// Where the app picker and the paywall are presented from.
    weak var presenter: UIViewController?
    /// Takes the cover down, then runs `then` (on the main thread) once it is gone.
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

    /// Not a subscriber, and the store has answered: a subscriber who reinstalled reads as free until then.
    var paywallApplies: Bool {
        !PurchaseService.shared.isPremium && PurchaseService.shared.answered
    }

    var isSubscriber: Bool { PurchaseService.shared.isPremium }

    var canAskForReminders: Bool {
        ShellReminders.shared.canAskForReminders
    }

    // MARK: Screen Time

    func requestAccess() async -> ScreenTimeAuthResult {
        #if canImport(FamilyControls)
        telemetry.track(.screenTimeAuthRequested, ["source": "onboarding"])
        var approved = false
        var code: String?
        // How long iOS took to put its prompt up: the app resigns active when the sheet covers it.
        // Absent when no prompt showed (an answer straight away, or an error).
        let asked = Date()
        let prompt = PromptClock()
        let observer = NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { _ in
            if prompt.ms == nil { prompt.ms = (Date().timeIntervalSince(asked) * 1000).rounded() }
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            approved = true
        } catch {
            code = ScreenTimeAccess.authorizationErrorCode(error)
        }
        let waited: TelemetryProp? = prompt.ms.map { .number($0) }
        let statusAfter = ScreenTimeAuthorization(rawValue: ScreenTimeAccess.authorization) ?? .notDetermined
        // The answer may be new (P3-04b): the schedules waited for a definite
        // one (step 4) and the shields for an approval (step 5).
        ShieldCoordinator.shared.authorizationAnswered()
        let result = ScreenTimeAuthClassifier.classify(approved: approved, errorCode: code, statusAfter: statusAfter, appName: appName)
        switch result.outcome {
        case .granted:
            telemetry.track(.screenTimeAuthGranted, ["source": "onboarding", "prompt_ms": waited])
        case .denied:
            telemetry.track(.screenTimeAuthDenied, ["source": "onboarding", "code": result.code.map(TelemetryProp.string), "prompt_ms": waited])
        case .failed, .unavailable:
            telemetry.track(.screenTimeAuthFailed, ["source": "onboarding", "code": .string(result.code ?? result.outcome.rawValue), "prompt_ms": waited])
        }
        return result
        #else
        return ScreenTimeAuthResult(outcome: .unavailable, code: "unavailable")
        #endif
    }

    func chooseApps() async -> Int {
        #if canImport(FamilyControls)
        let hadSelection = ScreenTimeAccess.mainSelectionCount > 0
        // The picker's completion runs once, on the main thread, when its sheet is gone.
        let count: Int = await withCheckedContinuation { continuation in
            ScreenTimeAccess.presentPicker(key: TaskLockShared.selectionKey, from: presenter) { count in
                continuation.resume(returning: count)
            }
        }
        if count > 0 {
            telemetry.track(.screenTimeAppsSelected, ["source": "onboarding", "type": "tasks", "count": .number(Double(count))])
        } else {
            telemetry.track(.screenTimeAppsPickerDismissed, ["source": "onboarding", "type": "tasks"])
        }
        // Blocking turns on after a first selection (P3-04b's Blocker bridge owns tl_screentime_enabled).
        _ = try? BlockerBridge.carryOut(.appsChosen(count: count, hadSelection: hadSelection), shield: ShellBlockerScreenTime.shared)
        return count
        #else
        return 0
        #endif
    }

    // MARK: The paywall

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
                payload: ["source": "onboarding", "trigger": "proactive", "throttled": 0, "sessionViews": 0],
                from: presenter,
                onGone: {
                    MainActor.assumeIsolated { done() }
                },
                completion: { resolution in
                    // No cover appeared: on at once (`onGone` never runs for it).
                    guard resolution.outcome == .failed else { return }
                    done()
                }
            )
        }
    }

    func restorePurchases() async -> PurchaseRules.RestoreResult {
        await PurchaseService.shared.restore()
    }

    // MARK: The reminders

    func turnOnReminders() async {
        _ = await ShellReminders.scheduler.setEnabled(true, source: .onboarding)
    }

    // MARK: The first locking task

    /// The first item, through the same rules and the one writer of its key, with the same `source` and `user_set` as before. The events the write causes are sent once, by the writer.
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
    }

    // MARK: Milestones and the end

    func setMilestones(_ attributes: [String: String]) {
        RevenueAttributes.setOnce(attributes)
    }

    func finish(_ result: FirstRunCompletion.Result) {
        let next = FirstRunFinish.complete(result)
        onClose {
            MainActor.assumeIsolated { FirstRunFinish.follow(next) }
        }
    }

    func close() {
        onClose {}
    }

    // MARK: The review request

    func requestReview() -> Bool {
        ReviewPrompter.shared.requestFromOnboarding()
    }

    func open(_ url: URL) {
        UIApplication.shared.open(url)
    }
}

// MARK: - Presentation

/// Shows the native onboarding full screen over the app. Called at launch
/// when a first run is due (`FirstRunLaunch`, once the backup check says
/// onboarding may start) and for a replay from settings.
@MainActor
enum NativeOnboardingPresenter {
    private static weak var current: UIViewController?

    /// On screen, or on its way there.
    static var isPresented: Bool { current != nil }

    /// `completion` says whether it is on screen: false if iOS refused to present it.
    static func present(mode: OnboardingMode, from presenter: UIViewController, completion: @escaping (Bool) -> Void = { _ in }) {
        guard current == nil else { return completion(true) }
        let services = AppOnboardingServices()
        let model = OnboardingModel(mode: mode, services: services)
        let host = UIHostingController(rootView: OnboardingScreen(model: model))
        host.modalPresentationStyle = .fullScreen
        host.isModalInPresentation = true
        // The first run is dark whatever the Appearance setting says (Ali's choice of 2026-12-20), and so is anything presented from it.
        host.overrideUserInterfaceStyle = .dark
        services.presenter = host
        services.onClose = { [weak host] then in
            current = nil
            ReviewPrompter.shared.setOnboardingOpen(false)
            guard let host else {
                then()
                DismissReasonPresenter.shared.presentPendingIfDue()
                return
            }
            host.dismiss(animated: true) {
                then()
                // A dismiss-reason question that waited behind the onboarding is asked for now that it is gone, as after the weekly report. Asked for before, it was presented from the onboarding still on screen and went with it, back to the next foreground (the final audit's F7).
                DismissReasonPresenter.shared.presentPendingIfDue()
            }
        }
        current = host
        // Over whatever the app has on screen (an alert, a sheet).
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
        // UIKit sets this at once when it accepts; a refusal (another
        // presentation under way) may never call the completion above.
        if top.presentedViewController !== host { answer(false) }
    }
}

// MARK: - The end of a first run (P3-02b)

/// What follows a first run, natively: `FirstRunCompletion` with the live Screen Time readings, then the landing tab or the routine builder.
@MainActor
enum FirstRunFinish {
    /// `onboarding_completed`'s live readings, as the web layer read them at the end: the authorization, whether apps are chosen, and the blocking switch (`tl_screentime_enabled`, `BlockerWriters`' to write).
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

    /// The event and the flags, now.
    static func complete(_ result: FirstRunCompletion.Result) -> FirstRunCompletion.Next {
        FirstRunCompletion.complete(result, status: liveStatus())
    }

    /// Once the onboarding is off screen: the landing tab, or the routine builder, which keeps `onboardingVisible` true (`TasksEnvironment`) so the first-unlock offer and the day-7 report hold back until it closes.
    static func follow(_ next: FirstRunCompletion.Next) {
        switch next {
        case .land(let section):
            ShellModel.shared.open(section)
        case .starter:
            StarterPresenter.present()
        case .stay, .alreadyDone:
            break
        }
    }
}

/// Shows the first-run routine builder (`StarterScreen`, P3-02b) full screen over the shell: in place of web `StarterSetup`, after a first run without a first item.
@MainActor
enum StarterPresenter {
    /// On screen, or on its way there.
    private(set) static var isPresented = false
    /// A builder whose presentation was refused (a cover was up): due at the next foreground, as long as the first run still asks for it (`presentIfDue`). In memory only: a kill drops it, as it dropped the builder before (review 6215581983, note 5).
    private static var due = false

    static func present() {
        guard !isPresented else { return }
        isPresented = true
        // Its tick and success haptics go through the app's one haptics, as the tabs' do (the final audit's F20).
        let model = StarterModel(questions: StarterText.questions, isPremium: { PurchaseService.shared.isPremium }, haptics: TasksEnvironment.haptics)
        weak var shown: UIViewController?
        let done: @MainActor () -> Void = {
            // `finishStarter`: the flag, then the landing tab once the dailies are there.
            let section = FirstRunCompletion.finishStarter()
            isPresented = false
            ReviewPrompter.shared.setOnboardingOpen(false)
            guard let host = shown else {
                DismissReasonPresenter.shared.presentPendingIfDue()
                return
            }
            // The router is told first, so that the question below can be presented; it waits for the builder's dismissal to be over (the final audit's F7).
            NativeRouter.didDismiss(host)
            host.dismiss(animated: true) {
                DismissReasonPresenter.shared.presentPendingIfDue()
            }
            if let section { ShellModel.shared.open(section) }
        }
        let host = UIHostingController(rootView: StarterScreen(model: model, onDone: done).environment(\.wideLayout, UIDevice.current.userInterfaceIdiom == .pad))
        host.modalPresentationStyle = .fullScreen
        host.isModalInPresentation = true
        shown = host
        NativeRouter.present(host, from: NativeRouter.shell) { presented in
            guard !presented else {
                // On screen, however it came here: nothing is due any more.
                due = false
                ReviewPrompter.shared.setOnboardingOpen(true)
                return
            }
            // Another cover is up: no builder this time, and nothing recorded (`tl_starter_done` stays unset). It is due at the next foreground.
            isPresented = false
            due = true
        }
    }

    /// The app came to the foreground: a builder that was refused is presented now, while the first run still asks for it. That rule is restated here from `FirstRunCompletion.complete` (`tl_onboarded` set, `tl_starter_done` not set and no daily) and must be kept in step with it — a kit call would be the cleaner shape, but it is documented, not wired (review 6236089994, finding 5). A cover up or the onboarding wait as they do for a first presentation: the builder stays due. The first run no longer asking for it clears the debt, so a builder is never shown that the user was not owed.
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

/// When Screen Time's prompt covered the app, in milliseconds after the ask. Written once, on the main queue, by the resign-active observer.
private final class PromptClock: @unchecked Sendable {
    var ms: Double?
}
