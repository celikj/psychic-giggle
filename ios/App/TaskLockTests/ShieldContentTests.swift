import XCTest

final class ShieldContentTests: XCTestCase {

    private let now = Date(timeIntervalSince1970: 1_767_268_800)
    private let fridayEvening = Date(timeIntervalSince1970: 1_767_396_600)
    private let saturdayNight = Date(timeIntervalSince1970: 1_767_402_000)

    private let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func snapshot(items: [[String: Any]], extra: [String: Any] = [:]) throws -> ShieldSnapshot {
        var object: [String: Any] = ["v": 1, "days": [TaskLockShared.localDateString(now): ["items": items]]]
        for (key, value) in extra { object[key] = value }
        return try XCTUnwrap(ShieldSnapshot.decode(try JSONSerialization.data(withJSONObject: object)))
    }

    private func widgetState(date: String, lockingLeft: Int, allLockingDone: Bool) -> TaskLockWidgetState {
        TaskLockWidgetState(date: date, lockingLeft: lockingLeft, allLockingDone: allLockingDone, hasLockingToday: true)
    }

    func testWithoutASnapshotOrAWidgetStateNothingExplainsTheShield() {
        XCTAssertEqual(ShieldContent.reason(snapshot: nil, widget: nil, now: now, calendar: utc), .unknown)
    }

    func testCountsTheItemsThatGateRightNowAndNamesTheFirst() throws {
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

        let over = try snapshot(items: [["title": "Send the invoice"]], extra: ["focusEndsAt": now.timeIntervalSince1970 * 1000 - 1])
        XCTAssertEqual(
            ShieldContent.reason(snapshot: over, widget: nil, now: now, calendar: utc),
            .tasks(remaining: 1, next: "Send the invoice", strict: false)
        )
    }

    func testAScheduledBlockWinsOverOpenItems() throws {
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
        XCTAssertEqual(
            ShieldContent.reason(snapshot: fridayNight, widget: nil, now: now, calendar: utc),
            .unknown
        )
    }

    func testWhenBlocksOverlapTheOneThatEndsLastIsNamed() throws {
        let both = try schedules([
            ["label": "Night", "start": "23:00", "end": "06:00", "days": [5]],
            ["label": "Morning", "start": "00:00", "end": "08:00", "days": [6]],
        ])
        XCTAssertEqual(
            ShieldContent.reason(snapshot: both, widget: nil, now: saturdayNight, calendar: utc),
            .schedule(label: "Morning", endHour: 8, endMinute: 0, openItems: 0)
        )
    }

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
