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
