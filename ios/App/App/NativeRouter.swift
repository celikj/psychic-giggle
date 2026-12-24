import Foundation
import os
import SafariServices
import SwiftUI
import TaskLockKit
import UIKit

// The one code that presents or dismisses a cover, and the presenters of the
// paywall and the weekly report (ADR 0001, section 4; plan sections 4.7 and
// 7.3 of docs/research/native-paywall-plan.md; P2-04b, P2-05b, P2-06b,
// P3-01b). The file is `ShellPlugin.swift` renamed (P3-08): the `Shell`
// Capacitor plugin that shared it was the web layer's way to these screens,
// and it went with the web layer. `present(payload:)`'s dictionaries keep
// their shape — they were the plugin's payloads, and they are what the kit's
// `PaywallModel.Request` decodes.

/// The one code that presents or dismisses a cover. It presents over the shell's root; nothing else changes for a cover.
@MainActor
enum NativeRouter {
    private static weak var current: UIViewController?

    /// The shell's root view controller, set by `RootViewController` when it loads. Nil until it is up: then nothing presents (before the shell there was a web view to present from; there is no longer one).
    static weak var shell: UIViewController?

    /// Whether a cover is on screen, or on its way there.
    static var isPresented: Bool { current != nil }

    /// Who presents a cover: the shell's root.
    static func presenter() -> UIViewController? {
        shell
    }

    /// Presents `host` full screen over whatever is on screen (an alert, a sheet). `onShown` says whether it got there: false when another cover is up, the onboarding's included, when there is nobody to present from, or when iOS refused.
    static func present(_ host: UIViewController, from presenter: UIViewController?, onShown: @escaping @MainActor (Bool) -> Void) {
        guard current == nil, !NativeOnboardingPresenter.isPresented, let presenter else {
            onShown(false)
            return
        }
        current = host
        var top = presenter
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        var answered = false
        let answer: (Bool) -> Void = { shown in
            guard !answered else { return }
            answered = true
            if !shown { current = nil }
            onShown(shown)
        }
        top.present(host, animated: true) { answer(host.presentingViewController != nil) }
        // UIKit sets this at once when it accepts; a refusal (another presentation under way) may never call the completion above.
        if top.presentedViewController !== host { answer(false) }
    }

    /// The cover is gone, or never came: the next one may be presented.
    static func didDismiss(_ host: UIViewController) {
        if current === host { current = nil }
    }
}

/// Shows the native paywall and settles its resolution (plan section 4.7). The native tabs' limit paywalls, the first-unlock offer and the Settings rows come through `present`, the weekly report's offer through `presentOverReport`.
@MainActor
enum PaywallPresenter {
    private static var listener: PurchaseService.Listener?

    /// `completion` gets the resolution of plan section 4.7, exactly once. `failed` means the cover never appeared. `onShown` is told once, before the resolution, whether the cover got on screen (the first-unlock offer records itself only then, P3-02b). `onGone` runs once, after the resolution, when the cover's dismissal is over (the dismiss-reason question waits for it, P1-17) — never for a cover that did not appear.
    static func present(payload: Any?, from presenter: UIViewController?, onShown: @escaping @MainActor (Bool) -> Void = { _ in }, onGone: @escaping () -> Void = {}, completion: @escaping @MainActor (PaywallActions.Resolution) -> Void) {
        let service = PurchaseService.shared
        guard let request = PaywallModel.Request(payload: payload) else {
            onShown(false)
            completion(PaywallActions.Resolution(outcome: .failed))
            return
        }
        // One paywall at a time, never for a subscriber: that resolves converted without a cover.
        let decision = PaywallActions.present(open: NativeRouter.isPresented, isPremium: service.isPremium)
        if let resolution = decision.resolution {
            onShown(false)
            completion(resolution)
            return
        }
        guard decision.presented, let presenter else {
            onShown(false)
            completion(PaywallActions.Resolution(outcome: .failed))
            return
        }
        show(request, from: presenter, over: nil, onShown: onShown, onGone: onGone, completion: completion)
    }

