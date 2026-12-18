import XCTest
import StoreKit
import TaskLockKit

/// `PersistedStore` (P2-02b) against a UserDefaults suite of its own, laid out the
/// way Capacitor Preferences laid out the app's defaults: the web layer's
/// text goes in and comes out unchanged, under the same names; the 1.0 and
/// 1.1 installs read as they are, with no migration; native writes never
/// lose an element or a field they could not read; "Clear data" removes the
/// `tl_` keys and nothing else.
final class PersistedStoreTests: XCTestCase {
    private let suiteName = "test.tasklock.app-store"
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

    private func dump(_ name: String) throws -> [String: String] {
        let data = try SharedFixture.data(named: name)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: String])
    }

    /// Puts a Preferences dump where the Capacitor plugin put it.
    private func install(_ dump: [String: String]) {
        for (key, text) in dump { defaults.set(text, forKey: "CapacitorStorage." + key) }
    }

    // MARK: The name

    /// This file imports both StoreKit and TaskLockKit, as the native paywall will (P2-05). If the package ever declares a type StoreKit also has, such as `AppStore`, this stops compiling ("'AppStore' is ambiguous"), so the clash shows here first (#68 review, N2).
    func testTheStoreNeverShadowsStoreKitsAppStore() {
        let storeKits: Any.Type = AppStore.self
        let ours: Any.Type = PersistedStore.self
        XCTAssertFalse(storeKits == ours)
    }

    // MARK: Where and how

    func testTheAppsStoreIsTheOneCapacitorPreferencesUsed() {
        XCTAssertTrue(PersistedStore.shared.preferences.defaults.isEqual(UserDefaults.standard))
        XCTAssertEqual(PersistedStore.shared.preferences.prefix, "CapacitorStorage.")
    }

    func testTextFromTheWebLayerIsStoredAsItIsUnderTheSameName() throws {
        // Byte for byte, including text that is not even JSON: the web layer
        // repairs what it reads, so this layer must not.
        for text in [#"[{"id":"a1","x":1}]"#, "null", "true", "\"en\"", "", "{not json", "  [ 1 ,2 ]"] {
            try store.setText(text, forKey: "tl_tasks", origin: .web)
            XCTAssertEqual(defaults.string(forKey: "CapacitorStorage.tl_tasks"), text)
            XCTAssertEqual(try store.text(forKey: "tl_tasks"), text)
        }
        try store.removeValue(forKey: "tl_tasks", origin: .web)
        XCTAssertNil(defaults.object(forKey: "CapacitorStorage.tl_tasks"))
        XCTAssertNil(try store.text(forKey: "tl_tasks"))
    }

    func testOnlyTlKeysAreItsOwn() {
        for key in ["", "tl_", "tasks", "CapacitorStorage.tl_tasks", "revenuecat", "rc_tl_tasks"] {
            XCTAssertThrowsError(try store.setText("1", forKey: key, origin: .web), key) { error in
                XCTAssertEqual(error as? PersistedStore.StoreError, .notOwnedKey(key))
            }
            XCTAssertThrowsError(try store.text(forKey: key), key)
            XCTAssertThrowsError(try store.removeValue(forKey: key, origin: .web), key)
        }
        XCTAssertTrue(defaults.dictionaryRepresentation().keys.filter { $0.hasPrefix("CapacitorStorage.") }.isEmpty)
    }

    func testAKeyANewerWebLayerAddsIsStoredToo() throws {
        try store.setText("1", forKey: "tl_some_future_key", origin: .web)
        XCTAssertEqual(defaults.string(forKey: "CapacitorStorage.tl_some_future_key"), "1")
    }

    // MARK: Upgrade and downgrade

    func testThe10And11InstallsReadAsTheyAreWithNoMigration() throws {
        for name in ["preferences-1.0.json", "preferences-1.1.json"] {
            defaults.removePersistentDomain(forName: suiteName)
            let old = try dump(name)
            install(old)
            let before = defaults.dictionaryRepresentation().filter { $0.key.hasPrefix("CapacitorStorage.") } as NSDictionary

            // The web layer sees the same text, key by key, and the same keys.
            for (key, text) in old {
                XCTAssertEqual(try store.text(forKey: key), text, "\(name) \(key)")
            }
            XCTAssertEqual(store.keys(), old.keys.sorted(), name)

            // Native code reads every value as its model.
            XCTAssertEqual(store.list(ToDo.self, for: .tasks)?.isFullyReadable, true, name)
            XCTAssertEqual(store.list(Daily.self, for: .dailies)?.isFullyReadable, true, name)
            XCTAssertEqual(store.list(Habit.self, for: .habits)?.isFullyReadable, true, name)
            XCTAssertEqual(store.list(ScheduledBlock.self, for: .schedules)?.isFullyReadable, true, name)
            XCTAssertNotNil(store.value(FocusSession.self, for: .focus), name)
            XCTAssertNotNil(store.value(EmergencyPass.self, for: .emergencyPass), name)
            XCTAssertEqual(store.value(Bool.self, for: .onboarded), true, name)

            // Reading changed nothing on disk.
            let after = defaults.dictionaryRepresentation().filter { $0.key.hasPrefix("CapacitorStorage.") } as NSDictionary
            XCTAssertEqual(before, after, name)
        }
    }

    func testEveryKeyRoundTripsThroughTheStoreAndAnOlderBuildReadsItBack() throws {
        // Every fixture of every key, written as the web layer writes it and
        // read back as both an older build (Capacitor's plain string read of
        // the same defaults key) and this build's model read it.
        for name in TaskLockFixture.names {
            let key = try XCTUnwrap(TaskLockFixture.key(of: name), name)
            let text = try TaskLockFixture.text(name)
            try store.setText(text, forKey: key.rawKey, origin: .web)
            XCTAssertEqual(defaults.string(forKey: "CapacitorStorage." + key.rawKey), text, name)
            XCTAssertEqual(try store.text(forKey: key.rawKey), text, name)
            try TaskKitAssertions.readsAndWritesBack(text, key: key)
        }
    }

    func testANativeWriteOfEveryModelIsTextAnOlderBuildReads() throws {
        install(try dump("preferences-1.1.json"))
        let tasksBefore = try XCTUnwrap(store.text(forKey: "tl_tasks"))
        try store.updateList(ToDo.self, for: .tasks) { _ in }
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(try XCTUnwrap(store.text(forKey: "tl_tasks")), tasksBefore))

        for (key, type) in [(StoredKey.dailies, "Daily"), (.habits, "Habit"), (.schedules, "ScheduledBlock")] {
            let before = try XCTUnwrap(store.text(forKey: key.rawKey), type)
            switch key {
            case .dailies: try store.updateList(Daily.self, for: key) { _ in }
            case .habits: try store.updateList(Habit.self, for: key) { _ in }
            default: try store.updateList(ScheduledBlock.self, for: key) { _ in }
            }
            XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(try XCTUnwrap(store.text(forKey: key.rawKey)), before), type)
        }

        let focusBefore = try XCTUnwrap(store.text(forKey: "tl_focus"))
        try store.update(FocusSession.self, for: .focus) { _ in }
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(try XCTUnwrap(store.text(forKey: "tl_focus")), focusBefore))

        // An empty slot is written as the web layer writes it.
        try store.write(Optional<EmergencyPass>.none, for: .emergencyPass)
        XCTAssertEqual(defaults.string(forKey: "CapacitorStorage.tl_emergency_pass"), "null")
        try store.write(true, for: .strict)
        XCTAssertEqual(defaults.string(forKey: "CapacitorStorage.tl_strict"), "true")
        try store.write(3, for: .freezesUsed)
        XCTAssertEqual(defaults.string(forKey: "CapacitorStorage.tl_freezes_used"), "3")
        try store.write("2026-12", for: .freezeMonth)
        XCTAssertEqual(defaults.string(forKey: "CapacitorStorage.tl_freeze_month"), "\"2026-12\"")
    }

    // MARK: What native writes must never lose

    func testANativeWriteNeverReplacesAListItCouldNotFullyRead() throws {
        let stored = #"[{"id":"t1","title":"A","completed":false,"date":"2026-12-05","priority":"medium","isLocking":true},{"id":"t2","title":7}]"#
        try store.setText(stored, forKey: "tl_tasks", origin: .web)

        XCTAssertEqual(store.list(ToDo.self, for: .tasks)?.unreadableCount, 1)
        var ran = false
        XCTAssertThrowsError(try store.updateList(ToDo.self, for: .tasks) { items in ran = true; items.removeAll() }) { error in
            XCTAssertEqual(error as? PersistedStore.StoreError, .listNotFullyReadable(.tasks, unreadable: 1))
        }
        XCTAssertFalse(ran)
        XCTAssertEqual(try store.text(forKey: "tl_tasks"), stored)

        // Text that is not a list at all is not replaced either.
        try store.setText(#"{"oops":true}"#, forKey: "tl_dailies", origin: .web)
        XCTAssertThrowsError(try store.updateList(Daily.self, for: .dailies) { $0 = [] })
        XCTAssertEqual(try store.text(forKey: "tl_dailies"), #"{"oops":true}"#)

        // A list key is never written whole through the single-value API.
        XCTAssertThrowsError(try store.write([ToDo](), for: .tasks)) { error in
            XCTAssertEqual(error as? PersistedStore.StoreError, .useUpdateList(.tasks))
        }
        XCTAssertThrowsError(try store.update([ToDo].self, for: .tasks) { $0 = [] })
        XCTAssertEqual(try store.text(forKey: "tl_tasks"), stored)

        // The web layer's own write is a full new value, and goes ahead.
        try store.setText("[]", forKey: "tl_tasks", origin: .web)
        XCTAssertEqual(try store.text(forKey: "tl_tasks"), "[]")
    }

    func testANativeWriteKeepsFieldsItDoesNotKnow() throws {
        try store.setText(
            ##"[{"id":"h1","title":"Read","emoji":"📖","color":"#fff","targetDays":[1],"note":{"a":[1,true,null]},"completedDates":null}]"##,
            forKey: "tl_habits", origin: .web
        )
        try store.updateList(Habit.self, for: .habits) { items in
            items[0].title = "Read more"
            items.append(Habit(id: "h2", title: "Walk", emoji: "🚶", color: "#000", targetDays: [0]))
        }
        let written = try XCTUnwrap(store.text(forKey: "tl_habits"))
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(
            written,
            ##"[{"id":"h1","title":"Read more","emoji":"📖","color":"#fff","targetDays":[1],"note":{"a":[1,true,null]},"completedDates":null},{"id":"h2","title":"Walk","emoji":"🚶","color":"#000","targetDays":[0]}]"##
        ), written)

        try store.setText(#"{"date":"2026-12-05","expiresAt":1,"source":"widget"}"#, forKey: "tl_emergency_pass", origin: .web)
        try store.update(EmergencyPass.self, for: .emergencyPass) { pass in pass?.expiresAt = 2 }
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(
            try XCTUnwrap(store.text(forKey: "tl_emergency_pass")),
            #"{"date":"2026-12-05","expiresAt":2,"source":"widget"}"#
        ))
    }

    func testANativeUpdateNeverReplacesAValueItCouldNotRead() throws {
        try store.setText(#"{"id":7}"#, forKey: "tl_focus", origin: .web)
        XCTAssertThrowsError(try store.update(FocusSession.self, for: .focus) { $0 = nil }) { error in
            XCTAssertEqual(error as? PersistedStore.StoreError, .valueNotReadable(.focus))
        }
        XCTAssertEqual(try store.text(forKey: "tl_focus"), #"{"id":7}"#)

        // `null` is an empty slot, not an unreadable one.
        try store.setText("null", forKey: "tl_focus", origin: .web)
        try store.update(FocusSession.self, for: .focus) { session in
            XCTAssertNil(session)
            session = FocusSession(id: "f", duration: 25, startedAt: "2026-12-05T10:00:00.000Z", endsAt: "2026-12-05T10:25:00.000Z", completed: false)
        }
        XCTAssertEqual(store.value(FocusSession.self, for: .focus)?.id, "f")
    }

    // MARK: Concurrency

    func testConcurrentNativeUpdatesAreNeverLost() throws {
        // Each update re-encodes the whole list, so keep the count modest: the point is the overlap, not the volume.
        let count = 64
        DispatchQueue.concurrentPerform(iterations: count) { index in
            try? store.updateList(ToDo.self, for: .tasks) { items in
                items.append(ToDo(id: "t\(index)", title: "T", completed: false, date: "2026-12-05", priority: .medium, isLocking: false))
            }
        }
        let ids = Set(try XCTUnwrap(store.list(ToDo.self, for: .tasks)).items.map(\.id))
        XCTAssertEqual(ids.count, count)
    }

    func testConcurrentWritesFromBothLayersEachLandWhole() throws {
        let count = 200
        DispatchQueue.concurrentPerform(iterations: count) { index in
            if index.isMultiple(of: 2) {
                try? store.setText("[\(index)]", forKey: "tl_telemetry_once", origin: .web)
            } else {
                try? store.update(Int.self, for: .freezesUsed) { value in value = (value ?? 0) + 1 }
            }
        }
        XCTAssertEqual(store.value(Int.self, for: .freezesUsed), count / 2)
        let last = try XCTUnwrap(store.text(forKey: "tl_telemetry_once"))
        XCTAssertNotNil(JSONValue.parse(last), last)
    }

    // MARK: Observing

    func testOnlyNativeChangesAreForTheWebLayerAndEveryChangeIsReported() throws {
        var changes: [PersistedStore.Change] = []
        let observation = store.observe { changes.append($0) }
        try store.setText("true", forKey: "tl_strict", origin: .web)
        try store.write(false, for: .strict)
        try store.removeValue(forKey: "tl_strict", origin: .web)
        XCTAssertEqual(changes, [
            PersistedStore.Change(key: "tl_strict", text: "true", origin: .web),
            PersistedStore.Change(key: "tl_strict", text: "false", origin: .native),
            PersistedStore.Change(key: "tl_strict", text: nil, origin: .web),
        ])
        observation.cancel()
        try store.write(true, for: .strict)
        XCTAssertEqual(changes.count, 3)
    }

    func testAnObservationStopsWhenReleased() throws {
        var calls = 0
        var observation: PersistedStore.Observation? = store.observe { _ in calls += 1 }
        try store.write(true, for: .strict)
        XCTAssertNotNil(observation)
        observation = nil
        try store.write(false, for: .strict)
        XCTAssertEqual(calls, 1)
    }

    // MARK: Clear data

    func testClearDataRemovesExactlyTheTlKeys() throws {
        install(try dump("preferences-1.1.json"))
        try store.setText("{}", forKey: "tl_rc_attributes", origin: .web)
        // Other owners' storage in the same defaults: RevenueCat, PostHog,
        // Aptabase, the web view lifecycle record, a Capacitor key that is
        // not the app's, and a look-alike without the prefix.
        let others: [String: Any] = [
            "com.revenuecat.userdefaults.appUserID.new": "$RCAnonymousID:abc",
            "com.revenuecat.userdefaults.purchaserInfo": Data([1, 2]),
            "posthog.distinctId": "x",
            "aptabase.sessionId": "y",
            "tasklock.webview.pendingTermination": ["at": 1],
            "CapacitorStorage.other_plugin": "z",
            "tl_tasks": "not under the prefix",
        ]
        for (key, value) in others { defaults.set(value, forKey: key) }

        let removed = store.reset(origin: .web)

        XCTAssertEqual(removed, (try dump("preferences-1.1.json").keys + ["tl_rc_attributes"]).sorted())
        XCTAssertTrue(store.keys().isEmpty)
        let left = defaults.dictionaryRepresentation()
        XCTAssertTrue(left.keys.filter { $0.hasPrefix("CapacitorStorage.tl_") }.isEmpty)
        for key in others.keys {
            XCTAssertNotNil(left[key], "Clear data removed \(key)")
        }
        XCTAssertEqual(store.keys(), [])
        XCTAssertEqual(PreferencesStore(defaults: defaults).keys(), ["other_plugin"])
    }

    func testKeysListsOnlyTheAppsKeys() throws {
        defaults.set("z", forKey: "CapacitorStorage.other_plugin")
        try store.setText("true", forKey: "tl_onboarded", origin: .web)
        try store.setText("1", forKey: "tl_freezes_used", origin: .web)
        XCTAssertEqual(store.keys(), ["tl_freezes_used", "tl_onboarded"])
    }

    // MARK: Each model reads exactly the fields it lists (review note on #65)

    /// Decodes an object that holds every one of the model's `fieldNames` with a valid value and nothing else: nothing may be left over as an unknown field (which would mean the model reads a field it does not list, or lists one it does not read), and writing it back gives exactly those names.
    private func assertReadsExactlyItsFields<T: Codable & Equatable>(
        _ type: T.Type, _ fieldNames: [String], _ json: String,
        unknownFields: (T) -> [String: JSONValue],
        file: StaticString = #filePath, line: UInt = #line
    ) throws {
        guard case .object(let members) = try XCTUnwrap(JSONValue.parse(json), file: file, line: line) else {
            return XCTFail("Not an object", file: file, line: line)
        }
        XCTAssertEqual(Set(members.keys), Set(fieldNames), "The sample must hold every field and no other", file: file, line: line)
        let decoded = try XCTUnwrap(StoredJSON.decode(T.self, json), file: file, line: line)
        XCTAssertEqual(unknownFields(decoded), [:], file: file, line: line)
        guard case .object(let written) = try XCTUnwrap(JSONValue.parse(try StoredJSON.encode(decoded)), file: file, line: line) else {
            return XCTFail("Not written as an object", file: file, line: line)
        }
        XCTAssertEqual(Set(written.keys), Set(fieldNames), file: file, line: line)
    }

    func testToDoReadsExactlyItsFields() throws {
        try assertReadsExactlyItsFields(ToDo.self, ToDo.fieldNames,
            #"{"id":"t","title":"T","completed":false,"date":"2026-12-05","priority":"high","isLocking":true}"#,
            unknownFields: \.unknownFields)
    }

    func testDailyReadsExactlyItsFields() throws {
        try assertReadsExactlyItsFields(Daily.self, Daily.fieldNames,
            #"{"id":"d","title":"D","emoji":"🪥","targetDays":[1],"time":"07:00","isLocking":true,"barcode":"123","completedDates":["2026-12-04"],"frozenDates":["2026-12-03"]}"#,
            unknownFields: \.unknownFields)
    }

    func testHabitReadsExactlyItsFields() throws {
        try assertReadsExactlyItsFields(Habit.self, Habit.fieldNames,
            ##"{"id":"h","title":"H","emoji":"📖","completedDates":["2026-12-04"],"frozenDates":[],"color":"#fff","targetDays":[0,6]}"##,
            unknownFields: \.unknownFields)
    }

    func testScheduledBlockReadsExactlyItsFields() throws {
        try assertReadsExactlyItsFields(ScheduledBlock.self, ScheduledBlock.fieldNames,
            #"{"id":"b","label":"Work","startTime":"09:00","endTime":"17:00","days":[1,2],"enabled":true}"#,
            unknownFields: \.unknownFields)
    }

    func testFocusSessionReadsExactlyItsFields() throws {
        try assertReadsExactlyItsFields(FocusSession.self, FocusSession.fieldNames,
            #"{"id":"f","duration":25,"startedAt":"2026-12-05T10:00:00.000Z","endsAt":"2026-12-05T10:25:00.000Z","completed":false}"#,
            unknownFields: \.unknownFields)
    }

    func testEmergencyPassReadsExactlyItsFields() throws {
        try assertReadsExactlyItsFields(EmergencyPass.self, EmergencyPass.fieldNames,
            #"{"date":"2026-12-05","expiresAt":1764930000000,"uses":2}"#,
            unknownFields: \.unknownFields)
    }

    /// The pass as every build before Premium's extra passes stored it (the fixture): no `uses`, which counts as one, and it is written back without one.
    func testTheOldEmergencyPassFormatReadsAsOneUseAndIsWrittenUnchanged() throws {
        let old = try TaskLockFixture.text(StoredKey.emergencyPass.rawKey)
        let pass = try XCTUnwrap(StoredJSON.decode(EmergencyPass.self, old))
        XCTAssertNil(pass.uses)
        XCTAssertEqual(pass.usesOn(pass.date), 1)
        XCTAssertEqual(pass.usesOn("1999-01-01"), 0)
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(try StoredJSON.encode(pass), old))
    }
}
