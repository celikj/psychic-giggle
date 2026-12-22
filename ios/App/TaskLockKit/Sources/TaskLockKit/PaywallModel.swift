import Foundation
import Observation

// The native paywall's view model (roadmap P2-05b): the rules of
// docs/research/native-paywall-plan.md section 4 over the store, the reminder
// scheduler and the telemetry, without a view. `PaywallScreen` (App target)
// renders it; `PaywallModelTests` drives it through a stand-in `PaywallStore`,
// so the states (loading, unavailable, busy, pending, confirmed) are tested
// without StoreKit.
//
// Who sends what (plan section 5): this sends `paywall_viewed`,
// `paywall_dismissed`, `purchase_started` and `restore_started`; the store
// sends the outcome events, since it is the one that talked to RevenueCat.
// Nothing is ever shown for an action that returned after Close: the cover is
// gone, and the resolution already said a purchase was in flight.

/// The view model of the native paywall cover.
@MainActor
@Observable
public final class PaywallModel {
    /// How Premium arrived.
    public enum Started: String, Equatable {
        case trial, purchased, restored
    }

    /// The confirmed screen (plan section 1 and 3.8).
    public struct Confirmation: Equatable {
        public let started: Started
        /// The trial's timeline, when Premium is in a free trial; its dates are the store's.
        public let timeline: TrialTimeline.Timeline?

        public init(started: Started, timeline: TrialTimeline.Timeline?) {
            self.started = started
            self.timeline = timeline
        }
    }

    /// The last result's notice, in place. Information or error; never an alert.
    public enum Notice: Equatable {
        case info(PaywallMessage)
        case error(PaywallMessage)

        public var message: PaywallMessage {
            switch self {
            case .info(let message), .error(let message): return message
            }
        }
    }

    /// The states of the body in place of the plans (plan section 1).
    public enum Plans: Equatable {
        /// "Loading plans…": RevenueCat has not answered since launch, or a fetch is running.
        case loading
        /// It answered and no package came: the store's sentence and "Try again".
        case unavailable
        case ready
    }

    /// How the confirmation speaks of the reminder (plan section 3.8).
    public enum ReminderLine: Equatable {
        /// The trial has none, it is late, or nothing is pending.
        case none
        /// `reminder_set`: it is scheduled, and fires at this instant (epoch milliseconds).
        case promised(Double)
        /// `reminder_action`: iOS has not been asked; the row carries the button, for this instant.
        case askable(Double)
        /// `reminder_off`: the permission was denied, so the safe cancellation deadline is named instead.
        case off(TrialReminder.Record)
    }

    /// Where the cover is (P3-23): the lead page, the five dotted pages with the pinned card, or the reminder step between the start pill and the App Store sheet.
    public enum Step: Equatable {
        case lead
        case pages
        case reminder
    }

    /// What opened the paywall: the payload of `Shell.present('paywall', …)`, which is the web layer's request without its function.
    public struct Request: Equatable, Sendable {
        public let source: String
        public let trigger: String
        /// For `stats`: which kind of item's stats the upsell was on.
        public let itemType: String?
        public let throttled: Int
        public let sessionViews: Int
        /// At a limit: the label of the limit's way out, as the web layer sent it. It may quote the item's title, which stays on the device.
        public let withoutLockingLabel: String?

        public init(source: String, trigger: String, itemType: String? = nil, throttled: Int = 0, sessionViews: Int = 0, withoutLockingLabel: String? = nil) {
            self.source = source
            self.trigger = trigger
            self.itemType = itemType
            self.throttled = throttled
            self.sessionViews = sessionViews
            self.withoutLockingLabel = withoutLockingLabel
        }

