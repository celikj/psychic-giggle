import AppIntents
import Foundation

extension Notification.Name {
    static let tasklockWidgetMarkDone = Notification.Name("tasklock.widgetMarkDone")
}

struct WidgetCompletion: Codable {
    let itemId: String
    let at: Double
}

struct WidgetCompletionQueue: Codable {
    static let storageKey = "tasklock.widgetCompletions"
    static let supportedVersion = 1
    static let limit = 5

    let items: [WidgetCompletion]?
    let v: Int?

    static func decode(_ data: Data) -> WidgetCompletionQueue? {
        guard let queue = try? JSONDecoder().decode(WidgetCompletionQueue.self, from: data) else { return nil }
        guard let version = queue.v, version >= 1, version <= supportedVersion else { return nil }
        return queue
    }
}

extension TaskLockShared {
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

struct MarkLockingItemDoneIntent: AppIntent {
    static let title: LocalizedStringResource = "Mark Done"
    static let description = IntentDescription("Marks a locking item as done.")

    static var isDiscoverable: Bool { false }

    @Parameter(title: "Item")
    var itemId: String

    init() {}

    init(itemId: String) {
        self.itemId = itemId
    }

    @available(*, deprecated)
    static var openAppWhenRun: Bool { true }

    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { [.foreground] }

    func perform() async throws -> some IntentResult {
        TaskLockShared.enqueueWidgetCompletion(itemId: itemId)
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .tasklockWidgetMarkDone, object: nil)
        }
        return .result()
    }
}
