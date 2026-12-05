import XCTest

/// The stored record of block screens (`BlockedAttempts`, roadmap P1-04,
/// hardened in #57): what is read back, what is refused, and what a write
/// does in each case. The Vitest suite (`src/lib/blockedAttempts.test.ts`)
/// mirrors these rules in TypeScript and reads the same v1 fixture.
final class BlockedAttemptsTests: AppGroupTestCase {

    // MARK: Reading

    func testReadsTheRecordTheFirstBuildWrote() throws {
        // Format v1, as written before the clamping and the version probe
        // existed: every later build must keep loading it.
        let data = try SharedFixture.data(named: "blocked-attempts.v1.json")

        guard case .record(let record) = BlockedAttempts.read(data) else {
            return XCTFail("The v1 fixture did not read as a record")
        }
        XCTAssertEqual(record.v, BlockedAttempts.supportedVersion)
        let days = try XCTUnwrap(record.days)
        let rawDays = try XCTUnwrap(record.rawDays)
        XCTAssertEqual(days, ["2026-12-03": 1, "2026-12-04": 3])
        XCTAssertEqual(rawDays, ["2026-12-03": 2, "2026-12-04": 5])
        XCTAssertEqual(record.lastCountedAt, 1_796_392_800_000)
        XCTAssertEqual(BlockedAttempts.maxCount, 1_000_000)

        // The older entry point hands out the same record.
        let decoded = try XCTUnwrap(BlockedAttempts.decode(data))
        XCTAssertEqual(decoded.days, record.days)
        XCTAssertEqual(decoded.rawDays, record.rawDays)
        XCTAssertEqual(decoded.lastCountedAt, record.lastCountedAt)
    }

