import Foundation

public enum TrialReminder {
    public static let id = "3000000000"

    public static let webReminderIdLimit: Double = 2_100_000_000

    public static func isWebReminderId(_ id: Double) -> Bool {
        id.isFinite && id.rounded() == id && id >= 0 && id < webReminderIdLimit
    }

    public enum Permission: String, Equatable {
        case granted
        case denied
        case prompt
    }

    public static func mayAskPermission(_ status: Permission) -> Bool {
        status == .prompt
    }

    public struct Subscription: Equatable {
        public enum Ownership: String, Equatable {
            case purchased = "PURCHASED"
            case familyShared = "FAMILY_SHARED"
            case unknown = "UNKNOWN"
        }

        public var active: Bool
        public var trial: Bool
        public var willRenew: Bool
        public var startedAt: Double?
        public var endsAt: Double?
        public var ownership: Ownership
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

        public static let none = Subscription(active: false, trial: false, willRenew: false, startedAt: nil, endsAt: nil, ownership: .unknown)
    }

    public static func wants(_ s: Subscription) -> Bool {
        s.active && s.trial && s.willRenew && s.ownership == .purchased
    }

    public struct Record: Equatable {
        public static let version = 1
        public let trialEndsAt: Double
        public let remindAt: Double

        public init(trialEndsAt: Double, remindAt: Double) {
            self.trialEndsAt = trialEndsAt
            self.remindAt = remindAt
        }

        public static func parse(_ text: String?) -> Record? {
            guard let text, !text.isEmpty, case .object(let members)? = JSONValue.parse(text) else { return nil }
            guard case .number(let v)? = members["v"], v == Double(version),
                  case .number(let ends)? = members["trialEndsAt"], isEpochMs(ends),
                  case .number(let remind)? = members["remindAt"], isEpochMs(remind) else { return nil }
            return Record(trialEndsAt: ends, remindAt: remind)
        }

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
        case cancel
        case keep(Record)
        case schedule(Record)
        case blocked(Record)
    }

    public static func reconcile(
        subscription: Subscription,
        record: Record?,
        permission: Permission,
        now: Double,
        reminderHour: Int = TrialTimeline.reminderHour,
        daysBefore: Int = TrialTimeline.reminderDaysBeforeBilling,
        timeZone: TimeZone = .current
    ) -> Decision {
        guard wants(subscription), let startedAt = subscription.startedAt, let endsAt = subscription.endsAt else { return .cancel }
        let timeline = TrialTimeline.timeline(startedAt: startedAt, endsAt: endsAt, now: now, reminderHour: reminderHour, daysBefore: daysBefore, timeZone: timeZone)
        guard timeline.reminder == .upcoming, let remindAt = timeline.reminderAt else { return .cancel }
        let wanted = Record(trialEndsAt: endsAt, remindAt: remindAt)
        if record == wanted { return .keep(wanted) }
        if permission != .granted { return .blocked(wanted) }
        return .schedule(wanted)
    }
}

public enum TrialReminderLead {
    public static let choices = [2, 3]
    public static let standard = TrialTimeline.reminderDaysBeforeBilling

    public static func read(_ store: PersistedStore) -> Int {
        sanitize(store.value(Int.self, for: .trialReminderLead))
    }

    public static func write(_ days: Int, to store: PersistedStore) throws {
        guard choices.contains(days) else { return }
        try store.write(days, for: .trialReminderLead)
    }

    public static func sanitize(_ days: Int?) -> Int {
        guard let days, choices.contains(days) else { return standard }
        return days
    }

    public static func choices(trialDays: Int) -> [Int] {
        choices.filter { trialDays >= $0 + 1 }
    }
}