        /// Reads `{ source, trigger, itemType?, throttled, sessionViews, withoutLocking?: { label } }` as the bridge hands it over. Nil when `source` or `trigger` is missing.
        public init?(payload: Any?) {
            guard let payload = payload as? [String: Any],
                  let source = payload["source"] as? String,
                  let trigger = payload["trigger"] as? String else { return nil }
            let label = (payload["withoutLocking"] as? [String: Any])?["label"] as? String
            self.init(
                source: source,
                trigger: trigger,
                itemType: payload["itemType"] as? String,
                throttled: (payload["throttled"] as? NSNumber)?.intValue ?? 0,
                sessionViews: (payload["sessionViews"] as? NSNumber)?.intValue ?? 0,
                withoutLockingLabel: label
            )
        }
    }

    public let request: Request
    /// Block screens the shield counted this week (P1-04), for the header line. The copy says "about"; nil or zero shows no line.
    public let stoppedThisWeek: Int?

    private let store: any PaywallStore
    private let reminders: TrialReminderScheduler
    private let telemetry: Telemetry
    private let now: @Sendable () -> Date
    private let gate = PaywallActions.Gate()

    /// The store action running, if any. Taken synchronously, before the store call.
    public private(set) var running: PaywallActions.Action?
    /// The plan the user picked; nil until one is, and then the first row stands in.
    public private(set) var selectedIdentifier: String?
    public private(set) var confirmation: Confirmation?
    /// The cover's step; it opens on the lead page.
    public private(set) var step: Step = .lead
    public private(set) var notice: Notice?
    /// A purchase on this paywall ended pending (Ask to Buy). Sticky for the life of the paywall, so no close leads into the dismiss-reason question.
    public private(set) var pendingPurchase = false
    private var converted = false
    private var resolved = false
    private var viewed = false
    /// "Continue" on the reminder step is running: a second tap is ignored.
    private var continuing = false
    /// The "Other plans" sheet is up.
    private var sheetOpen = false
    /// The pages `paywall_page_viewed` was sent for.
    private var pagesSeen: Set<String> = []
    /// The lead tapped on the reminder step, not yet kept.
    private var pickedLead: Int?

    /// Called once, with how the cover ended: the promise of `Shell.present` resolves with it.
    public var onClose: @MainActor (PaywallActions.Resolution) -> Void = { _ in }
    /// Opens a link of the terms block. The presenter shows it in Safari over the cover.
    public var onOpenURL: @MainActor (URL) -> Void = { _ in }

    public init(
        request: Request,
        store: any PaywallStore,
        reminders: TrialReminderScheduler,
        telemetry: Telemetry = .shared,
        stoppedThisWeek: Int? = nil,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.request = request
        self.store = store
        self.reminders = reminders
        self.telemetry = telemetry
        self.stoppedThisWeek = stoppedThisWeek
        self.now = now
    }

    // MARK: What the view shows

    /// The double-tap guard's state: the purchase button, the plan rows, the limit's way out and Restore are disabled and ignored; Close is not.
    public var busy: Bool { running != nil }

    public var plans: Plans {
        if !store.packages.isEmpty { return .ready }
        // As on the web today: a build with no store to ask (no RevenueCat key) shows the unavailable state, not an endless "Loading".
        if store.answered, !store.offeringsLoading { return .unavailable }
        return .loading
    }

    /// Annual first, monthly second, the rest in the store's order (plan section 4.5).
    public var packages: [PaywallPackage] {
        PaywallActions.order(store.packages) { $0.packageType }
    }

    /// Whether this Apple ID can still get the plan's introductory offer; nil when it is not checked yet.
    public func eligibility(for package: PaywallPackage) -> IntroOfferEligibility? {
        store.introEligibility[package.product.identifier]
    }

    /// The plan the card shows: the first in order (P3-23).
    public var headline: PaywallPackage? { PaywallStructure.headline(packages) }

    /// The plans of the "Other plans" sheet: every one but the card's.
    public var otherPackages: [PaywallPackage] { PaywallStructure.otherPlans(packages) }

