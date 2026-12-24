// The one writer of `tl_tasks` as the web layer reaches it (P3-01b): the action the `Tasks`
// plugin decodes, `TaskRules.apply(_:to:)` over a real `PersistedStore` (the first native
// write of user data), and `Telemetry.track(_:)` on what it returns. They lived at the end
// of TaskRulesTests.swift until the registration commit of that task.

import Foundation
import XCTest
import TaskLockKit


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

// MARK: - The writers of the Dailies and Habits tabs' keys (P3-02)

/// The native writers of `tl_dailies`, `tl_habits`, `tl_emergency_pass`,
/// `tl_freezes_used` and `tl_freeze_month` (P3-02), as the one of `tl_tasks`
/// above: each changes its key inside the store's lock, keeps what it did not
/// touch, never replaces what it could not read, and is heard by the web
/// layer as a native change. In this file rather than one of its own: a new
/// test file needs the project file, which P3-02's phase B leaves alone.
final class ItemWriterTests: XCTestCase {
    private let suiteName = "test.tasklock.item-writer"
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

    private func stored(_ key: StoredKey) throws -> String? { try store.text(forKey: key.rawKey) }

    /// Puts a Preferences dump where the Capacitor plugin put it.
    private func install(_ name: String) throws -> [String: String] {
        let dump = try XCTUnwrap(JSONSerialization.jsonObject(with: try SharedFixture.data(named: name)) as? [String: String])
        for (key, text) in dump { defaults.set(text, forKey: "CapacitorStorage." + key) }
        return dump
    }

    private func others(except keys: [StoredKey]) -> NSDictionary {
        let excluded = Set(keys.map { "CapacitorStorage." + $0.rawKey })
        return defaults.dictionaryRepresentation().filter { $0.key.hasPrefix("CapacitorStorage.") && !excluded.contains($0.key) } as NSDictionary
    }

    /// The 1.0 release's own install (preferences-1.0.json): a daily edit and a habit check-off go through the store, keep every field and value they did not touch, and leave every other key as it was. The formats have not changed since, so nothing is migrated.
    func testDailyAndHabitWritesOnA10InstallKeepEverythingTheyDidNotChange() throws {
        let old = try install("preferences-1.0.json")
        let untouched = others(except: [.dailies, .habits])

        let fields = ItemRules.DailyFields(title: "Floss", emoji: "🪥", targetDays: [0, 1, 2, 3, 4, 5, 6], time: "21:30", isLocking: true)
        let daily = try ItemRules.apply(.edit(id: "d1", fields: fields), to: store)
        XCTAssertEqual(daily.events.map(\.event.name), ["item_edited"])
        let expectedDailies = try XCTUnwrap(old["tl_dailies"]).replacingOccurrences(of: "\"Brush teeth\"", with: "\"Floss\"")
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(try XCTUnwrap(stored(.dailies)), expectedDailies))

