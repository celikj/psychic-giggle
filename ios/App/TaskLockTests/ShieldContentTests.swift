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

    func testACalendarEventSaysUntilWhenInsteadOfAskingForTheList() throws {
        let start = (now.timeIntervalSince1970 - 600) * 1000
        let end = now.addingTimeInterval(1800)
        let running = try snapshot(items: [["title": "Send the invoice"]], extra: ["events": [["from": start, "to": end.timeIntervalSince1970 * 1000]]])
        let reason = ShieldContent.reason(snapshot: running, widget: nil, now: now, calendar: utc)
        XCTAssertEqual(reason, .event(endsAt: end, openItems: 1))
        let copy = ShieldContent.copy(for: reason, snapshot: running, blockedName: nil, offer: .app, now: now, calendar: utc)
        XCTAssertEqual(copy.title, "Calendar event")
        XCTAssertTrue(copy.subtitle.hasPrefix("Locked until"))
        XCTAssertFalse(copy.subtitle.contains("Finish your list"))
        XCTAssertEqual(ShieldContent.reason(snapshot: running, widget: nil, now: end, calendar: utc), .tasks(remaining: 1, next: "Send the invoice", strict: false))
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

final class ShieldButtonsTests: XCTestCase {

    private let now = Date(timeIntervalSince1970: 1_767_268_800)
    private var store: UserDefaults!
    private let suite = "shield-buttons-tests"

    override func setUp() {
        super.setUp()
        store = UserDefaults(suiteName: suite)
        store.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        store.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    func testTheOfferFollowsWhatTheSystemCanDo() {
        XCTAssertEqual(ShieldOffer.current(opensApp: true, canNotify: { XCTFail("not asked where the app opens"); return false }), .app)
        XCTAssertEqual(ShieldOffer.current(opensApp: false, canNotify: { true }), .notification)
        XCTAssertEqual(ShieldOffer.current(opensApp: false, canNotify: { false }), .close)
    }

    func testTheMainButtonDoesWhatItSaid() {
        XCTAssertEqual(ShieldOffer.step(primary: true, offered: .app, opensApp: true), .openApp)
        XCTAssertEqual(ShieldOffer.step(primary: true, offered: .notification, opensApp: false), .notify)
        XCTAssertEqual(ShieldOffer.step(primary: true, offered: .close, opensApp: false), .close)
        XCTAssertEqual(ShieldOffer.step(primary: true, offered: nil, opensApp: false), .close)
        XCTAssertEqual(ShieldOffer.step(primary: true, offered: .app, opensApp: false), .close)
    }

    func testTheSecondButtonAlwaysCloses() {
        for offered in [ShieldOffer.app, .notification, .close, nil] {
            for opensApp in [true, false] {
                XCTAssertEqual(ShieldOffer.step(primary: false, offered: offered, opensApp: opensApp), .close)
            }
        }
    }

    func testTheLabelsNameTheStepAndASecondButtonOnlyAppearsBesideAnother() {
        func copy(_ offer: ShieldOffer) -> ShieldContent.Copy {
            ShieldContent.copy(for: .unknown, snapshot: nil, blockedName: nil, offer: offer, now: now)
        }
        XCTAssertEqual(copy(.app).button, "Open \(AppBrand.displayName)")
        XCTAssertEqual(copy(.app).secondButton, "Close app")
        XCTAssertEqual(copy(.notification).button, "Open via notification")
        XCTAssertEqual(copy(.notification).secondButton, "Close app")
        XCTAssertEqual(copy(.close).button, "Close app")
        XCTAssertNil(copy(.close).secondButton)
    }

    func testTheShownOfferIsKeptForThePress() {
        XCTAssertNil(TaskLockShared.loadShieldOffer(store: store))
        TaskLockShared.saveShieldOffer(ShieldOffer.notification.rawValue, store: store)
        XCTAssertEqual(TaskLockShared.loadShieldOffer(store: store).flatMap(ShieldOffer.init(rawValue:)), .notification)
        TaskLockShared.saveShieldOffer(ShieldOffer.close.rawValue, store: store)
        XCTAssertEqual(TaskLockShared.loadShieldOffer(store: store).flatMap(ShieldOffer.init(rawValue:)), .close)
    }

    func testARequestToOpenIsTakenOnceAndOnlyWhileFresh() {
        XCTAssertFalse(TaskLockShared.takeOpenRequest(at: now, store: store))

        TaskLockShared.requestOpen(at: now, store: store)
        XCTAssertTrue(TaskLockShared.takeOpenRequest(at: now.addingTimeInterval(2), store: store))
        XCTAssertFalse(TaskLockShared.takeOpenRequest(at: now.addingTimeInterval(3), store: store))

        TaskLockShared.requestOpen(at: now, store: store)
        XCTAssertFalse(TaskLockShared.takeOpenRequest(at: now.addingTimeInterval(TaskLockShared.openRequestWindow + 1), store: store))
        XCTAssertFalse(TaskLockShared.takeOpenRequest(at: now, store: store))

        TaskLockShared.requestOpen(at: now, store: store)
        XCTAssertFalse(TaskLockShared.takeOpenRequest(at: now.addingTimeInterval(-60), store: store))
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