    /// The selected plan: the first row when nothing was picked.
    public var selected: PaywallPackage? {
        let packages = self.packages
        return packages.first { $0.identifier == selectedIdentifier } ?? PaywallActions.defaultPackage(packages) { $0.packageType }
    }

    /// The store's own sentence under the unavailable state.
    public var offeringsError: String? { store.offeringsError }

    /// "Try again" is worth showing only where there is a store to ask.
    public var purchasesConfigured: Bool { store.configured }

    /// Whether a purchase may start now.
    public var canPurchase: Bool {
        !busy && confirmation == nil && selected != nil
    }

    /// Only a limit sends someone here "blocked" (also through "See Premium" next to it); settings, stats and the first unlock are browsing.
    public var isLimit: Bool { request.source == "locking" || request.source == "daily" }

    /// The system's notification permission, as last read.
    public var reminderPermission: TrialReminder.Permission { reminders.permission }

    /// The trial timeline card of the selected plan, a preview that assumes the purchase happens now (plan section 4.2). Nil when the plan has no free trial this Apple ID can still get.
    public var previewTimeline: TrialTimeline.Timeline? {
        guard let selected else { return nil }
        let offer = TrialTimeline.trialOffer(selected.product, store.introEligibility[selected.product.identifier])
        guard case .freeTrial(let dayCount) = offer, let days = dayCount else { return nil }
        return TrialTimeline.prospective(now: nowMs, trialDays: days)
    }

    /// The reminder line of the confirmation, from what the last decision left.
    public var confirmationReminder: ReminderLine {
        guard confirmation?.timeline != nil else { return .none }
        switch reminders.outcome {
        case .scheduled(let record): return .promised(record.remindAt)
        case .blocked(let record):
            return reminders.permission == .denied ? .off(record) : .askable(record.remindAt)
        case .none: return .none
        }
    }

    private var nowMs: Double { now().timeIntervalSince1970 * 1000 }

    /// The reminder step's timeline for the selected plan and the chosen lead, when the start pill goes through the step (a confirmed trial with room for a reminder, notifications not turned off); nil sends it straight to the purchase.
    public var reminderStepTimeline: TrialTimeline.Timeline? {
        guard let selected else { return nil }
        return PaywallStructure.reminderStep(selected.product, eligibility(for: selected), permission: reminders.permission, now: nowMs, daysBefore: reminderLead)
    }

    /// The reminder step's rows for the selected plan: each lead with its day.
    public var reminderChoices: [(daysBefore: Int, remindAt: Double)] {
        guard let selected else { return [] }
        return PaywallStructure.reminderChoices(selected.product, eligibility(for: selected), now: nowMs)
    }

    /// The lead picked on the reminder step; the stored one (3 when none) until a row is tapped. Kept only when Continue is tapped.
    public var reminderLead: Int { pickedLead ?? reminders.lead }

    /// A row of the reminder step.
    public func chooseReminderLead(_ days: Int) {
        guard step == .reminder, TrialReminderLead.choices.contains(days) else { return }
        pickedLead = days
    }

    // MARK: While the cover is up

    /// Once, when the cover has appeared: `paywall_viewed`, a fresh eligibility check and the permission.
    public func appear() {
        guard !viewed else { return }
        viewed = true
        telemetry.track(.paywallViewed, [
            "source": .string(request.source),
            "trigger": .string(request.trigger),
            "throttled": .number(Double(request.throttled)),
            "session_views": .number(Double(request.sessionViews)),
            "item_type": request.itemType.map(TelemetryProp.string),
        ])
        Task { await self.store.refreshIntroEligibility() }
        Task { await self.reminders.refreshPermission() }
        // The plans are read once at launch; if that read came back empty (StoreKit not ready yet, no network), the paywall would stay on "unavailable" until Try again. Read them again as it opens.
        if store.packages.isEmpty, !store.offeringsLoading {
            Task { await self.store.fetchOfferings() }
        }
    }

