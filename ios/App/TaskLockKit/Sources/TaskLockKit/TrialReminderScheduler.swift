import Foundation
import Observation

// The day-5 reminder's scheduler (roadmap P2-05b, plan section 4.3): the thin
// adapter that makes the device match the decision of `TrialReminder`. It is
// here, over a protocol in front of `UNUserNotificationCenter`, so XCTest can
// run it; the App target supplies the notification center (`NotificationReminderCenter`,
// in TrialReminderCenter.swift) and the moments it runs on.

/// What the reminder notification says. Fixed when the request is added.
public struct TrialReminderContent: Equatable, Sendable {
    public let title: String
    public let body: String

    public init(title: String, body: String) {
        self.title = title
        self.body = body
    }

    /// The text of plan section 3.9 for a trial. `{date}` is the billing day and `{cancelDate}, {cancelTime}` is `cancelBefore` (the end minus 24 hours), as every text about avoiding the charge names it. The body with the price is used when the purchased product's price and period are known; otherwise the second, which promises nothing about the amount.
    public static func make(
        timeline: TrialTimeline.Timeline,
        premiumName: String,
        product: PaywallProduct?,
        locale: Locale = .current,
        timeZone: TimeZone = .current,
        resolve: (PaywallMessage) -> String = PaywallCopy.englishText
    ) -> TrialReminderContent {
        let values = [
            "premiumName": premiumName,
            "date": PaywallDates.date(timeline.endsAt, locale: locale, timeZone: timeZone),
            "cancelDate": PaywallDates.date(timeline.cancelBefore, locale: locale, timeZone: timeZone),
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

/// The notification center as the reminder uses it. The App target's adapter answers from `UNUserNotificationCenter`; the tests stand one in.
@MainActor
public protocol ReminderCenter: AnyObject {
    func authorizationStatus() async -> TrialReminder.Permission
    /// Removes the pending request with the reminder's identifier. Harmless when there is none.
    func cancelReminder() async
    /// Adds the request, replacing any other with the same identifier. False when the center refused it.
    @discardableResult
    func scheduleReminder(_ content: TrialReminderContent, at remindAt: Double) async -> Bool
    /// Shows iOS's own dialog, which it does once per app. Nil when the center failed.
    func requestAuthorization() async -> TrialReminder.Permission?
}

/// Carries `TrialReminder.reconcile` out against the persisted record and the
/// notification center, and asks for the permission.
///
/// The decision logic is `TrialReminder`'s (P2-05b1); this only reads and
/// writes: `cancel` and `blocked` remove the pending request and the record,
/// `schedule` adds the request and writes the record, `keep` touches nothing.
/// The reminder follows the system's notification permission only: the in-app
/// reminders switch (`tl_notifications_enabled`) governs task reminders and
/// leaves this one alone.
@MainActor
@Observable
public final class TrialReminderScheduler {
    /// What the last decision left on the device.
    public enum Outcome: Equatable {
        case none
        /// The reminder is pending; it fires at the record's `remindAt`.
        case scheduled(TrialReminder.Record)
        /// Wanted, but the permission isn't granted: nothing is pending, and nothing may be promised.
        case blocked(TrialReminder.Record)
    }

    /// The system's notification permission, as last read.
    public private(set) var permission: TrialReminder.Permission = .prompt
    /// What the last decision left. Read it for the copy: `scheduled` is a promise the device keeps.
    public private(set) var outcome: Outcome = .none
    public private(set) var lastDecision: TrialReminder.Decision = .cancel

    private let store: PersistedStore
    private let center: any ReminderCenter
    private let telemetry: Telemetry
    private let now: @Sendable () -> Date
    private var reconciling = false
    private var rerun = false
    private var latest: TrialReminder.Subscription?

    /// The notification's text for a subscription and its timeline. The App target's `PurchaseService` sets one that looks the product up among the loaded packages, builds with the screen's catalog lookup and names the app.
    public var content: @MainActor (TrialReminder.Subscription, TrialTimeline.Timeline) -> TrialReminderContent

    /// - Parameters:
    ///   - content: See `content`. The default is the plan's English text without a price.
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

    /// Makes the device match the decision for `subscription` (nil: no active entitlement). Runs on every customer info update and whenever the permission changes while the app is open.
    ///
    /// One decision at a time: a call that arrives while one is running is answered by running once more with its own subscription, so the newest state always has the last word.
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

    /// How many days before the billing day the reminder fires: the paywall's choice (P3-23), 3 when none was made.
    public var lead: Int { TrialReminderLead.read(store) }

    /// Keeps the paywall's choice. The next decision schedules the reminder for it, replacing one for another day.
    public func setLead(_ days: Int) {
        try? TrialReminderLead.write(days, to: store)
    }

    /// Reads the permission again: iOS Settings may have changed it while the app was away.
    public func refreshPermission() async {
        permission = await center.authorizationStatus()
    }

    /// The paywall's reminder ask. Only while the status is `prompt` does iOS show its dialog; later taps return the earlier answer without one. The answer is `notification_permission_result` with `source: trial_reminder`; only `prior = prompt` means the dialog was shown.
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
        let record = TrialReminder.Record.parse(text)
        let status = await center.authorizationStatus()
        permission = status
        let nowMs = now().timeIntervalSince1970 * 1000
        let decision = TrialReminder.reconcile(subscription: subscription, record: record, permission: status, now: nowMs, daysBefore: lead)
        switch decision {
        case .cancel:
            // Also with no record: a request can outlive it (Clear data, a write that failed).
            await center.cancelReminder()
            clearRecord(ifStored: text)
            outcome = .none
        case .keep(let wanted):
            // Not the permission's business: a reminder already scheduled stays when it is taken away later, because iOS then simply doesn't show it.
            outcome = .scheduled(wanted)
        case .schedule(let wanted):
            if await add(wanted, for: subscription, now: nowMs) {
                try? store.setText(wanted.encoded, forKey: StoredKey.trialReminder.rawKey, origin: .native)
                outcome = .scheduled(wanted)
            } else {
                // Nothing was promised, so the record says nothing is scheduled; the next decision tries again.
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
