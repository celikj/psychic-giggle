import Foundation
import XCTest
import TaskLockKit

/// `TaskRules` answers as src/lib/taskActions.ts, src/lib/storeLogic.ts and
/// src/lib/monetization.ts do (roadmap P3-01b1). The cases come from
/// `src/lib/__fixtures__/task-actions.json`, generated from the TypeScript.
final class TaskRulesTests: XCTestCase {
    fileprivate enum Prop: Decodable, Equatable {
        case string(String)
        case bool(Bool)

        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let b = try? c.decode(Bool.self) { self = .bool(b) } else { self = .string(try c.decode(String.self)) }
        }

        var telemetry: TelemetryProp {
            switch self {
            case .string(let s): return .string(s)
            case .bool(let b): return .bool(b)
            }
        }
    }

    fileprivate struct EventJSON: Decodable {
        let name: String
        let props: [String: Prop]
    }

    fileprivate struct FirstLockingJSON: Decodable {
        let source: String
        let user_set: Bool
    }

    fileprivate struct ExpectJSON: Decodable {
        let tasks: [ToDo]
        let events: [EventJSON]
        let firstLocking: FirstLockingJSON?
        let deleted: ToDo?
    }

    fileprivate struct ActionCase: Decodable {
        let name: String
        /// Decoded by `TaskRules.Action` itself: the fixture's `action` members are the web layer's `TaskAction` values, so this is the `Tasks` plugin's own path.
        let action: TaskRules.Action
        /// The list the case starts from; nil for the fixture's shared list.
        let tasks: [ToDo]?
        let expect: ExpectJSON
    }

    private struct LockJSON: Decodable, Equatable {
        let dueDailyIds: [String]
        let gatingDailyIds: [String]
        let nextGateId: String?
        let lockingTaskIdsToday: [String]
        let lockingLeft: Int
        let allLockingDone: Bool
        let hasLockingToday: Bool
    }

    private struct StrictJSON: Decodable {
        let strictEnabled: Bool
        let emergencyUsedToday: Bool
        let expect: StrictExpect
    }

    private struct StrictExpect: Decodable {
        let isActive: Bool
        let canToggleBlocker: Bool
        let canDeleteLockingItem: Bool
        let canRemoveLocking: Bool
        let canUseEmergencyPass: Bool
    }

    private struct LockCase: Decodable {
        let name: String
        let tasks: [ToDo]
        let dailies: [Daily]
        let today: String
        let weekday: Int
        let nowMinutes: Int
        let expect: LockJSON
        let strict: [StrictJSON]
    }

    private struct LimitCase: Decodable {
        let isPremium: Bool
        let date: String
        let canAdd: Bool
        let canMake: [String: Bool]
    }

    private struct Helpers: Decodable {
        let overdue: [String]
        let orderForList: [String]
        let completedDates: [String]
        let limits: [LimitCase]
    }

    private struct RefusalCase: Decodable {
        let id: String
        let task: ToDo
        let strictActive: Bool
        let refuse: Bool
    }

    private struct Fixture: Decodable {
        let freeLockingTasksPerDay: Int
        let tasks: [ToDo]
        let actions: [ActionCase]
        let locks: [LockCase]
        let helpers: Helpers
        let refusals: [RefusalCase]
    }

    private var fixture: Fixture!

    override func setUpWithError() throws {
        fixture = try JSONDecoder().decode(Fixture.self, from: try SharedFixture.data(named: "task-actions.json"))
    }

    func testTheLimitMatches() {
        XCTAssertEqual(TaskRules.freeLockingTasksPerDay, fixture.freeLockingTasksPerDay)
    }

    func testEveryActionMatchesTheReference() throws {
        XCTAssertGreaterThan(fixture.actions.count, 30)
        for c in fixture.actions {
            let result = TaskRules.apply(c.tasks ?? fixture.tasks, c.action)
            XCTAssertEqual(result.tasks, c.expect.tasks, "\(c.name): tasks")
            XCTAssertEqual(result.events.map(\.event.name), c.expect.events.map(\.name), "\(c.name): events")
            for (got, want) in zip(result.events, c.expect.events) {
                XCTAssertEqual(got.props, want.props.mapValues(\.telemetry), "\(c.name): props of \(want.name)")
            }
            XCTAssertEqual(result.firstLocking.map { [$0.source, String($0.userSet)] }, c.expect.firstLocking.map { [$0.source, String($0.user_set)] }, "\(c.name): firstLocking")
            XCTAssertEqual(result.deleted, c.expect.deleted, "\(c.name): deleted")
        }
    }

    func testEveryLockStateAndStrictStateMatches() {
        XCTAssertGreaterThan(fixture.locks.count, 10)
        for c in fixture.locks {
            let lock = TaskRules.lockState(tasks: c.tasks, dailies: c.dailies, today: c.today, weekday: c.weekday, nowMinutes: c.nowMinutes)
            let got = LockJSON(
                dueDailyIds: lock.dueDailyIds, gatingDailyIds: lock.gatingDailyIds, nextGateId: lock.nextGateId,
                lockingTaskIdsToday: lock.lockingTaskIdsToday, lockingLeft: lock.lockingLeft,
                allLockingDone: lock.allLockingDone, hasLockingToday: lock.hasLockingToday
            )
            XCTAssertEqual(got, c.expect, c.name)
            for s in c.strict {
                let strict = TaskRules.strictState(strictEnabled: s.strictEnabled, lock: lock, emergencyUsedToday: s.emergencyUsedToday)
                let label = "\(c.name), strict \(s.strictEnabled), pass used \(s.emergencyUsedToday)"
                XCTAssertEqual(strict.isActive, s.expect.isActive, label)
                XCTAssertEqual(strict.canToggleBlocker, s.expect.canToggleBlocker, label)
                XCTAssertEqual(strict.canDeleteLockingItem, s.expect.canDeleteLockingItem, label)
                XCTAssertEqual(strict.canRemoveLocking, s.expect.canRemoveLocking, label)
                XCTAssertEqual(strict.canUseEmergencyPass, s.expect.canUseEmergencyPass, label)
            }
        }
    }

    /// The web layer would throw on a routine without `completedDates`; the port reads it as never done.
    func testARoutineWithoutCompletedDatesStillGates() {
        let routine = Daily(id: "r", title: "Routine", emoji: "x", targetDays: [0], isLocking: true)
        let lock = TaskRules.lockState(tasks: [], dailies: [routine], today: "2026-12-06", weekday: 0, nowMinutes: 600)
        XCTAssertEqual(lock.gatingDailyIds, ["r"])
        XCTAssertEqual(lock.lockingLeft, 1)
    }

    func testTheListHelpersAndLimitsMatch() {
        let tasks = fixture.tasks
        XCTAssertEqual(TaskRules.overdue(tasks, today: "2026-12-06").map(\.id), fixture.helpers.overdue)
        XCTAssertEqual(TaskRules.orderForList(tasks.filter { $0.date == "2026-12-06" }).map(\.id), fixture.helpers.orderForList)
        let extra = ToDo(id: "h", title: "Task h", completed: true, date: "2026-12-02", priority: .high, isLocking: false)
        XCTAssertEqual(TaskRules.completedDates(tasks + [extra]).sorted(), fixture.helpers.completedDates)
        for limit in fixture.helpers.limits {
            XCTAssertEqual(TaskRules.canAddLockingTask(tasks, date: limit.date, isPremium: limit.isPremium), limit.canAdd, "\(limit.date) premium \(limit.isPremium)")
            for (id, expected) in limit.canMake {
                XCTAssertEqual(TaskRules.canMakeTaskLocking(tasks, taskId: id, date: limit.date, isPremium: limit.isPremium), expected, "\(id) \(limit.date) premium \(limit.isPremium)")
            }
        }
    }

    func testEveryStrictModeRefusalMatches() {
        XCTAssertGreaterThan(fixture.refusals.count, 5)
        for c in fixture.refusals {
            XCTAssertEqual(TaskRules.strictModeRefuses(c.task, strictActive: c.strictActive), c.refuse, "\(c.id), strict \(c.strictActive)")
        }
    }
}

// The classes below are new in P3-01b. They move to files of their own, registered in the project file, with phase B of that task (which holds the project file's slot); until then they live here, at the end of this already registered file.

/// The web layer's actions as the `Tasks` plugin receives them (P3-01b): an
/// action the bridge hands over either is the web layer's `TaskAction`, or
/// decoding it fails and the call is refused with nothing stored.
final class TaskActionDecodingTests: XCTestCase {
    private func decode(_ members: [String: JSONValue]) throws -> TaskRules.Action {
        try JSONDecoder().decode(TaskRules.Action.self, from: Data(StoredJSON.encode(members).utf8))
    }

