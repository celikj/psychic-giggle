import StoreKit
import SwiftUI
import TaskLockKit
import UIKit

// The App Store review prompt's app side (roadmap P1-17, natively P3-08):
// the app's live readings around the kit's `ReviewPromptWatch`, and the
// request itself, which was the Screen Time plugin's `requestReview` until
// the plugin went with Capacitor. `TasksModel` reports the unlock moment
// (the celebration), the cover presenters report what is open and when it
// closes, and the watch pulls the readings fresh when it considers a
// request. Since P3-20 the moment opens the kit's rating sheet
// (`PreRatingSheet`) first, presented here over whatever is on top; its
// "Rate on the App Store" makes the request (`requestFromSheet`). iOS decides
// whether its prompt appears and never says, so `review_prompt_requested`
// counts requests, not prompts.

/// The review prompt's one driver per app.
@MainActor
final class ReviewPrompter {
    static let shared = ReviewPrompter()

    /// The watch, built at first use: its readings close over `self`, and a
    /// stored property may not hand `self` out while the instance is still
    /// being initialized (`readLive` reads this app's live state).
    private lazy var watch = ReviewPromptWatch(
        store: .shared,
        telemetry: .shared,
        now: { Date() },
        // Three parts, as the web build stored it from `package.json`: a request made on `1.1.0` is on the same version as the native `1.1` (the final audit's F12).
        version: { AppVersion.current },
        errorAt: { Telemetry.shared.lastErrorAtMs },
        readLive: { [weak self] in self?.live() ?? .empty },
        ask: { Self.requestStoreReview() },
        presentSheet: { [weak self] in self?.presentSheet() ?? false }
    )
    /// The rating sheet on screen, so a second moment never stacks another.
    private weak var sheetHost: UIViewController?
    /// The three covers the web layer counted into its `paywallOpen` (App.tsx): a paywall (the tabs', the first-unlock offer's, Settings', the one over the report), the weekly report itself, and the dismiss-reason question.
    private var paywallOpen = false
    private var reportOpen = false
    private var questionOpen = false
    /// The native onboarding or the routine builder is on screen.
    private var onboardingOpen = false

    private init() {}

    /// Whether any of the covers the rules care about is up.
    private var coverOpen: Bool { paywallOpen || reportOpen || questionOpen }

    /// The reading as the rules want it now. The lock state and the day are read from the store; the shields from the App Group's own records, which is more than the web layer could see (it used the status flags as a stand-in for "may have just come from a block screen").
    private func live() -> ReviewPromptWatch.Live {
        let date = Date()
        let today = TasksFormat.localDay(date)
        let store = PersistedStore.shared
        let tasks = store.list(ToDo.self, for: .tasks)?.items ?? []
        let dailies = store.list(Daily.self, for: .dailies)?.items ?? []
        let lock = TaskRules.lockState(tasks: tasks, dailies: dailies, today: today, weekday: TasksFormat.weekday(date), nowMinutes: TasksFormat.minutesOfDay(date))
        #if canImport(FamilyControls)
        let shieldOn = !lock.allLockingDone
            || TaskLockShared.isShielding(.tasks)
            || TaskLockShared.isShielding(.schedule)
            || TaskLockShared.isShielding(.focus)
        #else
        let shieldOn = !lock.allLockingDone
        #endif
        return ReviewPromptWatch.Live(
            paywallOpen: coverOpen,
            onboardingVisible: onboardingOpen,
            shieldOn: shieldOn,
            allLockingDone: lock.allLockingDone,
            today: today
        )
    }

    // MARK: The moments

    /// The day's locking items are all done and the apps unlocked (the celebration): the web layer's `review.noteUnlock()`.
    func noteUnlock() {
        watch.noteUnlock()
    }

    /// A paywall cover (including the one over the weekly report) opened or closed. The close stamps the quiet window's start.
    func setPaywallOpen(_ open: Bool) {
        set(\.paywallOpen, open) { [watch] in watch.notePaywallClosed() }
    }

    /// The weekly report's cover opened or closed.
    func setReportOpen(_ open: Bool) {
        set(\.reportOpen, open) { [watch] in watch.notePaywallClosed() }
    }

    /// The dismiss-reason question opened or closed.
    func setQuestionOpen(_ open: Bool) {
        set(\.questionOpen, open) { [watch] in watch.notePaywallClosed() }
    }

    /// The native onboarding or the routine builder opened or closed. The close stamps the onboarding quiet window's start.
    func setOnboardingOpen(_ open: Bool) {
        set(\.onboardingOpen, open) { [watch] in watch.noteOnboardingClosed() }
    }

    /// The first run's rating ask (P3-22): the kit's watch asks iOS, records the request and reports it with its own trigger, `first_lock`. It comes by Ali's choice, right after the lock was seen working, and outside the rules below (which wait for unlock days): the once-per-version rule holds for it too.
    func requestFromOnboarding() -> Bool {
        watch.requestFromOnboarding()
    }

    /// Applies the new value; the fall from the last open cover stamps its close, as the web's closedAt effects did.
    ///
    /// By key path, not `inout`: `coverOpen` reads the same flag, and reading a property while it is passed `inout` is an exclusivity violation, which stops the app (seen closing the first run's paywall on a simulator).
    private func set(_ flag: ReferenceWritableKeyPath<ReviewPrompter, Bool>, _ open: Bool, stamp: () -> Void) {
        let was = self[keyPath: flag]
        self[keyPath: flag] = open
        if was, !open, !coverOpen {
            stamp()
        }
    }

    // MARK: The rating sheet (P3-20)

    /// Presents the rating sheet over the top view controller of the foreground-active scene; answers whether it went up. Nothing is presented over a controller that is still coming or going, or while a sheet is already up.
    private func presentSheet() -> Bool {
        guard sheetHost == nil,
              let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene,
              var top = scene.windows.first(where: \.isKeyWindow)?.rootViewController else { return false }
        while let presented = top.presentedViewController { top = presented }
        guard !top.isBeingPresented, !top.isBeingDismissed else { return false }
        let model = PreRatingModel(
            appName: AppBrand.displayName,
            version: AppVersion.current,
            requestReview: { [weak self] in self?.watch.requestFromSheet() ?? false },
            openURL: { UIApplication.shared.open($0) },
            close: { [weak self] in self?.sheetHost?.dismiss(animated: true) }
        )
        let host = UIHostingController(rootView: PreRatingSheet(model: model))
        host.modalPresentationStyle = .pageSheet
        if let sheet = host.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = false
            sheet.preferredCornerRadius = 28
        }
        top.present(host, animated: true)
        sheetHost = host
        return true
    }

    // MARK: The request

    /// `requestStoreReview` (src/native/review.ts) as the deleted plugin's Swift side was: `AppStore.requestReview(in:)` on the first window scene whose activation state is foreground-active. iOS decides whether the prompt is shown and never says; `true` only means the request was handed over. Never throws.
    static func requestStoreReview() -> Bool {
        guard let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene else {
            return false
        }
        AppStore.requestReview(in: scene)
        return true
    }
}
