import Foundation
import Observation

@MainActor
@Observable
public final class PaywallModel {
    public enum Started: String, Equatable {
        case trial, purchased, restored
    }

    public struct Confirmation: Equatable {
        public let started: Started
        public let timeline: TrialTimeline.Timeline?

        public init(started: Started, timeline: TrialTimeline.Timeline?) {
            self.started = started
            self.timeline = timeline
        }
    }

    public enum Notice: Equatable {
        case info(PaywallMessage)
        case error(PaywallMessage)

        public var message: PaywallMessage {
            switch self {
            case .info(let message), .error(let message): return message
            }
        }
    }

    public enum Plans: Equatable {
        case loading
        case unavailable
        case ready
    }

    public enum ReminderLine: Equatable {
        case none
        case promised(Double)
        case askable(Double)
        case off(TrialReminder.Record)
    }

    public enum Step: Equatable {
        case lead
        case pages
        case reminder
    }

    public struct Request: Equatable, Sendable {
        public let source: String
        public let trigger: String
        public let itemType: String?
        public let throttled: Int
        public let withoutLockingLabel: String?
        public let required: Bool

        public init(source: String, trigger: String, itemType: String? = nil, throttled: Int = 0, withoutLockingLabel: String? = nil, required: Bool = false) {
            self.source = source
            self.trigger = trigger
            self.itemType = itemType
            self.throttled = throttled
            self.withoutLockingLabel = withoutLockingLabel
            self.required = required
        }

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
                withoutLockingLabel: label,
                required: payload["required"] as? Bool ?? false
            )
        }
    }

    public let request: Request
    public let stoppedThisWeek: Int?

    private let store: any PaywallStore
    private let reminders: TrialReminderScheduler
    private let telemetry: Telemetry
    private let views: PaywallSessionViews
    private let now: @Sendable () -> Date
    private let patience: TimeInterval
    private let gate = PaywallActions.Gate()

    public private(set) var running: PaywallActions.Action?
    public private(set) var selectedIdentifier: String?
    public private(set) var confirmation: Confirmation?
    public private(set) var step: Step = .lead
    public private(set) var notice: Notice?
    public private(set) var pendingPurchase = false
    public private(set) var storeTrouble = false
    private var plansAreSlow = false
    private var converted = false
    private var resolved = false
    private var viewed = false
    private var continuing = false
    private var sheetOpen = false
    private var pagesSeen: Set<String> = []
    private var pickedLead: Int?

    public var onClose: @MainActor (PaywallActions.Resolution) -> Void = { _ in }
    public var onOpenURL: @MainActor (URL) -> Void = { _ in }

    public init(
        request: Request,
        store: any PaywallStore,
        reminders: TrialReminderScheduler,
        telemetry: Telemetry = .shared,
        stoppedThisWeek: Int? = nil,
        views: PaywallSessionViews = .shared,
        patience: TimeInterval = 10,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.request = request
        self.store = store
        self.reminders = reminders
        self.telemetry = telemetry
        self.stoppedThisWeek = stoppedThisWeek
        self.views = views
        self.patience = patience
        self.now = now
    }

    public var busy: Bool { running != nil }

    public var plans: Plans {
        if !store.packages.isEmpty { return .ready }
        if store.answered, !store.offeringsLoading { return .unavailable }
        return .loading
    }

    public var packages: [PaywallPackage] {
        PaywallActions.order(store.packages) { $0.packageType }
    }

    public func eligibility(for package: PaywallPackage) -> IntroOfferEligibility? {
        store.introEligibility[package.product.identifier]
    }

    public var headline: PaywallPackage? { PaywallStructure.headline(packages) }

    public var otherPackages: [PaywallPackage] { PaywallStructure.otherPlans(packages) }

    public var selected: PaywallPackage? {
        let packages = self.packages
        return packages.first { $0.identifier == selectedIdentifier } ?? PaywallActions.defaultPackage(packages) { $0.packageType }
    }

    public var offeringsError: String? { store.offeringsError }

    public var purchasesConfigured: Bool { store.configured }

    public var canPurchase: Bool {
        !busy && confirmation == nil && selected != nil
    }

    public var mayContinue: Bool {
        guard request.required, !resolved, confirmation == nil, !busy else { return false }
        return pendingPurchase || storeTrouble || plans == .unavailable || (plansAreSlow && plans == .loading)
    }

    public var requiredBody: PaywallMessage {
        PaywallStructure.requiredBody(trigger: request.trigger, trialDays: headline.flatMap { PaywallStructure.trialDays($0.product, eligibility(for: $0)) })
    }

    public var isLimit: Bool { request.source == "locking" || request.source == "daily" }

    public var reminderPermission: TrialReminder.Permission { reminders.permission }

    public var previewTimeline: TrialTimeline.Timeline? {
        guard let selected else { return nil }
        let offer = TrialTimeline.trialOffer(selected.product, store.introEligibility[selected.product.identifier])
        guard case .freeTrial(let dayCount) = offer, let days = dayCount else { return nil }
        return TrialTimeline.prospective(now: nowMs, trialDays: days)
    }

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

    public var reminderStepTimeline: TrialTimeline.Timeline? {
        guard let selected else { return nil }
        return PaywallStructure.reminderStep(selected.product, eligibility(for: selected), permission: reminders.permission, now: nowMs, daysBefore: reminderLead)
    }

    public var reminderChoices: [(daysBefore: Int, remindAt: Double)] {
        guard let selected else { return [] }
        return PaywallStructure.reminderChoices(selected.product, eligibility(for: selected), now: nowMs)
    }

    public var reminderLead: Int { pickedLead ?? reminders.lead }

    public func chooseReminderLead(_ days: Int) {
        guard step == .reminder, TrialReminderLead.choices.contains(days) else { return }
        pickedLead = days
    }

    public func appear() {
        guard !viewed else { return }
        viewed = true
        telemetry.track(.paywallViewed, [
            "source": .string(request.source),
            "trigger": .string(request.trigger),
            "throttled": .number(Double(request.throttled)),
            "session_views": .number(Double(views.appeared())),
            "item_type": request.itemType.map(TelemetryProp.string),
        ])
        Task { await self.store.refreshIntroEligibility() }
        Task { await self.reminders.refreshPermission() }
        if store.packages.isEmpty || store.missesCurrentPlans, !store.offeringsLoading {
            Task { await self.store.fetchOfferings() }
        }
        if request.required {
            Task { [weak self, patience] in
                try? await Task.sleep(for: .seconds(patience))
                self?.plansAreSlow = true
            }
        }
    }

    public func select(_ package: PaywallPackage) {
        guard !busy, confirmation == nil, packages.contains(where: { $0.identifier == package.identifier }) else { return }
        selectedIdentifier = package.identifier
    }

    public func showPages() {
        guard confirmation == nil, step == .lead else { return }
        step = .pages
    }

    public func stepBack() {
        guard request.required, confirmation == nil, !busy, !continuing else { return }
        switch step {
        case .lead: return
        case .pages: step = .lead
        case .reminder:
            step = .lead
            selectedIdentifier = headline?.identifier
        }
    }

    public func pageShown(_ page: String) {
        guard !resolved, confirmation == nil, !pagesSeen.contains(page) else { return }
        pagesSeen.insert(page)
        telemetry.track(.paywallPageViewed, [
            "page": .string(page),
            "source": .string(request.source),
            "trigger": .string(request.trigger),
        ])
    }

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

    public func start() async {
        guard !resolved, canPurchase else { return }
        if reminderStepTimeline != nil {
            step = .reminder
            pageShown("reminder")
            return
        }
        await purchase()
    }

    public func continueFromReminder() async {
        guard !resolved, step == .reminder, confirmation == nil, !busy, !continuing else { return }
        continuing = true
        defer { continuing = false }
        if let pickedLead { reminders.setLead(pickedLead) }
        await askReminderPermission()
        guard !resolved else { return }
        step = .pages
        await purchase()
        if !sheetOpen, confirmation == nil { selectedIdentifier = headline?.identifier }
    }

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

    private func decideReminder(after before: Confirmation?) async {
        if confirmation != nil, before == nil {
            await reminders.reconcile(subscription: store.subscription)
        }
    }

    public func tryAgain() async {
        await store.fetchOfferings()
    }

    public func close() {
        guard !resolved, confirmation == nil, !request.required else { return }
        if !converted {
            telemetry.track(.paywallDismissed, [
                "source": .string(request.source),
                "trigger": .string(request.trigger),
                "via": "close",
            ])
        }
        resolve(PaywallActions.Resolution(outcome: .dismissed, via: .close, purchaseInFlight: running != nil, purchasePending: pendingPurchase))
    }

    public func continueForNow() {
        guard mayContinue else { return }
        telemetry.track(.paywallDismissed, [
            "source": .string(request.source),
            "trigger": .string(request.trigger),
            "via": "continue",
        ])
        resolve(PaywallActions.Resolution(outcome: .dismissed, via: .continueForNow, purchaseInFlight: false, purchasePending: pendingPurchase))
    }

    public func noLongerRequired() {
        guard request.required, !resolved, !busy, confirmation == nil else { return }
        resolve(PaywallActions.Resolution(outcome: .dismissed))
    }

    public func continueWithoutLocking() {
        guard !resolved, !busy, !converted, confirmation == nil, request.withoutLockingLabel != nil else { return }
        telemetry.track(.paywallDismissed, [
            "source": .string(request.source),
            "trigger": .string(request.trigger),
            "via": "without_locking",
        ])
        resolve(PaywallActions.Resolution(outcome: .dismissed, via: .withoutLocking, purchaseInFlight: false, purchasePending: pendingPurchase))
    }

    public func done() {
        guard confirmation != nil else { return }
        resolve(PaywallActions.Resolution(outcome: .converted))
    }

    public func premiumArrived() {
        guard !resolved, confirmation == nil, running == nil, store.isPremium else { return }
        converted = true
        if let timeline = trialTimeline {
            confirmation = Confirmation(started: .trial, timeline: timeline)
        } else {
            resolve(PaywallActions.Resolution(outcome: .converted))
        }
    }

    public func askReminderPermission() async {
        guard TrialReminder.mayAskPermission(reminders.permission) else { return }
        let result = await reminders.askPermission()
        if result == .granted {
            await reminders.reconcile(subscription: store.subscription)
        }
    }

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
            storeTrouble = storeTrouble || tone == .error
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
            storeTrouble = storeTrouble || tone == .error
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
