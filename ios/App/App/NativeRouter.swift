import Foundation
import os
import SafariServices
import SwiftUI
import TaskLockKit
import UIKit

@MainActor
enum NativeRouter {
    private static weak var current: UIViewController?

    static weak var shell: UIViewController?

    private static let systemScreenWait = Duration.seconds(5)

    static var isPresented: Bool { current != nil }

    static func presenter() -> UIViewController? {
        shell
    }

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
        guard top.presentedViewController !== host else { return }
        guard host is UIActivityViewController || host is UIDocumentPickerViewController else { return answer(false) }
        Task {
            try? await Task.sleep(for: systemScreenWait)
            if host.presentingViewController == nil { answer(false) }
        }
    }

    static func didDismiss(_ host: UIViewController) {
        if current === host { current = nil }
        AccessWall.presentSoon()
    }
}

@MainActor
enum PaywallPresenter {
    private static var listener: PurchaseService.Listener?
    private static weak var required: PaywallModel?

    static func releaseRequired() {
        if PurchaseService.shared.isPremium {
            required?.premiumArrived()
        } else {
            required?.noLongerRequired()
        }
    }

    static func present(payload: Any?, from presenter: UIViewController?, onShown: @escaping @MainActor (Bool) -> Void = { _ in }, onGone: @escaping () -> Void = {}, completion: @escaping @MainActor (PaywallActions.Resolution) -> Void) {
        let service = PurchaseService.shared
        guard let request = PaywallModel.Request(payload: payload) else {
            onShown(false)
            completion(PaywallActions.Resolution(outcome: .failed))
            return
        }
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

    static func presentOverReport(payload: Any?, from report: UIViewController, onGone: @escaping () -> Void, completion: @escaping @MainActor (PaywallActions.Resolution) -> Void) {
        let service = PurchaseService.shared
        guard let request = PaywallModel.Request(payload: payload) else {
            completion(PaywallActions.Resolution(outcome: .failed))
            return
        }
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

    private static func show(_ request: PaywallModel.Request, from presenter: UIViewController, over report: UIViewController?, onShown: @escaping @MainActor (Bool) -> Void, onGone: @escaping () -> Void, completion: @escaping @MainActor (PaywallActions.Resolution) -> Void) {
        let service = PurchaseService.shared
        let model = PaywallModel(request: request, store: service, reminders: service.reminders, stoppedThisWeek: stoppedThisWeek())
        if request.required { required = model }
        let gone = OnceGone {
            NativeBarcodeScanner.presentKept()
            onGone()
        }
        let host: UIViewController
        if model.pullsDown {
            host = PullDownHost(PaywallScreen(model: model)) { [weak model] in
                model?.pulledDown()
                gone()
            }
        } else {
            host = UIHostingController(rootView: PaywallScreen(model: model))
            host.modalPresentationStyle = .fullScreen
            host.isModalInPresentation = request.required
        }
        host.overrideUserInterfaceStyle = .dark
        model.onOpenURL = { [weak host] url in
            host?.present(SFSafariViewController(url: url), animated: true)
        }
        var settled = false
        let settle: @MainActor (PaywallActions.Resolution) -> Void = { [weak host] resolution in
            guard !settled else { return }
            settled = true
            listener?.cancel()
            listener = nil
            ReviewPrompter.shared.setPaywallOpen(false)
            if report == nil, let host { NativeRouter.didDismiss(host) }
            completion(resolution)
        }
        model.onClose = { [weak host] resolution in
            settle(resolution)
            guard let host, (host as? PullDownHost)?.isPulledDown != true else { return }
            if host.presentedViewController != nil {
                host.dismiss(animated: true) {
                    host.dismiss(animated: true) { MainActor.assumeIsolated { gone() } }
                }
            } else {
                host.dismiss(animated: true) { MainActor.assumeIsolated { gone() } }
            }
        }
        listener = service.listen { [weak model] in model?.premiumArrived() }
        if let report {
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

    static func stoppedThisWeek() -> Int? {
        guard let record = TaskLockShared.loadBlockedAttempts() else { return nil }
        let total = PaywallWeekCount.total(days: record.days, today: TaskLockShared.localDateString())
        return total > 0 ? total : nil
    }
}

@MainActor
enum WeeklyReportPresenter {
    private static var entitlementListener: PurchaseService.Listener?
    private static var waitingForEntitlement = false

    static func checkDay7() {
        guard UIApplication.shared.applicationState == .active,
              let presenter = NativeRouter.shell, presenter.presentedViewController == nil,
              !NativeRouter.isPresented, !NativeOnboardingPresenter.isPresented else { return }
        let store = PersistedStore.shared
        let service = PurchaseService.shared
        let report = reportInput(store: store, service: service)
        let outcome = WeeklyReportRules.day7WeeklyReport(
            WeeklyReportRules.Day7Input(
                installDate: store.value(String.self, for: .installDate) ?? TelemetryUsage.unknownInstall,
                isPremium: service.answered && (service.isPremium || !AccessGate.shared.isHard) ? service.isPremium : nil,
                shown: Day7ReportShown.isShown(in: store),
                onboardingVisible: NativeOnboardingPresenter.isPresented,
                paywallOpen: NativeRouter.isPresented,
                webSheetVisible: false,
                report: report
            ),
            effects: WeeklyReportRules.Day7Effects(
                storeFlag: { try Day7ReportShown.markShown(in: PersistedStore.shared) },
                present: { _ in
                    present(entry: .day7, input: report, isPremium: false, from: presenter) { appeared in
                        guard !appeared else { return }
                        try? Day7ReportShown.takeBack(in: PersistedStore.shared)
                        logger.warning("The day-7 report was not presented, so it stays due.")
                    }
                }
            )
        )
        waitingForEntitlement = false
        if case .blocked(.planUnknown) = outcome { waitingForEntitlement = true }
    }

    static func start() {
        entitlementListener = PurchaseService.shared.listen { entitlementAnswered() }
    }

    static func entitlementAnswered() {
        guard waitingForEntitlement else { return }
        checkDay7()
    }

    static func presentFromSettings(from presenter: UIViewController?, completion: @escaping @MainActor (Bool) -> Void) {
        present(entry: .user, input: nil, isPremium: PurchaseService.shared.isPremium, from: presenter, completion: completion)
    }

    static func reportInput(store: PersistedStore, service: PurchaseService) -> WeeklyReportRules.ReportInput {
        let days = TaskLockShared.loadBlockedAttempts()?.days ?? [:]
        return WeeklyReportRules.ReportInput(
            attempts: days.keys.sorted().map { WeeklyReportRules.DayCount(date: $0, count: days[$0] ?? 0) },
            tasks: store.list(ToDo.self, for: .tasks)?.items ?? [],
            dailies: store.list(Daily.self, for: .dailies)?.items ?? [],
            habits: [],
            plans: service.packages.map { WeeklyReportRules.Plan(product: $0.product, eligibility: service.introEligibility[$0.product.identifier]) },
            today: TelemetryBuckets.localDay(Date())
        )
    }

    private static func present(entry: WeeklyReportRules.Entry, input: WeeklyReportRules.ReportInput?, isPremium: Bool, from presenter: UIViewController?, completion: @escaping @MainActor (Bool) -> Void) {
        guard !NativeRouter.isPresented, !NativeOnboardingPresenter.isPresented, let presenter else {
            completion(false)
            return
        }
        let service = PurchaseService.shared
        let report = input ?? reportInput(store: .shared, service: service)
        let model = WeeklyReportModel(entry: entry, input: report, isPremium: isPremium, appName: AppBrand.displayName, resolve: PaywallText.message)
        let gone = OnceGone {
            NativeBarcodeScanner.presentKept()
            DismissReasonPresenter.shared.presentPendingIfDue()
        }
        let host = PullDownHost(WeeklyReportView(model: model)) { [weak model] in
            model?.close()
            gone()
        }
        var settled = false
        let settle: @MainActor (Bool) -> Void = { appeared in
            guard !settled else { return }
            settled = true
            reportListener?.cancel()
            reportListener = nil
            ReviewPrompter.shared.setReportOpen(false)
            completion(appeared)
        }
        model.onClose = { [weak host] in
            if let host { NativeRouter.didDismiss(host) }
            settle(true)
            guard let host, !host.isPulledDown else { return }
            host.dismiss(animated: true) { MainActor.assumeIsolated { gone() } }
        }
        model.onPaywall = { [weak host] request, done in
            guard let host else { return done(false) }
            let payload: [String: Any] = ["source": request.source, "trigger": request.trigger]
            PaywallPresenter.presentOverReport(payload: payload, from: host, onGone: { MainActor.assumeIsolated { done(true) } }) { resolution in
                if resolution.outcome == .failed { done(false) }
            }
        }
        reportListener = service.listen { [weak model] in model?.planChanged(isPremium: service.isPremium) }
        NativeRouter.present(host, from: presenter) { shown in
            guard shown else {
                settle(false)
                return
            }
            ReviewPrompter.shared.setReportOpen(true)
        }
    }

    private static var reportListener: PurchaseService.Listener?
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "app", category: "weekly-report")
}