    /// The weekly report's paywall (P2-06b): the same cover, presented by the report's own cover (`report`), which stays the router's. So "one cover at a time" is not consulted here: the report's model admits one paywall at a time, and a subscriber never asks. `failed` means no cover appeared, and every path that completes without a presentation completes with it: the report's `done(false)` then runs at once, and its buttons never stay inert behind a cover that never was (review 6236089994, finding 1). `completion` runs when the paywall resolves; `onGone` once, after that, when its cover is gone, and never for a cover that did not appear. The dismiss-reason question's rules are applied here as for the router's paywalls (P1-17): the request and the resolution are handed over when the cover is gone, and a question the rules allow waits behind the report.
    static func presentOverReport(payload: Any?, from report: UIViewController, onGone: @escaping () -> Void, completion: @escaping @MainActor (PaywallActions.Resolution) -> Void) {
        let service = PurchaseService.shared
        guard let request = PaywallModel.Request(payload: payload) else {
            completion(PaywallActions.Resolution(outcome: .failed))
            return
        }
        // Never for a subscriber: that resolves converted without a cover. Nothing is on screen, so the caller hears `failed`, not the store's `converted`: the report's completion runs `done(false)` at once (review 6236089994, finding 1).
        if PaywallActions.present(open: false, isPremium: service.isPremium).resolution != nil {
            completion(PaywallActions.Resolution(outcome: .failed))
            return
        }
        var resolution: PaywallActions.Resolution?
        show(request, from: report, over: report, onShown: { _ in }, onGone: {
            if let resolution {
                MainActor.assumeIsolated {
                    DismissReasonPresenter.shared.afterDismiss(request: request, resolution: resolution)
                }
            }
            onGone()
        }, completion: { outcome in
            resolution = outcome
            completion(outcome)
        })
    }

    /// Makes and presents the cover. `report` is the weekly report cover when the paywall is presented by it, nil when the router presents it. `onGone` runs when the cover's dismissal is over, after `completion` (UIKit calls it on the main thread, as the dismissal's own): the report's model waits for it before its Close works again (review 6215913513, finding 1).
    private static func show(_ request: PaywallModel.Request, from presenter: UIViewController, over report: UIViewController?, onShown: @escaping @MainActor (Bool) -> Void, onGone: @escaping () -> Void, completion: @escaping @MainActor (PaywallActions.Resolution) -> Void) {
        let service = PurchaseService.shared
        let model = PaywallModel(request: request, store: service, reminders: service.reminders, stoppedThisWeek: stoppedThisWeek())
        let host = UIHostingController(rootView: PaywallScreen(model: model))
        host.modalPresentationStyle = .fullScreen
        // The paywall is dark whatever the Appearance setting says (P3-23, the first run's house): the status bar, the sheet and Safari over it follow.
        host.overrideUserInterfaceStyle = .dark
        // The cover's root view holds the model, so nothing the model holds may hold the cover: the two would outlive the dismissal together (review 6215913513, finding 2).
        model.onOpenURL = { [weak host] url in
            host?.present(SFSafariViewController(url: url), animated: true)
        }
        var settled = false
        let settle: @MainActor (PaywallActions.Resolution) -> Void = { [weak host] resolution in
            guard !settled else { return }
            settled = true
            listener?.cancel()
            listener = nil
            // The cover is settled: the review prompt's quiet window starts here (the review prompt counts this cover as a paywall, P1-17). A cover that never appeared never opened, so the false is no edge.
            ReviewPrompter.shared.setPaywallOpen(false)
            // The router's cover is the paywall only when it presented it; over the report, the report stays.
            if report == nil, let host { NativeRouter.didDismiss(host) }
            completion(resolution)
        }
        // The cover closes as soon as the model resolves; the dismissal animation runs after.
        model.onClose = { [weak host] resolution in
            settle(resolution)
            guard let host else { return }
            // The terms link may still be showing in its Safari over the cover (`onOpenURL`), and the model can resolve while it is up (Premium arrives under it). The Safari case is why this is not one plain dismiss: from here a dismiss takes only that Safari down and runs `onGone` with the paywall still attached, inert until a second dismissal (review 6236089994, finding 2). So the Safari cover goes first, and `onGone` rides the outer dismissal — the one that really removes the paywall — to run exactly once, after the paywall is truly gone. If the first dismiss already takes the whole chain down, the second finds nothing presented and its completion still runs: `onGone` stays once.
            if host.presentedViewController != nil {
                host.dismiss(animated: true) {
                    host.dismiss(animated: true, completion: onGone)
                }
            } else {
                host.dismiss(animated: true, completion: onGone)
            }
        }
        // Premium arriving while the cover is open, by any route (an Ask to Buy approval, a restore elsewhere).
        listener = service.listen { [weak model] in model?.premiumArrived() }
        if let report {
            // Presented by the report cover, which presents nothing else: accepted at once, or refused at once.
            report.present(host, animated: true)
            guard report.presentedViewController === host else {
                settle(PaywallActions.Resolution(outcome: .failed))
                return
            }
            ReviewPrompter.shared.setPaywallOpen(true)
        } else {
            NativeRouter.present(host, from: presenter) { shown in
                onShown(shown)
                guard shown else {
                    settle(PaywallActions.Resolution(outcome: .failed))
                    return
                }
                ReviewPrompter.shared.setPaywallOpen(true)
            }
        }
    }