    /// Tapping a row selects it; the timeline card and the purchase button follow.
    public func select(_ package: PaywallPackage) {
        guard !busy, confirmation == nil, packages.contains(where: { $0.identifier == package.identifier }) else { return }
        selectedIdentifier = package.identifier
    }

    /// The lead page's button: on to the dotted pages.
    public func showPages() {
        guard confirmation == nil, step == .lead else { return }
        step = .pages
    }

    /// A page of the cover showed: `paywall_page_viewed`, once per page on this cover. The pages are `PaywallStructure.Page`'s and `reminder`.
    public func pageShown(_ page: String) {
        guard !resolved, confirmation == nil, !pagesSeen.contains(page) else { return }
        pagesSeen.insert(page)
        telemetry.track(.paywallPageViewed, [
            "page": .string(page),
            "source": .string(request.source),
            "trigger": .string(request.trigger),
        ])
    }

    /// The "Other plans" sheet opened or closed. Open, its first plan is picked (a plan picked in it stays while it is open); closed, the card's plan again, so the pinned pill always buys what the card shows. Closed on the way to the reminder step, the sheet's plan stays until that purchase has run.
    public func otherPlansShown(_ shown: Bool) {
        sheetOpen = shown
        guard confirmation == nil else { return }
        if shown {
            guard !busy else { return }
            if let first = otherPackages.first, !otherPackages.contains(where: { $0.identifier == selectedIdentifier }) {
                selectedIdentifier = first.identifier
            }
        } else if step != .reminder {
            selectedIdentifier = headline?.identifier
        }
    }

    /// The start pill (the card's or the sheet's): through the reminder step when the selected plan has one, else the purchase at once.
    public func start() async {
        guard !resolved, canPurchase else { return }
        if reminderStepTimeline != nil {
            step = .reminder
            pageShown("reminder")
            return
        }
        await purchase()
    }

    /// "Continue" on the reminder step: iOS's dialog while it may still be asked, then back on the pages and the purchase, whatever the answer.
    public func continueFromReminder() async {
        guard !resolved, step == .reminder, confirmation == nil, !busy, !continuing else { return }
        continuing = true
        defer { continuing = false }
        // The choice is kept first: a grant reconciles at once, and the purchase's own decision reads it.
        if let pickedLead { reminders.setLead(pickedLead) }
        await askReminderPermission()
        // Closed while iOS's dialog was up: no App Store sheet after the cover is gone.
        guard !resolved else { return }
        step = .pages
        await purchase()
        // Back on the pages with the sheet down: the pill buys the card's plan again.
        if !sheetOpen, confirmation == nil { selectedIdentifier = headline?.identifier }
    }

    /// Buys the selected plan. One store action at a time.
    public func purchase() async {
        guard confirmation == nil, let package = selected, gate.tryBegin(.purchase) else { return }
        running = .purchase
        notice = nil
        telemetry.track(.purchaseStarted, ["package": .string(package.telemetryPackage)])
        defer {
            gate.end()
            running = nil
        }
        let before = confirmation
        apply(await store.purchase(identifier: package.identifier))
        await decideReminder(after: before)
    }

    public func restore() async {
        guard confirmation == nil, gate.tryBegin(.restore) else { return }
        running = .restore
        notice = nil
        telemetry.track(.restoreStarted)
        defer {
            gate.end()
            running = nil
        }
        let before = confirmation
        apply(await store.restore())
        await decideReminder(after: before)
    }

    /// Once Premium arrived, the reminder's decision runs at once as well (the store runs it on the customer info update): the confirmation's line is right when it appears.
    private func decideReminder(after before: Confirmation?) async {
        if confirmation != nil, before == nil {
            await reminders.reconcile(subscription: store.subscription)
        }
    }

    /// "Try again" in the unavailable state: the same plan of reads over.
    public func tryAgain() async {
        await store.fetchOfferings()
    }