    private let todo = JSONValue.object([
        "id": .string("x"), "title": .string("Task x"), "completed": .bool(false),
        "date": .string("2026-12-06"), "priority": .string("high"), "isLocking": .bool(true),
    ])

    func testDecodesEveryActionTheWebLayerSends() throws {
        XCTAssertEqual(
            try decode(["type": .string("add"), "id": .string("n"), "title": .string("  Write  "), "isLocking": .bool(true), "date": .string("2026-12-06"), "source": .string("chip"), "userSet": .bool(false)]),
            .add(id: "n", title: "  Write  ", isLocking: true, date: "2026-12-06", source: "chip", userSet: false)
        )
        XCTAssertEqual(try decode(["type": .string("edit"), "id": .string("a"), "title": .string("Read"), "isLocking": .bool(false)]), .edit(id: "a", title: "Read", isLocking: false))
        XCTAssertEqual(try decode(["type": .string("toggle"), "id": .string("a")]), .toggle(id: "a"))
        XCTAssertEqual(try decode(["type": .string("complete"), "id": .string("a")]), .complete(id: "a"))
        XCTAssertEqual(try decode(["type": .string("delete"), "id": .string("a")]), .delete(id: "a"))
        XCTAssertEqual(try decode(["type": .string("undo_delete"), "task": todo]), .undoDelete(ToDo(id: "x", title: "Task x", completed: false, date: "2026-12-06", priority: .high, isLocking: true)))
        XCTAssertEqual(try decode(["type": .string("move_to_today"), "id": .string("d"), "today": .string("2026-12-06")]), .moveToToday(id: "d", today: "2026-12-06"))
        XCTAssertEqual(try decode(["type": .string("move_all_overdue"), "today": .string("2026-12-06")]), .moveAllOverdue(today: "2026-12-06"))
        XCTAssertEqual(try decode(["type": .string("reorder"), "ids": .array([.string("b"), .string("a")])]), .reorder(ids: ["b", "a"]))
    }

    func testKeepsAFieldOfAToDoThisBuildDoesNotKnow() throws {
        var stored = todo
        if case .object(var members) = stored {
            members["note"] = .string("kept as stored")
            stored = .object(members)
        }
        let action = try decode(["type": .string("undo_delete"), "task": stored])
        guard case let .undoDelete(task) = action else { return XCTFail("expected an undo_delete") }
        XCTAssertEqual(task.unknownFields["note"], .string("kept as stored"))
    }

    func testIgnoresAFieldThisBuildDoesNotKnowOnTheActionItself() throws {
        XCTAssertEqual(try decode(["type": .string("toggle"), "id": .string("a"), "from": .string("a newer web layer")]), .toggle(id: "a"))
    }

    func testRefusesWhatIsNotATaskAction() {
        let refused: [(String, [String: JSONValue])] = [
            ("no type", [:]),
            ("a type this build does not know", ["type": .string("rename")]),
            ("a type that is not text", ["type": .number(1)]),
            ("an add without a title", ["type": .string("add"), "id": .string("n"), "isLocking": .bool(true), "date": .string("2026-12-06"), "source": .string("form"), "userSet": .bool(true)]),
            ("an add without a source", ["type": .string("add"), "id": .string("n"), "title": .string("Write"), "isLocking": .bool(true), "date": .string("2026-12-06"), "userSet": .bool(true)]),
            ("a userSet that is not a boolean", ["type": .string("add"), "id": .string("n"), "title": .string("Write"), "isLocking": .bool(true), "date": .string("2026-12-06"), "source": .string("form"), "userSet": .string("yes")]),
            ("an id that is not text", ["type": .string("toggle"), "id": .number(3)]),
            ("a locking flag that is text", ["type": .string("edit"), "id": .string("a"), "title": .string("Read"), "isLocking": .string("yes")]),
            ("an undo without a to-do", ["type": .string("undo_delete")]),
            ("an undo of something that is not a to-do", ["type": .string("undo_delete"), "task": .object(["id": .string("u")])]),
            ("a reorder without ids", ["type": .string("reorder")]),
            ("a reorder of something else", ["type": .string("reorder"), "ids": .array([.string("a"), .number(1)])]),
        ]
        for (name, members) in refused {
            XCTAssertThrowsError(try decode(members), name)
        }
    }

    /// The fixture's `action` members are read through the same decoding above (`TaskRulesTests` decodes them as `TaskRules.Action`), so a type or a field named differently on the two sides cannot pass.
    func testTheFixtureDecodesThroughTheBridgeDecoding() throws {
        struct OnlyActions: Decodable {
            let actions: [TaskRulesTests.ActionCase]
        }
        let fixture = try JSONDecoder().decode(OnlyActions.self, from: try SharedFixture.data(named: "task-actions.json"))
        XCTAssertGreaterThan(fixture.actions.count, 30)
    }
}

/// `TaskRules.apply(_:to:)`, the one writer of `tl_tasks` (P3-01b): the first
/// native write of user data. It changes the stored list inside the store's
/// lock, keeps what it did not touch, never replaces what it could not read,
/// and is heard by the web layer as a native change.
final class TaskWriterTests: XCTestCase {
    private let suiteName = "test.tasklock.task-writer"
    private var defaults: UserDefaults!
    private var store: PersistedStore!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    private func stored() throws -> String? { try store.text(forKey: "tl_tasks") }

    /// Puts a Preferences dump where the Capacitor plugin put it; returns the text of `tl_tasks`.
    private func install(_ name: String) throws -> String {
        let dump = try XCTUnwrap(JSONSerialization.jsonObject(with: try SharedFixture.data(named: name)) as? [String: String])
        for (key, text) in dump { defaults.set(text, forKey: "CapacitorStorage." + key) }
        return try XCTUnwrap(dump["tl_tasks"])
    }

