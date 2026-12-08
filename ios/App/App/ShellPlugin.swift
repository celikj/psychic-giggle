import Capacitor
import Foundation
import os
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
// section 1). P2-06b adds the weekly report: its cover and view model are in
// TaskLockKit (`WeeklyReportView`, `WeeklyReportModel`), `WeeklyReportPresenter`
// here runs the day-7 check and presents it, the plugin's `present` gains
// `weeklyReport`, and the report's paywall is presented over its cover by
// `PaywallPresenter.presentOverReport`.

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

    /// `completion` gets the resolution of plan section 4.7, exactly once. `failed` means the cover never appeared. `onShown` is told once, before the resolution, whether the cover got on screen (the first-unlock offer records itself only then, P3-02b).
    static func present(payload: Any?, from presenter: UIViewController?, onShown: @escaping @MainActor (Bool) -> Void = { _ in }, completion: @escaping @MainActor (PaywallActions.Resolution) -> Void) {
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
        show(request, from: presenter, over: nil, onShown: onShown, onGone: {}, completion: completion)
    }

    /// The weekly report's paywall (P2-06b): the same cover, presented by the report's own cover (`report`), which stays the router's. So "one cover at a time" is not consulted here: the report's model admits one paywall at a time, and a subscriber never asks. `failed` means no cover appeared. `completion` runs when the paywall resolves; `onGone` once, after that, when its cover is gone, and never for a cover that did not appear.
    static func presentOverReport(payload: Any?, from report: UIViewController, onGone: @escaping () -> Void, completion: @escaping @MainActor (PaywallActions.Resolution) -> Void) {
        let service = PurchaseService.shared
        guard let request = PaywallModel.Request(payload: payload) else {
            completion(PaywallActions.Resolution(outcome: .failed))
            return
        }
        // Never for a subscriber: that resolves converted without a cover.
        if let resolution = PaywallActions.present(open: false, isPremium: service.isPremium).resolution {
            completion(resolution)
            return
        }
        show(request, from: report, over: report, onShown: { _ in }, onGone: onGone, completion: completion)
    }

    /// Makes and presents the cover. `report` is the weekly report cover when the paywall is presented by it, nil when the router presents it. `onGone` runs when the cover's dismissal is over, after `completion` (UIKit calls it on the main thread, as the dismissal's own): the report's model waits for it before its Close works again (review 6215913513, finding 1).
    private static func show(_ request: PaywallModel.Request, from presenter: UIViewController, over report: UIViewController?, onShown: @escaping @MainActor (Bool) -> Void, onGone: @escaping () -> Void, completion: @escaping @MainActor (PaywallActions.Resolution) -> Void) {
        let service = PurchaseService.shared
        let model = PaywallModel(request: request, store: service, reminders: service.reminders, stoppedThisWeek: stoppedThisWeek())
        let host = UIHostingController(rootView: PaywallScreen(model: model))
        host.modalPresentationStyle = .fullScreen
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
            // The router's cover is the paywall only when it presented it; over the report, the report stays.
            if report == nil, let host { NativeRouter.didDismiss(host) }
            completion(resolution)
        }
        // The cover closes as soon as the model resolves; the dismissal animation runs after.
        model.onClose = { [weak host] resolution in
            settle(resolution)
            host?.dismiss(animated: true, completion: onGone)
        }
        // Premium arriving while the cover is open, by any route (an Ask to Buy approval, a restore elsewhere).
        listener = service.listen { [weak model] in model?.premiumArrived() }
        if let report {
            // Presented by the report cover, which presents nothing else: accepted at once, or refused at once.
            report.present(host, animated: true)
            if report.presentedViewController !== host { settle(PaywallActions.Resolution(outcome: .failed)) }
        } else {
            NativeRouter.present(host, from: presenter) { shown in
                onShown(shown)
                guard !shown else { return }
                settle(PaywallActions.Resolution(outcome: .failed))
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
        // router cover nor onboarding (Apple's app picker over the web view): a moment like any other,
        // gone at the next foreground.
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
                webSheetVisible: ShellModel.shared.webFront,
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

    /// A report the user opened from Settings (`Shell.present('weeklyReport')`): no flag is written, and its event says `user`. `completion` says whether the cover appeared, once it is gone.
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
            habits: store.list(Habit.self, for: .habits)?.items ?? [],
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
            completion(appeared)
        }
        // As the paywall's (`PaywallPresenter.show`): the cover's root view holds the model, so the model's closures hold the cover weakly (review 6215913513, finding 2).
        model.onClose = { [weak host] in
            if let host { NativeRouter.didDismiss(host) }
            ShellPlugin.weeklyReportClosed()
            settle(true)
            host?.dismiss(animated: true)
        }
        model.onPaywall = { [weak host] request, done in
            guard let host else { return done(false) }
            let payload: [String: Any] = ["source": request.source, "trigger": request.trigger]
            // The web layer's two rules about a paywall having been open (the review prompt, the dismiss-reason question, P1-17) are told, as they were of the Tasks tab's.
            ShellPlugin.paywallOpened(source: request.source, trigger: request.trigger)
            // The model's `done(true)` waits for the paywall's cover to be gone, not for its resolution: for the length of the paywall's dismissal animation the report's Close and "Not now" stay inert, so a tap there cannot close the report under a cover that is still attached (review 6215913513, finding 1). A cover that never appeared is gone already.
            PaywallPresenter.presentOverReport(payload: payload, from: host, onGone: { MainActor.assumeIsolated { done(true) } }) { resolution in
                ShellPlugin.paywallClosed(resolution)
                if resolution.outcome == .failed { done(false) }
            }
        }
        // Premium arriving while the report is open, by any route: the report shows it at once.
        reportListener = service.listen { [weak model] in model?.premiumArrived() }
        NativeRouter.present(host, from: presenter) { shown in
            if shown {
                ShellPlugin.weeklyReportOpened()
            } else {
                settle(false)
            }
        }
    }

    /// The entitlement listener of the cover on screen.
    private static var reportListener: PurchaseService.Listener?
    /// The day-7 check's one log line (review 6215913513, finding 9b), as `PurchaseService` logs.
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "app", category: "weekly-report")
}