        let habit = try ItemRules.apply(.toggle(id: "h1", date: "2026-11-20"), to: store)
        XCTAssertEqual(habit.events.map(\.event.name), ["checkoffHabit"])
        let expectedHabits = try XCTUnwrap(old["tl_habits"]).replacingOccurrences(of: "[\"2026-11-19\"]", with: "[\"2026-11-19\",\"2026-11-20\"]")
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(try XCTUnwrap(stored(.habits)), expectedHabits))

        XCTAssertEqual(others(except: [.dailies, .habits]), untouched)
    }

    /// The key fixtures (ios/App/TaskLockKit/Tests/Fixtures), with the fields this build does not know: a change keeps them.
    func testAWriteKeepsTheFieldsThisBuildDoesNotKnow() throws {
        for (key, isDaily) in [(StoredKey.dailies, true), (.habits, false)] {
            let text = try TaskLockFixture.text(key.rawValue)
            try store.setText(text, forKey: key.rawKey, origin: .web)
            let readBefore = isDaily
                ? try XCTUnwrap(store.list(Daily.self, for: .dailies)).items.map(\.id)
                : try XCTUnwrap(store.list(Habit.self, for: .habits)).items.map(\.id)
            let id = try XCTUnwrap(readBefore.first)
            if isDaily {
                try ItemRules.apply(ItemRules.DailyAction.applyFreeze(id: id, date: "2026-01-01"), to: store)
            } else {
                try ItemRules.apply(ItemRules.HabitAction.applyFreeze(id: id, date: "2026-01-01"), to: store)
            }
            // Everything the web layer stored is still there, member for member, beside the new frozen day.
            let before = try XCTUnwrap(JSONValue.parse(text))
            let after = try XCTUnwrap(JSONValue.parse(try stored(key)))
            guard case let .array(beforeItems) = before, case let .array(afterItems) = after else { return XCTFail("\(key) is not a list") }
            XCTAssertEqual(beforeItems.count, afterItems.count, key.rawValue)
            for (b, a) in zip(beforeItems, afterItems) {
                guard case let .object(bm) = b, case let .object(am) = a else { return XCTFail("\(key): not an object") }
                for (name, value) in bm where name != "frozenDates" {
                    XCTAssertEqual(am[name], value, "\(key).\(name)")
                }
            }
        }
    }

    func testEveryFixtureActionAppliedThroughTheStoreMatchesTheReference() throws {
        struct Fixture: Decodable {
            let dailies: [Daily]
            let habits: [Habit]
            let dailyActions: [ItemRulesTests.DailyCase]
            let habitActions: [ItemRulesTests.HabitCase]
        }
        let fixture = try JSONDecoder().decode(Fixture.self, from: try SharedFixture.data(named: "item-rules.json"))
        for c in fixture.dailyActions {
            try store.setText(StoredJSON.encode(fixture.dailies), forKey: StoredKey.dailies.rawKey, origin: .web)
            let result = try ItemRules.apply(c.action, to: store)
            XCTAssertEqual(result.items, c.expect.items, "\(c.name): result")
            XCTAssertTrue(try TaskKitAssertions.meanTheSameJSON(XCTUnwrap(stored(.dailies)), StoredJSON.encode(c.expect.items)), "\(c.name): stored")
        }
        for c in fixture.habitActions {
            try store.setText(StoredJSON.encode(fixture.habits), forKey: StoredKey.habits.rawKey, origin: .web)
            let result = try ItemRules.apply(c.action, to: store)
            XCTAssertEqual(result.items, c.expect.items, "\(c.name): result")
            XCTAssertTrue(try TaskKitAssertions.meanTheSameJSON(XCTUnwrap(stored(.habits)), StoredJSON.encode(c.expect.items)), "\(c.name): stored")
        }
    }

    func testTheChangeIsOneStepAndTheWebLayerHearsItAsANativeChange() throws {
        var changes: [PersistedStore.Change] = []
        let observation = store.observe { changes.append($0) }
        defer { observation.cancel() }

        let fields = ItemRules.DailyFields(title: "Read", emoji: "📖", targetDays: [1], isLocking: false)
        try ItemRules.apply(.add(id: "n", fields: fields, source: "form", userSet: true), to: store)
        try ItemRules.apply(.add(id: "h", fields: ItemRules.HabitFields(title: "Run", emoji: "🏃", color: "#000", targetDays: [1])), to: store)
        try ItemRules.startEmergencyPass(in: store, today: "2026-12-07", now: 1000, strictEnabled: false)

        XCTAssertEqual(changes.map(\.key), ["tl_dailies", "tl_habits", "tl_emergency_pass"])
        XCTAssertEqual(changes.map(\.origin), [.native, .native, .native])
        // Stored in this build's spelling: keys in alphabetical order.
        XCTAssertEqual(try stored(.dailies), "[{\"completedDates\":[],\"emoji\":\"📖\",\"id\":\"n\",\"isLocking\":false,\"targetDays\":[1],\"title\":\"Read\"}]")
        XCTAssertEqual(try stored(.emergencyPass), "{\"date\":\"2026-12-07\",\"expiresAt\":901000}")
    }

    /// What could not be fully read is never replaced: the stored text stays byte for byte, nothing is heard, and the caller gets the error.
    func testWhatThisBuildCannotFullyReadIsRefusedAndLeftAsItWas() throws {
        var changes = 0
        let observation = store.observe { _ in changes += 1 }
        defer { observation.cancel() }
        for text in ["[{\"id\":\"a1\",\"x\":1}]", "{not json", "{\"oops\":1}", "null"] {
            try store.setText(text, forKey: StoredKey.dailies.rawKey, origin: .web)
            try store.setText(text, forKey: StoredKey.habits.rawKey, origin: .web)
            changes = 0
            XCTAssertThrowsError(try ItemRules.apply(.toggle(id: "a1", today: "2026-12-07"), to: store), text)
            XCTAssertThrowsError(try ItemRules.apply(.toggle(id: "a1", date: "2026-12-07"), to: store) as ItemRules.Result<Habit>, text)
            XCTAssertEqual(try stored(.dailies), text)
            XCTAssertEqual(try stored(.habits), text)
            XCTAssertEqual(changes, 0, text)
        }
        for (key, text) in [(StoredKey.freezesUsed, "\"two\""), (.freezeMonth, "12")] {
            try store.setText(text, forKey: key.rawKey, origin: .web)
        }
        changes = 0
        XCTAssertThrowsError(try ItemRules.noteFreezesUsed(1, in: store))
        XCTAssertThrowsError(try ItemRules.resetFreezesIfNewMonth(in: store, today: "2026-12-07"))
        XCTAssertEqual(try stored(.freezesUsed), "\"two\"")
        XCTAssertEqual(try stored(.freezeMonth), "12")
        XCTAssertEqual(changes, 0)
    }

    /// An emergency pass record that does not read as a pass is app state with nothing of the user's in it: the new pass replaces it, once (review 6211499273). Refusing would let the web layer lift the shields with nothing recorded, again and again.
    func testAnUnreadablePassRecordIsReplacedByTheNewPassOnce() throws {
        for text in ["{\"date\":1}", "{not json", "[1]"] {
            try store.setText(text, forKey: StoredKey.emergencyPass.rawKey, origin: .web)
            let first = try ItemRules.startEmergencyPass(in: store, today: "2026-12-07", now: 1_000, strictEnabled: false)
            XCTAssertEqual(first.events.map(\.event.name), ["emergency_pass_used"], text)
            XCTAssertEqual(first.pass, TaskLockKit.EmergencyPass(date: "2026-12-07", expiresAt: 901_000), text)
            XCTAssertEqual(store.value(TaskLockKit.EmergencyPass.self, for: .emergencyPass), TaskLockKit.EmergencyPass(date: "2026-12-07", expiresAt: 901_000), text)
            let again = try ItemRules.startEmergencyPass(in: store, today: "2026-12-07", now: 5_000, strictEnabled: false)
            XCTAssertEqual(again.events, [], text)
        }
    }

    /// The emergency pass of the 1.0 install was used on an earlier day: a new one starts; a second one the same day changes nothing and sends nothing, and keeps a field this build does not know.
    func testTheEmergencyPassIsOncePerDay() throws {
        _ = try install("preferences-1.0.json")
        let first = try ItemRules.startEmergencyPass(in: store, today: "2026-12-07", now: 2_000, strictEnabled: true)
        XCTAssertEqual(first.events.map(\.event.name), ["emergency_pass_used"])
        XCTAssertEqual(first.events.first?.props, ["strict_mode": .bool(true)])
        XCTAssertEqual(first.pass?.date, "2026-12-07")
        XCTAssertEqual(first.pass?.expiresAt, 902_000)

        try store.setText("{\"date\":\"2026-12-07\",\"expiresAt\":902000,\"note\":\"kept\"}", forKey: StoredKey.emergencyPass.rawKey, origin: .web)
        let again = try ItemRules.startEmergencyPass(in: store, today: "2026-12-07", now: 9_000, strictEnabled: true)
        XCTAssertEqual(again.events, [])
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(try XCTUnwrap(stored(.emergencyPass)), "{\"date\":\"2026-12-07\",\"expiresAt\":902000,\"note\":\"kept\"}"))
    }

    /// Premium's three passes a day: one at a time, the count stored from the second on, none after the third; the old record (no `uses`) counts as the day's first.
    func testPremiumPassesAreCountedOneAtATime() throws {
        defaults.removePersistentDomain(forName: suiteName)
        try store.setText("{\"date\":\"2026-12-07\",\"expiresAt\":902000}", forKey: StoredKey.emergencyPass.rawKey, origin: .web)
        // Still running: the second waits.
        XCTAssertEqual(try ItemRules.startEmergencyPass(in: store, today: "2026-12-07", now: 900_000, strictEnabled: false, perDay: 3).events, [])
        let second = try ItemRules.startEmergencyPass(in: store, today: "2026-12-07", now: 1_000_000, strictEnabled: false, perDay: 3)
        XCTAssertEqual(second.events.map(\.event.name), ["emergency_pass_used"])
        XCTAssertEqual(second.pass?.uses, 2)
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(try XCTUnwrap(stored(.emergencyPass)), "{\"date\":\"2026-12-07\",\"expiresAt\":1900000,\"uses\":2}"))
        let third = try ItemRules.startEmergencyPass(in: store, today: "2026-12-07", now: 2_000_000, strictEnabled: false, perDay: 3)
        XCTAssertEqual(third.pass?.uses, 3)
        XCTAssertEqual(try ItemRules.startEmergencyPass(in: store, today: "2026-12-07", now: 3_000_000, strictEnabled: false, perDay: 3).events, [])
        // The free plan's one a day, with three already used: nothing.
        XCTAssertEqual(try ItemRules.startEmergencyPass(in: store, today: "2026-12-07", now: 3_000_000, strictEnabled: false).events, [])
        // A new day starts at one again, and its first pass stores no count.
        let next = try ItemRules.startEmergencyPass(in: store, today: "2026-12-08", now: 90_000_000, strictEnabled: false, perDay: 3)
        XCTAssertNil(next.pass?.uses)
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(try XCTUnwrap(stored(.emergencyPass)), "{\"date\":\"2026-12-08\",\"expiresAt\":90900000}"))
    }

    /// The 1.0 install's ledger is for November: in December it is reset, the count first, then the month; a second run changes nothing.
    func testANewMonthResetsTheLedgerOnceAndAnAbsentMonthIsTheCurrentOne() throws {
        _ = try install("preferences-1.0.json")
        XCTAssertTrue(try ItemRules.resetFreezesIfNewMonth(in: store, today: "2026-12-07"))
        XCTAssertEqual(try stored(.freezesUsed), "0")
        XCTAssertEqual(try stored(.freezeMonth), "\"2026-12\"")
        XCTAssertFalse(try ItemRules.resetFreezesIfNewMonth(in: store, today: "2026-12-31"))
        XCTAssertEqual(try ItemRules.noteFreezesUsed(2, in: store), 2)
        XCTAssertEqual(try stored(.freezesUsed), "2")

        // No month stored (every install since #69): it is the current one, and it is written now, the count left alone.
        defaults.removePersistentDomain(forName: suiteName)
        XCTAssertFalse(try ItemRules.resetFreezesIfNewMonth(in: store, today: "2026-12-07"))
        XCTAssertEqual(try stored(.freezeMonth), "\"2026-12\"")
        XCTAssertNil(try stored(.freezesUsed))
        XCTAssertEqual(try ItemRules.noteFreezesUsed(1, in: store), 1)
    }

    /// Review 6211499273: a missing month, a freeze used, and the next month resets the count.
    func testAMissingMonthAFreezeUsedAndTheNextMonthResets() throws {
        defaults.removePersistentDomain(forName: suiteName)
        try store.setText("1", forKey: StoredKey.freezesUsed.rawKey, origin: .web)
        XCTAssertFalse(try ItemRules.resetFreezesIfNewMonth(in: store, today: "2026-12-20"))
        XCTAssertEqual(try stored(.freezesUsed), "1", "the count is this month's, left alone")
        XCTAssertEqual(try ItemRules.noteFreezesUsed(1, in: store), 2)
        XCTAssertTrue(try ItemRules.resetFreezesIfNewMonth(in: store, today: "2027-01-02"))
        XCTAssertEqual(try stored(.freezesUsed), "0")
        XCTAssertEqual(try stored(.freezeMonth), "\"2027-01\"")
    }

    func testTheBridgeDecodesEachKindAndRefusesTheRest() throws {
        XCTAssertEqual(try ItemsBridge.request(kind: "daily", action: Data(#"{"type":"toggle","id":"a","today":"2026-12-07"}"#.utf8)), .daily(.toggle(id: "a", today: "2026-12-07")))
        XCTAssertEqual(try ItemsBridge.request(kind: "habit", action: Data(#"{"type":"delete","id":"h"}"#.utf8)), .habit(.delete(id: "h")))
        XCTAssertEqual(try ItemsBridge.request(kind: "emergency_pass", action: nil), .emergencyPass)
        XCTAssertThrowsError(try ItemsBridge.request(kind: nil, action: nil))
        XCTAssertThrowsError(try ItemsBridge.request(kind: "task", action: Data(#"{"type":"toggle","id":"a"}"#.utf8)))
        XCTAssertThrowsError(try ItemsBridge.request(kind: "daily", action: nil))
        XCTAssertThrowsError(try ItemsBridge.request(kind: "daily", action: Data(#"{"type":"toggle","id":"a"}"#.utf8)))
    }
}

/// `Telemetry.track(_:)` on a daily or habit action's result, and the bridge's whole path: what `useStore`'s actions send on the web side, once each.
@MainActor
final class ItemTelemetryTests: XCTestCase {
    private let storeSuite = "test.tasklock.item-telemetry.store"
    private let identitySuite = "test.tasklock.item-telemetry.identity"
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

    private func own(_ index: Int) -> [String: TelemetryProp] {
        sink.events[index].props.filter { ["isLocking", "source", "type", "is_locking", "locking_changed", "user_set", "strict_mode"].contains($0.key) }
    }

    func testALockingDailySendsItsEventAndTheFirstLockingOnce() throws {
        let fields = ItemRules.DailyFields(title: "Read", emoji: "📖", targetDays: [1], time: "08:30", isLocking: true)
        try ItemsBridge.carryOut(.daily(.add(id: "n", fields: fields, source: "builder", userSet: false)), store: store, telemetry: telemetry)
        XCTAssertEqual(sink.events.map(\.event), ["addDaily", "first_block_created"])
        XCTAssertEqual(own(0), ["isLocking": .string("true"), "source": .string("builder")])
        XCTAssertEqual(own(1), ["type": .string("daily"), "source": .string("builder"), "user_set": .bool(false)])
        XCTAssertEqual(store.value(FirstLockingMarker.self, for: .firstLocking)?.userSet, false)

        try ItemsBridge.carryOut(.daily(.add(id: "m", fields: fields, source: "form", userSet: true)), store: store, telemetry: telemetry)
        XCTAssertEqual(sink.events.map(\.event), ["addDaily", "first_block_created", "addDaily"])
    }

    func testTheBridgeSendsEachKindsEventsOnceAndNothingForANoOp() throws {
        try ItemsBridge.carryOut(.habit(.add(id: "h", fields: ItemRules.HabitFields(title: "Run", emoji: "🏃", color: "#000", targetDays: [1]))), store: store, telemetry: telemetry)
        try ItemsBridge.carryOut(.habit(.toggle(id: "h", date: "2026-12-07")), store: store, telemetry: telemetry)
        try ItemsBridge.carryOut(.habit(.toggle(id: "missing", date: "2026-12-07")), store: store, telemetry: telemetry)
        try store.setText("true", forKey: StoredKey.strict.rawKey, origin: .web)
        let noon = Date(timeIntervalSince1970: 1_796_558_400)
        try ItemsBridge.carryOut(.emergencyPass, store: store, telemetry: telemetry, now: noon, timeZone: TimeZone(identifier: "UTC")!)
        try ItemsBridge.carryOut(.emergencyPass, store: store, telemetry: telemetry, now: noon, timeZone: TimeZone(identifier: "UTC")!)
        XCTAssertEqual(sink.events.map(\.event), ["addHabit", "checkoffHabit", "emergency_pass_used"])
        XCTAssertEqual(own(2), ["strict_mode": .bool(true)])
        XCTAssertEqual(store.value(EmergencyPass.self, for: .emergencyPass)?.date, "2026-12-06")
    }
}

/// The Dailies side's drivers (P3-02): the automatic freezes, the widget drain and the routine builder, each through the one writer of its keys, with the web layer's events.
@MainActor
final class ItemDriversTests: XCTestCase {
    private let storeSuite = "test.tasklock.item-drivers.store"
    private let identitySuite = "test.tasklock.item-drivers.identity"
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

    private var events: [String] { sink.events.map(\.event) }

    /// The 1.0 install's ledger is November's: in December it is reset, and the daily missed yesterday after a kept day is rescued with the month's one free freeze. A second run the same day changes nothing.
    func testTheFreezeDriverResetsTheMonthRescuesYesterdayAndRunsOnce() throws {
        let dump = try XCTUnwrap(JSONSerialization.jsonObject(with: try SharedFixture.data(named: "preferences-1.0.json")) as? [String: String])
        for (key, text) in dump { defaults.set(text, forKey: "CapacitorStorage." + key) }
        try store.setText(##"[{"id":"d1","title":"Read","emoji":"📖","targetDays":[0,1,2,3,4,5,6],"isLocking":false,"completedDates":["2026-12-05"]}]"##, forKey: StoredKey.dailies.rawKey, origin: .web)

        let first = FreezeDriver.run(store: store, telemetry: telemetry, today: "2026-12-07", isPremium: false)
        XCTAssertTrue(first.monthReset)
        XCTAssertEqual(first.applied.map(\.id), ["d1"])
        XCTAssertEqual(first.applied.first?.date, "2026-12-06")
        XCTAssertEqual(first.freezesLeft, 0)
        XCTAssertTrue(first.announces)
        XCTAssertEqual(try store.text(forKey: StoredKey.freezesUsed.rawKey), "1")
        XCTAssertEqual(try store.text(forKey: StoredKey.freezeMonth.rawKey), "\"2026-12\"")
        XCTAssertEqual(store.list(Daily.self, for: .dailies)?.items.first?.frozenDates, ["2026-12-06"])
        XCTAssertEqual(events, ["applyFreeze"])
        XCTAssertEqual(sink.events.first?.props["type"], .string("daily"))

        let again = FreezeDriver.run(store: store, telemetry: telemetry, today: "2026-12-07", isPremium: true)
        XCTAssertEqual(again.applied, [])
        XCTAssertFalse(again.monthReset)
        XCTAssertEqual(again.freezesLeft, 2)
        XCTAssertEqual(events, ["applyFreeze"])

        let note = StreakSavedText.note(count: 1, freezesLeft: 0)
        XCTAssertFalse(note.title.isEmpty)
        XCTAssertFalse(note.body.isEmpty)
    }

    /// Review 6211499273: a fresh install (no ledger at all) uses its free freeze in December, and January's run resets the count and rescues again.
    func testAFreshInstallGetsItsFreezeBackTheNextMonth() throws {
        try store.setText(##"[{"id":"d1","title":"Read","emoji":"📖","targetDays":[0,1,2,3,4,5,6],"isLocking":false,"completedDates":["2026-12-05"]}]"##, forKey: StoredKey.dailies.rawKey, origin: .web)
        let december = FreezeDriver.run(store: store, telemetry: telemetry, today: "2026-12-07", isPremium: false)
        XCTAssertEqual(december.applied.map(\.date), ["2026-12-06"])
        XCTAssertEqual(try store.text(forKey: StoredKey.freezeMonth.rawKey), "\"2026-12\"")
        XCTAssertEqual(try store.text(forKey: StoredKey.freezesUsed.rawKey), "1")

        try store.setText(##"[{"id":"d1","title":"Read","emoji":"📖","targetDays":[0,1,2,3,4,5,6],"isLocking":false,"completedDates":["2027-01-05"]}]"##, forKey: StoredKey.dailies.rawKey, origin: .web)
        let january = FreezeDriver.run(store: store, telemetry: telemetry, today: "2027-01-07", isPremium: false)
        XCTAssertTrue(january.monthReset)
        XCTAssertEqual(january.applied.map(\.date), ["2027-01-06"])
        XCTAssertEqual(try store.text(forKey: StoredKey.freezesUsed.rawKey), "1")
        XCTAssertEqual(try store.text(forKey: StoredKey.freezeMonth.rawKey), "\"2027-01\"")
    }

    /// P3-19: the habits are no longer shown, so no freeze is spent on one, and their stored list stays exactly as it was (no data loss).
    func testTheFreezeDriverLeavesStoredHabitsAlone() throws {
        let habits = ##"[{"id":"h1","title":"Read","emoji":"📖","completedDates":["2026-12-05"],"color":"#FF6B35","targetDays":[0,1,2,3,4,5,6]}]"##
        try store.setText(habits, forKey: StoredKey.habits.rawKey, origin: .web)
        let outcome = FreezeDriver.run(store: store, telemetry: telemetry, today: "2026-12-07", isPremium: true)
        XCTAssertEqual(outcome.applied, [])
        XCTAssertEqual(try store.text(forKey: StoredKey.habits.rawKey), habits)
        XCTAssertEqual(store.list(Habit.self, for: .habits)?.items.map(\.id), ["h1"])
        XCTAssertEqual(events, [])
    }

    /// Review 6211499273: a freeze count that does not read plans no freeze at all, so none is applied without being counted, at any foreground.
    func testAnUnreadableFreezeCountPlansNoFreeze() throws {
        try store.setText("\"2026-12\"", forKey: StoredKey.freezeMonth.rawKey, origin: .web)
        try store.setText("\"two\"", forKey: StoredKey.freezesUsed.rawKey, origin: .web)
        let dailies = ##"[{"id":"d1","title":"Read","emoji":"📖","targetDays":[0,1,2,3,4,5,6],"isLocking":false,"completedDates":["2026-12-05"]}]"##
        try store.setText(dailies, forKey: StoredKey.dailies.rawKey, origin: .web)
        for _ in 0..<2 {
            let outcome = FreezeDriver.run(store: store, telemetry: telemetry, today: "2026-12-07", isPremium: true)
            XCTAssertEqual(outcome.applied, [])
            XCTAssertFalse(outcome.announces)
        }
        XCTAssertEqual(try store.text(forKey: StoredKey.dailies.rawKey), dailies)
        XCTAssertEqual(try store.text(forKey: StoredKey.freezesUsed.rawKey), "\"two\"")
        XCTAssertEqual(events, [])
    }

    /// The freeze driver's own `app_error` (review 6265802443, finding 1): a daily list holding an element this build cannot read refuses the freeze, so nothing is applied or counted, the list stays as stored, and the refusal goes out once a session as `kind: store`, `name: list_not_fully_readable`, with no key.
    func testARefusedFreezeIsReportedOnceAndAppliesAndCountsNothing() throws {
        let dailies = ##"[{"id":"d1","title":"Read","emoji":"📖","targetDays":[0,1,2,3,4,5,6],"isLocking":false,"completedDates":["2026-12-05"]},{"id":"x1","x":1}]"##
        try store.setText(dailies, forKey: StoredKey.dailies.rawKey, origin: .web)
        for _ in 0..<2 {
            let outcome = FreezeDriver.run(store: store, telemetry: telemetry, today: "2026-12-07", isPremium: false)
            XCTAssertEqual(outcome.applied, [])
            XCTAssertFalse(outcome.announces)
            XCTAssertEqual(outcome.freezesLeft, 1)
        }
        XCTAssertEqual(try store.text(forKey: StoredKey.dailies.rawKey), dailies)
        XCTAssertNil(try store.text(forKey: StoredKey.freezesUsed.rawKey))
        XCTAssertEqual(events, ["app_error"])
        XCTAssertEqual(sink.events.first?.props["kind"], .string("store"))
        XCTAssertEqual(sink.events.first?.props["name"], .string("list_not_fully_readable"))
        XCTAssertNil(sink.events.first?.props["key"])
        XCTAssertNotNil(telemetry.lastErrorAtMs)
    }

    /// The widget drain's own `app_error`, for both its cases (review 6265802443, finding 1): a to-do list and a daily list this build cannot read refuse the tap's completion. The tap is still reported (`widget_mark_done`) and still lands on its tab; nothing is completed, and the refusal goes out once a session, with no key.
    func testARefusedWidgetCompletionIsReportedOnceAndCompletesNothing() throws {
        let utc = TimeZone(identifier: "UTC")!
        let now = Date(timeIntervalSince1970: 1_796_558_400) // 2026-12-06, a Sunday, noon UTC
        let ms = now.timeIntervalSince1970 * 1000
        let tasks = #"[{"id":"t","title":"Task t","completed":false,"date":"2026-12-06","priority":"medium","isLocking":true},{"id":"x","x":1}]"#
        let dailies = #"[{"id":"d","title":"Daily d","emoji":"x","targetDays":[0],"isLocking":true,"completedDates":[]},{"id":"y","x":1}]"#
        try store.setText(tasks, forKey: StoredKey.tasks.rawKey, origin: .web)
        try store.setText(dailies, forKey: StoredKey.dailies.rawKey, origin: .web)

        let task = WidgetDrain.apply([.init(itemId: "t", at: ms)], store: store, telemetry: telemetry, now: now, timeZone: utc)
        XCTAssertEqual(task, .init(landingTab: "tasks", scanDailyId: nil))
        XCTAssertEqual(events, ["widget_mark_done", "app_error"])
        XCTAssertEqual(sink.events.last?.props["kind"], .string("store"))
        XCTAssertEqual(sink.events.last?.props["name"], .string("list_not_fully_readable"))
        XCTAssertNil(sink.events.last?.props["key"])

        let daily = WidgetDrain.apply([.init(itemId: "d", at: ms)], store: store, telemetry: telemetry, now: now, timeZone: utc)
        XCTAssertEqual(daily, .init(landingTab: "dailies", scanDailyId: nil))
        // The daily's refusal is the same kind and name: said once a session, so only the tap is new.
        XCTAssertEqual(events, ["widget_mark_done", "app_error", "widget_mark_done"])
        XCTAssertEqual(try store.text(forKey: StoredKey.tasks.rawKey), tasks)
        XCTAssertEqual(try store.text(forKey: StoredKey.dailies.rawKey), dailies)
    }

    func testTheWidgetDrainCompletesOncePerItemAndSaysWhereToLand() throws {
        let utc = TimeZone(identifier: "UTC")!
        let now = Date(timeIntervalSince1970: 1_796_558_400) // 2026-12-06, a Sunday, noon UTC
        let ms = now.timeIntervalSince1970 * 1000
        try store.setText(#"[{"id":"t","title":"Task t","completed":false,"date":"2026-12-06","priority":"medium","isLocking":true}]"#, forKey: StoredKey.tasks.rawKey, origin: .web)
        try store.setText(#"[{"id":"d","title":"Daily d","emoji":"x","targetDays":[0],"isLocking":true,"completedDates":[]},{"id":"s","title":"Daily s","emoji":"x","targetDays":[0],"isLocking":true,"completedDates":[],"barcode":"42"}]"#, forKey: StoredKey.dailies.rawKey, origin: .web)

        let outcome = WidgetDrain.apply([
            .init(itemId: "t", at: ms - 1000), .init(itemId: "t", at: ms - 500), .init(itemId: "d", at: ms), .init(itemId: "gone", at: ms),
        ], store: store, telemetry: telemetry, now: now, timeZone: utc)
        XCTAssertEqual(outcome, .init(landingTab: "dailies", scanDailyId: nil))
        XCTAssertEqual(events, ["widget_mark_done", "completeTask", "widget_mark_done", "checkoffDaily", "widget_mark_done"])
        XCTAssertEqual(store.list(ToDo.self, for: .tasks)?.items.first?.completed, true)
        XCTAssertEqual(store.list(Daily.self, for: .dailies)?.items.first?.completedDates, ["2026-12-06"])

        sink.events = []
        let scan = WidgetDrain.apply([.init(itemId: "s", at: ms), .init(itemId: "d", at: ms)], store: store, telemetry: telemetry, now: now, timeZone: utc)
        XCTAssertEqual(scan, .init(landingTab: "dailies", scanDailyId: "s"))
        // The barcode daily is never checked off by a tap; the one already done is dropped.
        XCTAssertEqual(events, ["widget_mark_done", "widget_mark_done"])
        XCTAssertEqual(sink.events.map { $0.props["outcome"] }, [.string("open_scanner"), .string("dropped_already_done")])
        XCTAssertEqual(WidgetDrain.apply([], store: store, telemetry: telemetry, now: now, timeZone: utc), .init(landingTab: nil, scanDailyId: nil))
    }

    func testTheRoutineBuilderAddsThePlanWithTheFreeLimitAndItsEvents() throws {
        var ids = ["b1", "b2"]
        let model = StarterModel(questions: StarterText.questions, store: store, telemetry: telemetry, isPremium: { false }, newId: { ids.removeFirst() })
        XCTAssertEqual(model.selected, [0])
        model.toggle(1)
        model.setTime("06:45", at: 1)
        model.setTime("", at: 1)
        XCTAssertEqual(model.times[1], "06:45")
        XCTAssertEqual(model.cappedRows, [1])
        XCTAssertTrue(model.add())

        XCTAssertEqual(events, ["starter_setup_completed", "addDaily", "first_block_created", "addDaily"])
        XCTAssertEqual(sink.events[0].props["dailies"], .number(2))
        XCTAssertEqual(sink.events[0].props["locking"], .number(1))
        XCTAssertEqual(sink.events[0].props["locking_capped"], .number(1))
        XCTAssertEqual(sink.events[0].props["user_set"], .bool(true))
        XCTAssertEqual(sink.events[1].props["source"], .string("builder"))
        // The preselected row, unchanged, is a default; the first locking item is recorded as such.
        XCTAssertEqual(sink.events[2].props["user_set"], .bool(false))
        let stored = try XCTUnwrap(store.list(Daily.self, for: .dailies)?.items)
        XCTAssertEqual(stored.map(\.id), ["b1", "b2"])
        XCTAssertEqual(stored.map(\.isLocking), [true, false])
        XCTAssertEqual(stored[1].time, "06:45")

        sink.events = []
        model.skip()
        XCTAssertEqual(events, ["starter_setup_skipped"])
    }

    /// Review 6215581983, note 3: a store that refuses the write (a list this build cannot read) makes "Add" false with `failed` set, so the builder's cover stays up; nothing is stored, and `tl_starter_done` is not the builder's to write then (`FirstRunCompletion.finishStarter` runs from its `onDone`, which is not called).
    func testARefusedAddIsFalseAndFailedAndStoresNothing() throws {
        try store.setText("{not a list", forKey: StoredKey.dailies.rawKey, origin: .web)
        let model = StarterModel(questions: StarterText.questions, store: store, telemetry: telemetry, isPremium: { false }, newId: { "b1" })
        XCTAssertTrue(model.canAdd)
        XCTAssertFalse(model.failed)
        XCTAssertFalse(model.add())
        XCTAssertTrue(model.failed)
        // The event is the web's, sent before the rows as its was; no daily was written over the stored text. The refusal is reported once (`SaveRefusal`): no key, no count.
        XCTAssertEqual(events, ["starter_setup_completed", "app_error"])
        XCTAssertEqual(sink.events.last?.props["kind"], .string("store"))
        XCTAssertEqual(sink.events.last?.props["name"], .string("list_not_fully_readable"))
        XCTAssertNil(sink.events.last?.props["key"])
        XCTAssertEqual(try store.text(forKey: StoredKey.dailies.rawKey), "{not a list")
        XCTAssertNil(try store.text(forKey: StoredKey.starterDone.rawKey))
    }

    func testTheBuilderKnowsDefaultsFromChoices() {
        let questions = StarterText.questions
        XCTAssertFalse(StarterModel.setupIsUserSet(questions, selected: [0], times: questions.map(\.time)))
        XCTAssertTrue(StarterModel.setupIsUserSet(questions, selected: [0, 2], times: questions.map(\.time)))
        var times = questions.map(\.time)
        times[0] = "22:00"
        XCTAssertTrue(StarterModel.setupIsUserSet(questions, selected: [0], times: times))
        XCTAssertFalse(StarterModel.rowIsUserSet(questions[0], time: "21:30"))
        XCTAssertTrue(StarterModel.rowIsUserSet(questions[1], time: "07:30"))
    }

    /// The builder's two haptics go through its model (the final audit's F20): a tick on a toggle, the success buzz once "Add" stored every row, and nothing when the store refused.
    func testTheRoutineBuilderSHapticsGoThroughItsModel() throws {
        let haptics = RecordingStarterHaptics()
        let model = StarterModel(questions: StarterText.questions, store: store, telemetry: telemetry, isPremium: { false }, haptics: haptics)
        model.toggle(1)
        model.toggle(99)
        XCTAssertEqual(haptics.ticks, 1, "An index that is no row toggles nothing")
        XCTAssertTrue(model.add())
        XCTAssertEqual(haptics.successes, 1)

        try store.setText("{not a list", forKey: StoredKey.dailies.rawKey, origin: .web)
        let refused = StarterModel(questions: StarterText.questions, store: store, telemetry: telemetry, isPremium: { false }, haptics: haptics)
        XCTAssertFalse(refused.add())
        XCTAssertEqual(haptics.successes, 1, "A refused Add buzzes nothing")
    }
}

/// The routine builder's haptics, as a record.
@MainActor
private final class RecordingStarterHaptics: TasksHaptics {
    var ticks = 0
    var successes = 0

    func tick() { ticks += 1 }
    func delete() {}
    func success() { successes += 1 }
}

// MARK: - The first run's flags and its end (P3-02b)

/// `FirstRunFlags`, the one native writer of `tl_onboarded`, `tl_starter_done` and `tl_first_unlock_paywall_shown` (P3-02b), as the item writers above: one locked step each, on the format a 1.x install stored, refusing what does not read, heard by the web layer as a native change. `tl_onboarding_paywall_shown` is never written.
final class FirstRunFlagsTests: XCTestCase {
    private let suite = "test.tasklock.first-run-flags"
    private var defaults: UserDefaults!
    private var store: PersistedStore!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func text(_ key: StoredKey) throws -> String? { try store.text(forKey: key.rawKey) }

    func testTheOldFormatFixturesReadAndAreWrittenAsTheWebLayerWritesThem() throws {
        for key in FirstRunFlags.written + [.onboardingPaywallShown] {
            let old = try TaskLockFixture.text(key.rawKey)
            try store.setText(old, forKey: key.rawKey, origin: .web)
            XCTAssertEqual(FirstRunFlags.read(key, in: store), old == "true", key.rawKey)
        }
        for key in FirstRunFlags.written {
            try FirstRunFlags.set(key, in: store)
            XCTAssertEqual(try text(key), "true", key.rawKey)
        }
        // The legacy flag is read, never written.
        XCTAssertThrowsError(try FirstRunFlags.set(.onboardingPaywallShown, in: store))
        XCTAssertEqual(try text(.onboardingPaywallShown), try TaskLockFixture.text(StoredKey.onboardingPaywallShown.rawKey))
    }

    func testFalseAbsentAndNullBecomeTrueAndTheWebLayerHearsANativeChange() throws {
        var heard: [PersistedStore.Change] = []
        let observation = store.observe { heard.append($0) }
        try store.setText("false", forKey: StoredKey.onboarded.rawKey, origin: .web)
        try store.setText("null", forKey: StoredKey.firstUnlockPaywallShown.rawKey, origin: .web)
        heard = []
        for key in FirstRunFlags.written {
            XCTAssertEqual(FirstRunFlags.read(key, in: store), false, key.rawKey)
            try FirstRunFlags.set(key, in: store)
            XCTAssertEqual(FirstRunFlags.read(key, in: store), true, key.rawKey)
        }
        XCTAssertEqual(heard, FirstRunFlags.written.map { PersistedStore.Change(key: $0.rawKey, text: "true", origin: .native) })
        observation.cancel()
    }

    /// App state with nothing of the user's in it (decided for P3-02b, as the emergency pass record in #93): a value that is not a boolean is replaced by the write, once, and the next write takes the normal path.
    func testAValueThatIsNotABooleanIsReplacedOnceByTheWrite() throws {
        var heard: [PersistedStore.Change] = []
        let observation = store.observe { heard.append($0) }
        for (key, stored) in [(StoredKey.onboarded, #""yes""#), (.starterDone, "[true]"), (.firstUnlockPaywallShown, "{bad")] {
            try store.setText(stored, forKey: key.rawKey, origin: .web)
            XCTAssertNil(FirstRunFlags.read(key, in: store), key.rawKey)
            heard = []
            try FirstRunFlags.set(key, in: store)
            XCTAssertEqual(try text(key), "true", key.rawKey)
            XCTAssertEqual(FirstRunFlags.read(key, in: store), true, key.rawKey)
            XCTAssertEqual(heard, [PersistedStore.Change(key: key.rawKey, text: "true", origin: .native)], key.rawKey)
            try FirstRunFlags.set(key, in: store)
            XCTAssertEqual(try text(key), "true", key.rawKey)
        }
        observation.cancel()
    }

    /// The list keys stay impossible to replace, whatever the caller asks.
    func testAListKeyIsNeverReplacedEvenWhenAskedTo() throws {
        try store.setText("{not a list", forKey: StoredKey.dailies.rawKey, origin: .web)
        XCTAssertThrowsError(try store.update([Daily].self, for: .dailies, replacingUnreadable: true) { $0 = [] }) { error in
            XCTAssertEqual(error as? PersistedStore.StoreError, .useUpdateList(.dailies))
        }
        XCTAssertEqual(try text(.dailies), "{not a list")
    }
}

// MARK: - The Blocker keys (P3-04b)

/// The one native writer of `tl_schedules`, `tl_strict`, `tl_screentime_enabled`, `tl_focus` and `tl_focus_telemetry` (`BlockerWriters`, P3-04b), as the writers above: on the format a 1.x install stored, unknown fields kept, an empty `tl_focus` the text `null`, the lists and the session never replaced unreadable, heard by the web layer as native changes.
final class BlockerWriterTests: XCTestCase {
    private let suite = "test.tasklock.blocker-writer"
    private var defaults: UserDefaults!
    private var store: PersistedStore!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func text(_ key: StoredKey) throws -> String? { try store.text(forKey: key.rawKey) }

    private var monday: Date {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        return utc.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 10, minute: 0, second: 0))!
    }

    /// The stored fixtures read, and the stored texts come back as the web layer wrote them.
    func testTheStoredFixturesRead() throws {
        for key in [StoredKey.schedules, .focus, .focusTelemetry, .strict, .screenTimeEnabled] {
            try store.setText(try TaskLockFixture.text(key.rawKey), forKey: key.rawKey, origin: .web)
        }
        XCTAssertEqual(store.list(ScheduledBlock.self, for: .schedules)?.items.map(\.id), ["a6f5b7d9-1e3a-4f8c-0a1d-4b6c7d8e9f0a", "b7a6c8e0-2f4b-4a9d-1b2e-5c7d8e9f0a1b"])
        XCTAssertEqual(store.value(FocusSession.self, for: .focus)?.id, "c8b7d9f1-3a5c-4b0e-8c3f-6d8e9f0a1b2c")
        XCTAssertEqual(store.value(FocusTelemetryMarker.self, for: .focusTelemetry), FocusTelemetryMarker(id: "c8b7d9f1-3a5c-4b0e-8c3f-6d8e9f0a1b2c", ended: false))
        XCTAssertEqual(store.value(Bool.self, for: .strict), true)
        XCTAssertEqual(store.value(Bool.self, for: .screenTimeEnabled), true)
        try TaskKitAssertions.roundTrips(try TaskLockFixture.text(StoredKey.focus.rawKey), as: FocusSession.self)
        try TaskKitAssertions.roundTrips(try TaskLockFixture.text(StoredKey.schedules.rawKey), as: [ScheduledBlock].self)
        try TaskKitAssertions.roundTrips(try TaskLockFixture.text(StoredKey.focusTelemetry.rawKey), as: FocusTelemetryMarker.self)
        XCTAssertEqual(try TaskLockFixture.text(StoredKey.focus.rawValue + ".null"), "null")
    }

    func testAScheduleToggleEditsTheStoredListAndKeepsTheUnknownFields() throws {
        let stored = #"[{"id":"a","label":"Work","startTime":"09:00","endTime":"17:00","days":[1,2],"enabled":true,"note":"kept"},{"id":"b","label":null,"startTime":"23:00","endTime":"06:00","days":[0,6],"enabled":false}]"#
        try store.setText(stored, forKey: StoredKey.schedules.rawValue, origin: .web)
        var heard: [PersistedStore.Change] = []
        let observation = store.observe { heard.append($0) }

        let result = try BlockerRules.apply(.toggle(id: "b"), to: store)
        XCTAssertEqual(result.blocks.map(\.enabled), [true, true])
        XCTAssertEqual(result.blocks[0].unknownFields["note"], .string("kept"))
        XCTAssertNil(result.blocks[1].label)
        XCTAssertEqual(result.event, BlockerRules.Event(event: .scheduledBlockChanged, props: ["action": .string("enabled"), "blocks": .string("2")]))
        let expected = #"[{"id":"a","label":"Work","startTime":"09:00","endTime":"17:00","days":[1,2],"enabled":true,"note":"kept"},{"id":"b","label":null,"startTime":"23:00","endTime":"06:00","days":[0,6],"enabled":true}]"#
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(try XCTUnwrap(text(.schedules)), expected), "the null label and the unknown field come back as stored")
        XCTAssertEqual(heard.count, 1)
        XCTAssertEqual(heard[0].key, StoredKey.schedules.rawValue)
        XCTAssertEqual(heard[0].origin, .native)
        observation.cancel()

        // An unknown id changes nothing and sends nothing.
        let same = try BlockerRules.apply(.delete(id: "zzz"), to: store)
        XCTAssertEqual(same.blocks, result.blocks)
        XCTAssertNil(same.event)
        XCTAssertEqual(try text(.schedules), heard[0].text)

        // An edit replaces the members it names and leaves the rest.
        let edited = try BlockerRules.apply(.edit(id: "a", updates: BlockerRules.ScheduleUpdates(label: "Focus", days: [1, 2, 3])), to: store)
        XCTAssertEqual(edited.blocks[0].label, "Focus")
        XCTAssertEqual(edited.blocks[0].days, [1, 2, 3])
        XCTAssertEqual(edited.blocks[0].unknownFields["note"], .string("kept"))
        XCTAssertEqual(edited.event?.props["action"], .string("edited"))

        // An add appends.
        let added = try BlockerRules.apply(.add(block: ScheduledBlock(id: "c", label: "Night", startTime: "22:00", endTime: "06:00", days: [1], enabled: true)), to: store)
        XCTAssertEqual(added.blocks.map(\.id), ["a", "b", "c"])
        XCTAssertEqual(added.event?.props, ["action": .string("added"), "blocks": .string("3+")])

        let deleted = try BlockerRules.apply(.delete(id: "a"), to: store)
        XCTAssertEqual(deleted.blocks.map(\.id), ["b", "c"])
        XCTAssertEqual(deleted.event?.props, ["action": .string("deleted"), "blocks": .string("2")])
    }

    /// The lists are never replaced unreadable: a block this build cannot read, or text that is not a list.
    func testAScheduleListThatCouldNotBeFullyReadIsNeverReplaced() throws {
        for stored in [#"[{"id":"a","startTime":"09:00"}]"#, "{not a list", #""a string""#] {
            try store.setText(stored, forKey: StoredKey.schedules.rawValue, origin: .web)
            XCTAssertThrowsError(try BlockerRules.apply(.add(block: ScheduledBlock(id: "c", startTime: "09:00", endTime: "17:00", days: [], enabled: true)), to: store), stored)
            XCTAssertEqual(try text(.schedules), stored)
        }
    }

    func testTheFlagsWriteTheWebsTextsAndReportTheirEvents() throws {
        var heard: [PersistedStore.Change] = []
        let observation = store.observe { heard.append($0) }

        // Absent reads as false, the web hook's default: the first "on" is a change.
        XCTAssertEqual(try BlockerRules.setStrict(true, in: store), BlockerRules.Event(event: .strictModeChanged, props: ["enabled": .bool(true)]))
        XCTAssertEqual(try text(.strict), "true")
        XCTAssertNil(try BlockerRules.setStrict(true, in: store), "already on: nothing to report")
        XCTAssertEqual(try text(.strict), "true")
        XCTAssertEqual(try BlockerRules.setStrict(false, in: store), BlockerRules.Event(event: .strictModeChanged, props: ["enabled": .bool(false)]))
        XCTAssertEqual(try text(.strict), "false")

        // The switch reports only a change that says where it came from.
        XCTAssertEqual(try BlockerRules.setEnabled(true, source: "toggle", in: store), BlockerRules.Event(event: .blockingEnabled, props: ["source": .string("toggle")]))
        XCTAssertEqual(try text(.screenTimeEnabled), "true")
        XCTAssertNil(try BlockerRules.setEnabled(false, source: nil, in: store), "written silently")
        XCTAssertEqual(try text(.screenTimeEnabled), "false")
        XCTAssertEqual(try BlockerRules.setEnabled(false, source: "auto", in: store), BlockerRules.Event(event: .blockingDisabled, props: ["source": .string("auto")]), "reported even for the value it already had, as the hook does")

        XCTAssertEqual(heard.map(\.key), [StoredKey.strict, .strict, .strict, .screenTimeEnabled, .screenTimeEnabled, .screenTimeEnabled].map(\.rawValue))
        XCTAssertTrue(heard.allSatisfy { $0.origin == .native })
        observation.cancel()
    }

    /// App state with nothing of the user's in them: a flag that is not a boolean is replaced by the write.
    func testAFlagThatIsNotABooleanIsReplacedByTheWrite() throws {
        try store.setText(#""yes""#, forKey: StoredKey.strict.rawValue, origin: .web)
        try store.setText("{bad", forKey: StoredKey.screenTimeEnabled.rawValue, origin: .web)
        XCTAssertEqual(try BlockerRules.setStrict(true, in: store), BlockerRules.Event(event: .strictModeChanged, props: ["enabled": .bool(true)]))
        XCTAssertEqual(try BlockerRules.setEnabled(false, source: "toggle", in: store), BlockerRules.Event(event: .blockingDisabled, props: ["source": .string("toggle")]))
        XCTAssertEqual(try text(.strict), "true")
        XCTAssertEqual(try text(.screenTimeEnabled), "false")
    }

    func testTheFirstSelectionRuleTurnsTheSwitchOnOnceAndOnlyOnce() throws {
        // The pick's event, then the rule: the switch was off, so it turns on by itself.
        let first = try BlockerRules.appsChosen(count: 3, hadSelection: false, source: "blocker", type: .tasks, in: store)
        XCTAssertEqual(first.map(\.event), [.screenTimeAppsSelected, .blockingEnabled])
        XCTAssertEqual(first[0].props, ["source": .string("blocker"), "type": .string("tasks"), "count": .number(3)])
        XCTAssertEqual(first[1].props, ["source": .string("auto")])
        XCTAssertEqual(try text(.screenTimeEnabled), "true")

        // The switch is on now: a later pick reports itself and writes nothing.
        let again = try BlockerRules.appsChosen(count: 2, hadSelection: true, source: "blocker", type: .tasks, in: store)
        XCTAssertEqual(again.map(\.event), [.screenTimeAppsSelected])

        // The focus selection, and an empty pick, never turn it on.
        try store.setText("false", forKey: StoredKey.screenTimeEnabled.rawValue, origin: .web)
        let focus = try BlockerRules.appsChosen(count: 5, hadSelection: false, source: "focus", type: .focus, in: store)
        XCTAssertEqual(focus.map(\.event), [.screenTimeAppsSelected])
        let dismissed = try BlockerRules.appsChosen(count: 0, hadSelection: false, source: "blocker", type: .tasks, in: store)
        XCTAssertEqual(dismissed.map(\.event), [.screenTimeAppsPickerDismissed])
        XCTAssertEqual(try text(.screenTimeEnabled), "false")

        // The bridge's call: only the rule, no pick's event.
        XCTAssertNil(try BlockerRules.enableAfterFirstSelection(count: 0, hadSelection: false, in: store))
        XCTAssertNil(try BlockerRules.enableAfterFirstSelection(count: 4, hadSelection: true, in: store))
        XCTAssertEqual(try text(.screenTimeEnabled), "false")
        XCTAssertEqual(try BlockerRules.enableAfterFirstSelection(count: 4, hadSelection: false, in: store), BlockerRules.Event(event: .blockingEnabled, props: ["source": .string("auto")]))
        XCTAssertEqual(try text(.screenTimeEnabled), "true")
    }

    func testAFocusStartWritesTheSessionAndItsMarkerWithIsoTimestamps() throws {
        var heard: [PersistedStore.Change] = []
        let observation = store.observe { heard.append($0) }
        let started = try BlockerRules.startFocus(durationMinutes: 25, source: nil, in: store, now: monday, id: "f1")
        XCTAssertEqual(started.session, FocusSession(id: "f1", duration: 25, startedAt: "2026-12-07T10:00:00.000Z", endsAt: "2026-12-07T10:25:00.000Z", completed: false))
        XCTAssertEqual(started.events, [BlockerRules.Event(event: .focusStarted, props: ["duration_min": .string("25")])])
        XCTAssertEqual(heard.map(\.key), [StoredKey.focus, .focusTelemetry].map(\.rawValue))
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(try XCTUnwrap(text(.focusTelemetry)), #"{"id":"f1","ended":false}"#))
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(try XCTUnwrap(text(.focus)), #"{"id":"f1","duration":25,"startedAt":"2026-12-07T10:00:00.000Z","endsAt":"2026-12-07T10:25:00.000Z","completed":false}"#))
        observation.cancel()

        let tryNow = try BlockerRules.startFocus(durationMinutes: 30, source: "try_now", in: store, now: monday, id: "f2")
        XCTAssertEqual(tryNow.events, [BlockerRules.Event(event: .focusStarted, props: ["duration_min": .string("30"), "source": .string("try_now")])])
    }

    func testACancelReportsTheEndMarksTheSessionCompletedAndKeepsItsUnknownFields() throws {
        try store.setText(#"{"id":"f1","duration":25,"startedAt":"2026-12-07T10:00:00.000Z","endsAt":"2026-12-07T10:25:00.000Z","completed":false,"note":"kept"}"#, forKey: StoredKey.focus.rawValue, origin: .web)
        try store.setText(#"{"id":"f1","ended":false}"#, forKey: StoredKey.focusTelemetry.rawValue, origin: .web)

        // Fifteen seconds in: `elapsed` lands in the "10-30s" bucket.
        let events = try BlockerRules.cancelFocus(reason: .cancelled, in: store, now: monday.addingTimeInterval(15))
        XCTAssertEqual(events.map(\.event), [.focusEnded])
        XCTAssertEqual(events[0].props, ["reason": .string("cancelled"), "duration_min": .string("25"), "elapsed": .string("10-30s")])
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(try XCTUnwrap(text(.focus)), #"{"id":"f1","duration":25,"startedAt":"2026-12-07T10:00:00.000Z","endsAt":"2026-12-07T10:25:00.000Z","completed":true,"note":"kept"}"#))
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(try XCTUnwrap(text(.focusTelemetry)), #"{"id":"f1","ended":true}"#))

        // Already over: nothing more to report, the marker stays ended, the session is stored as it was.
        let marker = try text(.focusTelemetry)
        let again = try BlockerRules.cancelFocus(reason: .startFailed, in: store, now: monday)
        XCTAssertTrue(again.isEmpty)
        XCTAssertEqual(try text(.focusTelemetry), marker)

        // No session: the key stays `null`, as the web hook writes an empty `tl_focus`; the marker is not touched.
        try store.setText("null", forKey: StoredKey.focus.rawValue, origin: .web)
        try store.removeValue(forKey: StoredKey.focusTelemetry.rawValue, origin: .web)
        XCTAssertTrue(try BlockerRules.cancelFocus(reason: .cancelled, in: store, now: monday).isEmpty)
        XCTAssertEqual(try text(.focus), "null")
        XCTAssertNil(try text(.focusTelemetry))
    }

    func testTheEndOfASessionThatRanOutIsReportedOnce() throws {
        let session = FocusSession(id: "f1", duration: 25, startedAt: "2026-12-07T10:00:00.000Z", endsAt: "2026-12-07T10:25:00.000Z", completed: false)
        try store.write(session, for: .focus)
        try store.write(FocusTelemetryMarker(id: "f1", ended: false), for: .focusTelemetry)

        // Still running: nothing.
        XCTAssertNil(try BlockerRules.reportFocusEndIfDue(in: store, now: monday.addingTimeInterval(24 * 60)))
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(try XCTUnwrap(text(.focusTelemetry)), #"{"id":"f1","ended":false}"#))

        // Over: `focus_ended` with `completed`, once, and the marker says so.
        let end = monday.addingTimeInterval(25 * 60)
        XCTAssertEqual(try BlockerRules.reportFocusEndIfDue(in: store, now: end), BlockerRules.Event(event: .focusEnded, props: ["reason": .string("completed"), "duration_min": .string("25")]))
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(try XCTUnwrap(text(.focusTelemetry)), #"{"id":"f1","ended":true}"#))
        XCTAssertNil(try BlockerRules.reportFocusEndIfDue(in: store, now: end.addingTimeInterval(60)), "already reported")

        // A session an older build started (no marker) never reports an end.
        try store.removeValue(forKey: StoredKey.focusTelemetry.rawValue, origin: .web)
        XCTAssertNil(try BlockerRules.reportFocusEndIfDue(in: store, now: end))
    }

    /// The fix round of #98: a start that comes before the coordinator's timer got to a runout never loses that end. The stored session's `focus_ended` with `completed` is reported, its marker written, before the new session is written over it, and so before the new `focus_started`; once: the marker then names the new session, so neither the timer's rule nor the writer's next ask finds anything to report of the first.
    func testASessionThatRanOutIsReportedBeforeANewOneIsWrittenAndOnce() throws {
        var heard: [PersistedStore.Change] = []
        let observation = store.observe { heard.append($0) }
        defer { observation.cancel() }

        _ = try BlockerRules.startFocus(durationMinutes: 25, source: nil, in: store, now: monday, id: "f1")
        // A start while the stored session still runs: nothing of it to report (the web hook overwrote it the same way).
        let running = try BlockerRules.startFocus(durationMinutes: 50, source: nil, in: store, now: monday.addingTimeInterval(5 * 60), id: "f2")
        XCTAssertEqual(running.events.map(\.event), [.focusStarted])
        heard = []

        // The second session ran out five minutes ago (it ended at 10:55), and nothing settled it.
        let later = monday.addingTimeInterval(60 * 60)
        let third = try BlockerRules.startFocus(durationMinutes: 25, source: nil, in: store, now: later, id: "f3")
        XCTAssertEqual(third.events, [
            BlockerRules.Event(event: .focusEnded, props: ["reason": .string("completed"), "duration_min": .string("50")]),
            BlockerRules.Event(event: .focusStarted, props: ["duration_min": .string("25")]),
        ])
        XCTAssertEqual(third.session.id, "f3")
        // Before the new session: the first write is the ended marker of the session that ran out.
        XCTAssertEqual(heard.map(\.key), [StoredKey.focusTelemetry, .focus, .focusTelemetry].map(\.rawValue))
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(heard[0].text ?? "", #"{"id":"f2","ended":true}"#))
        XCTAssertEqual(store.value(FocusSession.self, for: .focus)?.id, "f3")
        XCTAssertEqual(store.value(FocusTelemetryMarker.self, for: .focusTelemetry), FocusTelemetryMarker(id: "f3", ended: false))

        // Once: the rule finds nothing of the first now, whoever asks.
        XCTAssertNil(try BlockerRules.reportFocusEndIfDue(in: store, now: later))
        let again = try BlockerRules.startFocus(durationMinutes: 25, source: nil, in: store, now: later.addingTimeInterval(60), id: "f4")
        XCTAssertEqual(again.events.map(\.event), [.focusStarted], "the third still runs: nothing of the second is left to report")
    }

    func testASessionThatDoesNotReadIsNeverReplaced() throws {
        try store.setText("{bad", forKey: StoredKey.focus.rawValue, origin: .web)
        XCTAssertThrowsError(try BlockerRules.cancelFocus(reason: .cancelled, in: store, now: monday))
        XCTAssertThrowsError(try BlockerRules.startFocus(durationMinutes: 25, source: nil, in: store, now: monday, id: "f1"))
        XCTAssertEqual(try text(.focus), "{bad")
        XCTAssertNil(try text(.focusTelemetry), "a refused start stores nothing: no session, no marker")
    }
}

/// `FirstRunCompletion`: App.tsx's `completeFirstRun` and `finishStarter`, natively (P3-02b), with `onboarding_completed`'s props as the web layer sent them.
@MainActor
final class FirstRunCompletionTests: XCTestCase {
    private let storeSuite = "test.tasklock.first-run.store"
    private let identitySuite = "test.tasklock.first-run.identity"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var sink: RecordingTelemetrySink!
    private var telemetry: Telemetry!
    private let status = FirstRunCompletion.Status(screenTime: "approved", appsSelected: true, blockingOn: false)

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: storeSuite)
        UserDefaults(suiteName: identitySuite)?.removePersistentDomain(forName: identitySuite)
        defaults.removePersistentDomain(forName: storeSuite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        sink = RecordingTelemetrySink()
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

    func testAFirstItemLandsOnItsListAndMarksTheBuilderDone() throws {
        let result = FirstRunCompletion.Result(firstItem: "typed", firstItemKind: "daily", tryNow: "started")
        XCTAssertEqual(FirstRunCompletion.complete(result, status: status, store: store, telemetry: telemetry), .land(.dailies))
        XCTAssertEqual(sink.events.map(\.event), ["onboarding_completed"])
        let expected: [String: TelemetryProp] = [
            "screen_time": .string("approved"), "apps_selected": .bool(true), "blocking_on": .bool(false),
            "first_item": .string("typed"), "user_set": .bool(true), "try_now": .string("started"),
        ]
        for (key, value) in expected { XCTAssertEqual(sink.events[0].props[key], value, key) }
        XCTAssertEqual(try store.text(forKey: StoredKey.onboarded.rawKey), "true")
        XCTAssertEqual(try store.text(forKey: StoredKey.starterDone.rawKey), "true")

        // Carried out once: a second finish does nothing.
        sink.events = []
        XCTAssertEqual(FirstRunCompletion.complete(result, status: status, store: store, telemetry: telemetry), .alreadyDone)
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testNoFirstItemOffersTheBuilderOnlyWithNoDailiesAndTheBuilderNotDone() throws {
        let none = FirstRunCompletion.Result(firstItem: "none", firstItemKind: "task", tryNow: "unavailable")
        XCTAssertNil(none.firstItemKind)
        XCTAssertEqual(FirstRunCompletion.complete(none, status: status, store: store, telemetry: telemetry), .starter)
        XCTAssertNil(sink.events[0].props["user_set"])
        XCTAssertNil(try store.text(forKey: StoredKey.starterDone.rawKey))

        try store.removeValue(forKey: StoredKey.onboarded.rawKey, origin: .web)
        try store.setText(##"[{"id":"d","title":"Read","emoji":"📖","targetDays":[1],"isLocking":false,"completedDates":[]}]"##, forKey: StoredKey.dailies.rawKey, origin: .web)
        XCTAssertEqual(FirstRunCompletion.complete(none, status: status, store: store, telemetry: telemetry), .stay)

        try store.removeValue(forKey: StoredKey.onboarded.rawKey, origin: .web)
        try store.setText("[]", forKey: StoredKey.dailies.rawKey, origin: .web)
        try store.setText("true", forKey: StoredKey.starterDone.rawKey, origin: .web)
        XCTAssertEqual(FirstRunCompletion.complete(none, status: status, store: store, telemetry: telemetry), .stay)

        // Corrupt flags: an onboarded flag that is not a boolean is carried out and replaced; a builder flag that is not one offers the builder.
        try store.setText(#""yes""#, forKey: StoredKey.onboarded.rawKey, origin: .web)
        try store.setText("{bad", forKey: StoredKey.starterDone.rawKey, origin: .web)
        XCTAssertEqual(FirstRunCompletion.complete(none, status: status, store: store, telemetry: telemetry), .starter)
        XCTAssertEqual(try store.text(forKey: StoredKey.onboarded.rawKey), "true")
        XCTAssertNil(FirstRunCompletion.finishStarter(store: store))
        XCTAssertEqual(try store.text(forKey: StoredKey.starterDone.rawKey), "true")
    }

    func testFinishingTheBuilderMarksItDoneAndLandsOnDailiesWhenToDosAreEmpty() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let monday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 10))!
        let utc = TimeZone(identifier: "UTC")!
        try store.setText(##"[{"id":"d","title":"Read","emoji":"📖","targetDays":[1],"isLocking":true,"completedDates":[]}]"##, forKey: StoredKey.dailies.rawKey, origin: .web)
        XCTAssertEqual(FirstRunCompletion.finishStarter(store: store, now: monday, timeZone: utc), .dailies)
        XCTAssertEqual(try store.text(forKey: StoredKey.starterDone.rawKey), "true")
        try store.setText(##"[{"id":"t","title":"Call","completed":false,"date":"2026-12-07","priority":"medium","isLocking":false}]"##, forKey: StoredKey.tasks.rawKey, origin: .web)
        XCTAssertNil(FirstRunCompletion.finishStarter(store: store, now: monday, timeZone: utc))
        // Not due today: no landing.
        try store.setText("[]", forKey: StoredKey.tasks.rawKey, origin: .web)
        XCTAssertNil(FirstRunCompletion.starterLanding(store: store, now: monday.addingTimeInterval(86_400), timeZone: utc))
    }
}

// MARK: - The Blocker bridge (P3-04b)

/// The coordinator as the test holds it: what the `Blocker` bridge asks of it for a focus session.
@MainActor
private final class RecordingFocusShield: BlockerFocusShield {
    struct Start: Equatable {
        let id: String
        let endsAt: String
        let tryNow: Bool
    }

    var starts: [Start] = []
    var cancels: [String] = []
    /// What `startFocus` answers: the test turns it to false as the coordinator does when it refuses (no focus apps chosen).
    var refuses = false

    func startFocus(id: String, endsAt: String, tryNow: Bool) -> Bool {
        starts.append(Start(id: id, endsAt: endsAt, tryNow: tryNow))
        return !refuses
    }

    func cancelFocus(id: String) {
        cancels.append(id)
    }
}

/// The `Blocker` bridge's work (P3-04b, plan section 7): the request decoded from the JSON the web layer sends, carried out through the one writer of its key, the focus shield handed to the coordinator (the recording one here), and the events returned once, as the web handlers sent them.
@MainActor
final class BlockerBridgeTests: XCTestCase {
    private let suite = "test.tasklock.blocker-bridge"
    private let identitySuite = "test.tasklock.blocker-bridge.identity"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var sink: RecordingTelemetrySink!
    private var telemetry: Telemetry!
    private var shield: RecordingFocusShield!
    private var clock: ManualClock!
    /// The ids `newId` hands out, in order; "f1" when empty.
    private var ids: [String] = []

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        UserDefaults(suiteName: identitySuite)?.removePersistentDomain(forName: identitySuite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        sink = RecordingTelemetrySink()
        // No provider key: only the recording sink is sent to.
        telemetry = Telemetry(store: store, identityDefaults: UserDefaults(suiteName: identitySuite), makeTransport: { FakeCaptureTransport() })
        telemetry.attach(sink)
        _ = telemetry.configure(Telemetry.Config(aptabaseKey: "", isDebug: false, appVersion: "1.1.0", postHogKey: "", context: .nothingKnown))
        telemetry.processLaunched(inForeground: false)
        sink.events = []
        shield = RecordingFocusShield()
        clock = ManualClock()
        // 7 December 2026 at noon, in the simulator's own time zone.
        clock.now = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date(timeIntervalSince1970: 1_796_601_600)) ?? Date()
        ids = []
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        UserDefaults(suiteName: identitySuite)?.removePersistentDomain(forName: identitySuite)
        super.tearDown()
    }

    private var events: [String] { sink.events.map(\.event) }

    private func fields(_ json: String) -> Data { Data(json.utf8) }

    private func carryOut(_ request: BlockerBridge.Request) throws -> BlockerBridge.Outcome {
        let store = self.store!
        let telemetry = self.telemetry!
        let shield = self.shield!
        let clock = self.clock!
        var ids = self.ids
        return try BlockerBridge.carryOut(request, shield: shield, store: store, telemetry: telemetry, now: clock.now, newId: { ids.isEmpty ? "f1" : ids.removeFirst() })
    }

    /// The request: each kind with its members, and what is refused, with nothing written and nothing sent.
    func testTheRequestIsDecodedAndTheRestIsRefused() throws {
        XCTAssertEqual(try BlockerBridge.request(kind: "start_focus", fields: fields(#"{"minutes":30,"tryNow":true}"#)), .startFocus(minutes: 30, tryNow: true))
        XCTAssertEqual(try BlockerBridge.request(kind: "start_focus", fields: fields(#"{"minutes":45}"#)), .startFocus(minutes: 45, tryNow: false))
        XCTAssertEqual(try BlockerBridge.request(kind: "cancel_focus", fields: fields(#"{"reason":"cancelled"}"#)), .cancelFocus(reason: .cancelled))
        XCTAssertEqual(try BlockerBridge.request(kind: "cancel_focus", fields: nil), .cancelFocus(reason: .cancelled))
        XCTAssertEqual(try BlockerBridge.request(kind: "apps_chosen", fields: fields(#"{"count":3,"hadSelection":false,"extra":"ignored"}"#)), .appsChosen(count: 3, hadSelection: false))
        for (kind, json) in [
            ("start_focus", #"{"tryNow":true}"#),
            ("start_focus", #"{"minutes":0}"#),
            ("start_focus", #"{"minutes":"30"}"#),
            ("cancel_focus", #"{"reason":"completed"}"#),
            ("apps_chosen", #"{"count":3}"#),
            ("apps_chosen", #"{"count":2.5,"hadSelection":true}"#),
            ("apps_chosen", #"{"count":-1,"hadSelection":true}"#),
            ("enable_strict", #"{}"#),
        ] {
            XCTAssertThrowsError(try BlockerBridge.request(kind: kind, fields: fields(json)), "\(kind) \(json)")
        }
        XCTAssertThrowsError(try BlockerBridge.request(kind: nil, fields: fields(#"{}"#)))
        XCTAssertEqual(events, [])
        XCTAssertNil(store.value(FocusSession.self, for: .focus))
    }

    /// A start: the session and its marker written, `focus_started` sent once, the shield started with the session's id. The same start again, for the session that is running, answers started and writes and sends nothing. A start the coordinator refuses ends the session at once, with `start_failed`.
    func testAStartWritesOnceSendsOnceAndStartsTheShieldAndARefusedOneEndsAtOnce() throws {
        XCTAssertEqual(try carryOut(.startFocus(minutes: 30, tryNow: true)), .started(true))
        let session = try XCTUnwrap(store.value(FocusSession.self, for: .focus))
        XCTAssertEqual(session.id, "f1")
        XCTAssertEqual(session.duration, 30)
        XCTAssertFalse(session.completed)
        XCTAssertEqual(store.value(FocusTelemetryMarker.self, for: .focusTelemetry), FocusTelemetryMarker(id: "f1", ended: false))
        XCTAssertEqual(events, ["focus_started"])
        XCTAssertEqual(sink.events.first?.props["source"], .string("try_now"))
        XCTAssertEqual(shield.starts, [RecordingFocusShield.Start(id: "f1", endsAt: session.endsAt, tryNow: true)])

        // The channel redelivers its message after a reload: a running session answers started, and nothing is written or sent again.
        XCTAssertEqual(try carryOut(.startFocus(minutes: 30, tryNow: true)), .started(true))
        XCTAssertEqual(events, ["focus_started"])
        XCTAssertEqual(shield.starts.count, 1)

        // The coordinator refuses (no focus apps chosen): the timer must not run over nothing blocked.
        _ = try carryOut(.cancelFocus(reason: .cancelled))
        shield.refuses = true
        sink.events = []
        XCTAssertEqual(try carryOut(.startFocus(minutes: 25, tryNow: false)), .started(false))
        XCTAssertEqual(events, ["focus_started", "focus_ended"])
        XCTAssertEqual(sink.events.last?.props["reason"], .string("start_failed"))
        XCTAssertEqual(store.value(FocusSession.self, for: .focus)?.completed, true)
        XCTAssertEqual(store.value(FocusTelemetryMarker.self, for: .focusTelemetry), FocusTelemetryMarker(id: "f1", ended: true))
    }

    /// The fix round of #98: a start that reaches the bridge before the coordinator's timer settled a runout (the channel redelivers, or the React intro asks again) reports that end first, once, through the writer, so the session it writes over never loses its `focus_ended` with `completed`.
    func testAStartAfterARunoutReportsTheEndedSessionFirstOnce() throws {
        XCTAssertEqual(try carryOut(.startFocus(minutes: 25, tryNow: false)), .started(true))
        // It ran out with the app open, and nothing settled it before this start.
        clock.advance(minutes: 26)
        ids = ["f2"]
        XCTAssertEqual(try carryOut(.startFocus(minutes: 25, tryNow: false)), .started(true))
        XCTAssertEqual(events, ["focus_started", "focus_ended", "focus_started"])
        XCTAssertEqual(sink.events[1].props["reason"], .string("completed"))
        XCTAssertEqual(sink.events[1].props["duration_min"], .string("25"))
        XCTAssertNil(sink.events[1].props["elapsed"], "a full session's end has no elapsed")
        XCTAssertEqual(store.value(FocusSession.self, for: .focus)?.id, "f2")
        XCTAssertEqual(store.value(FocusTelemetryMarker.self, for: .focusTelemetry), FocusTelemetryMarker(id: "f2", ended: false))
        XCTAssertEqual(shield.starts.map(\.id), ["f1", "f2"])

        // Once: the rule finds nothing of the first now, and a redelivered start for the running second writes nothing.
        XCTAssertNil(try BlockerRules.reportFocusEndIfDue(in: store, now: clock.now))
        sink.events = []
        XCTAssertEqual(try carryOut(.startFocus(minutes: 25, tryNow: false)), .started(true))
        XCTAssertEqual(events, [])
        XCTAssertEqual(shield.starts.count, 2)
    }

    /// A cancel: the shield ends first, then the session is stored as completed with `focus_ended` cancelled, once; with no session, nothing. The first selection: the switch written on with `blocking_enabled` from `auto`, once, and nothing for a selection that is not the first or for an empty pick.
    func testACancelEndsTheShieldThenTheSessionAndTheFirstSelectionTurnsTheSwitchOn() throws {
        XCTAssertEqual(try carryOut(.cancelFocus(reason: .cancelled)), .done)
        XCTAssertEqual(shield.cancels, [])
        XCTAssertEqual(events, [])
        XCTAssertNil(store.value(FocusSession.self, for: .focus))

        _ = try carryOut(.startFocus(minutes: 25, tryNow: false))
        sink.events = []
        XCTAssertEqual(try carryOut(.cancelFocus(reason: .cancelled)), .done)
        XCTAssertEqual(shield.cancels, ["f1"])
        XCTAssertEqual(store.value(FocusSession.self, for: .focus)?.completed, true)
        XCTAssertEqual(events, ["focus_ended"])
        XCTAssertEqual(sink.events.first?.props["reason"], .string("cancelled"))

        XCTAssertEqual(try carryOut(.appsChosen(count: 3, hadSelection: false)), .done)
        XCTAssertEqual(store.value(Bool.self, for: .screenTimeEnabled), true)
        XCTAssertEqual(events, ["focus_ended", "blocking_enabled"])
        XCTAssertEqual(sink.events.last?.props["source"], .string("auto"))
        // Not the first selection, and an empty pick: nothing changes, nothing is sent.
        XCTAssertEqual(try carryOut(.appsChosen(count: 5, hadSelection: true)), .done)
        XCTAssertEqual(try carryOut(.appsChosen(count: 0, hadSelection: false)), .done)
        XCTAssertEqual(events, ["focus_ended", "blocking_enabled"])
        XCTAssertEqual(store.value(Bool.self, for: .screenTimeEnabled), true)
    }
}

// MARK: - The engagement pack (P3-14)

/// The engagement pack's rules: milestones, the streak forecast, templates,
/// the sleep lock, the waiting room, the calendar windows and the block
/// statistics.
final class EngagementRulesTests: XCTestCase {
    private let today = "2026-12-18"

    private func daily(_ id: String, done: [String]) -> Daily {
        Daily(id: id, title: id, emoji: "", targetDays: [0, 1, 2, 3, 4, 5, 6], isLocking: false, completedDates: done)
    }

    private func days(back count: Int, from offset: Int = 0) -> [String] {
        // 2026-12-18 and the days before it.
        (offset..<(offset + count)).map { back in
            let date = Calendar(identifier: .gregorian).date(byAdding: .day, value: -back, to: iso("2026-12-18T12:00:00Z"))!
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: "UTC")!
            let parts = calendar.dateComponents([.year, .month, .day], from: date)
            return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
        }
    }

    private func iso(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }

    // Milestones

    func testMilestonesAreReachedByTheirCountsAndKeptOnceEarned() {
        let input = MilestoneInput(streak: 7, tasksDone: 12, routineDays: 9, hasSchedule: true)
        let reached = MilestoneRules.newlyEarned(input, record: [:])
        XCTAssertEqual(reached, [.dayOne, .streak3, .streak7, .tasks1, .tasks10, .firstSchedule])
        let record = MilestoneRules.recording(reached, today: today, in: ["streak_3": "2026-12-01"])
        XCTAssertEqual(record["streak_3"], "2026-12-01", "an earlier day stays")
        XCTAssertEqual(record["tasks_10"], today)
        // The streak broke: what was earned stays earned, and nothing new comes of it.
        let broken = MilestoneInput(streak: 0, tasksDone: 12, routineDays: 9, hasSchedule: true)
        XCTAssertEqual(MilestoneRules.newlyEarned(broken, record: record), [])
        let page = MilestoneRules.progress(broken, record: record)
        XCTAssertEqual(page.first { $0.kind == .streak7 }?.earned, true)
        XCTAssertEqual(page.first { $0.kind == .streak14 }?.progress, 0)
        XCTAssertEqual(page.first { $0.kind == .tasks50 }?.progress, 12)
        XCTAssertEqual(page.count, MilestoneKind.allCases.count)
    }

    func testTheInputCountsTheBestStreakDoneTasksAndRoutineDaysButNotTheSleepBlock() {
        let sleepBlock = ScheduledBlock(id: "s", label: "Sleep", startTime: "23:00", endTime: "07:00", days: [0, 1, 2, 3, 4, 5, 6], enabled: true)
        let input = MilestoneRules.input(
            tasks: [ToDo(id: "a", title: "a", completed: true, date: today, priority: .medium, isLocking: false),
                    ToDo(id: "b", title: "b", completed: false, date: today, priority: .medium, isLocking: false)],
            dailies: [daily("d", done: days(back: 4)), daily("e", done: days(back: 2))],
            habits: [],
            schedules: [sleepBlock],
            sleep: SleepSettings(enabled: true, blockId: "s"),
            calendar: nil,
            today: today
        )
        XCTAssertEqual(input, MilestoneInput(streak: 4, tasksDone: 1, routineDays: 6, hasSchedule: false, sleepOn: true, calendarOn: false))
    }

    // Streak forecast

    func testTheForecastNamesTheNextLengthAndItsDay() {
        XCTAssertEqual(StreakForecast.next(streak: 4, keptToday: true, today: today), StreakForecast.Next(target: 7, date: "2026-12-21", daysLeft: 3))
        // Not kept yet: today is one of the days still to keep.
        XCTAssertEqual(StreakForecast.next(streak: 4, keptToday: false, today: today), StreakForecast.Next(target: 7, date: "2026-12-20", daysLeft: 3))
        XCTAssertEqual(StreakForecast.next(streak: 30, keptToday: true, today: today)?.target, 60)
        XCTAssertNil(StreakForecast.next(streak: 365, keptToday: true, today: today))
        let now = StreakForecast.current(dailies: [daily("d", done: days(back: 3, from: 1))], habits: [], today: today)
        XCTAssertEqual(now.streak, 3)
        XCTAssertFalse(now.keptToday)
    }

    // Templates

    func testSuggestionsLeaveOutTimesABlockHasAlready() {
        let work = ScheduledBlock(id: "w", startTime: "09:00", endTime: "17:00", days: [1], enabled: true)
        XCTAssertEqual(ScheduleTemplate.suggestions(existing: []), [.focusedMornings, .workHours, .schoolHours])
        XCTAssertEqual(ScheduleTemplate.suggestions(existing: [work]), [.focusedMornings, .schoolHours, .quietEvenings])
        XCTAssertEqual(ScheduleTemplate.schoolHours.days, [1, 2, 3, 4, 5])
        XCTAssertEqual(ScheduleTemplate.weekendReset.days, [0, 6])
    }

    // Sleep

    func testTheNightIsMeasuredPastMidnight() {
        XCTAssertEqual(SleepRules.minutes(bedtime: "23:00", wake: "07:00"), 480)
        XCTAssertEqual(SleepRules.minutes(bedtime: "01:00", wake: "08:30"), 450)
        XCTAssertEqual(SleepRules.minutes(bedtime: "23:00", wake: "23:00"), 0)
        XCTAssertEqual(SleepRules.minutes(bedtime: "late", wake: "07:00"), 0)
    }

    func testTheSleepLockAddsEditsAndDeletesItsOneBlock() {
        let off = SleepSettings()
        let on = SleepSettings(enabled: true, bedtime: "22:30", wake: "06:30")
        XCTAssertEqual(
            SleepRules.scheduleAction(from: off, to: on, blocks: [], newId: "n", label: "Uyku"),
            .add(block: ScheduledBlock(id: "n", label: "Uyku", startTime: "22:30", endTime: "06:30", days: [0, 1, 2, 3, 4, 5, 6], enabled: true))
        )
        let block = ScheduledBlock(id: "n", label: "Uyku", startTime: "22:30", endTime: "06:30", days: [0, 1, 2, 3, 4, 5, 6], enabled: true)
        var stored = on
        stored.blockId = "n"
        XCTAssertNil(SleepRules.scheduleAction(from: stored, to: stored, blocks: [block], newId: "x", label: "Uyku"))
        var later = stored
        later.bedtime = "23:00"
        XCTAssertEqual(
            SleepRules.scheduleAction(from: stored, to: later, blocks: [block], newId: "x", label: "Uyku"),
            .edit(id: "n", updates: BlockerRules.ScheduleUpdates(startTime: "23:00", endTime: "06:30", days: [0, 1, 2, 3, 4, 5, 6], enabled: true))
        )
        var none = stored
        none.enabled = false
        XCTAssertEqual(SleepRules.scheduleAction(from: stored, to: none, blocks: [block], newId: "x", label: "Uyku"), .delete(id: "n"))
        XCTAssertEqual(SleepRules.telemetryAction(from: off, to: on), "enabled")
        XCTAssertEqual(SleepRules.telemetryAction(from: stored, to: later), "edited")
        XCTAssertEqual(SleepRules.telemetryAction(from: stored, to: none), "disabled")
        XCTAssertNil(SleepRules.telemetryAction(from: stored, to: stored))
    }

    // The waiting room

    func testTheWaitIsOneOfTheChoices() {
        XCTAssertEqual(WaitingRoomSettings.standard.wait, 30)
        XCTAssertTrue(WaitingRoomSettings.standard.enabled)
        XCTAssertEqual(WaitingRoomSettings(seconds: 45).wait, 30)
        XCTAssertEqual(WaitingRoomSettings(seconds: 999).wait, 60)
        XCTAssertEqual(WaitingRoomSettings(seconds: -3).wait, 10)
        let absent = try! JSONDecoder().decode(WaitingRoomSettings.self, from: Data("{}".utf8))
        XCTAssertEqual(absent.enabled, true)
        XCTAssertEqual(absent.seconds, 30)
    }

    // The calendar

    func testCalendarWindowsSkipWhatCannotLockMergeOverlapsAndKeepTheSoonest() {
        let now = iso("2026-12-18T09:00:00Z")
        let events = [
            CalendarEventInput(identifier: "past", start: iso("2026-12-18T07:00:00Z"), end: iso("2026-12-18T08:00:00Z")),
            CalendarEventInput(identifier: "allday", start: iso("2026-12-18T00:00:00Z"), end: iso("2026-12-19T00:00:00Z"), allDay: true),
            CalendarEventInput(identifier: "no", start: iso("2026-12-18T10:00:00Z"), end: iso("2026-12-18T11:00:00Z"), declined: true),
            // Running now: from now.
            CalendarEventInput(identifier: "running", start: iso("2026-12-18T08:30:00Z"), end: iso("2026-12-18T09:30:00Z")),
            // Overlapping pair: one window.
            CalendarEventInput(identifier: "a", start: iso("2026-12-18T12:00:00Z"), end: iso("2026-12-18T13:00:00Z")),
            CalendarEventInput(identifier: "b", start: iso("2026-12-18T12:30:00Z"), end: iso("2026-12-18T14:00:00Z")),
            // Short: at least 15 minutes.
            CalendarEventInput(identifier: "short", start: iso("2026-12-18T16:00:00Z"), end: iso("2026-12-18T16:05:00Z")),
            CalendarEventInput(identifier: "c", start: iso("2026-12-19T10:00:00Z"), end: iso("2026-12-19T11:00:00Z")),
            CalendarEventInput(identifier: "d", start: iso("2026-12-19T15:00:00Z"), end: iso("2026-12-19T16:00:00Z")),
            // Past the 48 hours.
            CalendarEventInput(identifier: "far", start: iso("2026-12-21T10:00:00Z"), end: iso("2026-12-21T11:00:00Z")),
        ]
        let windows = CalendarRules.windows(events, now: now)
        XCTAssertEqual(windows.count, CalendarRules.maxWindows)
        XCTAssertEqual(windows.map(\.start), ["2026-12-18T09:00:00.000Z", "2026-12-18T12:00:00.000Z", "2026-12-18T16:00:00.000Z", "2026-12-19T10:00:00.000Z"])
        XCTAssertEqual(windows.map(\.end), ["2026-12-18T09:30:00.000Z", "2026-12-18T14:00:00.000Z", "2026-12-18T16:15:00.000Z", "2026-12-19T11:00:00.000Z"])
        XCTAssertEqual(Set(windows.map(\.id)).count, 4)
        XCTAssertEqual(CalendarRules.windows(events, now: now).map(\.id), windows.map(\.id), "the ids are stable")
        XCTAssertEqual(CalendarRules.windows(events, now: now.addingTimeInterval(20 * 60)).map(\.id), windows.map(\.id), "and stay so while an event runs, its last 15 minutes included")
        var moved = events
        moved[3].end = iso("2026-12-18T10:30:00Z")
        let after = CalendarRules.windows(moved, now: now)
        XCTAssertNotEqual(after[0].id, windows[0].id, "an event whose end moves is another window")
        XCTAssertEqual(after.dropFirst().map(\.id), windows.dropFirst().map(\.id))
        XCTAssertTrue(CalendarRules.active(windows, now: iso("2026-12-18T12:45:00Z")))
        XCTAssertFalse(CalendarRules.active(windows, now: iso("2026-12-18T14:00:00Z")))
    }

    // Block statistics

    func testTheStatisticsCountTheWeeksAndTheScheduledTime() {
        let week = days(back: 7)
        let before = days(back: 7, from: 7)
        var counts: [String: Int] = [:]
        for (index, day) in week.enumerated() { counts[day] = index + 1 }
        for day in before { counts[day] = 2 }
        counts[days(back: 1, from: 40)[0]] = 99
        let blocks = [
            ScheduledBlock(id: "w", startTime: "09:00", endTime: "17:00", days: [1, 2, 3, 4, 5], enabled: true),
            ScheduledBlock(id: "n", startTime: "23:00", endTime: "07:00", days: [0, 6], enabled: true),
            ScheduledBlock(id: "off", startTime: "09:00", endTime: "10:00", days: [1], enabled: false),
        ]
        let stats = BlockStats.summary(days: counts, schedules: blocks, today: today)
        XCTAssertEqual(stats.week.count, 7)
        XCTAssertEqual(stats.week.last?.date, today)
        XCTAssertEqual(stats.week.last?.count, 1)
        XCTAssertEqual(stats.weekTotal, 28)
        XCTAssertEqual(stats.lastWeekTotal, 14)
        XCTAssertEqual(stats.monthTotal, 28 + 14)
        XCTAssertEqual(stats.busiest?.count, 7)
        XCTAssertEqual(stats.scheduledMinutesPerWeek, 5 * 480 + 2 * 480)
        XCTAssertNil(BlockStats.summary(days: [:], schedules: [], today: today).busiest)
    }
}

/// The engagement model and the Blocker's waiting room over a real store.
@MainActor
final class EngagementModelTests: XCTestCase {
    private let suite = "test.tasklock.engagement"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var sink: RecordingTelemetrySink!
    private var telemetry: Telemetry!
    private var transport: FakeCaptureTransport!
    private let now = ISO8601DateFormatter().date(from: "2026-12-18T09:00:00Z")!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        transport = FakeCaptureTransport()
        sink = RecordingTelemetrySink()
        let transport = self.transport!
        let date = now
        telemetry = Telemetry(store: store, makeTransport: { transport }, now: { date })
        telemetry.attach(sink)
        XCTAssertTrue(telemetry.configure(Telemetry.Config(
            aptabaseKey: "A-0000000000", isDebug: false, appVersion: "1.1.0", postHogKey: "",
            context: TelemetryContext(build: "42", iosMajor: "26", distribution: .appStore)
        )))
        telemetry.processLaunched(inForeground: true)
        sink.events = []
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private var events: [String] { sink.events.map(\.event) }

    private func model(access: FakeCalendarAccess? = nil, canCelebrate: Bool = true) -> EngagementModel {
        let date = now
        return EngagementModel(store: store, telemetry: telemetry, calendarAccess: access, canCelebrate: { canCelebrate }, now: { date }, timeZone: { TimeZone(identifier: "UTC")! })
    }

    func testTheFirstCheckRecordsQuietlyAndLaterOnesCelebrate() throws {
        let engagement = model()
        XCTAssertEqual(MilestoneRules.read(in: store), ["day_one": "2026-12-18"])
        XCTAssertEqual(engagement.celebration, [])
        XCTAssertEqual(events, ["milestone_earned"])
        try store.updateList(ToDo.self, for: .tasks) { $0 = [ToDo(id: "a", title: "a", completed: true, date: "2026-12-18", priority: .medium, isLocking: false)] }
        XCTAssertEqual(engagement.celebration, [.tasks1])
        XCTAssertEqual(sink.events.last?.props["milestone"], .string("tasks_1"))
        engagement.dismissCelebration()
        XCTAssertEqual(engagement.celebration, [])
    }

    func testACelebrationWaitsWhileSomethingCoversTheShell() throws {
        var free = true
        let date = now
        let engagement = EngagementModel(store: store, telemetry: telemetry, canCelebrate: { free }, now: { date }, timeZone: { TimeZone(identifier: "UTC")! })
        free = false
        try store.updateList(ScheduledBlock.self, for: .schedules) { $0 = [ScheduledBlock(id: "w", startTime: "09:00", endTime: "17:00", days: [1], enabled: true)] }
        XCTAssertEqual(engagement.celebration, [])
        free = true
        engagement.foreground()
        XCTAssertEqual(engagement.celebration, [.firstSchedule])
    }

    func testTheCalendarLockAsksOnceAndStoresTheWindows() async {
        let access = FakeCalendarAccess()
        access.answer = true
        access.list = [CalendarInfo(id: "work", title: "Work"), CalendarInfo(id: "home", title: "Home")]
        access.items = [CalendarEventInput(identifier: "e", start: now.addingTimeInterval(3600), end: now.addingTimeInterval(7200))]
        let engagement = model(access: access)
        await engagement.setCalendarLock(true)
        XCTAssertEqual(access.requests, 1)
        XCTAssertTrue(engagement.calendar.enabled)
        XCTAssertEqual(CalendarSettings.read(in: store).windows.count, 1)
        XCTAssertEqual(sink.events.last { $0.event == "calendar_lock_changed" }?.props["access"], .string("granted"))
        engagement.toggleCalendar("home")
        XCTAssertEqual(engagement.calendar.calendarIds, ["work"])
        engagement.toggleCalendar("work")
        XCTAssertEqual(engagement.calendar.calendarIds, ["work"], "the last calendar stays")
        engagement.toggleCalendar("home")
        XCTAssertNil(engagement.calendar.calendarIds, "every calendar again")
        await engagement.setCalendarLock(false)
        XCTAssertEqual(CalendarSettings.read(in: store), CalendarSettings(enabled: false, calendarIds: nil, windows: []))
    }

    func testARefusedCalendarLeavesTheLockOff() async {
        let access = FakeCalendarAccess()
        access.answer = false
        let engagement = model(access: access)
        await engagement.setCalendarLock(true)
        XCTAssertFalse(engagement.calendar.enabled)
        XCTAssertEqual(engagement.calendarState, .denied)
        XCTAssertEqual(sink.events.last?.props["access"], .string("denied"))
    }

    func testTheWaitingRoomStandsBetweenTheTapAndThePass() {
        let date = now
        let blocker = BlockerModel(store: store, telemetry: telemetry, appName: "App", now: { date })
        blocker.askForEmergencyPass()
        blocker.unlockTapped()
        XCTAssertNil(blocker.confirmation)
        XCTAssertEqual(blocker.waitingRoomSeconds, 30)
        XCTAssertNil(store.value(EmergencyPass.self, for: .emergencyPass), "nothing spent yet")
        blocker.finishWaitingRoom(unlock: false)
        XCTAssertNil(blocker.waitingRoomSeconds)
        XCTAssertNil(store.value(EmergencyPass.self, for: .emergencyPass))
        XCTAssertEqual(sink.events.last?.event, "waiting_room_finished")
        XCTAssertEqual(sink.events.last?.props["outcome"], .string("left"))
        // Off: the tap uses the pass, as before P3-14.
        try? store.write(WaitingRoomSettings(enabled: false), for: .waitingRoom)
        blocker.unlockTapped()
        XCTAssertNil(blocker.waitingRoomSeconds)
        XCTAssertTrue(events.contains("emergency_pass_used"))
    }

    func testTheSleepCardWritesItsBlockAndItsRecord() {
        let date = now
        let blocker = BlockerModel(store: store, telemetry: telemetry, appName: "App", newId: { "night" }, now: { date })
        blocker.saveSleep(SleepSettings(enabled: true, bedtime: "23:00", wake: "07:00"), label: "Sleep")
        XCTAssertEqual(store.list(ScheduledBlock.self, for: .schedules)?.items.map(\.id), ["night"])
        XCTAssertEqual(store.value(SleepSettings.self, for: .sleep)?.blockId, "night")
        XCTAssertTrue(blocker.sleep.enabled)
        XCTAssertEqual(Array(events.suffix(2)), ["scheduled_block_changed", "sleep_lock_changed"])
        blocker.saveSleep(SleepSettings(enabled: false, bedtime: "23:00", wake: "07:00", blockId: "night"), label: "Sleep")
        XCTAssertEqual(store.list(ScheduledBlock.self, for: .schedules)?.items ?? [], [])
        XCTAssertFalse(blocker.sleep.enabled)
        XCTAssertNil(store.value(SleepSettings.self, for: .sleep)?.blockId)
    }
}

/// A calendar that answers as told.
@MainActor
final class FakeCalendarAccess: CalendarAccess {
    var answer = true
    var requests = 0
    var current: CalendarAccessState = .notDetermined
    var list: [CalendarInfo] = []
    var items: [CalendarEventInput] = []

    var state: CalendarAccessState { current }

    func request() async -> Bool {
        requests += 1
        current = answer ? .granted : .denied
        return answer
    }

    func calendars() -> [CalendarInfo] { list }

    func events(from start: Date, to end: Date, calendarIds: [String]?) -> [CalendarEventInput] {
        items.filter { $0.end > start && $0.start < end }
    }

    func onChange(_ handler: @escaping @MainActor () -> Void) {}
}

/// P3-15: the spans the screen time report asks the system for.
final class ScreenTimeRangeTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    func testTodayRunsFromMidnightToNow() {
        let now = date(19, 14, 30)
        let interval = ScreenTimeRange.today.interval(now: now, calendar: calendar)
        XCTAssertEqual(interval.start, date(19, 0))
        XCTAssertEqual(interval.end, now)
    }

    func testWeekCoversSevenDaysWithToday() {
        let now = date(19, 9)
        let interval = ScreenTimeRange.week.interval(now: now, calendar: calendar)
        XCTAssertEqual(interval.start, date(13, 0))
        XCTAssertEqual(interval.end, now)
    }

    func testJustAfterMidnightTodayIsShortButValid() {
        let now = date(19, 0, 1)
        let interval = ScreenTimeRange.today.interval(now: now, calendar: calendar)
        XCTAssertEqual(interval.duration, 60)
    }

    func testRangesAreTheTwoTheSettingsPageOffers() {
        XCTAssertEqual(ScreenTimeRange.allCases, [.today, .week])
    }
}