    /// The 1.0 release's own install (preferences-1.0.json): an edit goes through the store, keeps every field and value it did not touch, and leaves every other key as it was. The format of a to-do has not changed since, so nothing is migrated.
    func testAnEditOnA10InstallKeepsEverythingItDidNotChange() throws {
        let old = try install("preferences-1.0.json")
        let others = { (all: [String: Any]) in all.filter { $0.key.hasPrefix("CapacitorStorage.") && $0.key != "CapacitorStorage.tl_tasks" } as NSDictionary }
        let untouchedBefore = others(defaults.dictionaryRepresentation())

        let result = try TaskRules.apply(.edit(id: "t1", title: "Paid", isLocking: false), to: store)

        XCTAssertEqual(result.tasks, [ToDo(id: "t1", title: "Paid", completed: false, date: "2026-11-20", priority: .medium, isLocking: false)])
        XCTAssertEqual(result.events.map(\.event.name), ["item_edited"])
        XCTAssertEqual(result.deleted, nil)
        // The stored list means the 1.0 release's list with the two edited values, and nothing else.
        let expected = old
            .replacingOccurrences(of: "\"Send the invoice\"", with: "\"Paid\"")
            .replacingOccurrences(of: "\"isLocking\":true", with: "\"isLocking\":false")
        let written = try XCTUnwrap(stored())
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(written, expected))
        XCTAssertFalse(TaskKitAssertions.meanTheSameJSON(written, old))
        XCTAssertEqual(old.replacingOccurrences(of: "\"Send the invoice\"", with: "").count, old.count - "\"Send the invoice\"".count, "the 1.0 fixture no longer holds the text this test edits")
        let list = try XCTUnwrap(store.list(ToDo.self, for: .tasks))
        XCTAssertEqual(list.items, result.tasks)
        XCTAssertEqual(list.unreadableCount, 0)
        XCTAssertEqual(others(defaults.dictionaryRepresentation()), untouchedBefore)
    }

    func testEveryFixtureActionAppliedThroughTheStoreMatchesTheReference() throws {
        struct Case: Decodable {
            let name: String
            let action: TaskRules.Action
            let tasks: [ToDo]?
            let expect: TaskRulesTests.ExpectJSON
        }
        struct Fixture: Decodable {
            let tasks: [ToDo]
            let actions: [Case]
        }
        let fixture = try JSONDecoder().decode(Fixture.self, from: try SharedFixture.data(named: "task-actions.json"))
        XCTAssertGreaterThan(fixture.actions.count, 30)
        for c in fixture.actions {
            defaults.removePersistentDomain(forName: suiteName)
            // The web layer's text, as it stored it before native wrote.
            try store.setText(StoredJSON.encode(c.tasks ?? fixture.tasks), forKey: "tl_tasks", origin: .web)

            let result = try TaskRules.apply(c.action, to: store)

            XCTAssertEqual(result.tasks, c.expect.tasks, "\(c.name): result")
            XCTAssertTrue(try TaskKitAssertions.meanTheSameJSON(XCTUnwrap(stored()), StoredJSON.encode(c.expect.tasks)), "\(c.name): stored")
        }
    }

    func testTheChangeIsOneStepAndTheWebLayerHearsItAsANativeChange() throws {
        var changes: [PersistedStore.Change] = []
        let observation = store.observe { changes.append($0) }
        defer { observation.cancel() }
        try store.setText("[]", forKey: "tl_tasks", origin: .web)
        changes = []

        let result = try TaskRules.apply(.add(id: "n", title: "  Write  ", isLocking: true, date: "2026-12-06", source: "form", userSet: true), to: store)

        XCTAssertEqual(changes.map(\.key), ["tl_tasks"])
        XCTAssertEqual(changes.map(\.origin), [.native])
        let storedText = try StoredJSON.encode(result.tasks)
        XCTAssertEqual(JSONValue.parse(changes.first?.text), JSONValue.parse(storedText))
        XCTAssertEqual(result.events.map(\.event.name), ["addTask"])
        XCTAssertEqual(result.firstLocking?.source, "form")
        // Stored in this build's spelling: keys in alphabetical order.
        XCTAssertEqual(try stored(), "[{\"completed\":false,\"date\":\"2026-12-06\",\"id\":\"n\",\"isLocking\":true,\"priority\":\"medium\",\"title\":\"Write\"}]")
    }

    func testAnActionThatChangesNothingStoresTheSameListAndSendsNothing() throws {
        let text = "[{\"id\":\"a\",\"title\":\"Task a\",\"completed\":false,\"date\":\"2026-12-06\",\"priority\":\"high\",\"isLocking\":true}]"
        try store.setText(text, forKey: "tl_tasks", origin: .web)

        let result = try TaskRules.apply(.toggle(id: "missing"), to: store)

        XCTAssertEqual(result.events, [])
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(try XCTUnwrap(stored()), text))
    }

    /// What could not be fully read is never replaced: the stored text stays byte for byte, nothing is heard, and the caller gets the error.
    func testAListThisBuildCannotFullyReadIsRefusedAndLeftAsItWas() throws {
        for text in ["[{\"id\":\"a1\",\"x\":1}]", "{not json", "{\"oops\":1}", "null"] {
            try store.setText(text, forKey: "tl_tasks", origin: .web)
            var changes = 0
            let observation = store.observe { _ in changes += 1 }
            defer { observation.cancel() }

            XCTAssertThrowsError(try TaskRules.apply(.add(id: "n", title: "Write", isLocking: false, date: "2026-12-06", source: "form", userSet: true), to: store), text)
            XCTAssertEqual(try stored(), text)
            XCTAssertEqual(changes, 0, text)
        }
        XCTAssertThrowsError(try TaskRules.apply(.add(id: "n", title: "Write", isLocking: false, date: "2026-12-06", source: "form", userSet: true), to: store)) { error in
            XCTAssertEqual(error as? PersistedStore.StoreError, .listNotFullyReadable(.tasks, unreadable: 0))
        }
    }

    /// An absent key starts empty, as for the web layer.
    func testAnAbsentKeyStartsEmpty() throws {
        let result = try TaskRules.apply(.add(id: "n", title: "Write", isLocking: false, date: "2026-12-06", source: "form", userSet: true), to: store)
        XCTAssertEqual(result.tasks.map(\.id), ["n"])
        XCTAssertEqual(try stored(), "[{\"completed\":false,\"date\":\"2026-12-06\",\"id\":\"n\",\"isLocking\":false,\"priority\":\"medium\",\"title\":\"Write\"}]")
    }
}

/// `Telemetry.track(_:)` on a task action's result: what `useStore`'s task
/// actions send on the web side, once each, with the once-per-install
/// `first_block_created` recorded as the web layer records it.
final class TaskTelemetryTests: XCTestCase {
    private let storeSuite = "test.tasklock.task-telemetry.store"
    private let identitySuite = "test.tasklock.task-telemetry.identity"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var sink: RecordingTelemetrySink!
    private var telemetry: Telemetry!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: storeSuite)
        UserDefaults(suiteName: identitySuite)?.removePersistentDomain(forName: identitySuite)
        defaults.removePersistentDomain(forName: storeSuite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        sink = RecordingTelemetrySink()
        // No provider key: only the recording sink is sent to.
        telemetry = Telemetry(store: store, identityDefaults: UserDefaults(suiteName: identitySuite), makeTransport: { FakeCaptureTransport() })
        telemetry.attach(sink)
        _ = telemetry.configure(Telemetry.Config(aptabaseKey: "", isDebug: false, appVersion: "1.1.0", postHogKey: "", context: .nothingKnown))
        telemetry.processLaunched(inForeground: false)
        sink.events = []
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: storeSuite)
        UserDefaults(suiteName: identitySuite)?.removePersistentDomain(forName: identitySuite)
        super.tearDown()
    }

    /// Each event's own properties as text, without the cohort, plan and context every event carries.
    private var own: [[String: String]] {
        sink.events.map { event -> [String: String] in
            event.props.filter { ["isLocking", "source", "type", "is_locking", "locking_changed", "user_set"].contains($0.key) }
                .mapValues { prop -> String in
                    switch prop {
                    case .string(let text): return text
                    case .bool(let flag): return flag ? "true" : "false"
                    case .number(let number): return String(number)
                    }
                }
        }
    }

    func testASentResultCarriesItsEventsAndTheFirstLockingOnce() throws {
        let result = try TaskRules.apply(.add(id: "n", title: "Write", isLocking: true, date: "2026-12-06", source: "form", userSet: true), to: store)
        telemetry.track(result)
        XCTAssertEqual(sink.events.map(\.event), ["addTask", "first_block_created"])
        XCTAssertEqual(own[0], ["isLocking": "true", "source": "form"])
        XCTAssertEqual(own[1], ["type": "task", "source": "form", "user_set": "true"])

        // The first locking item is on record, once: a second locking to-do sends no second first_block_created.
        XCTAssertEqual(store.value(FirstLockingMarker.self, for: .firstLocking)?.userSet, true)
        telemetry.track(try TaskRules.apply(.add(id: "n2", title: "More", isLocking: true, date: "2026-12-06", source: "chip", userSet: false), to: store))
        XCTAssertEqual(sink.events.map(\.event), ["addTask", "first_block_created", "addTask"])
        XCTAssertEqual(store.value(FirstLockingMarker.self, for: .firstLocking)?.userSet, true)
    }

    func testAHiddenDefaultIsRecordedAsNotTheUsersOwn() throws {
        let result = try TaskRules.apply(.add(id: "n", title: "Write", isLocking: true, date: "2026-12-06", source: "chip", userSet: false), to: store)
        telemetry.track(result)
        XCTAssertEqual(own.last, ["type": "task", "source": "chip", "user_set": "false"])
        XCTAssertEqual(store.value(FirstLockingMarker.self, for: .firstLocking)?.userSet, false)
    }

    /// The props the fixture holds each event to are the props that go out; `first_block_created` goes out once per install, so only for the first locking to-do the fixture adds.
    func testTheFixtureEventsGoOutWithTheirProps() throws {
        struct Case: Decodable {
            let name: String
            let action: TaskRules.Action
            let tasks: [ToDo]?
            let expect: TaskRulesTests.ExpectJSON
        }
        struct Fixture: Decodable {
            let tasks: [ToDo]
            let actions: [Case]
        }
        struct Sent: Equatable {
            let name: String
            let props: [String: String]
        }
        let asText: (TaskRulesTests.Prop) -> String = { prop in
            switch prop {
            case .string(let text): return text
            case .bool(let flag): return flag ? "true" : "false"
            }
        }
        let fixture = try JSONDecoder().decode(Fixture.self, from: try SharedFixture.data(named: "task-actions.json"))
        var firstBlockSent = false
        for c in fixture.actions {
            sink.events = []
            try store.setText(StoredJSON.encode(c.tasks ?? fixture.tasks), forKey: "tl_tasks", origin: .web)
            telemetry.track(try TaskRules.apply(c.action, to: store))

            let expected = c.expect.events.map { Sent(name: $0.name, props: $0.props.mapValues(asText)) }
            // Only what the action caused is the fixture's: the once-per-install event is checked below.
            let caused = zip(sink.events, own).filter { $0.0.event != "first_block_created" }.map { Sent(name: $0.0.event, props: $0.1) }
            XCTAssertEqual(caused, expected, c.name)

            let firsts = sink.events.filter { $0.event == "first_block_created" }
            if c.expect.firstLocking != nil, !firstBlockSent {
                XCTAssertEqual(firsts.count, 1, c.name)
                XCTAssertEqual(firsts.first?.props["type"], .string("task"))
                XCTAssertEqual(firsts.first?.props["source"], .string(c.expect.firstLocking?.source ?? ""))
                XCTAssertEqual(firsts.first?.props["user_set"], .bool(c.expect.firstLocking?.user_set ?? false))
                firstBlockSent = true
            } else {
                XCTAssertEqual(firsts.count, 0, c.name)
            }
        }
        XCTAssertTrue(firstBlockSent)
    }

    func testNothingIsSentForAnActionThatChangedNothing() throws {
        try store.setText("[]", forKey: "tl_tasks", origin: .web)
        telemetry.track(try TaskRules.apply(.toggle(id: "missing"), to: store))
        XCTAssertEqual(sink.events.map(\.event), [])
    }
}

