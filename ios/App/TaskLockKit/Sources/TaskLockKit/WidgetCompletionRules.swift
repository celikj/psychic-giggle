import Foundation

/// What a widget's "mark done" tap means for the app's state (roadmap P3-02,
/// where the drain moves to native): a port of src/lib/widgetCompletion.ts,
/// held to `src/lib/__fixtures__/item-rules.json`. Named `Tap` here, because
/// the App Group's queue entry (ios/App/Shared/WidgetMarkDone.swift) is
/// already called `WidgetCompletion` in the App target.
public enum WidgetCompletionRules {
    /// A tap older than this is dropped.
    public static let maxAgeMs: Double = 2 * 60_000

    /// Upper bound for an id read back from the queue.
    static let itemIdMaxLength = 200

    public struct Tap: Equatable {
        public let itemId: String
        /// Epoch milliseconds.
        public let at: Double

        public init(itemId: String, at: Double) {
            self.itemId = itemId
            self.at = at
        }
    }

    public enum Plan: Equatable {
        case completeTask(itemId: String)
        case completeDaily(itemId: String)
        /// The daily needs a barcode scan: open the scanner, never check it off.
        case scanDaily(itemId: String)
        /// `reason`: expired, unknown_item, already_done or not_offered; `itemType`: task, daily or unknown.
        case ignore(reason: String, itemType: String)
    }

    /// What one tap means at `now`, in `timeZone` (the device's).
    public static func plan(_ tap: Tap, tasks: [ToDo], dailies: [Daily], today: String, now: Double, timeZone: TimeZone = .current) -> Plan {
        guard tap.at.isFinite, abs(now - tap.at) <= maxAgeMs else { return .ignore(reason: "expired", itemType: "unknown") }
        let tapDay = TelemetryBuckets.localDay(Date(timeIntervalSince1970: tap.at / 1000), timeZone: timeZone)
        guard tapDay == today else { return .ignore(reason: "expired", itemType: "unknown") }
        if let task = tasks.first(where: { $0.id == tap.itemId }) {
            if task.completed { return .ignore(reason: "already_done", itemType: "task") }
            if task.date != today { return .ignore(reason: "unknown_item", itemType: "task") }
            if !task.isLocking { return .ignore(reason: "not_offered", itemType: "task") }
            return .completeTask(itemId: tap.itemId)
        }
        guard let daily = dailies.first(where: { $0.id == tap.itemId }) else { return .ignore(reason: "unknown_item", itemType: "unknown") }
        if (daily.completedDates ?? []).contains(today) { return .ignore(reason: "already_done", itemType: "daily") }
        // The tap is from today, so its weekday is today's.
        let weekday = ItemRules.dayNumber(tapDay).map(ItemRules.weekday) ?? -1
        if !daily.isLocking || !daily.targetDays.contains(weekday) { return .ignore(reason: "not_offered", itemType: "daily") }
        if let barcode = daily.barcode, !barcode.isEmpty { return .scanDaily(itemId: tap.itemId) }
        return .completeDaily(itemId: tap.itemId)
    }

    /// One item is completed once, by its newest tap (a later tap wins a tie), in first-seen order.
    public static func newestPerItem(_ taps: [Tap]) -> [Tap] {
        var order: [String] = []
        var newest: [String: Tap] = [:]
        for tap in taps {
            if let seen = newest[tap.itemId] {
                if tap.at >= seen.at { newest[tap.itemId] = tap }
            } else {
                order.append(tap.itemId)
                newest[tap.itemId] = tap
            }
        }
        return order.compactMap { newest[$0] }
    }

    /// Props of `widget_mark_done`: what kind of item, and what became of the tap. No id, no title.
    public static func eventProps(_ plan: Plan) -> [String: TelemetryProp] {
        switch plan {
        case .completeTask: return ["item_type": .string("task"), "outcome": .string("completed")]
        case .completeDaily: return ["item_type": .string("daily"), "outcome": .string("completed")]
        case .scanDaily: return ["item_type": .string("daily"), "outcome": .string("open_scanner")]
        case let .ignore(reason, itemType): return ["item_type": .string(itemType), "outcome": .string("dropped_\(reason)")]
        }
    }
}
