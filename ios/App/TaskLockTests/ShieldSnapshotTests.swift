import XCTest
import TaskLockKit

final class ShieldSnapshotTests: AppGroupTestCase {

    func testReadsTheSnapshotTheWebLayerWrites() throws {
        let data = try SharedFixture.data(named: "shield-snapshot.v1.json")
        let snapshot = try XCTUnwrap(ShieldSnapshot.decode(data))

        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let days = try XCTUnwrap(object["days"] as? [String: Any])
        XCTAssertEqual(snapshot.v, ShieldSnapshot.supportedVersion)
        XCTAssertEqual(Set(try XCTUnwrap(snapshot.days).keys), Set(days.keys))
        for (date, day) in days {
            let items = try XCTUnwrap(day as? [String: Any])["items"] as? [[String: Any]] ?? []
            XCTAssertEqual(snapshot.days?[date]?.items?.count, items.count, "items on \(date)")
        }

        let firstDay = try XCTUnwrap(snapshot.days?["2026-07-20"])
        XCTAssertEqual(firstDay.streak, 3)
        let items = try XCTUnwrap(firstDay.items)
        XCTAssertEqual(items.count, 4)
        XCTAssertEqual(items[0].id, "task-invoice")
        XCTAssertEqual(items[0].title, "Send the invoice")
        XCTAssertNil(items[0].from)
        XCTAssertNil(items[0].proof)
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

    func testSavingKeepsThePreviousSnapshotWhenTheNewOneIsUnreadable() throws {
        let store = try XCTUnwrap(TaskLockShared.defaults, "The shared code could not open its App Group store")
        let good = #"{"v":1,"writtenAt":"2026-11-01T10:00:00.000Z","days":{},"focusEndsAt":null,"schedules":[],"strict":true,"style":null}"#
        XCTAssertTrue(TaskLockShared.saveShieldSnapshot(json: good))
        XCTAssertEqual(TaskLockShared.loadShieldSnapshot()?.strict, true)

        XCTAssertFalse(TaskLockShared.saveShieldSnapshot(json: #"{"v":1,"days":{"2026-11-01""#))
        XCTAssertFalse(TaskLockShared.saveShieldSnapshot(json: #"{"v":2,"days":{}}"#))
        XCTAssertEqual(store.data(forKey: ShieldSnapshot.storageKey), Data(good.utf8))
        XCTAssertEqual(TaskLockShared.loadShieldSnapshot()?.strict, true)
        XCTAssertEqual(TaskLockShared.loadShieldSnapshot()?.writtenAt, "2026-11-01T10:00:00.000Z")
    }
}

final class ShieldSnapshotBuilderTests: XCTestCase {
    private struct StyleJSON: Decodable, Equatable {
        let theme: String
        let message: String

        var style: ShieldSnapshotBuilder.Style { ShieldSnapshotBuilder.Style(theme: theme, message: message) }
    }

    private struct PrefsJSON: Decodable {
        let theme: String
        let message: String?
    }

    private struct InputJSON: Decodable {
        let tasks: [ToDo]
        let dailies: [Daily]
        let habits: [Habit]
        let focusSession: FocusSession?
        let scheduledBlocks: [ScheduledBlock]
        let strictEnabled: Bool
        let style: StyleJSON?
        let now: Double

        func input(zone: TimeZone) -> ShieldSnapshotBuilder.Input {
            ShieldSnapshotBuilder.Input(
                tasks: tasks, dailies: dailies, habits: habits, focusSession: focusSession, scheduledBlocks: scheduledBlocks,
                strictEnabled: strictEnabled, style: style?.style, now: Date(timeIntervalSince1970: now / 1000), timeZone: zone
            )
        }
    }

    private struct SnapshotCase: Decodable {
        let name: String
        let input: InputJSON
        let expect: ShieldSnapshotBuilder.Snapshot
    }

    private struct StyleCase: Decodable {
        let name: String
        let prefs: PrefsJSON
        let isPremium: Bool
        let expect: StyleJSON?
    }

    private struct MessageCase: Decodable {
        let name: String
        let raw: String
        let expect: String
    }

    private struct GoldenJSON: Decodable {
        let input: InputJSON
        let expectFile: String
    }

    private struct SnapshotJSON: Decodable {
        let golden: GoldenJSON
        let cases: [SnapshotCase]
        let styles: [StyleCase]
        let messages: [MessageCase]
    }

    private struct Fixture: Decodable {
        let timeZone: String
        let snapshot: SnapshotJSON
    }

    private func fixture() throws -> Fixture {
        try JSONDecoder().decode(Fixture.self, from: try SharedFixture.data(named: "blocker-rules.json"))
    }

    private func zone(_ fixture: Fixture) throws -> TimeZone {
        try XCTUnwrap(TimeZone(identifier: fixture.timeZone))
    }

    private func referenceText(_ address: String) throws -> String {
        let object = try JSONSerialization.jsonObject(with: try SharedFixture.data(named: "blocker-rules.json"))
        var node: Any = object
        for part in address.split(separator: "/") {
            if let index = Int(part), let list = node as? [Any] {
                node = list[index]
            } else if let dictionary = node as? [String: Any], let next = dictionary[String(part)] {
                node = next
            } else {
                return try XCTUnwrap(nil, "\(address): no \(part) in the fixture")
            }
        }
        return String(decoding: try JSONSerialization.data(withJSONObject: node), as: UTF8.self)
    }

    private let dash = "-"

    private func styleLine(_ style: ShieldSnapshot.Style?) -> String {
        guard let style else { return dash }
        return "\(style.theme ?? dash) | \(style.message ?? dash)"
    }

    private func lines(_ snapshot: ShieldSnapshot) -> [String] {
        var out = [
            "v \(snapshot.v.map { String($0) } ?? dash)",
            "writtenAt \(snapshot.writtenAt ?? dash)",
            "focusEndsAt \(snapshot.focusEndsAt.map { String($0) } ?? dash)",
            "strict \(snapshot.strict.map { String($0) } ?? dash)",
            "style \(styleLine(snapshot.style))",
        ]
        out += (snapshot.schedules ?? []).map { schedule in
            let days = schedule.days.map { $0.map { String($0) }.joined(separator: ",") } ?? dash
            return "schedule \(schedule.label ?? dash) \(schedule.start ?? dash) \(schedule.end ?? dash) \(days)"
        }
        for date in (snapshot.days ?? [:]).keys.sorted() {
            let day = (snapshot.days ?? [:])[date]!
            let streak = day.streak.map { String($0) } ?? dash
            out.append("day \(date) streak \(streak)")
            out += (day.items ?? []).map { item in
                let proof = item.proof.map { String($0) } ?? dash
                return "item \(item.title ?? dash) from \(item.from ?? dash) id \(item.id ?? dash) proof \(proof)"
            }
        }
        return out
    }

    func testTheBuilderWritesTheGoldenSnapshotAndTheReaderReadsTheSameThroughItsBytes() throws {
        let f = try fixture()
        let goldenText = String(decoding: try SharedFixture.data(named: f.snapshot.golden.expectFile), as: UTF8.self)
        let golden = try JSONDecoder().decode(ShieldSnapshotBuilder.Snapshot.self, from: Data(goldenText.utf8))
        let built = ShieldSnapshotBuilder.build(f.snapshot.golden.input.input(zone: try zone(f)))
        XCTAssertEqual(built, golden)
        XCTAssertEqual(built.writtenAt, "2026-07-20T12:00:00.000Z")
        XCTAssertEqual(built.focusEndsAt, 1_784_550_300_000)
        XCTAssertEqual(built.days.count, 8)

        let json = ShieldSnapshotBuilder.serialize(built)
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(json, goldenText), json)
        XCTAssertEqual(ShieldSnapshotBuilder.version, ShieldSnapshot.supportedVersion)

        let readNative = try XCTUnwrap(ShieldSnapshot.decode(Data(json.utf8)), "the reader refused the native bytes")
        let readGolden = try XCTUnwrap(ShieldSnapshot.decode(Data(goldenText.utf8)))
        XCTAssertEqual(lines(readNative), lines(readGolden))
    }

    func testEverySnapshotCaseMatchesTheReference() throws {
        let f = try fixture()
        let zone = try zone(f)
        XCTAssertEqual(f.snapshot.cases.count, 11)
        for (index, c) in f.snapshot.cases.enumerated() {
            let built = ShieldSnapshotBuilder.build(c.input.input(zone: zone))
            XCTAssertEqual(built, c.expect, c.name)

            let json = ShieldSnapshotBuilder.serialize(built)
            let reference = try referenceText("snapshot/cases/\(index)/expect")
            XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(json, reference), c.name)
            let read = try XCTUnwrap(ShieldSnapshot.decode(Data(json.utf8)), c.name)
            XCTAssertEqual(lines(read), lines(try XCTUnwrap(ShieldSnapshot.decode(Data(reference.utf8)), c.name)), c.name)
        }
    }

    func testTheLookIsGatedAndTheMessageCleanedAsTheReferenceDoes() throws {
        let f = try fixture()
        XCTAssertEqual(f.snapshot.styles.count, 5)
        for c in f.snapshot.styles {
            let prefs = ShieldSnapshotBuilder.Prefs(theme: c.prefs.theme, message: c.prefs.message)
            let got = ShieldSnapshotBuilder.effectiveShieldStyle(prefs: prefs, isPremium: c.isPremium)
            XCTAssertEqual(got.map { StyleJSON(theme: $0.theme, message: $0.message) }, c.expect, c.name)
        }
        XCTAssertFalse(ShieldSnapshotBuilder.hasPremiumExtras(isPremium: false))
        XCTAssertEqual(ShieldSnapshotBuilder.defaultThemeId, "ember")
        for c in f.snapshot.messages {
            XCTAssertEqual(ShieldSnapshotBuilder.normalizeShieldMessage(c.raw), c.expect, c.name)
        }
    }

    func testTheContentKeyIgnoresTheTimestampAndNothingElse() throws {
        let f = try fixture()
        let zone = try zone(f)
        let input = f.snapshot.golden.input.input(zone: zone)
        let a = ShieldSnapshotBuilder.build(input)
        var later = input
        later.now = later.now.addingTimeInterval(60)
        let b = ShieldSnapshotBuilder.build(later)
        XCTAssertNotEqual(a.writtenAt, b.writtenAt)
        XCTAssertEqual(ShieldSnapshotBuilder.contentKey(a), ShieldSnapshotBuilder.contentKey(b))
        XCTAssertTrue(ShieldSnapshotBuilder.contentKey(a).contains(#""writtenAt":""#))

        var stricter = input
        stricter.strictEnabled = false
        XCTAssertNotEqual(ShieldSnapshotBuilder.contentKey(ShieldSnapshotBuilder.build(stricter)), ShieldSnapshotBuilder.contentKey(a))
        var unstyled = input
        unstyled.style = nil
        XCTAssertNotEqual(ShieldSnapshotBuilder.contentKey(ShieldSnapshotBuilder.build(unstyled)), ShieldSnapshotBuilder.contentKey(a))
    }

    func testTheBytesAreWhatJsonStringifyWrites() throws {
        let zone = try zone(try fixture())
        let title = "Say \"hi\" \\ bye \u{01} é 🦷 / ok"
        let input = ShieldSnapshotBuilder.Input(
            tasks: [ToDo(id: "t", title: title, completed: false, date: "2026-12-07", priority: .medium, isLocking: true)],
            dailies: [], habits: [], focusSession: nil, scheduledBlocks: [], strictEnabled: false, style: nil,
            now: Date(timeIntervalSince1970: 1_796_644_800), timeZone: zone
        )
        let built = ShieldSnapshotBuilder.build(input)
        XCTAssertEqual(built.days["2026-12-07"]?.items, [ShieldSnapshotBuilder.AgendaItem(title: title, id: "t")])
        let json = ShieldSnapshotBuilder.serialize(built)
        XCTAssertTrue(json.hasPrefix(#"{"v":1,"writtenAt":"2026-12-07T12:00:00.000Z","days":{"2026-12-07":{"items":[{"id":"t","title":""#), json)
        XCTAssertTrue(json.contains(#""title":"Say \"hi\" \\ bye \u0001 é 🦷 / ok"}]}},"focusEndsAt":null,"schedules":[],"strict":false,"style":null}"#), json)
        XCTAssertEqual(try JSONDecoder().decode(ShieldSnapshotBuilder.Snapshot.self, from: Data(json.utf8)), built)
    }

    func testTheHatReachesTheWidgetAndTheBlockScreen() throws {
        var input = ShieldSnapshotBuilder.Input(
            tasks: [], dailies: [], habits: [], focusSession: nil, scheduledBlocks: [], strictEnabled: false, style: nil,
            now: Date(timeIntervalSince1970: 1_796_644_800), timeZone: try zone(try fixture())
        )
        let bare = ShieldSnapshotBuilder.build(input)
        XCTAssertFalse(ShieldSnapshotBuilder.serialize(bare).contains("hat"))
        XCTAssertNil(try XCTUnwrap(ShieldSnapshot.decode(Data(ShieldSnapshotBuilder.serialize(bare).utf8))).hat)
        for hat in [PeekHat.january, .always] {
            input.hat = hat
            let built = ShieldSnapshotBuilder.build(input)
            XCTAssertNotEqual(ShieldSnapshotBuilder.contentKey(built), ShieldSnapshotBuilder.contentKey(bare))
            let read = try XCTUnwrap(ShieldSnapshot.decode(Data(ShieldSnapshotBuilder.serialize(built).utf8)))
            XCTAssertEqual(read.hat.flatMap(PeekHat.init(rawValue:)), hat)
        }
    }

    func testTheWidgetStateIsTheWebsFourValues() throws {
        struct LockJSON: Decodable {
            let lockingLeft: Int
            let allLockingDone: Bool
            let hasLockingToday: Bool
        }
        struct LockCase: Decodable {
            let name: String
            let tasks: [ToDo]
            let dailies: [Daily]
            let today: String
            let nowMinutes: Int
            let expect: LockJSON
        }
        struct LocksFixture: Decodable {
            let locks: [LockCase]
        }
        let fixture = try JSONDecoder().decode(LocksFixture.self, from: try SharedFixture.data(named: "task-actions.json"))
        XCTAssertGreaterThan(fixture.locks.count, 10)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        for c in fixture.locks {
            let parts = c.today.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3 else { XCTFail("\(c.name): today is not YYYY-MM-DD"); continue }
            let now = try XCTUnwrap(utc.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: c.nowMinutes / 60, minute: c.nowMinutes % 60)), c.name)
            let got = ShieldSnapshotBuilder.widgetState(tasks: c.tasks, dailies: c.dailies, now: now, timeZone: utc.timeZone)
            XCTAssertEqual(
                got,
                ShieldSnapshotBuilder.WidgetState(date: c.today, lockingLeft: c.expect.lockingLeft, allLockingDone: c.expect.allLockingDone, hasLockingToday: c.expect.hasLockingToday),
                c.name
            )
        }
    }

    func testTheCalendarWindowsGoIntoTheSnapshotAsTimesOnly() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func window(_ from: Double, _ to: Double) -> CalendarWindow {
            CalendarWindow(id: "w", start: BlockerRules.isoString(now.addingTimeInterval(from)), end: BlockerRules.isoString(now.addingTimeInterval(to)))
        }
        func text(_ windows: [CalendarWindow]) -> String {
            ShieldSnapshotBuilder.serialize(ShieldSnapshotBuilder.build(ShieldSnapshotBuilder.Input(
                tasks: [], dailies: [], habits: [], focusSession: nil, scheduledBlocks: [], calendarWindows: windows, strictEnabled: false, style: nil, now: now
            )))
        }
        XCTAssertFalse(text([]).contains("events"))
        XCTAssertFalse(text([window(-7200, -3600)]).contains("events"), "a window that is over is left out")
        let read = try XCTUnwrap(ShieldSnapshot.decode(Data(text([window(-600, 3000), window(7200, 9000)]).utf8)))
        XCTAssertEqual(read.events?.map(\.from), [1_799_999_400_000, 1_800_007_200_000])
        XCTAssertEqual(read.events?.map(\.to), [1_800_003_000_000, 1_800_009_000_000])
    }
}

final class LockWindowTests: XCTestCase {
    private let suite = "test.tasklock.lock-window"
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    func testAnEditedTimeIsNotTheRegisteredOne() {
        let registered = DateComponents(calendar: Calendar(identifier: .gregorian), timeZone: .current, hour: 23, minute: 0, weekday: 2)
        XCTAssertTrue(TaskLockShared.sameWeeklyTime(registered, DateComponents(hour: 23, minute: 0, weekday: 2)))
        XCTAssertFalse(TaskLockShared.sameWeeklyTime(registered, DateComponents(hour: 22, minute: 0, weekday: 2)))
        XCTAssertFalse(TaskLockShared.sameWeeklyTime(registered, DateComponents(hour: 23, minute: 30, weekday: 2)))
        XCTAssertFalse(TaskLockShared.sameWeeklyTime(registered, DateComponents(hour: 23, minute: 0, weekday: 3)))
    }

    func testATimedLockLateInTheEveningRunsLongEnoughForTheSystem() {
        func end(_ hour: Int, _ minute: Int) -> String {
            let end = TaskLockShared.timedWindowEnd(hour: hour, minute: minute)
            return String(format: "%02d:%02d", end.hour, end.minute)
        }
        XCTAssertEqual(end(9, 0), "23:59")
        XCTAssertEqual(end(23, 44), "23:59")
        XCTAssertEqual(end(23, 45), "00:00")
        XCTAssertEqual(end(23, 59), "00:14")

        let calendar = Calendar.current
        func at(_ hour: Int, _ minute: Int) -> Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: hour, minute: minute)) ?? .distantPast }
        XCTAssertTrue(TaskLockShared.timeReached("23:50", at: at(23, 50)))
        XCTAssertTrue(TaskLockShared.timeReached("23:50", at: at(23, 49)), "iOS may call a moment early")
        XCTAssertFalse(TaskLockShared.timeReached("23:50", at: at(0, 2)), "a late call after midnight does not lock the new day")
    }

    func testAPassRunsUntilItsEndAndNeverLongerThanAnHour() {
        let now = Date(timeIntervalSince1970: 1_796_558_400)
        XCTAssertFalse(TaskLockShared.passRuns(at: now, store: defaults))
        TaskLockShared.savePassEnd(now.addingTimeInterval(15 * 60), store: defaults)
        XCTAssertTrue(TaskLockShared.passRuns(at: now, store: defaults))
        XCTAssertTrue(TaskLockShared.passRuns(at: now.addingTimeInterval(15 * 60 - 1), store: defaults))
        XCTAssertFalse(TaskLockShared.passRuns(at: now.addingTimeInterval(15 * 60), store: defaults))
        XCTAssertFalse(TaskLockShared.passRuns(at: now.addingTimeInterval(-24 * 60 * 60), store: defaults), "a clock set back does not hold the locks off")
        TaskLockShared.savePassEnd(nil, store: defaults)
        XCTAssertFalse(TaskLockShared.passRuns(at: now, store: defaults))
    }
}
