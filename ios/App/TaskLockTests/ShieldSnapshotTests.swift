import XCTest

/// `ShieldSnapshot`: the block screen's view of the app, written by the web
/// layer (`src/lib/shieldSnapshot.ts`) and read here. The format rules are in
/// ShieldSnapshot.swift; the Vitest suite (`src/lib/shieldSnapshot.test.ts`)
/// pins the writer to the same fixture this file decodes.
final class ShieldSnapshotTests: AppGroupTestCase {

    // MARK: Reading

    func testReadsTheSnapshotTheWebLayerWrites() throws {
        let data = try SharedFixture.data(named: "shield-snapshot.v1.json")
        let snapshot = try XCTUnwrap(ShieldSnapshot.decode(data))

        // What the fixture says, read as plain JSON, is what was decoded:
        // every day, with every item on it.
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let days = try XCTUnwrap(object["days"] as? [String: Any])
        XCTAssertEqual(snapshot.v, ShieldSnapshot.supportedVersion)
        XCTAssertEqual(Set(try XCTUnwrap(snapshot.days).keys), Set(days.keys))
        for (date, day) in days {
            let items = try XCTUnwrap(day as? [String: Any])["items"] as? [[String: Any]] ?? []
            XCTAssertEqual(snapshot.days?[date]?.items?.count, items.count, "items on \(date)")
        }

        // And item by item, for the first day.
        let firstDay = try XCTUnwrap(snapshot.days?["2026-07-20"])
        XCTAssertEqual(firstDay.streak, 3)
        let items = try XCTUnwrap(firstDay.items)
        XCTAssertEqual(items.count, 4)
        XCTAssertEqual(items[0].id, "task-invoice")
        XCTAssertEqual(items[0].title, "Send the invoice")
        XCTAssertNil(items[0].from)
        XCTAssertNil(items[0].proof)
        // A routine that needs a barcode scan, and only locks from its start time.
        XCTAssertEqual(items[2].id, "daily-vitamins")
        XCTAssertEqual(items[2].from, "07:30")
        XCTAssertEqual(items[2].proof, true)

        XCTAssertEqual(snapshot.focusEndsAt, 1_784_550_300_000)
        let schedules = try XCTUnwrap(snapshot.schedules)
        XCTAssertEqual(schedules.count, 2)
        XCTAssertEqual(schedules[0].label, "Work hours")
        XCTAssertEqual(schedules[0].start, "09:00")
        XCTAssertEqual(schedules[0].end, "17:00")
        XCTAssertEqual(schedules[0].days, [1, 2, 3, 4, 5])
        XCTAssertEqual(snapshot.strict, true)
        XCTAssertEqual(snapshot.style?.theme, "ocean")
        XCTAssertEqual(snapshot.style?.message, "Back to work.")
    }

    func testReadsASnapshotFromBeforeTheWidgetItemIds() throws {
        // Written by the build before P1-05: items carry neither an id nor a
        // proof flag. Missing fields mean "not known", never an error.
        let snapshot = try XCTUnwrap(ShieldSnapshot.decode(Data(
            #"{"v":1,"writtenAt":"2026-11-01T10:00:00.000Z","days":{"2026-11-01":{"items":[{"title":"Send the invoice"},{"title":"Brush teeth","from":"21:30"}]}},"focusEndsAt":null,"schedules":[],"strict":false,"style":null}"#.utf8
        )))
        XCTAssertEqual(snapshot.writtenAt, "2026-11-01T10:00:00.000Z")
        let items = try XCTUnwrap(snapshot.days?["2026-11-01"]?.items)
        XCTAssertEqual(items.count, 2)
        XCTAssertNil(items[0].id)
        XCTAssertNil(items[0].proof)
        XCTAssertNil(items[0].from)
        XCTAssertEqual(items[1].from, "21:30")
        XCTAssertNil(items[1].id)
        XCTAssertNil(snapshot.focusEndsAt)
        XCTAssertEqual(snapshot.schedules?.count, 0)
        XCTAssertEqual(snapshot.strict, false)
        XCTAssertNil(snapshot.style)
    }

    func testEveryFieldButTheVersionMayBeMissing() throws {
        let bare = try XCTUnwrap(ShieldSnapshot.decode(Data(#"{"v":1}"#.utf8)))
        XCTAssertNil(bare.writtenAt)
        XCTAssertNil(bare.days)
        XCTAssertNil(bare.focusEndsAt)
        XCTAssertNil(bare.schedules)
        XCTAssertNil(bare.strict)
        XCTAssertNil(bare.style)

        // A day that only carries a streak.
        let streakOnly = try XCTUnwrap(ShieldSnapshot.decode(Data(#"{"v":1,"days":{"2026-11-02":{"streak":4}}}"#.utf8)))
        let day = try XCTUnwrap(streakOnly.days?["2026-11-02"])
        XCTAssertNil(day.items)
        XCTAssertEqual(day.streak, 4)
    }

    func testIgnoresWhatItCannotRead() {
        let refused: [(what: String, data: Data)] = [
            ("nothing stored", Data()),
            ("cut short", Data(#"{"v":1,"days":{"2026-11-01":"#.utf8)),
            ("no version", Data(#"{"writtenAt":"2026-11-01T10:00:00.000Z"}"#.utf8)),
            ("a version that never existed", Data(#"{"v":0}"#.utf8)),
            ("from a newer build", Data(#"{"v":2,"days":{}}"#.utf8)),
            ("a version that is not a number", Data(#"{"v":"1"}"#.utf8)),
            ("a field of the wrong type", Data(#"{"v":1,"focusEndsAt":"soon"}"#.utf8)),
        ]
        for (what, data) in refused {
            XCTAssertNil(ShieldSnapshot.decode(data), "Decoded, though it is \(what)")
        }
    }

    func testKeepsItsKeyAndVersionWhereBothSidesReadThem() {
        XCTAssertEqual(ShieldSnapshot.storageKey, "tasklock.shieldState")
        XCTAssertEqual(ShieldSnapshot.supportedVersion, 1)
    }

    // MARK: Writing

    func testSavingKeepsThePreviousSnapshotWhenTheNewOneIsUnreadable() throws {
        let store = try XCTUnwrap(TaskLockShared.defaults, "The shared code could not open its App Group store")
        let good = #"{"v":1,"writtenAt":"2026-11-01T10:00:00.000Z","days":{},"focusEndsAt":null,"schedules":[],"strict":true,"style":null}"#
        XCTAssertTrue(TaskLockShared.saveShieldSnapshot(json: good))
        XCTAssertEqual(TaskLockShared.loadShieldSnapshot()?.strict, true)

        // Cut short, and from a newer build: both refused, stored as they are,
        // and the snapshot that was there stays.
        XCTAssertFalse(TaskLockShared.saveShieldSnapshot(json: #"{"v":1,"days":{"2026-11-01""#))
        XCTAssertFalse(TaskLockShared.saveShieldSnapshot(json: #"{"v":2,"days":{}}"#))
        XCTAssertEqual(store.data(forKey: ShieldSnapshot.storageKey), Data(good.utf8))
        XCTAssertEqual(TaskLockShared.loadShieldSnapshot()?.strict, true)
        XCTAssertEqual(TaskLockShared.loadShieldSnapshot()?.writtenAt, "2026-11-01T10:00:00.000Z")
    }
}