    func testReadsARowThatSaysNothingYet() throws {
        // Every field but the version may be missing.
        let bare = try XCTUnwrap(BlockedAttempts.decode(Data(#"{"v":1}"#.utf8)))
        XCTAssertNil(bare.days)
        XCTAssertNil(bare.rawDays)
        XCTAssertNil(bare.lastCountedAt)

        let partial = try XCTUnwrap(BlockedAttempts.decode(Data(#"{"days":{"2026-12-04":2},"v":1}"#.utf8)))
        XCTAssertEqual(partial.days, ["2026-12-04": 2])
        XCTAssertNil(partial.rawDays)
        XCTAssertNil(partial.lastCountedAt)
    }

    func testClampsCountsThatCannotBeReal() throws {
        // Above the ceiling and below zero are read back within 0...maxCount;
        // a real count, and the time, are left alone.
        let record = try XCTUnwrap(BlockedAttempts.decode(Data(
            #"{"days":{"2026-12-03":7,"2026-12-04":2000000},"rawDays":{"2026-12-04":-4},"lastCountedAt":1796392800000,"v":1}"#.utf8
        )))
        XCTAssertEqual(record.days, ["2026-12-03": 7, "2026-12-04": BlockedAttempts.maxCount])
        XCTAssertEqual(record.rawDays, ["2026-12-04": 0])
        XCTAssertEqual(record.lastCountedAt, 1_796_392_800_000)
    }

    func testRefusesWhatIsNotARecord() {
        let unreadable: [(what: String, data: Data)] = [
            ("nothing stored", Data()),
            ("cut short", Data(#"{"days":{"2026-12-04":3"#.utf8)),
            ("not JSON", Data("corrupt".utf8)),
            ("not an object", Data(#"[]"#.utf8)),
            ("days is not a day-to-count map", Data(#"{"days":[1,2],"rawDays":{},"v":1}"#.utf8)),
            ("a count no Int can hold", Data(#"{"days":{"2026-12-04":9223372036854775808},"rawDays":{},"v":1}"#.utf8)),
            ("the version is not a number", Data(#"{"days":{},"rawDays":{},"v":"1"}"#.utf8)),
            ("no version", Data(#"{"days":{"2026-12-04":3},"rawDays":{},"lastCountedAt":1796392800000}"#.utf8)),
            ("a version that never existed", Data(#"{"days":{},"rawDays":{},"v":0}"#.utf8)),
        ]
        for (what, data) in unreadable {
            guard case .unreadable = BlockedAttempts.read(data) else {
                XCTFail("Read as something else, though it is \(what)")
                continue
            }
            XCTAssertNil(BlockedAttempts.decode(data), "Decoded, though it is \(what)")
        }
    }

    func testRecognisesANewerRecordByItsVersionAlone() {
        let newer: [(what: String, data: Data)] = [
            ("fields this build still understands", Data(#"{"days":{"2026-12-04":5},"rawDays":{},"lastCountedAt":1796392800000,"v":2}"#.utf8)),
            ("fields this build has never heard of", Data(#"{"v":3,"weeks":{"2026-W49":12}}"#.utf8)),
            ("nothing but the version", Data(#"{"v":99}"#.utf8)),
        ]
        for (what, data) in newer {
            guard case .newerVersion = BlockedAttempts.read(data) else {
                XCTFail("A newer record was not recognised, though it has \(what)")
                continue
            }
            XCTAssertNil(BlockedAttempts.decode(data), "An older build must not show a newer record")
        }
    }

    func testIncrementNeverOverflows() {
        XCTAssertEqual(BlockedAttempts.incremented(0), 1)
        XCTAssertEqual(BlockedAttempts.incremented(41), 42)
        XCTAssertEqual(BlockedAttempts.incremented(-7), 1)
        XCTAssertEqual(BlockedAttempts.incremented(BlockedAttempts.maxCount), BlockedAttempts.maxCount)
        XCTAssertEqual(BlockedAttempts.incremented(.max), BlockedAttempts.maxCount)
    }

    // MARK: Writing

    /// Noon UTC on 1 January 2026: the same local day in every time zone from
    /// UTC-11 to UTC+11, and far from midnight in all of them.
    private let noon = Date(timeIntervalSince1970: 1_767_268_800)

    private func milliseconds(_ date: Date) -> Double {
        date.timeIntervalSince1970 * 1000
    }

    func testRecordingCountsEachBlockScreenOnce() throws {
        let first = noon
        XCTAssertTrue(TaskLockShared.recordBlockedAttempt(now: first))
        // A second request for the same block screen two seconds on: no new attempt.
        XCTAssertFalse(TaskLockShared.recordBlockedAttempt(now: first.addingTimeInterval(2)))
        // The blocked app closed and opened again six seconds after the first request.
        XCTAssertTrue(TaskLockShared.recordBlockedAttempt(now: first.addingTimeInterval(6)))

        let record = try XCTUnwrap(TaskLockShared.loadBlockedAttempts())
        let today = TaskLockShared.localDateString(first)
        XCTAssertEqual(record.days, [today: 2])
        XCTAssertEqual(record.rawDays, [today: 3])
        XCTAssertEqual(record.lastCountedAt, milliseconds(first.addingTimeInterval(6)))
        XCTAssertEqual(record.v, BlockedAttempts.supportedVersion)
    }

    func testRecordingLeavesANewerRecordAlone() throws {
        let store = try XCTUnwrap(TaskLockShared.defaults, "The shared code could not open its App Group store")
        let newer = Data(#"{"days":{"2026-12-04":5},"rawDays":{"2026-12-04":6},"lastCountedAt":1796392800000,"v":2}"#.utf8)
        store.set(newer, forKey: BlockedAttempts.storageKey)

        // Nothing counted, and not one byte changed: an older build must not
        // overwrite a history it cannot read, or show it as if it were empty.
        XCTAssertFalse(TaskLockShared.recordBlockedAttempt(now: noon))
        XCTAssertEqual(store.data(forKey: BlockedAttempts.storageKey), newer)
        XCTAssertNil(TaskLockShared.loadBlockedAttempts())
    }

    func testRecordingStartsOverWhenTheRecordIsCorrupt() throws {
        let store = try XCTUnwrap(TaskLockShared.defaults)
        store.set(Data("corrupt".utf8), forKey: BlockedAttempts.storageKey)

        XCTAssertTrue(TaskLockShared.recordBlockedAttempt(now: noon))
        let record = try XCTUnwrap(TaskLockShared.loadBlockedAttempts())
        XCTAssertEqual(record.days, [TaskLockShared.localDateString(noon): 1])
        XCTAssertEqual(record.rawDays, [TaskLockShared.localDateString(noon): 1])
    }

    func testRecordingSurvivesAHugeStoredCount() throws {
        let store = try XCTUnwrap(TaskLockShared.defaults)
        let today = TaskLockShared.localDateString(noon)
        let json = #"{"days":{"\#(today)":2000000},"rawDays":{"\#(today)":2000000},"lastCountedAt":1,"v":1}"#
        store.set(Data(json.utf8), forKey: BlockedAttempts.storageKey)

        // Clamped on the way in, so the increment stays at the ceiling
        // instead of going past what an Int can hold.
        XCTAssertTrue(TaskLockShared.recordBlockedAttempt(now: noon))
        let record = try XCTUnwrap(TaskLockShared.loadBlockedAttempts())
        XCTAssertEqual(record.days, [today: BlockedAttempts.maxCount])
        XCTAssertEqual(record.rawDays, [today: BlockedAttempts.maxCount])
    }

    func testRecordingDropsDaysTooOldToMatter() throws {
        let store = try XCTUnwrap(TaskLockShared.defaults)
        let today = TaskLockShared.localDateString(noon)
        let day: TimeInterval = 24 * 60 * 60
        let old = TaskLockShared.localDateString(noon.addingTimeInterval(-20 * day))
        let kept = TaskLockShared.localDateString(noon.addingTimeInterval(-5 * day))
        let json = #"{"days":{"\#(old)":9,"\#(kept)":4,"\#(today)":0},"rawDays":{"\#(old)":9,"\#(kept)":4,"\#(today)":0},"v":1}"#
        store.set(Data(json.utf8), forKey: BlockedAttempts.storageKey)

        XCTAssertTrue(TaskLockShared.recordBlockedAttempt(now: noon))
        let record = try XCTUnwrap(TaskLockShared.loadBlockedAttempts())
        XCTAssertEqual(record.days, [kept: 4, today: 1])
        XCTAssertEqual(record.rawDays, [kept: 4, today: 1])
    }
}