// The three classes below are new in phase B of P3-01b (the model the native Tasks screen renders). They move to files of their own with the registration commit, as the three above do.

/// The session's paywall throttle, a port of `createPaywallThrottle` (src/lib/paywallTiming.ts), with the cases of its Vitest file.
@MainActor
final class TasksPaywallThrottleTests: XCTestCase {
    private let window = TasksPaywallThrottle.repeatWindowMs

    func testTheWindowIsFiveMinutes() {
        XCTAssertEqual(window, 5 * 60 * 1000)
    }

    func testOpensFreelyUntilADismiss() {
        let throttle = TasksPaywallThrottle()
        XCTAssertEqual(throttle.request(.locking, trigger: .limit, now: 0), .open(throttled: 0, sessionViews: 0))
        // Not dismissed (bought, or still open): no throttle.
        XCTAssertEqual(throttle.request(.locking, trigger: .limit, now: 1000), .open(throttled: 0, sessionViews: 1))
    }

    func testHoldsTheSameSourceBackForTheWindowAfterADismissThenSaysHowOften() {
        let throttle = TasksPaywallThrottle()
        _ = throttle.request(.locking, trigger: .limit, now: 0)
        throttle.dismissed(.locking, now: 10_000)

        XCTAssertEqual(throttle.request(.locking, trigger: .limit, now: 20_000), .heldBack)
        XCTAssertEqual(throttle.request(.locking, trigger: .limit, now: 10_000 + window - 1), .heldBack)

        // The window is over: it opens, and says it was held back twice since the last view.
        XCTAssertEqual(throttle.request(.locking, trigger: .limit, now: 10_000 + window), .open(throttled: 2, sessionViews: 1))
        // The count starts over after a view.
        throttle.dismissed(.locking, now: 10_000 + window)
        XCTAssertEqual(throttle.request(.locking, trigger: .limit, now: 20_000 + 2 * window), .open(throttled: 0, sessionViews: 2))
    }

    func testIsPerSource() {
        let throttle = TasksPaywallThrottle()
        _ = throttle.request(.locking, trigger: .limit, now: 0)
        throttle.dismissed(.locking, now: 0)
        XCTAssertEqual(throttle.request(.daily, trigger: .limit, now: 1000), .open(throttled: 0, sessionViews: 1))
        XCTAssertEqual(throttle.request(.locking, trigger: .limit, now: 1000), .heldBack)
    }

    func testNeverHoldsBackADeliberateTap() {
        let throttle = TasksPaywallThrottle()
        _ = throttle.request(.settings, trigger: .user, now: 0)
        throttle.dismissed(.settings, now: 0)
        XCTAssertEqual(throttle.request(.settings, trigger: .user, now: 1000), .open(throttled: 0, sessionViews: 1))

        // Even for a source that is throttled for its automatic trigger:
        // "See Premium" next to a throttled limit opens at once.
        _ = throttle.request(.locking, trigger: .limit, now: 0)
        throttle.dismissed(.locking, now: 0)
        XCTAssertEqual(throttle.request(.locking, trigger: .limit, now: 1000), .heldBack)
        XCTAssertEqual(throttle.request(.locking, trigger: .user, now: 2000), .open(throttled: 1, sessionViews: 3))
    }

    func testASessionStartsFresh() {
        let first = TasksPaywallThrottle()
        _ = first.request(.daily, trigger: .limit, now: 0)
        first.dismissed(.daily, now: 0)
        XCTAssertEqual(first.request(.daily, trigger: .limit, now: 1000), .heldBack)
        XCTAssertEqual(TasksPaywallThrottle().request(.daily, trigger: .limit, now: 1000), .open(throttled: 0, sessionViews: 0))
    }
}

/// The screen's dates and percentage, as the web layer writes them (src/lib/i18n.ts, CalendarStrip.tsx).
final class TasksFormatTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC")!
    private let us = Locale(identifier: "en_US")

    func testTheHeadersDatesAsTheWebWritesThem() {
        XCTAssertEqual(TasksFormat.headerDate("2026-12-06", locale: us, timeZone: utc), "Dec 6")
        XCTAssertEqual(TasksFormat.overdueDate("2026-12-06", locale: us, timeZone: utc), "Sun, Dec 6")
        XCTAssertEqual(TasksFormat.fullDate("2026-12-06", locale: us, timeZone: utc), "Sunday, December 6")
        XCTAssertEqual(TasksFormat.monthLabel(of: "2026-12-06", today: "2026-12-06", locale: us, timeZone: utc), "December")
        // Another year than today's is named.
        XCTAssertEqual(TasksFormat.monthLabel(of: "2027-01-02", today: "2026-12-06", locale: us, timeZone: utc), "January 2027")

        // A text that is not a day is shown as it is, never as another day.
        XCTAssertEqual(TasksFormat.headerDate("soon", locale: us, timeZone: utc), "soon")
        XCTAssertEqual(TasksFormat.overdueDate("soon", locale: us, timeZone: utc), "soon")
    }

    func testThePercentageFollowsTheLocale() {
        XCTAssertEqual(TasksFormat.percent(0, locale: us), "0%")
        XCTAssertEqual(TasksFormat.percent(33, locale: us), "33%")
        XCTAssertEqual(TasksFormat.percent(50, locale: us), "50%")
        XCTAssertEqual(TasksFormat.percent(100, locale: us), "100%")
        // Where the locale puts the sign first (Intl in Turkish: "%50").
        XCTAssertEqual(TasksFormat.percent(50, locale: Locale(identifier: "tr_TR")).filter(\.isNumber), "50")
        XCTAssertTrue(TasksFormat.percent(50, locale: Locale(identifier: "tr_TR")).contains("%"))
        XCTAssertTrue(TasksFormat.percent(50, locale: Locale(identifier: "fr_FR")).contains("50"))
    }

    func testTheStripCoversTheWeekBeforeAndTwoWeeksAfter() {
        let days = TasksFormat.stripDays(today: "2026-12-06", locale: us, timeZone: utc)
        XCTAssertEqual(days.count, 22)
        XCTAssertEqual(days.first?.date, "2026-11-29")
        XCTAssertEqual(days[7].date, "2026-12-06")
        XCTAssertEqual(days[7].weekday, "Sun")
        XCTAssertEqual(days[7].dayNumber, 6)
        XCTAssertEqual(days.last?.date, "2026-12-20")
        XCTAssertTrue(TasksFormat.stripDays(today: "soon").isEmpty)
    }

    func testDayKeysMoveByCalendarDaysAcrossAClockChange() {
        let newYork = TimeZone(identifier: "America/New_York")!
        // The clocks change in New York on 8 March 2026.
        XCTAssertEqual(TasksFormat.day("2026-03-07", offsetBy: 1, timeZone: newYork), "2026-03-08")
        XCTAssertEqual(TasksFormat.day("2026-03-08", offsetBy: 1, timeZone: newYork), "2026-03-09")
        XCTAssertEqual(TasksFormat.day("2026-12-31", offsetBy: 1, timeZone: utc), "2027-01-01")
        XCTAssertEqual(TasksFormat.day("2026-12-06", offsetBy: -7, timeZone: utc), "2026-11-29")
        // Not a local day, or not a date at all.
        XCTAssertNil(TasksFormat.date(ofLocalDay: "soon"))
        XCTAssertNil(TasksFormat.day("7 March", offsetBy: 1))
        XCTAssertNil(TasksFormat.day("soon", offsetBy: 1))
    }

    func testTheWeekdayAndTheMinutesReadLikeJavaScript() {
        // A Sunday, 13:30 UTC (6 December 2026, 00:00 UTC, is 1_796_515_200).
        let date = Date(timeIntervalSince1970: 1_796_515_200 + 13 * 3600 + 30 * 60)
        XCTAssertEqual(TasksFormat.weekday(date, timeZone: utc), 0)
        XCTAssertEqual(TasksFormat.minutesOfDay(date, timeZone: utc), 810)
        XCTAssertEqual(TasksFormat.localDay(date, timeZone: utc), "2026-12-06")
        // Fourteen hours ahead, it is already the next day (src/lib/date.ts).
        XCTAssertEqual(TasksFormat.localDay(date, timeZone: TimeZone(identifier: "Pacific/Kiritimati")!), "2026-12-07")
        XCTAssertTrue(TasksFormat.isLocalDate("2026-02-30"))
        XCTAssertFalse(TasksFormat.isLocalDate("2026-2-3"))
    }
}

