import XCTest

/// The queue of "mark done" taps a widget hands to the app (roadmap P1-05):
/// what is read back from the App Group, and what adding to and taking from
/// the queue do. The Vitest suite (`src/lib/widgetCompletion.test.ts`) pins
/// this file's source from outside.
final class WidgetCompletionQueueTests: AppGroupTestCase {

    // MARK: Reading

    func testDecodesTheQueueTheWidgetWrites() throws {
        let queue = try XCTUnwrap(WidgetCompletionQueue.decode(Data(
            #"{"items":[{"itemId":"task-1","at":1796392800000},{"itemId":"daily-2","at":1796392801500}],"v":1}"#.utf8
        )))
        XCTAssertEqual(queue.v, WidgetCompletionQueue.supportedVersion)
        let items = try XCTUnwrap(queue.items)
        XCTAssertEqual(items.count, 2)
        // Oldest first.
        XCTAssertEqual(items[0].itemId, "task-1")
        XCTAssertEqual(items[0].at, 1_796_392_800_000)
        XCTAssertEqual(items[1].itemId, "daily-2")
        XCTAssertEqual(items[1].at, 1_796_392_801_500)
    }

    func testDecodesAnEmptyQueueAndOneWithoutItems() throws {
        let empty = try XCTUnwrap(WidgetCompletionQueue.decode(Data(#"{"items":[],"v":1}"#.utf8)))
        XCTAssertEqual(empty.items?.count, 0)
        let none = try XCTUnwrap(WidgetCompletionQueue.decode(Data(#"{"v":1}"#.utf8)))
        XCTAssertNil(none.items)
    }

    func testRefusesWhatItCannotRead() {
        let refused: [(what: String, data: Data)] = [
            ("nothing stored", Data()),
            ("cut short", Data(#"{"items":[{"itemId":"task-1","at":1796392800000}],"v":1"#.utf8)),
            ("no version", Data(#"{"items":[]}"#.utf8)),
            ("a version that never existed", Data(#"{"items":[],"v":0}"#.utf8)),
            ("from a newer build", Data(#"{"items":[],"v":2}"#.utf8)),
            ("a time that is not a number", Data(#"{"items":[{"itemId":"task-1","at":"soon"}],"v":1}"#.utf8)),
            ("an id that is not text", Data(#"{"items":[{"itemId":7,"at":1796392800000}],"v":1}"#.utf8)),
        ]
        for (what, data) in refused {
            XCTAssertNil(WidgetCompletionQueue.decode(data), "Decoded, though it is \(what)")
        }
    }

    func testRoundTripsThroughItsOwnEncoding() throws {
        let queue = WidgetCompletionQueue(items: [
            WidgetCompletion(itemId: "task-1", at: 1_796_392_800_000),
            WidgetCompletion(itemId: "daily-2", at: 1_796_392_801_500.5),
        ], v: WidgetCompletionQueue.supportedVersion)
        let decoded = try XCTUnwrap(WidgetCompletionQueue.decode(try JSONEncoder().encode(queue)))
        XCTAssertEqual(decoded.items?.map(\.itemId), ["task-1", "daily-2"])
        XCTAssertEqual(decoded.items?.map(\.at), [1_796_392_800_000, 1_796_392_801_500.5])
    }

    func testKeepsItsKeyAndLimitWhereBothSidesReadThem() {
        XCTAssertEqual(WidgetCompletionQueue.storageKey, "tasklock.widgetCompletions")
        XCTAssertEqual(WidgetCompletionQueue.supportedVersion, 1)
        XCTAssertEqual(WidgetCompletionQueue.limit, 5)
    }

    // MARK: Through the App Group

    /// Noon UTC on 1 January 2026: far from midnight in every time zone from
    /// UTC-11 to UTC+11.
    private let noon = Date(timeIntervalSince1970: 1_767_268_800)

    private func milliseconds(_ date: Date) -> Double {
        date.timeIntervalSince1970 * 1000
    }

    func testTakingHandsEachTapOverOnce() throws {
        let store = try XCTUnwrap(TaskLockShared.defaults, "The shared code could not open its App Group store")
        TaskLockShared.enqueueWidgetCompletion(itemId: "task-1", now: noon)
        TaskLockShared.enqueueWidgetCompletion(itemId: "daily-2", now: noon.addingTimeInterval(1.5))

        let taken = TaskLockShared.takeWidgetCompletions()
        XCTAssertEqual(taken.map(\.itemId), ["task-1", "daily-2"])
        XCTAssertEqual(taken.map(\.at), [milliseconds(noon), milliseconds(noon.addingTimeInterval(1.5))])

        // The queue is empty now, and stays empty.
        XCTAssertTrue(TaskLockShared.takeWidgetCompletions().isEmpty)
        XCTAssertNil(store.data(forKey: WidgetCompletionQueue.storageKey))
    }

    func testEnqueueingReplacesTheTapWaitingForTheSameItem() throws {
        TaskLockShared.enqueueWidgetCompletion(itemId: "task-1", now: noon)
        TaskLockShared.enqueueWidgetCompletion(itemId: "daily-2", now: noon.addingTimeInterval(1))
        TaskLockShared.enqueueWidgetCompletion(itemId: "task-1", now: noon.addingTimeInterval(2))

        // One tap per item, the newest, and still oldest first.
        let taken = TaskLockShared.takeWidgetCompletions()
        XCTAssertEqual(taken.map(\.itemId), ["daily-2", "task-1"])
        XCTAssertEqual(taken.last?.at, milliseconds(noon.addingTimeInterval(2)))
    }

    func testEnqueueingKeepsTheNewestFive() throws {
        for index in 0..<7 {
            TaskLockShared.enqueueWidgetCompletion(itemId: "item-\(index)", now: noon.addingTimeInterval(TimeInterval(index)))
        }
        let taken = TaskLockShared.takeWidgetCompletions()
        XCTAssertEqual(taken.count, WidgetCompletionQueue.limit)
        XCTAssertEqual(taken.map(\.itemId), ["item-2", "item-3", "item-4", "item-5", "item-6"])
    }

    func testEnqueueingIgnoresAnItemWithoutAnId() throws {
        let store = try XCTUnwrap(TaskLockShared.defaults)
        TaskLockShared.enqueueWidgetCompletion(itemId: "", now: noon)
        XCTAssertNil(store.data(forKey: WidgetCompletionQueue.storageKey))
        XCTAssertTrue(TaskLockShared.takeWidgetCompletions().isEmpty)
    }

    func testTakingDiscardsAQueueFromANewerBuild() throws {
        let store = try XCTUnwrap(TaskLockShared.defaults)
        store.set(Data(#"{"items":[{"itemId":"task-1","at":1796392800000}],"v":2}"#.utf8), forKey: WidgetCompletionQueue.storageKey)

        // Not read, and not left behind to be found again either.
        XCTAssertTrue(TaskLockShared.takeWidgetCompletions().isEmpty)
        XCTAssertNil(store.data(forKey: WidgetCompletionQueue.storageKey))
    }
}
