import XCTest

/// `ShieldContent` (what the block screen says, P1-03) and `ShieldTheme`:
/// pure logic over the snapshot, with the unit tests ShieldContent.swift
/// announces for P2-01. The words themselves are pinned, from outside, by
/// `src/lib/shieldStrings.test.ts`.
final class ShieldContentTests: XCTestCase {

    /// Noon UTC on Thursday 1 January 2026, read in UTC whatever the device's
    /// zone is: the clock the reason is judged on is fixed.
    private let now = Date(timeIntervalSince1970: 1_767_268_800)
    /// Friday 2 January 2026, 23:30 UTC, and Saturday 3 January, 01:00 UTC: either
    /// side of the midnight a Friday-evening block runs through.
    private let fridayEvening = Date(timeIntervalSince1970: 1_767_396_600)
    private let saturdayNight = Date(timeIntervalSince1970: 1_767_402_000)

    private let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    /// A snapshot with the given open items on the local date of `now` (the day the reason looks up), plus any extra fields.
    private func snapshot(items: [[String: Any]], extra: [String: Any] = [:]) throws -> ShieldSnapshot {
        var object: [String: Any] = ["v": 1, "days": [TaskLockShared.localDateString(now): ["items": items]]]
        for (key, value) in extra { object[key] = value }
        return try XCTUnwrap(ShieldSnapshot.decode(try JSONSerialization.data(withJSONObject: object)))
    }

    private func widgetState(date: String, lockingLeft: Int, allLockingDone: Bool) -> TaskLockWidgetState {
        TaskLockWidgetState(date: date, lockingLeft: lockingLeft, allLockingDone: allLockingDone, hasLockingToday: true)
    }

    // MARK: Reason

    func testWithoutASnapshotOrAWidgetStateNothingExplainsTheShield() {
        XCTAssertEqual(ShieldContent.reason(snapshot: nil, widget: nil, now: now, calendar: utc), .unknown)
    }

    func testCountsTheItemsThatGateRightNowAndNamesTheFirst() throws {
        // One to-do that gates all day, and one routine that only starts at 13:00.
        let mixed = try snapshot(items: [
            ["title": " Send the invoice "],
            ["title": "Brush teeth", "from": "13:00"],
        ])
        XCTAssertEqual(
            ShieldContent.reason(snapshot: mixed, widget: nil, now: now, calendar: utc),
            .tasks(remaining: 1, next: "Send the invoice", strict: false)
        )
    }

    func testAStartTimeThatHasPassedGatesToo() throws {
        let started = try snapshot(items: [
            ["title": "Send the invoice"],
            ["title": "Vitamins", "from": "12:00"],
            ["title": "Run", "from": "11:00"],
        ], extra: ["strict": true])
        XCTAssertEqual(
            ShieldContent.reason(snapshot: started, widget: nil, now: now, calendar: utc),
            .tasks(remaining: 3, next: "Send the invoice", strict: true)
        )
    }

    func testABlankTitleIsNeverTheNextItem() throws {
        let blank = try snapshot(items: [["title": "   "], ["title": "", "id": "x"], ["title": "Read"]])
        XCTAssertEqual(
            ShieldContent.reason(snapshot: blank, widget: nil, now: now, calendar: utc),
            .tasks(remaining: 3, next: "Read", strict: false)
        )
    }

