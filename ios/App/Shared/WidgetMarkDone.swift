import AppIntents
import Foundation

/// A "mark done" tap on a widget, waiting for the app to apply it (roadmap
/// P1-05).
///
/// The widget extension never changes an item itself. It links no Screen Time
/// framework (PR #18), so it could not lift the shield; and the stored to-dos
/// and dailies have one writer, the app's `PersistedStore`, and the
/// completion's record, the reminders and the widget all follow its write.
/// The button's intent therefore only queues the tap in the App Group and
/// opens the app, which drains the queue as soon as it runs (the kit's
/// `WidgetDrain`, P1-05; the App target's `ItemsDrivers` calls it at launch,
/// at every foreground and when the notification below is posted).
///
/// Compiled into the app and the widget extension. The system runs perform()
/// in the app; the widget needs the type only to name the intent in a button.

extension Notification.Name {
    /// Posted in the app process once a tap is queued.
    static let tasklockWidgetMarkDone = Notification.Name("tasklock.widgetMarkDone")
}

/// One queued tap.
struct WidgetCompletion: Codable {
    /// The snapshot item's id: a to-do's or a daily's.
    let itemId: String
    /// Epoch milliseconds, when the button was tapped.
    let at: Double
}

/// The queue, in the App Group so either process can hand a tap over.
struct WidgetCompletionQueue: Codable {
    static let storageKey = "tasklock.widgetCompletions"
    static let supportedVersion = 1
    /// Taps kept at once. One is the norm; the rest cover several taps
    /// before the app could run.
    static let limit = 5

    /// Oldest first.
    let items: [WidgetCompletion]?
    let v: Int?

    /// Decodes `data`, or nil if it isn't a queue this code can read.
    static func decode(_ data: Data) -> WidgetCompletionQueue? {
        guard let queue = try? JSONDecoder().decode(WidgetCompletionQueue.self, from: data) else { return nil }
        guard let version = queue.v, version >= 1, version <= supportedVersion else { return nil }
        return queue
    }
}

extension TaskLockShared {
    /// Adds a tap, newest last. A tap already waiting for the same item is
    /// replaced, so one item is never completed twice.
    static func enqueueWidgetCompletion(itemId: String, now: Date = Date()) {
        guard let store = defaults, !itemId.isEmpty else { return }
        let queue = loadWidgetCompletions()
            ?? WidgetCompletionQueue(items: [], v: WidgetCompletionQueue.supportedVersion)
        var items = (queue.items ?? []).filter { $0.itemId != itemId }
        items.append(WidgetCompletion(itemId: itemId, at: now.timeIntervalSince1970 * 1000))
        if items.count > WidgetCompletionQueue.limit {
            items.removeFirst(items.count - WidgetCompletionQueue.limit)
        }
        let updated = WidgetCompletionQueue(items: items, v: WidgetCompletionQueue.supportedVersion)
        guard let data = try? JSONEncoder().encode(updated) else { return }
        store.set(data, forKey: WidgetCompletionQueue.storageKey)
    }

    /// The queued taps, oldest first, and removes them from the queue: each
    /// is handed over once. A queue this build cannot read is discarded.
    static func takeWidgetCompletions() -> [WidgetCompletion] {
        guard let store = defaults, let data = store.data(forKey: WidgetCompletionQueue.storageKey) else { return [] }
        store.removeObject(forKey: WidgetCompletionQueue.storageKey)
        return WidgetCompletionQueue.decode(data)?.items ?? []
    }

    private static func loadWidgetCompletions() -> WidgetCompletionQueue? {
        guard let data = defaults?.data(forKey: WidgetCompletionQueue.storageKey) else { return nil }
        return WidgetCompletionQueue.decode(data)
    }
}

/// The widget's "Done" button. `itemId` is the item as the shield snapshot
/// names it (ShieldSnapshot.Item.id).
struct MarkLockingItemDoneIntent: AppIntent {
    static let title: LocalizedStringResource = "Mark Done"
    static let description = IntentDescription("Marks a locking item as done.")

    /// Only the widget's button runs this: it isn't offered in Shortcuts,
    /// Spotlight or Siri, where it would ask for a raw item id. The app
    /// still checks every tap against its own data (planWidgetCompletion).
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Item")
    var itemId: String

    init() {}

    init(itemId: String) {
        self.itemId = itemId
    }

    /// iOS 17 to 25: the app is brought to the foreground to run this.
    @available(*, deprecated)
    static var openAppWhenRun: Bool { true }

    /// iOS 26 and later say the same with supportedModes.
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { [.foreground] }

    func perform() async throws -> some IntentResult {
        TaskLockShared.enqueueWidgetCompletion(itemId: itemId)
        // On the main thread: the app's `ItemsDrivers` observes it on the main queue and drains the queue.
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .tasklockWidgetMarkDone, object: nil)
        }
        return .result()
    }
}
