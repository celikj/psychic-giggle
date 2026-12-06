import Capacitor
import Foundation
import SafariServices
import SwiftUI
import TaskLockKit
import UIKit

// The web layer's way to native screens (ADR 0001, section 4; plan sections
// 4.7 and 7.3 of docs/research/native-paywall-plan.md). P2-04b landed the
// onboarding with its own presenter and no router; P2-05b added the router
// that task's plan names and the `Shell` plugin, with the paywall as their
// first cover. P3-01b adds the shell itself: from now on the router presents
// over the shell's root, the native Tasks tab included, and the plugin gains
// `getInfo` and `navigate`, and `setWebFront` for the sheets the web layer
// shows over the native Tasks screen (docs/research/native-tasks-plan.md,
// section 1).

/// The one code that presents or dismisses a cover. From P3-01 on it presents over the shell's root; nothing else changes for a cover.
@MainActor
enum NativeRouter {
    private static weak var current: UIViewController?

    /// The shell's root view controller, set by `RootViewController` when it loads. Nil until it is up: then the web view's controller presents, as before the shell.
    static weak var shell: UIViewController?

    /// Whether a cover is on screen, or on its way there.
    static var isPresented: Bool { current != nil }

    /// Who presents a cover: the shell's root when there is one, else the web view's controller.
    static func presenter(over webView: UIViewController?) -> UIViewController? {
        shell ?? webView
    }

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

// `ShellTab` and `ShellRules` are in TaskLockKit; `ShellModel` is in ShellModel.swift, away from Capacitor's `KeyPath`.

/// `Shell`: what the web layer calls to show a native screen, and to ask about and move the shell.
@objc(ShellPlugin)
public class ShellPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "ShellPlugin"
    public let jsName = "Shell"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "present", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getInfo", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "navigate", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "setWebFront", returnType: CAPPluginReturnPromise),
    ]

    /// The tab changed on the bar: `{ tab }`.
    static let navigateEvent = "navigate"
    /// A paywall the native Tasks tab asked for opened or closed: `{ phase, … }`. The web layer's mirror of the paywall (the review prompt's and the dismiss-reason question's rules, P1-17) needs both, as it needed its own.
    static let paywallEvent = "paywall"

    /// The loaded plugin, for what native screens ask the web layer; nil once the bridge is gone.
    private static weak var instance: ShellPlugin?

    override public func load() {
        Self.instance = self
        // The shell's model is main actor; nothing can switch a tab before this lands.
        Task { @MainActor [weak self] in
            guard let self else { return }
            ShellModel.shared.onTabChanged = { [weak self] tab in
                self?.notifyListeners(ShellPlugin.navigateEvent, data: ["tab": tab.rawValue])
            }
        }
    }

    /// `present({ screen: 'paywall', payload })` → `{ outcome, via?, purchaseInFlight?, purchasePending? }`.
    @objc func present(_ call: CAPPluginCall) {
        guard call.getString("screen") == "paywall" else {
            call.reject("Unknown screen; this build presents: paywall")
            return
        }
        let payload = call.getValue("payload")
        Task { @MainActor in
            // Over the shell's root when it is up: the cover covers the native Tasks tab too.
            PaywallPresenter.present(payload: payload, from: NativeRouter.presenter(over: self.bridge?.viewController)) { resolution in
                call.resolve(PaywallResolution.object(resolution))
            }
        }
    }

    /// `getInfo()` → `{ embedded, tab }`: `embedded` is true once the shell is up, and the web layer then hides its own `BottomNav`, stops reserving the tab's height and takes `tab` as the tab on screen (after a web view reload the shell kept it).
    @objc func getInfo(_ call: CAPPluginCall) {
        Task { @MainActor in
            call.resolve([
                "embedded": NativeRouter.shell != nil,
                "tab": ShellModel.shared.tab.rawValue,
            ])
        }
    }

    /// `navigate({ tab })` switches tabs from the web layer: the landing tab after onboarding or the starter questions, its "Open Blocker", or the tab put back after a web view reload. A tab that is not one of the five is refused. The change is not echoed back as a `navigate` event: the web layer's mirror made it itself.
    @objc func navigate(_ call: CAPPluginCall) {
        guard let raw = call.getString("tab"), let tab = ShellTab(rawValue: raw) else {
            call.reject("tab must be one of: " + ShellTab.allCases.map(\.rawValue).joined(separator: ", "))
            return
        }
        Task { @MainActor in
            ShellModel.shared.navigate(to: tab, by: .web)
            call.resolve()
        }
    }

    /// `setWebFront({ front })`: the web layer says whether it has a sheet or full-screen flow on screen that is not a tab's content (the React intro, the starter questions, the dismiss-reason question). While one is up the Tasks tab shows the web view instead of the native Tasks screen, which covers it (`ShellRules.content`); the tab itself does not change. A page sends its first value when it starts, so after a web view reload no sheet the last page had is kept. Resolves once the shell holds the value.
    @objc func setWebFront(_ call: CAPPluginCall) {
        guard let front = call.getBool("front") else {
            call.reject("front must be true or false")
            return
        }
        Task { @MainActor in
            ShellModel.shared.setWebFront(front)
            call.resolve()
        }
    }

    /// Tells the web layer a paywall the native Tasks tab asked for is opening (`{ phase: 'open', source, trigger }`), before it knows whether one appears: a `close` with the outcome `failed` follows if none did.
    static func paywallOpened(source: String, trigger: String) {
        instance?.notifyListeners(paywallEvent, data: ["phase": "open", "source": source, "trigger": trigger])
    }

    /// Tells the web layer how that paywall ended (`{ phase: 'close', outcome, via?, purchaseInFlight?, purchasePending? }`), in the shape of `present`'s resolution.
    static func paywallClosed(_ resolution: PaywallActions.Resolution) {
        var data: [String: Any] = ["phase": "close"]
        for (key, value) in PaywallResolution.object(resolution) {
            data[key] = value
        }
        instance?.notifyListeners(paywallEvent, data: data)
    }
}