    /// The block screens the shield counted this week (plan section 1, "the header"): zero, unreadable or absent is nil, and no line.
    static func stoppedThisWeek() -> Int? {
        guard let record = TaskLockShared.loadBlockedAttempts() else { return nil }
        let total = PaywallWeekCount.total(days: record.days, today: TaskLockShared.localDateString())
        return total > 0 ? total : nil
    }
}

// `ShellTab` and `ShellRules` are in TaskLockKit; `ShellModel` is in ShellModel.swift.

/// Shows the native weekly report (roadmap P2-06b; docs/research/native-weekly-report-plan.md,
/// sections "The day-7 report" and "What P2-06b builds", items 3 and 4). The
/// decisions are `WeeklyReportRules`, the view model `WeeklyReportModel` and
/// the view `WeeklyReportView`, all in TaskLockKit; this reads the inputs
/// (the store, the App Group's counter, `PurchaseService`), presents the
/// cover through `NativeRouter`, and provides the two things the model asks
/// for: the paywall of P2-05b, over this cover, and the close.
@MainActor
enum WeeklyReportPresenter {
    /// Keeps the check waiting for RevenueCat's first answer of this process.
    private static var entitlementListener: PurchaseService.Listener?
    /// The last check found the entitlement not known yet: it runs again when the answer arrives. Nothing else makes it run twice: a report held back by a cover waits for the next foreground, as the plan says.
    private static var waitingForEntitlement = false

    /// The day-7 check, for `AppDelegate` to run at launch and each time the app comes to the foreground. Everything is read once, here, on the main thread. The rules decide (`WeeklyReportRules.day7WeeklyReport`), and their two effects are here: the flag is stored, then the cover is presented. A cover that is up or on its way is one of the moments the rule waits out.
    static func checkDay7() {
        // Nobody to present from yet, or the shell is showing something of its own that is neither a
        // router cover nor onboarding (Apple's app picker): a moment like any other, gone at the next foreground.
        guard let presenter = NativeRouter.shell, presenter.presentedViewController == nil,
              !NativeRouter.isPresented, !NativeOnboardingPresenter.isPresented else { return }
        let store = PersistedStore.shared
        let service = PurchaseService.shared
        let report = reportInput(store: store, service: service)
        let outcome = WeeklyReportRules.day7WeeklyReport(
            WeeklyReportRules.Day7Input(
                installDate: store.value(String.self, for: .installDate) ?? TelemetryUsage.unknownInstall,
                // Known only once RevenueCat has answered in this process: the free tier the app renders until then is not "known free".
                isPremium: service.answered ? service.isPremium : nil,
                shown: Day7ReportShown.isShown(in: store),
                onboardingVisible: NativeOnboardingPresenter.isPresented,
                paywallOpen: NativeRouter.isPresented,
                // The web front was a web sheet over the shell; the web layer it served is gone (P3-08).
                webSheetVisible: false,
                report: report
            ),
            effects: WeeklyReportRules.Day7Effects(
                storeFlag: { try Day7ReportShown.markShown(in: PersistedStore.shared) },
                present: { _ in
                    present(entry: .day7, input: report, isPremium: false, from: presenter) { appeared in
                        // The flag was stored the moment before: a cover that did not appear is the one way the report is spent unseen (the plan accepts it, within the window), so it is said, with nothing of the week in it (review 6215913513, finding 9b).
                        if !appeared { logger.warning("The day-7 report was not presented after its flag was stored.") }
                    }
                }
            )
        )
        waitingForEntitlement = false
        if case .blocked(.planUnknown) = outcome { waitingForEntitlement = true }
    }

    /// Starts listening for RevenueCat's answer, once per process: the check that waited for it runs when the answer arrives.
    static func start() {
        entitlementListener = PurchaseService.shared.listen { entitlementAnswered() }
    }

    /// The entitlement was answered (or changed): run the check again, only when a check had waited for it.
    static func entitlementAnswered() {
        guard waitingForEntitlement else { return }
        checkDay7()
    }