/// Stands in for the paywall cover: records what was asked and ends it as the test decides.
@MainActor
private final class FakeTasksPaywall: TasksPaywall {
    struct Request: Equatable {
        let trigger: TasksPaywallThrottle.Trigger
        let throttled: Int
        let sessionViews: Int
        let withoutLockingLabel: String?
    }

    var requests: [Request] = []
    private var completions: [@MainActor (TasksModel.PaywallOutcome?) -> Void] = []

    func presentLimitPaywall(trigger: TasksPaywallThrottle.Trigger, throttled: Int, sessionViews: Int, withoutLockingLabel: String?, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void) {
        requests.append(Request(trigger: trigger, throttled: throttled, sessionViews: sessionViews, withoutLockingLabel: withoutLockingLabel))
        completions.append(completion)
    }

    /// Ends the oldest cover the test left open with `outcome`.
    func finish(with outcome: TasksModel.PaywallOutcome?) {
        guard !completions.isEmpty else { return }
        completions.removeFirst()(outcome)
    }
}

@MainActor
private final class RecordingTasksShell: TasksShell {
    var blocker = 0
    var stats = 0

    func openBlockerTab() { blocker += 1 }
    func openStats() { stats += 1 }
}

@MainActor
private final class RecordingTasksHaptics: TasksHaptics {
    var ticks = 0
    var deletes = 0

    func tick() { ticks += 1 }
    func delete() { deletes += 1 }
}

