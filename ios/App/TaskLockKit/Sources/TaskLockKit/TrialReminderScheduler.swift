import Foundation
import Observation

public struct TrialReminderContent: Equatable, Sendable {
    public let title: String
    public let body: String

    public init(title: String, body: String) {
        self.title = title
        self.body = body
    }

    public static func make(
        timeline: TrialTimeline.Timeline,
        premiumName: String,
        product: PaywallProduct?,
        now: Date = Date(),
        locale: Locale = .current,
        timeZone: TimeZone = .current,
        resolve: (PaywallMessage) -> String = PaywallCopy.englishText
    ) -> TrialReminderContent {
        let values = [
            "premiumName": premiumName,
            "date": PaywallDates.date(timeline.endsAt, now: now, locale: locale, timeZone: timeZone),
            "cancelDate": PaywallDates.date(timeline.cancelBefore, now: now, locale: locale, timeZone: timeZone),
            "cancelTime": PaywallDates.time(timeline.cancelBefore, locale: locale, timeZone: timeZone),
        ]
        let cadence = product.flatMap { SubscriptionCopy.cadence(SubscriptionCopy.parsePeriod($0.subscriptionPeriod), resolve: resolve) } ?? ""
        let body: String
        if let product, !cadence.isEmpty {
            body = resolve(PaywallMessage("paywall.reminder.body", values.merging(["price": product.priceString, "cadence": cadence]) { ours, _ in ours }))
        } else {
            body = resolve(PaywallMessage("paywall.reminder.body_no_price", values))
        }
        return TrialReminderContent(title: resolve(PaywallMessage("paywall.reminder.title", values)), body: body)
    }
}

@MainActor
public protocol ReminderCenter: AnyObject {
    func authorizationStatus() async -> TrialReminder.Permission
    func hasPendingReminder() async -> Bool
    func cancelReminder() async
    @discardableResult
    func scheduleReminder(_ content: TrialReminderContent, at remindAt: Double) async -> Bool
    func requestAuthorization() async -> TrialReminder.Permission?
}

@MainActor
@Observable
public final class TrialReminderScheduler {
    public enum Outcome: Equatable {
        case none
        case scheduled(TrialReminder.Record)
        case blocked(TrialReminder.Record)
    }

    public private(set) var permission: TrialReminder.Permission = .prompt
    public private(set) var outcome: Outcome = .none
    public private(set) var lastDecision: TrialReminder.Decision = .cancel

    private let store: PersistedStore
    private let center: any ReminderCenter
    private let telemetry: Telemetry
    private let now: @Sendable () -> Date
    private var reconciling = false
    private var rerun = false
    private var latest: TrialReminder.Subscription?

    public var content: @MainActor (TrialReminder.Subscription, TrialTimeline.Timeline) -> TrialReminderContent

    public init(
        store: PersistedStore,
        center: any ReminderCenter,
        telemetry: Telemetry,
        now: @escaping @Sendable () -> Date = { Date() },
        content: @escaping @MainActor (TrialReminder.Subscription, TrialTimeline.Timeline) -> TrialReminderContent = { _, timeline in
            TrialReminderContent.make(timeline: timeline, premiumName: "", product: nil)
        }
    ) {
        self.store = store
        self.center = center
        self.telemetry = telemetry
        self.now = now
        self.content = content
    }

    @discardableResult
    public func reconcile(subscription: TrialReminder.Subscription?) async -> TrialReminder.Decision {
        latest = subscription
        if reconciling {
            rerun = true
            return lastDecision
        }
        reconciling = true
        defer { reconciling = false }
        var decision = lastDecision
        repeat {
            rerun = false
            decision = await decide(latest ?? TrialReminder.Subscription.none)
        } while rerun
        lastDecision = decision
        return decision
    }

    public var lead: Int { TrialReminderLead.read(store) }

    public func setLead(_ days: Int) {
        try? TrialReminderLead.write(days, to: store)
    }

    public func refreshPermission() async {
        permission = await center.authorizationStatus()
    }

    @discardableResult
    public func askPermission() async -> TrialReminder.Permission {
        let prior = await center.authorizationStatus()
        permission = prior
        guard TrialReminder.mayAskPermission(prior) else { return prior }
        guard let result = await center.requestAuthorization() else {
            trackPermission(result: "error", prior: prior)
            return prior
        }
        permission = result
        trackPermission(result: result.rawValue, prior: prior)
        return result
    }

    private func trackPermission(result: String, prior: TrialReminder.Permission) {
        telemetry.track(.notificationPermissionResult, [
            "result": .string(result),
            "prior": .string(prior.rawValue),
            "source": "trial_reminder",
        ])
    }

    private func decide(_ subscription: TrialReminder.Subscription) async -> TrialReminder.Decision {
        let text = (try? store.text(forKey: StoredKey.trialReminder.rawKey)) ?? nil
        var record = TrialReminder.Record.parse(text)
        if record != nil, await !center.hasPendingReminder() { record = nil }
        let status = await center.authorizationStatus()
        permission = status
        let nowMs = now().timeIntervalSince1970 * 1000
        let decision = TrialReminder.reconcile(subscription: subscription, record: record, permission: status, now: nowMs, daysBefore: lead)
        switch decision {
        case .cancel:
            await center.cancelReminder()
            clearRecord(ifStored: text)
            outcome = .none
        case .keep(let wanted):
            outcome = .scheduled(wanted)
        case .schedule(let wanted):
            if await add(wanted, for: subscription, now: nowMs) {
                try? store.setText(wanted.encoded, forKey: StoredKey.trialReminder.rawKey, origin: .native)
                outcome = .scheduled(wanted)
            } else {
                clearRecord(ifStored: text)
                outcome = .none
            }
        case .blocked(let wanted):
            await center.cancelReminder()
            clearRecord(ifStored: text)
            outcome = .blocked(wanted)
        }
        return decision
    }

    private func add(_ wanted: TrialReminder.Record, for subscription: TrialReminder.Subscription, now: Double) async -> Bool {
        guard let startedAt = subscription.startedAt, let endsAt = subscription.endsAt else { return false }
        let timeline = TrialTimeline.timeline(startedAt: startedAt, endsAt: endsAt, now: now, daysBefore: lead)
        return await center.scheduleReminder(content(subscription, timeline), at: wanted.remindAt)
    }

    private func clearRecord(ifStored text: String?) {
        guard text != nil else { return }
        try? store.removeValue(forKey: StoredKey.trialReminder.rawKey, origin: .native)
    }
}