    /// A report the user opened from Settings (P3-06's row, the web layer's `Shell.present('weeklyReport')` before it): no flag is written, and its event says `user`. `completion` says whether the cover appeared, once it is gone.
    static func presentFromSettings(from presenter: UIViewController?, completion: @escaping @MainActor (Bool) -> Void) {
        present(entry: .user, input: nil, isPremium: PurchaseService.shared.isPremium, from: presenter, completion: completion)
    }

    /// The report's inputs, read now. The counter's `days` (never `rawDays`; no readable record is an empty week), the items as native reads them, and the paywall's plans with RevenueCat's eligibility answer. Today is read once, here, so the day-7 rule and the report's seven days cannot disagree.
    static func reportInput(store: PersistedStore, service: PurchaseService) -> WeeklyReportRules.ReportInput {
        let days = TaskLockShared.loadBlockedAttempts()?.days ?? [:]
        return WeeklyReportRules.ReportInput(
            attempts: days.keys.sorted().map { WeeklyReportRules.DayCount(date: $0, count: days[$0] ?? 0) },
            tasks: store.list(ToDo.self, for: .tasks)?.items ?? [],
            dailies: store.list(Daily.self, for: .dailies)?.items ?? [],
            // P3-19: the habits are no longer shown, so the report counts the to-dos and the dailies.
            habits: [],
            plans: service.packages.map { WeeklyReportRules.Plan(product: $0.product, eligibility: service.introEligibility[$0.product.identifier]) },
            today: TelemetryBuckets.localDay(Date())
        )
    }

    /// Presents the cover. `input` is the report's inputs when the caller read them already (the day-7 check: the model then shows exactly what the rules decided on, the same inputs read once); nil reads them now. `completion` runs once, with whether the cover appeared, when it is gone.
    private static func present(entry: WeeklyReportRules.Entry, input: WeeklyReportRules.ReportInput?, isPremium: Bool, from presenter: UIViewController?, completion: @escaping @MainActor (Bool) -> Void) {
        guard !NativeRouter.isPresented, !NativeOnboardingPresenter.isPresented, let presenter else {
            completion(false)
            return
        }
        let service = PurchaseService.shared
        let report = input ?? reportInput(store: .shared, service: service)
        let model = WeeklyReportModel(entry: entry, input: report, isPremium: isPremium, appName: AppBrand.displayName, resolve: PaywallText.message)
        let host = UIHostingController(rootView: WeeklyReportView(model: model))
        host.modalPresentationStyle = .fullScreen
        var settled = false
        let settle: @MainActor (Bool) -> Void = { appeared in
            guard !settled else { return }
            settled = true
            reportListener?.cancel()
            reportListener = nil
            // The cover is settled: the review prompt's quiet window starts here (it counts this cover as a paywall, P1-17). A cover that never appeared never opened, so the false is no edge.
            ReviewPrompter.shared.setReportOpen(false)
            completion(appeared)
        }
        // As the paywall's (`PaywallPresenter.show`): the cover's root view holds the model, so the model's closures hold the cover weakly (review 6215913513, finding 2).
        model.onClose = { [weak host] in
            if let host { NativeRouter.didDismiss(host) }
            settle(true)
            host?.dismiss(animated: true) {
                // A dismiss-reason question the report's paywall left waiting shows now (never stacked over the report, P1-17).
                DismissReasonPresenter.shared.presentPendingIfDue()
            }
        }
        model.onPaywall = { [weak host] request, done in
            guard let host else { return done(false) }
            let payload: [String: Any] = ["source": request.source, "trigger": request.trigger]
            // The model's `done(true)` waits for the paywall's cover to be gone, not for its resolution: for the length of the paywall's dismissal animation the report's Close and "Not now" stay inert, so a tap there cannot close the report under a cover that is still attached (review 6215913513, finding 1). A cover that never appeared is gone already.
            PaywallPresenter.presentOverReport(payload: payload, from: host, onGone: { MainActor.assumeIsolated { done(true) } }) { resolution in
                if resolution.outcome == .failed { done(false) }
            }
        }
        // Premium arriving while the report is open, by any route: the report shows it at once.
        reportListener = service.listen { [weak model] in model?.premiumArrived() }
        NativeRouter.present(host, from: presenter) { shown in
            guard shown else {
                settle(false)
                return
            }
            ReviewPrompter.shared.setReportOpen(true)
        }
    }

    /// The entitlement listener of the cover on screen.
    private static var reportListener: PurchaseService.Listener?
    /// The day-7 check's one log line (review 6215913513, finding 9b), as `PurchaseService` logs.
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "app", category: "weekly-report")
}
