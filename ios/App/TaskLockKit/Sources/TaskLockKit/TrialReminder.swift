import Foundation

/// The day-5 reminder of a free trial (roadmap P2-05, P2-05b1): when one local
/// notification is scheduled, when it is cancelled, and what is remembered
/// about it on the device. A port of `src/lib/trialReminder.ts`; both are held
/// to `src/lib/__fixtures__/trial-reminder.json`, generated from the TypeScript.
///
/// One reminder at most, with one fixed identifier: adding a request with an
/// identifier that is already pending replaces it, so the scheduler can always
/// "make the device match the decision". The reminder follows the system's
/// notification permission only.
public enum TrialReminder {
    /// The lowest id of the native range (ADR 0001, section 2).
    public static let id = "3000000000"

    /// Web reminders are below this; native ones are 3,000,000,000 and up.
    public static let webReminderIdLimit: Double = 2_100_000_000

    /// Whether a pending notification is the web layer's to cancel.
    public static func isWebReminderId(_ id: Double) -> Bool {
        id.isFinite && id.rounded() == id && id >= 0 && id < webReminderIdLimit
    }

    /// `UNAuthorizationStatus` as the paywall needs it: `prompt` is "not determined".
    public enum Permission: String, Equatable {
        case granted
        case denied
        case prompt
    }

    /// iOS shows its permission dialog once per app: asking is worthwhile only while `prompt`.
    public static func mayAskPermission(_ status: Permission) -> Bool {
        status == .prompt
    }

    /// What RevenueCat says about the Premium subscription.
    public struct Subscription: Equatable {
        public enum Ownership: String, Equatable {
            case purchased = "PURCHASED"
            case familyShared = "FAMILY_SHARED"
            case unknown = "UNKNOWN"
        }

        public var active: Bool
        public var trial: Bool
        public var willRenew: Bool
        /// Epoch milliseconds, if the store reported them.
        public var startedAt: Double?
        public var endsAt: Double?
        /// RevenueCat's `EntitlementInfo.ownershipType` on the `premium` entitlement.
        public var ownership: Ownership
        /// The store product the entitlement is for (P2-05b), for the reminder's price and cadence.
        public var productIdentifier: String?

        public init(active: Bool, trial: Bool, willRenew: Bool, startedAt: Double?, endsAt: Double?, ownership: Ownership, productIdentifier: String? = nil) {
            self.active = active
            self.trial = trial
            self.willRenew = willRenew
            self.startedAt = startedAt
            self.endsAt = endsAt
            self.ownership = ownership
            self.productIdentifier = productIdentifier
        }

        /// No active entitlement: the answer that always cancels the reminder.
        public static let none = Subscription(active: false, trial: false, willRenew: false, startedAt: nil, endsAt: nil, ownership: .unknown)
    }

    /// A reminder is due for exactly these: a trial this Apple ID bought that will be billed.
    public static func wants(_ s: Subscription) -> Bool {
        s.active && s.trial && s.willRenew && s.ownership == .purchased
    }

    /// `tl_trial_reminder`: `{"v":1,"trialEndsAt":…,"remindAt":…}`, epoch milliseconds.
    public struct Record: Equatable {
        public static let version = 1
        public let trialEndsAt: Double
        public let remindAt: Double

        public init(trialEndsAt: Double, remindAt: Double) {
            self.trialEndsAt = trialEndsAt
            self.remindAt = remindAt
        }

        /// Anything missing, unreadable or of another version is "nothing scheduled".
        public static func parse(_ text: String?) -> Record? {
            guard let text, !text.isEmpty, case .object(let members)? = JSONValue.parse(text) else { return nil }
            guard case .number(let v)? = members["v"], v == Double(version),
                  case .number(let ends)? = members["trialEndsAt"], isEpochMs(ends),
                  case .number(let remind)? = members["remindAt"], isEpochMs(remind) else { return nil }
            return Record(trialEndsAt: ends, remindAt: remind)
        }

        /// The text to store: the same compact JSON the web layer's `JSON.stringify` writes.
        public var encoded: String {
            "{\"v\":\(Record.version),\"trialEndsAt\":\(Record.integer(trialEndsAt)),\"remindAt\":\(Record.integer(remindAt))}"
        }

        private static func isEpochMs(_ value: Double) -> Bool {
            value.isFinite && value.rounded() == value
        }

        private static func integer(_ value: Double) -> String {
            String(Int64(value))
        }
    }

    public enum Decision: Equatable {
        /// A reminder must not fire: remove the pending request and the record (harmless when neither exists).
        case cancel
        /// The wanted reminder is already the one on record: leave it.
        case keep(Record)
        /// Add the request (replacing any other with the same identifier) and write the record.
        case schedule(Record)
        /// Wanted, but the permission isn't granted: remove anything stale, add nothing, promise nothing.
        case blocked(Record)
    }

    /// What to do about the reminder, given RevenueCat's latest answer, the
    /// record on the device and the notification permission.
    public static func reconcile(
        subscription: Subscription,
        record: Record?,
        permission: Permission,
        now: Double,
        reminderHour: Int = TrialTimeline.reminderHour,
        daysBefore: Int = TrialTimeline.reminderDaysBeforeBilling,
        timeZone: TimeZone = .current
    ) -> Decision {
        // Cancel even with no record: a request can outlive it.
        guard wants(subscription), let startedAt = subscription.startedAt, let endsAt = subscription.endsAt else { return .cancel }
        let timeline = TrialTimeline.timeline(startedAt: startedAt, endsAt: endsAt, now: now, reminderHour: reminderHour, daysBefore: daysBefore, timeZone: timeZone)
        guard timeline.reminder == .upcoming, let remindAt = timeline.reminderAt else { return .cancel }
        let wanted = Record(trialEndsAt: endsAt, remindAt: remindAt)
        if record == wanted { return .keep(wanted) }
        if permission != .granted { return .blocked(wanted) }
        return .schedule(wanted)
    }
}

/// `tl_trial_reminder_lead` (P3-23): how many days before the billing day the
/// trial reminder fires, as the user chose it on the paywall's reminder step.
/// A JSON number, 2 or 3. Absent (every install before P3-23), unreadable or any
/// other value reads as 3, the day-5 reminder of D17, so nothing changes for
/// anyone who never chose. Native alone writes and reads it.
public enum TrialReminderLead {
    /// The choices the reminder step offers, in its order.
    public static let choices = [2, 3]
    /// The lead when none was chosen (D17).
    public static let standard = TrialTimeline.reminderDaysBeforeBilling

    /// The stored lead, or the standard one.
    public static func read(_ store: PersistedStore) -> Int {
        sanitize(store.value(Int.self, for: .trialReminderLead))
    }

    /// Writes a lead the step offers; any other value is not written.
    public static func write(_ days: Int, to store: PersistedStore) throws {
        guard choices.contains(days) else { return }
        try store.write(days, for: .trialReminderLead)
    }

    /// A value the step offers, or the standard one.
    public static func sanitize(_ days: Int?) -> Int {
        guard let days, choices.contains(days) else { return standard }
        return days
    }

    /// The choices a trial of `trialDays` has room for: never on the day the trial starts.
    public static func choices(trialDays: Int) -> [Int] {
        choices.filter { trialDays >= $0 + 1 }
    }
}
