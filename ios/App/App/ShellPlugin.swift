import Capacitor
import Foundation
import SafariServices
import SwiftUI
import TaskLockKit
import UIKit

// The web layer's way to native screens (ADR 0001, section 4; plan sections
// 4.7 and 7.3). P2-04b landed the onboarding with its own presenter and no
// router; this adds the router that task's plan names and the `Shell` plugin,
// with the paywall as their first cover. The weekly report (P2-06b) and, from
// P3-01, the shell present through the same router.

/// The one code that presents or dismisses a cover over the Capacitor view
/// controller. From P3-01 on it presents from the shell; nothing else changes
/// for a cover.
@MainActor
enum NativeRouter {
    private static weak var current: UIViewController?

    /// Whether a cover is on screen, or on its way there.
    static var isPresented: Bool { current != nil }

    /// Presents `host` full screen over whatever the web layer has on screen (an alert, a sheet). `onShown` says whether it got there: false when another cover is up, the onboarding's included, when there is nobody to present from, or when iOS refused.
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

/// Shows the native paywall and settles its promise: the `Shell` plugin's `present('paywall', …)` (plan section 4.7).
@MainActor
enum PaywallPresenter {
    private static var listener: PurchaseService.Listener?

    /// `completion` gets the resolution of plan section 4.7, exactly once. `failed` means the cover never appeared.
    static func present(payload: Any?, from presenter: UIViewController?, completion: @escaping @MainActor (PaywallActions.Resolution) -> Void) {
        let service = PurchaseService.shared
        guard let request = PaywallModel.Request(payload: payload) else {
            completion(PaywallActions.Resolution(outcome: .failed))
            return
        }
        // One paywall at a time, never for a subscriber: that resolves converted without a cover.
        let decision = PaywallActions.present(open: NativeRouter.isPresented, isPremium: service.isPremium)
        if let resolution = decision.resolution {
            completion(resolution)
            return
        }
        guard decision.presented else {
            completion(PaywallActions.Resolution(outcome: .failed))
            return
        }

        let model = PaywallModel(request: request, store: service, reminders: service.reminders, stoppedThisWeek: stoppedThisWeek())
        let host = UIHostingController(rootView: PaywallScreen(model: model))
        host.modalPresentationStyle = .fullScreen
        model.onOpenURL = { url in
            host.present(SFSafariViewController(url: url), animated: true)
        }
        var settled = false
        let settle: @MainActor (PaywallActions.Resolution) -> Void = { resolution in
            guard !settled else { return }
            settled = true
            listener?.cancel()
            listener = nil
            NativeRouter.didDismiss(host)
            completion(resolution)
        }
        // The cover closes as soon as the model resolves; the dismissal animation runs after.
        model.onClose = { resolution in
            settle(resolution)
            host.dismiss(animated: true)
        }
        // Premium arriving while the cover is open, by any route (an Ask to Buy approval, a restore elsewhere).
        listener = service.listen { [weak model] in model?.premiumArrived() }
        NativeRouter.present(host, from: presenter) { shown in
            guard !shown else { return }
            settle(PaywallActions.Resolution(outcome: .failed))
        }
    }

    /// The block screens the shield counted this week (plan section 1, "the header"): zero, unreadable or absent is nil, and no line.
    static func stoppedThisWeek() -> Int? {
        guard let record = TaskLockShared.loadBlockedAttempts() else { return nil }
        let total = PaywallWeekCount.total(days: record.days, today: TaskLockShared.localDateString())
        return total > 0 ? total : nil
    }
}

/// The resolution as the bridge hands it over: the keys that are set, and no others, so the web layer's `settlePaywall` reads `undefined` for the rest.
enum PaywallResolution {
    static func object(_ resolution: PaywallActions.Resolution) -> [String: Any] {
        var object: [String: Any] = ["outcome": resolution.outcome.rawValue]
        if let via = resolution.via { object["via"] = via.rawValue }
        if let value = resolution.purchaseInFlight { object["purchaseInFlight"] = value }
        if let value = resolution.purchasePending { object["purchasePending"] = value }
        return object
    }
}

/// `Shell`: what the web layer calls to show a native screen.
@objc(ShellPlugin)
public class ShellPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "ShellPlugin"
    public let jsName = "Shell"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "present", returnType: CAPPluginReturnPromise),
    ]

    /// `present({ screen: 'paywall', payload })` → `{ outcome, via?, purchaseInFlight?, purchasePending? }`.
    @objc func present(_ call: CAPPluginCall) {
        guard call.getString("screen") == "paywall" else {
            call.reject("Unknown screen; this build presents: paywall")
            return
        }
        let payload = call.getValue("payload")
        Task { @MainActor in
            PaywallPresenter.present(payload: payload, from: self.bridge?.viewController) { resolution in
                call.resolve(PaywallResolution.object(resolution))
            }
        }
    }
}