/// `TasksModel`: the native Tasks tab's decisions over a real `PersistedStore`, the way `TasksView.tsx` and `useStore.ts` make them. Every write goes through `TaskRules.apply(_:to:)`; the events are the web's, once each.
@MainActor
final class TasksModelTests: XCTestCase {
    private let suiteName = "test.tasklock.tasks-model"
    private let identitySuite = "test.tasklock.tasks-model.identity"
    /// The test's "today": the clock's day, 6 December 2026 at noon, wherever the simulator runs.
    private var today: String { TasksFormat.localDay(clock.now) }
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var sink: RecordingTelemetrySink!
    private var telemetry: Telemetry!
    private var clock: ManualClock!
    private var paywall: FakeTasksPaywall!
    private var shell: RecordingTasksShell!
    private var haptics: RecordingTasksHaptics!
    private var premium = false
    private var setup = TasksModel.SetupStatus(approved: true, selectionCount: 3)
    /// The ids `newId` hands out, in order; "new" when empty.
    private var ids: [String] = []

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suiteName)
        UserDefaults(suiteName: identitySuite)?.removePersistentDomain(forName: identitySuite)
        defaults.removePersistentDomain(forName: suiteName)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        sink = RecordingTelemetrySink()
        let transport = FakeCaptureTransport()
        // No provider key: only the recording sink is sent to.
        telemetry = Telemetry(store: store, identityDefaults: UserDefaults(suiteName: identitySuite), makeTransport: { transport })
        telemetry.attach(sink)
        _ = telemetry.configure(Telemetry.Config(aptabaseKey: "", isDebug: false, appVersion: "1.1.0", postHogKey: "", context: .nothingKnown))
        telemetry.processLaunched(inForeground: false)
        sink.events = []
        clock = ManualClock()
        // Noon on the test's day, in the simulator's own time zone.
        clock.now = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date(timeIntervalSince1970: 1_796_558_400)) ?? Date()
        paywall = FakeTasksPaywall()
        shell = RecordingTasksShell()
        haptics = RecordingTasksHaptics()
        premium = false
        setup = TasksModel.SetupStatus(approved: true, selectionCount: 3)
        ids = []
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        UserDefaults(suiteName: identitySuite)?.removePersistentDomain(forName: identitySuite)
        super.tearDown()
    }

    // MARK: Helpers

    private func task(_ id: String, _ title: String = "Task", date: String, locking: Bool = false, done: Bool = false, priority: Priority = .medium, extra: [String: JSONValue] = [:]) -> ToDo {
        ToDo(id: id, title: title, completed: done, date: date, priority: priority, isLocking: locking, unknownFields: extra)
    }

    /// The web layer's text, as it stored it before native wrote. A model made before this hears it as a change.
    private func seed(_ tasks: [ToDo]) throws {
        try store.setText(StoredJSON.encode(tasks), forKey: "tl_tasks", origin: .web)
    }

    private func makeModel() -> TasksModel {
        let store = self.store!
        let telemetry = self.telemetry!
        let paywall = self.paywall!
        let shell = self.shell!
        let haptics = self.haptics!
        let clock = self.clock!
        return TasksModel(
            store: store, telemetry: telemetry, paywall: paywall, shell: shell, haptics: haptics,
            isPremium: { self.premium },
            setupStatus: { self.setup },
            withoutLockingLabel: { $0 ? "Save without locking" : "Add without locking" },
            newId: { self.ids.isEmpty ? "new" : self.ids.removeFirst() },
            now: { clock.now }
        )
    }

    private var events: [String] { sink.events.map(\.event) }

    /// An event's own properties, without the cohort, plan and context every event carries.
    private func own(_ event: (event: String, props: [String: TelemetryProp])?) -> [String: TelemetryProp]? {
        event?.props.filter { ["isLocking", "source", "type", "is_locking", "locking_changed", "user_set"].contains($0.key) }
    }

    private func storedTasks() throws -> [ToDo] {
        try XCTUnwrap(store.list(ToDo.self, for: .tasks)?.items)
    }

    // MARK: The list

    func testTheListHasThreeGroupsEachInStoredOrder() throws {
        try seed([
            task("a1", "Errands", date: today),
            task("b2", "Write", date: today, locking: true),
            task("z", "Read", date: today, done: true),
            task("b1", "Call", date: today, locking: true),
            task("other", date: "2026-12-05"),
        ])
        let model = makeModel()

        // Open locking to-dos, the other open ones, then the done ones; each as stored.
        XCTAssertEqual(model.groups.openLocking.map(\.id), ["b2", "b1"])
        XCTAssertEqual(model.groups.openOther.map(\.id), ["a1"])
        XCTAssertEqual(model.groups.completed.map(\.id), ["z"])
        XCTAssertEqual(model.tasks(in: .openLocking).map(\.id), ["b2", "b1"])
        XCTAssertEqual(model.tasks(in: .openOther).map(\.id), ["a1"])
        XCTAssertEqual(model.completedCount, 1)
        XCTAssertEqual(model.percentDone, 25)
        XCTAssertFalse(model.showsEmptyState)

        // Another day shows only its own to-dos.
        model.selectDate("2026-12-05")
        XCTAssertEqual(model.groups.openOther.map(\.id), ["other"])
        XCTAssertEqual(model.percentDone, 0)
        model.selectDate("2026-12-07")
        XCTAssertTrue(model.showsEmptyState)
        // A text that is not a day changes nothing.
        model.selectDate("yesterday")
        XCTAssertEqual(model.selectedDate, "2026-12-07")
    }

    // MARK: Overdue

    func testOverdueIsForTodayOnlyOldestFirstAndHasBothWaysOut() throws {
        try seed([
            task("late", date: "2026-12-03"),
            task("older", date: "2026-12-01"),
            task("wasDone", date: "2026-12-02", done: true),
            task("today", date: today),
        ])
        let model = makeModel()
        XCTAssertEqual(model.overdue.map(\.id), ["older", "late"])
        XCTAssertTrue(model.showsOverdue)
        XCTAssertTrue(model.canMoveAllOverdue)
        XCTAssertFalse(model.showsEmptyState)

        model.selectDate("2026-12-05")
        XCTAssertFalse(model.showsOverdue, "the section is today's only")
        model.selectDate(today)

        // "Today" on one row.
        model.moveToToday(model.overdue[1])
        XCTAssertEqual(model.overdue.map(\.id), ["older"])
        XCTAssertEqual(model.tasks.first { $0.id == "late" }?.date, today)
        XCTAssertEqual(model.tasks.first { $0.id == "wasDone" }?.date, "2026-12-02", "a done to-do is neither overdue nor moved")
        XCTAssertEqual(events, [], "moving sends nothing")

        // "Move all to today".
        model.moveAllOverdueToToday()
        XCTAssertTrue(model.overdue.isEmpty)
        XCTAssertFalse(model.showsOverdue)
        XCTAssertEqual(Set(model.tasks.filter { $0.date == today }.map(\.id)), ["today", "older", "late"])
        XCTAssertEqual(events, [])
    }

    // MARK: Done and undone

    func testDoneAndUndoneAgainSendTheirEventsOnce() throws {
        try seed([task("a", "Write", date: today, locking: true), task("b", "Read", date: today)])
        let model = makeModel()

        model.toggle(model.tasks[0])
        XCTAssertEqual(events, ["completeTask"])
        XCTAssertEqual(own(sink.events.first), ["isLocking": .string("true")])
        XCTAssertEqual(model.groups.completed.map(\.id), ["a"])
        XCTAssertEqual(haptics.ticks, 1)

        model.toggle(model.tasks[0])
        XCTAssertEqual(events, ["completeTask", "item_unchecked"])
        XCTAssertEqual(own(sink.events.last), ["type": .string("task"), "is_locking": .bool(true)])
        XCTAssertEqual(model.groups.openLocking.map(\.id), ["a"])
        XCTAssertEqual(haptics.ticks, 2)

        // A to-do that does not lock.
        model.toggle(model.tasks[1])
        XCTAssertEqual(sink.events.last?.event, "completeTask")
        XCTAssertEqual(own(sink.events.last), ["isLocking": .string("false")])
    }

    // MARK: The editor

    func testAnEditKeepsTheStoredPriorityAndTheFieldsItDoesNotTouch() throws {
        try seed([task("a", "Send the invoice", date: today, locking: true, priority: .high, extra: ["note": .string("kept")])])
        let model = makeModel()

        model.startEditing(model.tasks[0])
        XCTAssertEqual(model.editor?.title, "Send the invoice")
        XCTAssertTrue(model.editor?.isLocking == true)
        XCTAssertEqual(model.editor?.editingId, "a")
        model.setEditorTitle("  Paid  ")
        model.toggleEditorLocking()
        XCTAssertTrue(model.canSubmit)
        model.submitEditor()

        XCTAssertNil(model.editor)
        XCTAssertEqual(try storedTasks(), [ToDo(id: "a", title: "Paid", completed: false, date: today, priority: .high, isLocking: false, unknownFields: ["note": .string("kept")])])
        XCTAssertEqual(events, ["item_edited"])
        XCTAssertEqual(own(sink.events.first), ["type": .string("task"), "is_locking": .bool(false), "locking_changed": .bool(true)])
    }

    func testABlankTitleSavesNothing() throws {
        try seed([])
        let model = makeModel()
        model.startAdding()
        XCTAssertFalse(model.canSubmit)
        model.setEditorTitle("   ")
        model.submitEditor()
        XCTAssertTrue(model.tasks.isEmpty)
        XCTAssertEqual(events, [])

        // The editor replaces the row it edits, and Cancel closes it.
        try seed([task("a", date: today)])
        model.startEditing(model.tasks[0])
        XCTAssertTrue(model.isEditing(model.tasks[0]))
        XCTAssertFalse(model.showsEmptyState)
        model.cancelEditing()
        XCTAssertNil(model.editor)
        XCTAssertFalse(model.isEditing(model.tasks[0]))
    }

    func testAnAddedToDoIsTheFormsOwnForTheSelectedDayWithAGivenId() throws {
        try seed([])
        ids = ["n1"]
        let model = makeModel()
        model.startAdding()
        model.setEditorTitle("  Write  ")
        model.submitEditor()
        XCTAssertEqual(try storedTasks(), [ToDo(id: "n1", title: "Write", completed: false, date: today, priority: .medium, isLocking: false)])
        XCTAssertEqual(events, ["addTask"])
        XCTAssertEqual(own(sink.events.first), ["isLocking": .string("false"), "source": .string("form")])
    }

    // MARK: Strict Mode

    func testStrictModeRefusesADeleteAndAnUnmark() throws {
        try store.setText("true", forKey: "tl_strict", origin: .web)
        try seed([
            task("lock", "Deep work", date: today, locking: true),
            task("done", "Sent", date: today, locking: true, done: true),
            task("old", "Last week", date: "2026-11-30", locking: true),
        ])
        let model = makeModel()
        XCTAssertTrue(model.strict.isActive)
        XCTAssertTrue(model.deleteIsStrictBlocked(model.tasks[0]))

        // The delete of an open locking to-do is refused, and nothing happens.
        model.requestDelete(model.tasks[0])
        XCTAssertEqual(model.alert, .strictBlocksDelete)
        XCTAssertNil(model.deleteConfirmation)
        XCTAssertEqual(model.tasks.count, 3)
        XCTAssertEqual(haptics.deletes, 0)
        XCTAssertEqual(events, [])

        // A past day does not gate: its row's delete never asks and is never refused.
        model.dismissAlert()
        model.deleteOverdue(model.overdue[0])
        XCTAssertEqual(model.overdue.isEmpty, true)
        XCTAssertEqual(model.tasks.map(\.id).sorted(), ["done", "lock"])
        XCTAssertEqual(haptics.deletes, 1)
        XCTAssertEqual(events, ["item_deleted"])

        // The flag cannot be taken off while Strict Mode is active.
        model.startEditing(model.tasks[0])
        model.toggleEditorLocking()
        XCTAssertEqual(model.alert, .strictBlocksRemovingLocking)
        XCTAssertTrue(model.editor?.isLocking == true)
        model.cancelEditing()

        // A done locking to-do does not gate: it is deleted without asking.
        model.dismissAlert()
        model.requestDelete(model.tasks.first { $0.id == "done" }!)
        XCTAssertEqual(model.tasks.map(\.id), ["lock"])
        XCTAssertEqual(events.count, 2)

        // Strict off: an open locking to-do asks first, and is deleted on yes.
        try store.setText("false", forKey: "tl_strict", origin: .web)
        XCTAssertFalse(model.strict.isActive)
        model.requestDelete(model.tasks[0])
        XCTAssertEqual(model.deleteConfirmation?.id, "lock")
        XCTAssertEqual(model.tasks.count, 1, "nothing is deleted before the answer")
        model.cancelDelete()
        XCTAssertEqual(model.tasks.count, 1)
        model.requestDelete(model.tasks[0])
        model.confirmDelete()
        XCTAssertTrue(model.tasks.isEmpty)
        XCTAssertEqual(events.count, 3)
        XCTAssertEqual(own(sink.events.last), ["type": .string("task"), "is_locking": .bool(true)])
    }

    // MARK: The free limit

    func testTheFreeLimitForAFreeUser() throws {
        try seed([task("one", date: today, locking: true), task("plain", date: today)])
        let model = makeModel()

        // A second locking to-do is over the limit: the paywall opens, nothing is stored, and the editor keeps the text.
        model.startAdding()
        model.setEditorTitle("Second")
        model.toggleEditorLocking()
        XCTAssertTrue(model.atLockingLimit)
        model.submitEditor()
        XCTAssertEqual(paywall.requests.map(\.trigger), [.limit])
        XCTAssertEqual(paywall.requests.first?.throttled, 0)
        XCTAssertEqual(paywall.requests.first?.sessionViews, 0)
        XCTAssertEqual(paywall.requests.first?.withoutLockingLabel, "Add without locking")
        XCTAssertEqual(model.tasks.count, 2)
        XCTAssertEqual(model.editor?.title, "Second")
        XCTAssertFalse(model.editor?.limitNotice ?? true)
        XCTAssertEqual(events, [])

        // Closed without buying: nothing is saved, and the throttle holds the paywall back from here on.
        var dismissed = 0
        model.onPaywallDismissed = { dismissed += 1 }
        paywall.finish(with: .dismissed(.close))
        XCTAssertEqual(dismissed, 1)
        XCTAssertEqual(model.tasks.count, 2)
        XCTAssertEqual(model.editor?.title, "Second")
        model.submitEditor()
        XCTAssertEqual(paywall.requests.count, 1, "held back by the throttle")
        XCTAssertTrue(model.editor?.limitNotice ?? false)
        XCTAssertEqual(model.withoutLockingText, "Add without locking")

        // The inline note's way out saves the same to-do, as typed, without locking.
        model.saveWithoutLocking()
        XCTAssertNil(model.editor)
        let added = model.tasks.first { $0.title == "Second" }
        XCTAssertEqual(added?.isLocking, false)
        XCTAssertEqual(added?.date, today)
        XCTAssertEqual(added?.priority, .medium)
        XCTAssertEqual(events, ["addTask"])
        XCTAssertEqual(own(sink.events.first), ["isLocking": .string("false"), "source": .string("form")])

        // A non-locking to-do is never over the limit.
        model.startAdding()
        model.setEditorTitle("Plain")
        XCTAssertFalse(model.atLockingLimit)
        model.cancelEditing()
    }

    func testSeePremiumIsNeverHeldBackAndTheCoversWayOutSavesWithoutLocking() throws {
        try seed([task("one", date: today, locking: true)])
        let model = makeModel()
        model.startAdding()
        model.setEditorTitle("Third")
        model.toggleEditorLocking()
        model.submitEditor()
        paywall.finish(with: .dismissed(.close))
        model.submitEditor()
        XCTAssertEqual(paywall.requests.count, 1)
        XCTAssertTrue(model.editor?.limitNotice ?? false)

        // "See Premium" is a deliberate tap.
        model.seePremium()
        XCTAssertEqual(paywall.requests.count, 2)
        XCTAssertEqual(paywall.requests.last?.trigger, .user)
        XCTAssertEqual(paywall.requests.last?.throttled, 1, "held back once since the last view")

        // The cover's own way out.
        paywall.finish(with: .dismissed(.withoutLocking))
        XCTAssertEqual(model.tasks.first { $0.title == "Third" }?.isLocking, false)
        XCTAssertNil(model.editor)
        XCTAssertEqual(events, ["addTask"])
    }

    func testACoverThatNeverAppearedIsNotAClose() throws {
        try seed([task("one", date: today, locking: true)])
        let model = makeModel()
        model.startAdding()
        model.setEditorTitle("Second")
        model.toggleEditorLocking()
        model.submitEditor()
        paywall.finish(with: nil)
        // Nothing recorded in the throttle: the next ask opens again.
        model.submitEditor()
        XCTAssertEqual(paywall.requests.count, 2)
        XCTAssertEqual(paywall.requests.last?.trigger, .limit)
        XCTAssertEqual(model.editor?.title, "Second")
        XCTAssertEqual(model.tasks.count, 1)
    }

    func testTheLimitIsJudgedForTheSelectedDayAndForAnEditByCanMakeTaskLocking() throws {
        try seed([task("one", date: today, locking: true), task("plain", date: today), task("tomorrow", date: "2026-12-07")])
        let model = makeModel()

        // Changing a plain to-do into a locking one is over the limit with one open locking today.
        model.startEditing(model.tasks[1])
        model.toggleEditorLocking()
        XCTAssertTrue(model.atLockingLimit)
        XCTAssertEqual(model.withoutLockingText, "Save without locking")
        model.submitEditor()
        XCTAssertEqual(paywall.requests.last?.withoutLockingLabel, "Save without locking")
        XCTAssertEqual(model.editor?.isEditing, true)
        paywall.finish(with: .dismissed(.close))
        model.cancelEditing()

        // Keeping the locking to-do it already is, is fine.
        model.startEditing(model.tasks[0])
        XCTAssertTrue(model.editor?.isLocking == true)
        XCTAssertFalse(model.atLockingLimit)
        model.cancelEditing()

        // The limit is per day, and judged for the selected day (the web's `store.selectedDate`).
        model.selectDate("2026-12-07")
        model.startAdding()
        model.setEditorTitle("Then")
        model.toggleEditorLocking()
        XCTAssertFalse(model.atLockingLimit)
        model.submitEditor()
        XCTAssertEqual(paywall.requests.count, 1)
        XCTAssertEqual(model.tasks.first { $0.title == "Then" }?.date, "2026-12-07")
        XCTAssertEqual(model.tasks.first { $0.title == "Then" }?.isLocking, true)
    }

    func testAPremiumUserIsNeverOverTheLimit() throws {
        premium = true
        try seed([task("one", date: today, locking: true), task("two", date: today, locking: true)])
        let model = makeModel()
        model.startAdding()
        model.setEditorTitle("Third")
        model.toggleEditorLocking()
        XCTAssertFalse(model.atLockingLimit)
        model.submitEditor()
        XCTAssertEqual(paywall.requests.count, 0)
        XCTAssertEqual(model.tasks.filter(\.isLocking).count, 3)
        // The install's first locking to-do was created here: once per install.
        XCTAssertEqual(events, ["addTask", "first_block_created"])
        XCTAssertEqual(own(sink.events.last), ["type": .string("task"), "source": .string("form"), "user_set": .bool(true)])
        XCTAssertEqual(store.value(FirstLockingMarker.self, for: .firstLocking)?.userSet, true)
    }

    // MARK: Undo

    func testUndoBringsTheDeletedToDoBackAsItWasAndAToastIsForTheLatestDelete() throws {
        try seed([task("a", "Write", date: today, extra: ["note": .string("kept")]), task("b", "Read", date: today)])
        let model = makeModel()

        model.requestDelete(model.tasks[0])
        XCTAssertEqual(model.pendingUndo?.id, "a")
        XCTAssertEqual(events, ["item_deleted"])
        XCTAssertEqual(model.tasks.map(\.id), ["b"])

        model.undoDelete()
        XCTAssertEqual(model.tasks.map(\.id), ["b", "a"], "at the end of the list, as `undo_delete` puts it")
        XCTAssertEqual(model.tasks[1].unknownFields["note"], .string("kept"))
        XCTAssertEqual(events, ["item_deleted", "item_delete_undone"])
        XCTAssertNil(model.pendingUndo)
        // Nothing left to undo: no second event.
        model.undoDelete()
        XCTAssertEqual(events.count, 2)

        // A second delete replaces the toast: only the latest delete can be undone.
        model.requestDelete(model.tasks[0])
        model.requestDelete(model.tasks[0])
        XCTAssertEqual(model.pendingUndo?.id, "a")
        XCTAssertEqual(model.tasks.isEmpty, true)
        model.undoDelete()
        XCTAssertEqual(model.tasks.map(\.id), ["a"])
        XCTAssertEqual(events.last, "item_delete_undone")

        // Dismissed, or its time ran out: the delete stands.
        model.requestDelete(model.tasks[0])
        XCTAssertNotNil(model.pendingUndo)
        model.dismissUndo()
        XCTAssertNil(model.pendingUndo)
        XCTAssertTrue(model.tasks.isEmpty)
        XCTAssertEqual(haptics.deletes, 4)
    }

    func testAnUndoOfAToDoThatIsAlreadyBackSendsNothing() throws {
        try seed([task("a", date: today)])
        let model = makeModel()
        model.requestDelete(model.tasks[0])
        XCTAssertNotNil(model.pendingUndo)
        // Another layer brought it back in the meantime.
        _ = try TaskRules.apply(.undoDelete(model.pendingUndo!), to: store)
        XCTAssertEqual(model.tasks.map(\.id), ["a"])
        sink.events = []

        model.undoDelete()
        XCTAssertEqual(model.tasks.map(\.id), ["a"])
        XCTAssertNil(model.pendingUndo)
        XCTAssertEqual(events, [])
    }

    // MARK: The day

    func testTheSelectedDayFollowsMidnightWhenItWasToday() throws {
        let calendar = Calendar.current
        let evening = try XCTUnwrap(calendar.date(bySettingHour: 23, minute: 50, second: 0, of: Date(timeIntervalSince1970: 1_796_558_400)))
        clock.now = evening
        let startDay = TasksFormat.localDay(evening)
        try seed([task("a", date: startDay)])
        let model = makeModel()
        XCTAssertEqual(model.today, startDay)
        XCTAssertTrue(model.isTodaySelected)

        // Twenty minutes pass: a new day, and the list follows it.
        clock.now = evening.addingTimeInterval(20 * 60)
        let nextDay = try XCTUnwrap(TasksFormat.day(startDay, offsetBy: 1))
        model.checkTheTime()
        XCTAssertEqual(model.today, nextDay)
        XCTAssertEqual(model.selectedDate, nextDay, "the user was on today")
        XCTAssertEqual(model.overdue.map(\.id), ["a"], "yesterday's open to-do is overdue now")
        XCTAssertTrue(model.showsOverdue)

        // A user who had picked another day stays there.
        model.selectDate("2026-12-01")
        clock.now = clock.now.addingTimeInterval(24 * 60 * 60)
        model.checkTheTime()
        XCTAssertEqual(model.selectedDate, "2026-12-01")
        XCTAssertEqual(model.today, TasksFormat.day(nextDay, offsetBy: 1))
    }

    func testTheClockCanBeStartedAgainAndStopped() throws {
        try seed([])
        let model = makeModel()
        model.startClock()
        model.startClock()
        model.stopClock()
        // Nothing to see but no crash: the job is the model's to release.
        XCTAssertEqual(model.today, TasksFormat.localDay(clock.now))
    }

    // MARK: The setup nudge

    func testTheSetupNudgeShowsWhileSetupIsUnfinishedAndHidesForOneVisit() throws {
        setup = TasksModel.SetupStatus(approved: false, selectionCount: 0)
        let model = makeModel()
        XCTAssertTrue(model.showSetupNudge)
        XCTAssertEqual(model.setupNudgeText, .allowAccess)

        // Access approved, nothing chosen: still unfinished, with the other line.
        setup = TasksModel.SetupStatus(approved: true, selectionCount: 0)
        model.refreshSetupStatus()
        XCTAssertTrue(model.showSetupNudge)
        XCTAssertEqual(model.setupNudgeText, .chooseApps)

        // Dismissed for this visit only: back on the next visit while setup is still unfinished.
        model.dismissSetupNudge()
        XCTAssertFalse(model.showSetupNudge)
        model.visitBegan()
        XCTAssertTrue(model.showSetupNudge)

        // Finished: never shown.
        setup = TasksModel.SetupStatus(approved: true, selectionCount: 2)
        model.visitBegan()
        XCTAssertFalse(model.showSetupNudge)
        XCTAssertFalse(model.setupIncomplete)

        model.openBlockerTab()
        XCTAssertEqual(shell.blocker, 1)
        model.openStats()
        XCTAssertEqual(shell.stats, 1)
    }

    // MARK: The store is the source of truth

    func testARestoreOrClearDataShowsAtOnceAndNothingIsWrittenBack() throws {
        try seed([task("a", date: today)])
        let model = makeModel()
        var changes: [PersistedStore.Change] = []
        let observation = store.observe { changes.append($0) }
        defer { observation.cancel() }

        // A backup restore: the web layer writes the key, then reloads its page.
        try store.setText("true", forKey: "tl_strict", origin: .web)
        let restored = [task("r1", "Restored", date: today, locking: true), task("r2", date: "2026-12-08")]
        try store.setText(StoredJSON.encode(restored), forKey: "tl_tasks", origin: .web)

        XCTAssertEqual(model.tasks, restored, "shown at once, without a relaunch")
        XCTAssertTrue(model.strictEnabled)
        XCTAssertTrue(model.strict.isActive)
        XCTAssertEqual(model.tasks(in: .openLocking).map(\.id), ["r1"])
        XCTAssertEqual(changes.filter { $0.origin == .native }, [], "the model wrote nothing back")

        // Clear data: every key goes, and the screen is empty.
        _ = store.reset(origin: .web)
        XCTAssertTrue(model.tasks.isEmpty)
        XCTAssertFalse(model.strictEnabled)
        XCTAssertFalse(model.strict.isActive)
        XCTAssertTrue(model.showsEmptyState)
        XCTAssertEqual(changes.filter { $0.origin == .native }.count, 0)
        XCTAssertEqual(try store.text(forKey: "tl_tasks"), nil)
    }

    /// A write from another thread, as a restore's arrives on the bridge queue: the change is shown after the hop to the main actor.
    func testAChangeFromAnotherThreadShowsToo() async throws {
        try seed([task("a", date: today)])
        let model = makeModel()
        let store = self.store!
        let text = try StoredJSON.encode([task("b", date: today)])

        await Task.detached { try? store.setText(text, forKey: "tl_tasks", origin: .web) }.value
        for _ in 0..<50 where model.tasks.map(\.id) != ["b"] {
            await Task.yield()
        }

        XCTAssertEqual(model.tasks.map(\.id), ["b"])
    }

    func testAWriteTheStoreRefusesKeepsTheEditorOpenAndSaysSo() throws {
        // One element this build cannot read, and one that is not a to-do at all.
        let text = "[{\"id\":\"a\",\"title\":\"Task a\",\"completed\":false,\"date\":\"2026-12-06\",\"priority\":\"high\",\"isLocking\":false,\"note\":1}, {\"id\":\"x\"}]"
        try store.setText(text, forKey: "tl_tasks", origin: .web)
        let model = makeModel()
        XCTAssertFalse(model.listIsReadable)
        XCTAssertEqual(model.tasks.count, 1, "the elements that can be read still show")

        model.startAdding()
        model.setEditorTitle("Keep me")
        model.submitEditor()
        XCTAssertEqual(model.alert, .couldNotSave)
        XCTAssertEqual(model.editor?.title, "Keep me", "the text as typed is not lost")
        XCTAssertEqual(try store.text(forKey: "tl_tasks"), text, "nothing was written over")
        XCTAssertEqual(events, [])

        model.requestDelete(model.tasks[0])
        XCTAssertEqual(model.alert, .couldNotSave)
        XCTAssertEqual(model.tasks.count, 1)

        // Text that is not a list at all is refused the same way.
        try store.setText("{\"oops\":1}", forKey: "tl_tasks", origin: .web)
        XCTAssertFalse(model.listIsReadable)
        XCTAssertTrue(model.tasks.isEmpty)
    }

    // MARK: Reorder

    func testAReorderMovesWithinTheRowsOwnGroupAndTicksOnce() throws {
        try seed([
            task("lockA", date: today, locking: true), task("lockB", date: today, locking: true),
            task("otherC", date: today), task("otherD", date: today),
            task("done", date: today, done: true),
        ])
        let model = makeModel()

        // The other open group: its two rows swap; the locking rows above do not move.
        model.reorder(in: .openOther, from: 0, to: 1)
        XCTAssertEqual(try storedTasks().map(\.id), ["lockA", "lockB", "otherD", "otherC", "done"])
        XCTAssertEqual(haptics.ticks, 1)

        // The locking group.
        model.reorder(in: .openLocking, from: 1, to: 0)
        XCTAssertEqual(try storedTasks().map(\.id), ["lockB", "lockA", "otherD", "otherC", "done"])
        XCTAssertEqual(haptics.ticks, 2)

        // A drop where the drag began, or outside the group: nothing moves and nothing ticks.
        model.reorder(in: .openLocking, from: 0, to: 0)
        model.reorder(in: .openLocking, from: 0, to: 5)
        model.reorder(in: .openLocking, from: -1, to: 0)
        XCTAssertEqual(try storedTasks().map(\.id), ["lockB", "lockA", "otherD", "otherC", "done"])
        XCTAssertEqual(haptics.ticks, 2)
        XCTAssertEqual(events, [], "a reorder sends nothing")

        // VoiceOver's actions move a row one place within its group.
        model.move(model.tasks[2], up: false)
        XCTAssertEqual(try storedTasks().map(\.id), ["lockB", "lockA", "otherC", "otherD", "done"])
        model.move(model.tasks[3], up: true)
        XCTAssertEqual(try storedTasks().map(\.id), ["lockB", "lockA", "otherD", "otherC", "done"])
        model.move(model.tasks[1], up: true)
        XCTAssertEqual(try storedTasks().map(\.id), ["lockA", "lockB", "otherD", "otherC", "done"])
        XCTAssertEqual(haptics.ticks, 5)
        // The top of the list is the top of its group.
        model.move(model.tasks[0], up: true)
        XCTAssertEqual(haptics.ticks, 5)
    }

    // MARK: The celebration

    func testTheCelebrationFollowsTheLastLockingItem() throws {
        try seed([task("a", date: today, locking: true)])
        let model = makeModel()
        XCTAssertFalse(model.celebrating)

        model.toggle(model.tasks[0])
        XCTAssertTrue(model.celebrating)

        // Unchecked right after: gone at once.
        model.toggle(model.tasks[0])
        XCTAssertFalse(model.celebrating)

        // All done with nothing locking today is no unlock.
        try seed([task("done", date: today, done: true)])
        XCTAssertFalse(model.celebrating)

        // A launch never celebrates, not even with every locking to-do done (App.tsx starts from the stored state).
        try seed([task("done", date: today, locking: true, done: true)])
        XCTAssertFalse(makeModel().celebrating)

        // A locking daily counts too: done on the web's Dailies tab, it is the last item, and the rule sees it.
        let weekday = TasksFormat.weekday(clock.now)
        try seed([])
        try store.setText("[{\"id\":\"r\",\"title\":\"Routine\",\"emoji\":\"x\",\"targetDays\":[\(weekday)],\"isLocking\":true,\"completedDates\":[]}]", forKey: "tl_dailies", origin: .web)
        let withRoutine = makeModel()
        XCTAssertFalse(withRoutine.allLockingDone)
        try store.setText("[{\"id\":\"r\",\"title\":\"Routine\",\"emoji\":\"x\",\"targetDays\":[\(weekday)],\"isLocking\":true,\"completedDates\":[\"\(model.today)\"]}]", forKey: "tl_dailies", origin: .web)
        XCTAssertTrue(withRoutine.celebrating)
    }
}