    /// Close, from the top right. Allowed while an action runs: the action completes in the background and still updates Premium and the reminder.
    public func close() {
        guard !resolved, confirmation == nil else { return }
        if !converted {
            telemetry.track(.paywallDismissed, [
                "source": .string(request.source),
                "trigger": .string(request.trigger),
                "via": "close",
            ])
        }
        resolve(PaywallActions.Resolution(outcome: .dismissed, via: .close, purchaseInFlight: running != nil, purchasePending: pendingPurchase))
    }

    /// The limit's way out: the web layer runs the limit's own action when the resolution arrives. Nothing once the cover is resolved (a second tap around its dismissal).
    public func continueWithoutLocking() {
        guard !resolved, !busy, !converted, confirmation == nil, request.withoutLockingLabel != nil else { return }
        telemetry.track(.paywallDismissed, [
            "source": .string(request.source),
            "trigger": .string(request.trigger),
            "via": "without_locking",
        ])
        resolve(PaywallActions.Resolution(outcome: .dismissed, via: .withoutLocking, purchaseInFlight: false, purchasePending: pendingPurchase))
    }

    /// "Done" on the confirmed screen.
    public func done() {
        guard confirmation != nil else { return }
        resolve(PaywallActions.Resolution(outcome: .converted))
    }

    /// A customer info update arrived while the cover is open. Premium by any route but our own running action (Ask to Buy, a restore elsewhere): a trial shows the confirmation, so the reminder can be offered; anything else closes the cover as converted at once.
    public func premiumArrived() {
        guard !resolved, confirmation == nil, running == nil, store.isPremium else { return }
        converted = true
        if let timeline = trialTimeline {
            confirmation = Confirmation(started: .trial, timeline: timeline)
        } else {
            resolve(PaywallActions.Resolution(outcome: .converted))
        }
    }

    /// The paywall's reminder ask (plan section 4.3): the system dialog, and on a grant the decision runs again, so the reminder is scheduled.
    public func askReminderPermission() async {
        guard TrialReminder.mayAskPermission(reminders.permission) else { return }
        let result = await reminders.askPermission()
        if result == .granted {
            await reminders.reconcile(subscription: store.subscription)
        }
    }

    // MARK: Results

    private var trialTimeline: TrialTimeline.Timeline? {
        guard let subscription = store.subscription, subscription.trial,
              let startedAt = subscription.startedAt, let endsAt = subscription.endsAt else { return nil }
        return TrialTimeline.timeline(startedAt: startedAt, endsAt: endsAt, now: nowMs, daysBefore: reminders.lead)
    }

    private func apply(_ result: PurchaseRules.PurchaseResult) {
        switch PaywallActions.step(after: result) {
        case .converted(let started, _):
            guard let kind = Started(rawValue: started) else { return }
            converted = true
            guard !resolved, confirmation == nil else { return }
            confirmation = Confirmation(started: kind, timeline: kind == .trial ? trialTimeline : nil)
        case .notice(let tone, let message, let pending):
            pendingPurchase = pendingPurchase || pending
            guard !resolved else { return }
            notice = tone == .info ? Notice.info(message) : Notice.error(message)
        case .silent(let pending):
            pendingPurchase = pendingPurchase || pending
        }
    }

    private func apply(_ result: PurchaseRules.RestoreResult) {
        switch PaywallActions.step(after: result) {
        case .converted:
            converted = true
            guard !resolved, confirmation == nil else { return }
            confirmation = Confirmation(started: .restored, timeline: trialTimeline)
        case .notice(let tone, let message, _):
            guard !resolved else { return }
            notice = tone == .info ? Notice.info(message) : Notice.error(message)
        case .silent:
            break
        }
    }

    private func resolve(_ resolution: PaywallActions.Resolution) {
        guard !resolved else { return }
        resolved = true
        onClose(resolution)
    }
}