/// What the native Dailies and Habits tabs (P3-02) ask the web layer for while it still owns it: the reminders (`notif.setEnabled(true, 'prompt')`, until P3-06). From P3-05 the barcode scanner is native (`NativeBarcodeScanner`, BarcodeScanner.swift), so `reminders` is the only kind left. Sent as the `Shell` plugin's `relay` event, `{ id, kind, … }`; the web layer acts on it, and answers a request it cannot read with `relayDone({ id })`.
///
/// A request made while no page listens (the web view is still loading) is held and sent once the page says it listens (`relayReady`).
///
/// Each request that waits for an answer gets exactly one: the web layer's, or nil when the page it was sent to is replaced (a web view reload asks `getInfo` again), or when a newer request of the same kind replaces it.
@MainActor
enum WebRelay {
    private struct Waiting {
        let kind: String
        let reply: (@MainActor (String?) -> Void)?
        /// Sent to a page; false while held for the next one.
        var sent: Bool
        let data: [String: Any]
    }

    private static var nextId = 0
    private static var waiting: [Int: Waiting] = [:]

    /// Asks the web layer. `reply` gets the web layer's answer, or nil when the request never showed or was replaced.
    static func ask(_ kind: String, _ members: [String: Any] = [:], reply: (@MainActor (String?) -> Void)? = nil) {
        // One of a kind at a time: an older one still waiting is closed.
        for (id, entry) in waiting where entry.kind == kind {
            waiting[id] = nil
            entry.reply?(nil)
        }
        nextId += 1
        let id = nextId
        var data = members
        data["id"] = id
        data["kind"] = kind
        let sent = ShellPlugin.sendRelay(data)
        // Kept while it waits for an answer, or for a page to send it to.
        if reply != nil || !sent {
            waiting[id] = Waiting(kind: kind, reply: reply, sent: sent, data: data)
        }
    }

    /// The web layer's answer. Once per id.
    static func answer(id: Int, code: String?) {
        guard let entry = waiting.removeValue(forKey: id) else { return }
        entry.reply?(code)
    }

    /// A page listens now: what was held is sent, oldest first.
    static func sendQueued() {
        for id in waiting.keys.sorted() {
            guard var entry = waiting[id], !entry.sent else { continue }
            guard ShellPlugin.sendRelay(entry.data) else { return }
            if entry.reply == nil {
                waiting[id] = nil
            } else {
                entry.sent = true
                waiting[id] = entry
            }
        }
    }