    func testADayThatIsNotTodayCountsForNothing() throws {
        let other = try XCTUnwrap(ShieldSnapshot.decode(Data(#"{"v":1,"days":{"1999-01-01":{"items":[{"title":"Old"}]}}}"#.utf8)))
        XCTAssertEqual(ShieldContent.reason(snapshot: other, widget: nil, now: now, calendar: utc), .unknown)
    }

    func testARunningFocusSessionWinsOverOpenItems() throws {
        let endsAt = now.addingTimeInterval(10 * 60)
        let running = try snapshot(items: [["title": "Send the invoice"]], extra: ["focusEndsAt": endsAt.timeIntervalSince1970 * 1000])
        XCTAssertEqual(
            ShieldContent.reason(snapshot: running, widget: nil, now: now, calendar: utc),
            .focus(endsAt: endsAt, openItems: 1)
        )

        // A session that is over says nothing.
        let over = try snapshot(items: [["title": "Send the invoice"]], extra: ["focusEndsAt": now.timeIntervalSince1970 * 1000 - 1])
        XCTAssertEqual(
            ShieldContent.reason(snapshot: over, widget: nil, now: now, calendar: utc),
            .tasks(remaining: 1, next: "Send the invoice", strict: false)
        )
    }

    func testAScheduledBlockWinsOverOpenItems() throws {
        // Thursday, counted the way the web layer counts (0 is Sunday): 09:00 to 17:00.
        let workHours = try snapshot(items: [["title": "Send the invoice"]], extra: [
            "schedules": [["label": " Work hours ", "start": "09:00", "end": "17:00", "days": [1, 2, 3, 4, 5]]],
        ])
        XCTAssertEqual(
            ShieldContent.reason(snapshot: workHours, widget: nil, now: now, calendar: utc),
            .schedule(label: "Work hours", endHour: 17, endMinute: 0, openItems: 1)
        )
    }

    func testAScheduleForAnotherDayDoesNotApply() throws {
        let weekend = try snapshot(items: [], extra: [
            "schedules": [["label": "Weekend", "start": "09:00", "end": "17:00", "days": [0, 6]]],
        ])
        XCTAssertEqual(ShieldContent.reason(snapshot: weekend, widget: nil, now: now, calendar: utc), .unknown)
    }

    private func schedules(_ blocks: [[String: Any]]) throws -> ShieldSnapshot {
        try snapshot(items: [], extra: ["schedules": blocks])
    }

    func testABlockThatRunsPastMidnightGatesFromItsEvening() throws {
        // 23:00 to 06:00 the next day, on Fridays: the end is at or before the
        // start, so the block belongs to the evening it starts in.
        let fridayNight = try schedules([["label": "Night", "start": "23:00", "end": "06:00", "days": [5]]])
        let untilSix = ShieldContent.Reason.schedule(label: "Night", endHour: 6, endMinute: 0, openItems: 0)

        XCTAssertEqual(
            ShieldContent.reason(snapshot: fridayNight, widget: nil, now: fridayEvening, calendar: utc),
            untilSix
        )
        XCTAssertEqual(
            ShieldContent.reason(snapshot: fridayNight, widget: nil, now: saturdayNight, calendar: utc),
            untilSix
        )
        // Not on any other evening or night.
        XCTAssertEqual(
            ShieldContent.reason(snapshot: fridayNight, widget: nil, now: now, calendar: utc),
            .unknown
        )
    }

    func testWhenBlocksOverlapTheOneThatEndsLastIsNamed() throws {
        // At 01:00 on Saturday both run: Friday night's block ends at 06:00,
        // Saturday's at 08:00.
        let both = try schedules([
            ["label": "Night", "start": "23:00", "end": "06:00", "days": [5]],
            ["label": "Morning", "start": "00:00", "end": "08:00", "days": [6]],
        ])
        XCTAssertEqual(
            ShieldContent.reason(snapshot: both, widget: nil, now: saturdayNight, calendar: utc),
            .schedule(label: "Morning", endHour: 8, endMinute: 0, openItems: 0)
        )
    }

    // MARK: The widget state, when there is no snapshot yet

    func testAFreshWidgetStateStandsInForAMissingSnapshot() {
        let widget = widgetState(date: TaskLockShared.localDateString(now), lockingLeft: 3, allLockingDone: false)
        XCTAssertEqual(
            ShieldContent.reason(snapshot: nil, widget: widget, now: now, calendar: utc),
            .tasks(remaining: 3, next: nil, strict: false)
        )
    }

    func testAYesterdayWidgetStateOrOneWithNothingLeftSaysNothing() {
        let yesterday = widgetState(date: "1999-01-01", lockingLeft: 3, allLockingDone: false)
        XCTAssertEqual(ShieldContent.reason(snapshot: nil, widget: yesterday, now: now, calendar: utc), .unknown)

        let done = widgetState(date: TaskLockShared.localDateString(now), lockingLeft: 0, allLockingDone: true)
        XCTAssertEqual(ShieldContent.reason(snapshot: nil, widget: done, now: now, calendar: utc), .unknown)
    }

    func testASnapshotWinsOverTheWidgetState() throws {
        let withItems = try snapshot(items: [["title": "Send the invoice"]])
        let widget = widgetState(date: TaskLockShared.localDateString(now), lockingLeft: 9, allLockingDone: false)
        XCTAssertEqual(
            ShieldContent.reason(snapshot: withItems, widget: widget, now: now, calendar: utc),
            .tasks(remaining: 1, next: "Send the invoice", strict: false)
        )
    }
}

final class ShieldThemeTests: XCTestCase {

    func testEveryIdResolvesAndAnythingElseFallsBackToTheDefault() {
        XCTAssertEqual(ShieldTheme.defaultId, "ember")
        XCTAssertEqual(ShieldTheme.named(nil).id, ShieldTheme.defaultId)
        XCTAssertEqual(ShieldTheme.named("ocean").id, "ocean")
        XCTAssertEqual(ShieldTheme.named("no such theme").id, ShieldTheme.defaultId)
        XCTAssertEqual(ShieldTheme.named("").id, ShieldTheme.defaultId)
        for theme in ShieldTheme.all {
            XCTAssertEqual(ShieldTheme.named(theme.id).id, theme.id)
        }
    }

    func testIdsAreUniqueAndTheDefaultIsAmongThem() {
        let ids = ShieldTheme.all.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertTrue(ids.contains(ShieldTheme.defaultId))
    }
}
