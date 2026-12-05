import XCTest
import TaskLockKit

/// The Preferences of an install that ran the 1.0.0 release, as the web
/// layer's own fixture holds them: every key is still known, today's models
/// read every value, and it all comes back out of the store as it went in.
final class LegacyPreferencesTests: XCTestCase {
    private let suiteName = "test.tasklock.legacy-preferences"
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    /// The 1.0.0 dump: each key, and the text it stored.
    private func legacyDump() throws -> [String: String] {
        let data = try SharedFixture.data(named: "preferences-1.0.json")
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: String])
    }

    func testEveryKeyTheFirstReleaseWroteIsStillKnown() throws {
        let keys = try legacyDump().keys.sorted()
        XCTAssertEqual(keys.count, 19)
        for key in keys {
            XCTAssertNotNil(StoredKey(rawValue: key), "A key the first release wrote is unknown: \(key)")
        }
        // Three of them only say that they exist.
        XCTAssertEqual(
            keys.filter { StoredKey(rawValue: $0)?.isLegacyMarker == true },
            ["tl_track_apps_selected", "tl_track_authorized", "tl_track_first_locking"]
        )
    }

    func testTheFirstReleasesDataReadsAsWhatItIs() throws {
        let dump = try legacyDump()

        let tasks = try XCTUnwrap(StoredJSON.decode([ToDo].self, dump["tl_tasks"]))
        XCTAssertEqual(tasks, [ToDo(id: "t1", title: "Send the invoice", completed: false, date: "2026-11-20", priority: .medium, isLocking: true)])

        // No barcode and no frozen days back then: those read as nothing.
        let dailies = try XCTUnwrap(StoredJSON.decode([Daily].self, dump["tl_dailies"]))
        XCTAssertEqual(dailies, [Daily(id: "d1", title: "Brush teeth", emoji: "🪥", targetDays: [0, 1, 2, 3, 4, 5, 6], time: "21:30", isLocking: true, completedDates: ["2026-11-19"])])

        let habits = try XCTUnwrap(StoredJSON.decode([Habit].self, dump["tl_habits"]))
        XCTAssertEqual(habits, [Habit(id: "h1", title: "Read", emoji: "📖", completedDates: ["2026-11-19"], color: "#FF6B35", targetDays: [1, 2, 3, 4, 5])])

        XCTAssertEqual(
            StoredJSON.decode(FocusSession.self, dump["tl_focus"]),
            FocusSession(id: "f1", duration: 25, startedAt: "2026-11-19T10:00:00.000Z", endsAt: "2026-11-19T10:25:00.000Z", completed: false)
        )
        XCTAssertEqual(
            StoredJSON.decode([ScheduledBlock].self, dump["tl_schedules"]),
            [ScheduledBlock(id: "b1", label: "Work hours", startTime: "09:00", endTime: "17:00", days: [1, 2, 3, 4, 5], enabled: true)]
        )
        XCTAssertEqual(StoredJSON.decode(EmergencyPass.self, dump["tl_emergency_pass"]), EmergencyPass(date: "2026-11-19", expiresAt: 1_763_547_300_000))
        XCTAssertEqual(StoredJSON.decode(Bool.self, dump["tl_strict"]), false)
        XCTAssertEqual(StoredJSON.decode(Int.self, dump["tl_freezes_used"]), 1)
        XCTAssertEqual(StoredJSON.decode(String.self, dump["tl_freeze_month"]), "2026-11")
        XCTAssertEqual(StoredJSON.decode(String.self, dump["tl_last_backup"]), "2026-11-19T20:00:00.000Z")
        XCTAssertEqual(StoredJSON.decode(AppLocale.self, dump["tl_locale"]), .en)
        XCTAssertEqual(StoredJSON.decode(Bool.self, dump["tl_onboarded"]), true)
        XCTAssertEqual(StoredJSON.decode(Bool.self, dump["tl_notifications_enabled"]), false)
        XCTAssertEqual(StoredJSON.decode(Bool.self, dump["tl_screentime_enabled"]), true)
    }

    func testTheFirstReleasesDataWritesBackToTheSameJSON() throws {
        // Through a store shaped like the one Capacitor used, the old data
        // comes out as it went in: reading and writing it loses nothing.
        let dump = try legacyDump()
        let store = PreferencesStore(defaults: defaults)

        for (key, text) in dump {
            let storedKey = try XCTUnwrap(StoredKey(rawValue: key))
            store.set(text, forKey: key)
            let read = try XCTUnwrap(store.string(forKey: key))
            try TaskKitAssertions.readsAndWritesBack(read, key: storedKey)
        }

        // Exactly the first release's keys are in the store, under Capacitor's prefix.
        XCTAssertEqual(store.keys().sorted(), dump.keys.sorted())
        XCTAssertEqual(store.keys().count, 19)
    }
}