    /// A new page: every request sent to the last one ends unanswered. One still held for a page stays.
    static func dropSent() {
        for (id, entry) in waiting where entry.sent {
            waiting[id] = nil
            entry.reply?(nil)
        }
    }
}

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
        CAPPluginMethod(name: "relayDone", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "relayReady", returnType: CAPPluginReturnPromise),
    ]

    /// The tab changed on the bar: `{ tab }`.
    static let navigateEvent = "navigate"
    /// A paywall native code asked for (a native tab's limit, the item stats' upsell, the weekly report's offer) opened or closed: `{ phase, … }`. The web layer's mirror of the paywall (the review prompt's and the dismiss-reason question's rules, P1-17) needs both, as it needed its own.
    static let paywallEvent = "paywall"
    /// A native tab asks the web layer for something it still owns (P3-02; `WebRelay`): `{ id, kind, … }`.
    static let relayEvent = "relay"
    /// The weekly report cover (P2-06b) is on screen (`{ phase: 'open' }`) or gone (`{ phase: 'close', outcome }`): the web layer's review prompt keeps its distance from it as from a paywall (P1-17).
    static let weeklyReportEvent = "weeklyReport"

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

    /// `present({ screen: 'paywall', payload })` → `{ outcome, via?, purchaseInFlight?, purchasePending? }`. `present({ screen: 'weeklyReport', payload: { trigger: 'user' } })` → `{ outcome: 'dismissed' | 'failed' }`, once the report closed; the day-7 report is the app's own and never comes through here.
    @objc func present(_ call: CAPPluginCall) {
        let screen = call.getString("screen")
        guard screen == "paywall" || screen == "weeklyReport" else {
            call.reject("Unknown screen; this build presents: paywall, weeklyReport")
            return
        }
        let payload = call.getValue("payload")
        if screen == "weeklyReport", (payload as? [String: Any])?["trigger"] as? String != "user" {
            call.reject("weeklyReport is presented with { trigger: 'user' }")
            return
        }
        Self.onMain {
            // Over the shell's root when it is up: the cover covers the native tabs too.
            let presenter = NativeRouter.presenter(over: self.bridge?.viewController)
            if screen == "weeklyReport" {
                WeeklyReportPresenter.presentFromSettings(from: presenter) { appeared in
                    call.resolve(["outcome": appeared ? "dismissed" : "failed"])
                }
            } else {
                PaywallPresenter.present(payload: payload, from: presenter) { resolution in
                    call.resolve(PaywallResolution.object(resolution))
                }
            }
        }
    }

    /// `getInfo()` → `{ embedded, tab }`: `embedded` is true once the shell is up, and the web layer then hides its own `BottomNav`, stops reserving the tab's height and takes `tab` as the tab on screen (after a web view reload the shell kept it).
    @objc func getInfo(_ call: CAPPluginCall) {
        Self.onMain {
            // A page asks once when it loads: whatever the last page was asked for (a request it had up) ended with it.
            WebRelay.dropSent()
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
        Self.onMain {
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
        Self.onMain {
            ShellModel.shared.setWebFront(front)
            call.resolve()
        }
    }

    /// `relayDone({ id, code? })`: the web layer closed what a native tab asked it for (`WebRelay`). No request carries a code since the scanner went native (P3-05); a `code` is still read, for a page of an older build. An id that is not waiting (answered already, or from before a reload) is ignored.
    @objc func relayDone(_ call: CAPPluginCall) {
        guard let id = call.getInt("id") else {
            call.reject("id must be a number")
            return
        }
        let code = call.getString("code")
        Self.onMain {
            WebRelay.answer(id: id, code: code)
            call.resolve()
        }
    }

    /// `relayReady()`: the page listens for `relay` now. What a native tab asked for before the page had loaded is sent.
    @objc func relayReady(_ call: CAPPluginCall) {
        Self.onMain {
            WebRelay.sendQueued()
            call.resolve()
        }
    }

    /// Runs `work` on the main thread in the order the calls arrived. Capacitor hands each call over on its own queue, in order; `DispatchQueue.main` keeps that order, which separate `Task { @MainActor in }` do not promise (review 6211264528): a quick `setWebFront(true)` then `false`, or two `navigate`s, land as they were sent.
    private static func onMain(_ work: @escaping @MainActor () -> Void) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated { work() }
        }
    }

    /// Sends a relay request to the web layer. False when there is no page listening (no bridge, or a page that has not started yet): the request is not waited for.
    static func sendRelay(_ data: [String: Any]) -> Bool {
        guard let instance, instance.hasListeners(relayEvent) else { return false }
        instance.notifyListeners(relayEvent, data: data)
        return true
    }

    /// Tells the web layer a paywall the native Tasks tab asked for is opening (`{ phase: 'open', source, trigger }`), before it knows whether one appears: a `close` with the outcome `failed` follows if none did.
    static func paywallOpened(source: String, trigger: String, itemType: String? = nil) {
        var data: [String: Any] = ["phase": "open", "source": source, "trigger": trigger]
        // The item stats' upsell (P3-03): its dismiss-reason answer carries the item's type, as from the web's own sheet.
        if let itemType { data["itemType"] = itemType }
        instance?.notifyListeners(paywallEvent, data: data)
    }

    /// Tells the web layer how that paywall ended (`{ phase: 'close', outcome, via?, purchaseInFlight?, purchasePending? }`), in the shape of `present`'s resolution.
    static func paywallClosed(_ resolution: PaywallActions.Resolution) {
        var data: [String: Any] = ["phase": "close"]
        for (key, value) in PaywallResolution.object(resolution) {
            data[key] = value
        }
        instance?.notifyListeners(paywallEvent, data: data)
    }

    /// Tells the web layer the weekly report cover is on screen (`{ phase: 'open' }`): once it is, never for a cover that failed to appear.
    static func weeklyReportOpened() {
        instance?.notifyListeners(weeklyReportEvent, data: ["phase": "open"])
    }

    /// Tells the web layer the weekly report cover is gone (`{ phase: 'close', outcome: 'dismissed' }`), as its dismissal begins.
    static func weeklyReportClosed() {
        instance?.notifyListeners(weeklyReportEvent, data: ["phase": "close", "outcome": "dismissed"])
    }
}
