import XCTest
import TaskLockKit

/// `PreferencesStore` against a UserDefaults suite of its own: it must keep
/// text where Capacitor Preferences keeps it, under the same name, and touch
/// nothing else.
final class PreferencesStoreTests: XCTestCase {
    private let suiteName = "test.tasklock.preferences-store"
    private var defaults: UserDefaults!
    private var store: PreferencesStore!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
        store = PreferencesStore(defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testTheAppsStoreIsTheOneCapacitorWritesTo() {
        let appStore = PreferencesStore()
        XCTAssertEqual(appStore.prefix, "CapacitorStorage.")
        XCTAssertEqual(appStore.prefix, PreferencesStore.defaultPrefix)
        XCTAssertTrue(appStore.defaults.isEqual(UserDefaults.standard))
    }

    func testStoresTextUnderThePrefixedKey() {
        store.set(#"[{"id":"a1"}]"#, forKey: StoredKey.tasks.rawValue)

        XCTAssertEqual(store.string(forKey: StoredKey.tasks.rawValue), #"[{"id":"a1"}]"#)
        XCTAssertEqual(defaults.string(forKey: "CapacitorStorage.tl_tasks"), #"[{"id":"a1"}]"#)
        XCTAssertTrue(store.contains(StoredKey.tasks.rawValue))
    }

    func testReadsWhatCapacitorWrote() {
        defaults.set("true", forKey: "CapacitorStorage.tl_strict")
        defaults.set("[]", forKey: "CapacitorStorage.tl_habits")

        XCTAssertEqual(store.string(forKey: "tl_strict"), "true")
        XCTAssertEqual(store.string(forKey: StoredKey.habits.rawValue), "[]")
    }

    func testAnAbsentKeyHoldsNothing() {
        XCTAssertNil(store.string(forKey: StoredKey.tasks.rawValue))
        XCTAssertFalse(store.contains(StoredKey.tasks.rawValue))
    }

    func testASlotThatIsNotTextReadsAsItsTextAsInCapacitor() {
        // Capacitor's getter asks for a string, and UserDefaults answers with a
        // number's text, so this store, which asks the same way, does too.
        defaults.set(1, forKey: "CapacitorStorage.tl_freezes_used")
        defaults.set(true, forKey: "CapacitorStorage.tl_strict")

        XCTAssertEqual(store.string(forKey: StoredKey.freezesUsed.rawValue), "1")
        XCTAssertEqual(store.string(forKey: StoredKey.strict.rawValue), "1")
        XCTAssertTrue(store.contains(StoredKey.strict.rawValue))
    }

    func testOverwritingReplacesTheText() {
        store.set("false", forKey: StoredKey.onboarded.rawValue)
        store.set("true", forKey: StoredKey.onboarded.rawValue)
        XCTAssertEqual(store.string(forKey: StoredKey.onboarded.rawValue), "true")
    }

    func testRemovingTakesOutOnlyThatKey() {
        store.set("true", forKey: StoredKey.strict.rawValue)
        store.set(#""en""#, forKey: StoredKey.locale.rawValue)
        store.removeValue(forKey: StoredKey.strict.rawValue)

        XCTAssertNil(store.string(forKey: StoredKey.strict.rawValue))
        XCTAssertEqual(store.string(forKey: StoredKey.locale.rawValue), #""en""#)
    }

    func testKeysListsThisStoresKeysOnlyWithoutThePrefixInOrder() {
        store.set("true", forKey: StoredKey.onboarded.rawValue)
        store.set("[]", forKey: StoredKey.tasks.rawValue)
        store.set("1", forKey: StoredKey.freezesUsed.rawValue)
        defaults.set("another owner's value", forKey: "SomeOtherPluginKey")
        defaults.set("almost the prefix", forKey: "CapacitorStorage_withoutADot")

        XCTAssertEqual(store.keys(), ["tl_freezes_used", "tl_onboarded", "tl_tasks"])
    }

    func testRemovingEverythingLeavesOtherOwnersAlone() {
        store.set("true", forKey: StoredKey.onboarded.rawValue)
        store.set("1", forKey: StoredKey.freezesUsed.rawValue)
        defaults.set("another owner's value", forKey: "SomeOtherPluginKey")
        defaults.set("almost the prefix", forKey: "CapacitorStorage_withoutADot")

        store.removeAll()

        XCTAssertEqual(store.keys(), [])
        XCTAssertEqual(defaults.string(forKey: "SomeOtherPluginKey"), "another owner's value")
        XCTAssertEqual(defaults.string(forKey: "CapacitorStorage_withoutADot"), "almost the prefix")
    }

    func testAnotherPrefixIsAnotherStore() {
        let other = PreferencesStore(defaults: defaults, prefix: "Other.")
        store.set("one", forKey: "k")
        other.set("two", forKey: "k")

        XCTAssertEqual(store.string(forKey: "k"), "one")
        XCTAssertEqual(other.string(forKey: "k"), "two")
        XCTAssertEqual(store.keys(), ["k"])
    }
}
