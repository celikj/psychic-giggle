import CloudKit
import SwiftUI
import TaskLockKit
import UIKit
import XCTest

/// `TaskLockKit` as a whole: the list of persisted keys, and for every key a
/// fixture of real-format JSON that its model reads and writes back as the
/// same JSON.
final class TaskLockKitTests: XCTestCase {

    // MARK: The keys

    func testThereAreFortySevenKeysAndTheFirstReleasesMarkersAreAmongThem() {
        XCTAssertEqual(StoredKey.allCases.count, 47)
        XCTAssertEqual(
            StoredKey.allCases.filter(\.isLegacyMarker).map(\.rawKey),
            ["tl_track_apps_selected", "tl_track_authorized", "tl_track_first_locking"]
        )
        XCTAssertTrue(StoredKey.allCases.allSatisfy { $0.rawKey.hasPrefix("tl_") })
        // The key is the web layer's, spelled without Capacitor's prefix.
        XCTAssertEqual(StoredKey.tasks.rawValue, "tl_tasks")
        XCTAssertEqual(StoredKey.pageSession.rawValue, "tl_page_session")
        XCTAssertEqual(Set(StoredKey.allCases.map(\.rawKey)).count, StoredKey.allCases.count)
    }

    // MARK: The fixtures

    func testEveryKeyHasAFixtureOfItsOwn() throws {
        for key in StoredKey.allCases {
            XCTAssertFalse(try TaskLockFixture.text(key.rawKey).isEmpty, "No fixture for \(key.rawKey)")
        }
    }

    func testEveryFixtureNamesAKeyAndItsModelReadsItAndWritesBackTheSameJSON() throws {
        let names = TaskLockFixture.names
        XCTAssertGreaterThanOrEqual(names.count, StoredKey.allCases.count)
        for name in names {
            let key = try XCTUnwrap(TaskLockFixture.key(of: name), "A fixture names no key: \(name)")
            let text = try TaskLockFixture.text(name)
            try TaskKitAssertions.readsAndWritesBack(text, key: key)
        }
    }

    func testTheFixturesHoldTheValuesTheySayTheyHold() throws {
        let tasks = try XCTUnwrap(StoredJSON.decode([ToDo].self, try TaskLockFixture.text("tl_tasks")))
        XCTAssertEqual(tasks.count, 3)
        XCTAssertEqual(
            tasks[0],
            ToDo(id: "a1f0d2c4-6b7e-4f8a-9c1d-2e3f4a5b6c7d", title: "Send the invoice", completed: false, date: "2026-12-05", priority: .medium, isLocking: true)
        )
        XCTAssertEqual(tasks[1].priority, .low)
        XCTAssertEqual(tasks[2].priority, .high)
        XCTAssertTrue(tasks[1].completed)
        XCTAssertFalse(tasks[1].isLocking)

        let dailies = try XCTUnwrap(StoredJSON.decode([Daily].self, try TaskLockFixture.text("tl_dailies")))
        XCTAssertEqual(dailies.count, 3)
        XCTAssertEqual(dailies[0].time, "21:30")
        XCTAssertEqual(dailies[0].frozenDates, ["2026-12-02"])
        XCTAssertNil(dailies[0].barcode)
        XCTAssertEqual(dailies[0].completedDates, ["2026-12-03", "2026-12-04"])
        XCTAssertEqual(dailies[1].barcode, "4006381333931")
        XCTAssertNil(dailies[1].frozenDates)
        XCTAssertEqual(dailies[1].targetDays, [1, 3, 5])
        XCTAssertNil(dailies[2].time)
        XCTAssertEqual(dailies[2].completedDates, [])

        let habits = try XCTUnwrap(StoredJSON.decode([Habit].self, try TaskLockFixture.text("tl_habits")))
        XCTAssertEqual(habits.count, 2)
        XCTAssertNil(habits[0].frozenDates)
        XCTAssertEqual(habits[1].frozenDates, ["2026-12-01"])
        XCTAssertEqual(habits[0].color, "#FF6B35")

        let schedules = try XCTUnwrap(StoredJSON.decode([ScheduledBlock].self, try TaskLockFixture.text("tl_schedules")))
        XCTAssertEqual(schedules.count, 2)
        XCTAssertEqual(schedules[0].label, "Work hours")
        XCTAssertTrue(schedules[0].enabled)
        XCTAssertEqual(schedules[1].days, [0, 6])
        XCTAssertFalse(schedules[1].enabled)

        XCTAssertEqual(
            StoredJSON.decode(FocusSession.self, try TaskLockFixture.text("tl_focus")),
            FocusSession(id: "c8b7d9f1-3a5c-4b0e-8c3f-6d8e9f0a1b2c", duration: 25, startedAt: "2026-12-05T08:00:00.000Z", endsAt: "2026-12-05T08:25:00.000Z", completed: false)
        )
        XCTAssertEqual(
            StoredJSON.decode(FocusTelemetryMarker.self, try TaskLockFixture.text("tl_focus_telemetry")),
            FocusTelemetryMarker(id: "c8b7d9f1-3a5c-4b0e-8c3f-6d8e9f0a1b2c", ended: false)
        )
        XCTAssertEqual(
            StoredJSON.decode(EmergencyPass.self, try TaskLockFixture.text("tl_emergency_pass")),
            EmergencyPass(date: "2026-12-05", expiresAt: 1_765_231_800_000)
        )
        XCTAssertEqual(StoredJSON.decode(Int.self, try TaskLockFixture.text("tl_freezes_used")), 1)
        XCTAssertEqual(StoredJSON.decode(String.self, try TaskLockFixture.text("tl_freeze_month")), "2026-12")

        for name in ["tl_strict", "tl_screentime_enabled", "tl_onboarded", "tl_starter_done", "tl_onboarding_paywall_shown",
                     "tl_notif_prompted", "tl_quickstart_dailies_hidden", "tl_notifications_enabled"] {
            XCTAssertEqual(StoredJSON.decode(Bool.self, try TaskLockFixture.text(name)), true, name)
        }
        for name in ["tl_first_unlock_paywall_shown", "tl_quickstart_habits_hidden"] {
            XCTAssertEqual(StoredJSON.decode(Bool.self, try TaskLockFixture.text(name)), false, name)
        }

        XCTAssertEqual(StoredJSON.decode(AppLocale.self, try TaskLockFixture.text("tl_locale")), .en)
        XCTAssertEqual(StoredJSON.decode(ShieldThemeId.self, try TaskLockFixture.text("tl_shield_theme"))?.rawValue, "ocean")
        XCTAssertEqual(StoredJSON.decode(String.self, try TaskLockFixture.text("tl_shield_message")), "Back to it.")
        XCTAssertEqual(StoredJSON.decode(String.self, try TaskLockFixture.text("tl_last_backup")), "2026-12-05T09:00:00.000Z")
        XCTAssertEqual(StoredJSON.decode([String].self, try TaskLockFixture.text("tl_telemetry_once")), ["first_block_created", "first_shield_applied"])
        XCTAssertEqual(StoredJSON.decode(String.self, try TaskLockFixture.text("tl_install_date")), "2026-11-28")
        XCTAssertEqual(StoredJSON.decode(String.self, try TaskLockFixture.text("tl_install_date.pre")), "pre")
        XCTAssertEqual(
            StoredJSON.decode(UsageState.self, try TaskLockFixture.text("tl_usage_stats")),
            UsageState(lastOpenAt: 1_765_231_200_000, day: "2026-12-05", opensToday: 3, activeDays: 4)
        )
        // The first release's markers: this build only asks that they are there.
        XCTAssertEqual(StoredJSON.decode(Bool.self, try TaskLockFixture.text("tl_track_first_locking")), true)
        XCTAssertEqual(StoredJSON.decode(FirstLockingMarker.self, try TaskLockFixture.text("tl_first_locking")), FirstLockingMarker(userSet: true))

        // The keys P1-17 added.
        XCTAssertTrue(DismissReasonAsked.isAsked(try TaskLockFixture.text("tl_paywall_reason_asked")))
        XCTAssertEqual(try StoredJSON.encode(DismissReasonAsked.asked), try TaskLockFixture.text("tl_paywall_reason_asked"))
        XCTAssertEqual(
            RevenueAttributesState.reading(try TaskLockFixture.text("tl_rc_attributes")),
            RevenueAttributesState(
                sent: ["tl_onboarding": "completed", "tl_first_item": "typed", "tl_try_now": "started", "tl_install_week": "2026-W48"],
                pending: ["tl_first_shield": "tasks"]
            )
        )
        XCTAssertEqual(
            RevenueAttributesState.reading(try TaskLockFixture.text("tl_rc_attributes.pre")),
            RevenueAttributesState(sent: ["tl_install_week": "pre"], pending: [:])
        )
        XCTAssertEqual(
            ReviewPromptState.reading(try TaskLockFixture.text("tl_review_prompt")),
            ReviewPromptState(unlockDays: 4, lastUnlockDay: "2026-12-04", lastRequestedAt: 1_765_231_200_000, lastRequestedVersion: "1.1.0")
        )
        XCTAssertEqual(ReviewPromptState.reading(try TaskLockFixture.text("tl_review_prompt.fresh")), ReviewPromptState.empty)
    }

    func testTheReviewStateIsWrittenWithEveryFieldAsTheWebLayerWritesIt() throws {
        // `JSON.stringify` writes a field that holds nothing as `null`, never leaves it out.
        let written = try StoredJSON.encode(ReviewPromptState.empty)
        XCTAssertEqual(written, #"{"lastRequestedAt":null,"lastRequestedVersion":null,"lastUnlockDay":null,"unlockDays":0,"v":1}"#)
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(written, try TaskLockFixture.text("tl_review_prompt.fresh")))
    }

    func testAKeyWithNothingInItReadsAsNoValue() throws {
        for name in ["tl_focus.null", "tl_focus_telemetry.null", "tl_emergency_pass.null", "tl_last_backup.null"] {
            XCTAssertEqual(try TaskLockFixture.text(name), "null", name)
        }
    }

    func testWritingIsStable() throws {
        // Written twice, the same value gives the same text, with keys in alphabetical order.
        let text = try TaskLockFixture.text("tl_page_session")
        let once = try StoredJSON.encode(try XCTUnwrap(PageSessionRecord.reading(text)))
        let twice = try StoredJSON.encode(try XCTUnwrap(PageSessionRecord.reading(once)))
        XCTAssertEqual(once, twice)
        XCTAssertTrue(once.hasPrefix(#"{"aliveAt":"#), once)
        XCTAssertTrue(once.contains(#""ui":{"tab":"dailies"}"#), once)

        let tasks = try StoredJSON.encode(try XCTUnwrap(StoredJSON.decode([ToDo].self, try TaskLockFixture.text("tl_tasks"))))
        XCTAssertTrue(tasks.hasPrefix(#"[{"completed":false,"date":"2026-12-05","id":""#), tasks)
    }
}

// MARK: - Motion (P3-07)

/// The motion vocabulary's pure parts: the raw values the screens' springs
/// and durations are built from (a silent retune shows here), and the Reduce
/// Motion gate as a pure function of its flag. The springs and modifiers
/// themselves are SwiftUI: their feel is the device list's.
final class MotionTests: XCTestCase {
    func testTheRawValuesAreWhatThePassChose() {
        // The springs: the web `celebrate` overshoot, and the slides.
        XCTAssertEqual(Motion.pressSeconds, 0.5)
        XCTAssertEqual(Motion.pressBounce, 0.3, accuracy: 0.0001)
        XCTAssertEqual(Motion.slideSeconds, 0.3)
        XCTAssertEqual(Motion.slideBounce, 0, accuracy: 0.0001)
        // The durations, each the web class or behaviour it replaces.
        XCTAssertEqual(Motion.quickSeconds, 0.15)
        XCTAssertEqual(Motion.settleSeconds, 0.2)
        XCTAssertEqual(Motion.easeSeconds, 0.25)
        XCTAssertEqual(Motion.fillSeconds, 0.7)
        XCTAssertEqual(Motion.ringSweepSeconds, 0.4)
        XCTAssertEqual(Motion.ringSettleSeconds, 0.4)
    }

    /// Checking off a to-do: the check lands during the hold, the ring ends with the row, and it is all over within half a second.
    func testTheCompletionMomentIsInStepAndShort() {
        XCTAssertEqual(Motion.checkSeconds, 0.2)
        XCTAssertEqual(Motion.checkBounce, 0.5, accuracy: 0.0001)
        XCTAssertEqual(Motion.completeHoldSeconds, 0.2)
        let whole = Motion.completeHoldSeconds + Motion.settleSeconds
        XCTAssertLessThanOrEqual(Motion.checkSeconds, Motion.completeHoldSeconds)
        XCTAssertEqual(whole, Motion.ringSweepSeconds, accuracy: 0.0001)
        XCTAssertLessThan(whole, 0.5)
        XCTAssertNil(Motion.adjusted(Motion.check, reduceMotion: true))
        XCTAssertNil(Motion.adjusted(Motion.complete, reduceMotion: true))
        // The celebration follows the row, and its padlock opens after the card began to appear.
        XCTAssertGreaterThan(Motion.unlockOpenSeconds, whole)
        XCTAssertNil(Motion.adjusted(Motion.unlock, reduceMotion: true))
    }

    func testReduceMotionDropsTheAnimationAndOtherwiseKeepsIt() {
        // With Reduce Motion on, every animation becomes nil: the caller's
        // `.animation(nil, value:)` (or `withAnimation(nil)`) makes the change
        // a plain one and skips the transition under it.
        XCTAssertNil(Motion.adjusted(Motion.press, reduceMotion: true))
        XCTAssertNil(Motion.adjusted(Motion.slide, reduceMotion: true))
        XCTAssertNil(Motion.adjusted(.easeInOut(duration: Motion.fillSeconds), reduceMotion: true))
        // With it off, the animation passes through as it is (`Animation` is
        // not `Equatable`, so presence is what the test holds).
        XCTAssertNotNil(Motion.adjusted(Motion.press, reduceMotion: false))
        XCTAssertNotNil(Motion.adjusted(Motion.slide, reduceMotion: false))
        XCTAssertNotNil(Motion.adjusted(.easeInOut(duration: Motion.settleSeconds), reduceMotion: false))
    }

    /// The calendar strip's scroll is one of the vocabulary (the final audit's F20): an animation, gated by Reduce Motion like the rest.
    func testTheStripSScrollIsOfTheVocabularyAndGated() {
        XCTAssertNotNil(Motion.adjusted(Motion.scroll, reduceMotion: false))
        XCTAssertNil(Motion.adjusted(Motion.scroll, reduceMotion: true))
    }
}

// MARK: - Appearance (P3-10)

/// `tl_appearance`: the stored text read as a choice, System for anything else, and the mapping to the window's style and SwiftUI's colour scheme.
final class AppearanceChoiceTests: XCTestCase {
    private let suite = "test.tasklock.appearance"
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

    func testTheThreeValuesReadAsThemselves() {
        XCTAssertEqual(AppearanceChoice.parse("\"system\""), .system)
        XCTAssertEqual(AppearanceChoice.parse("\"light\""), .light)
        XCTAssertEqual(AppearanceChoice.parse("\"dark\""), .dark)
        XCTAssertEqual(AppearanceChoice.allCases.map(\.rawValue), ["system", "light", "dark"])
        XCTAssertEqual(StoredKey.appearance.rawValue, "tl_appearance")
        XCTAssertEqual(AppearanceChoice.parse(try? TaskLockFixture.text(StoredKey.appearance.rawKey)), .light)
    }

    /// The default is System, for a new install and an upgrade alike; anything unreadable or unknown is System too.
    func testAbsentUnreadableAndUnknownValuesReadAsSystem() {
        XCTAssertEqual(AppearanceChoice.fallback, .system)
        for text in [nil, "", "null", "\"\"", "\"Dark\"", "\"sepia\"", "dark", "true", "1", "{\"mode\":\"dark\"}", "[\"dark\"]", "not json"] as [String?] {
            XCTAssertEqual(AppearanceChoice.parse(text), .system, String(describing: text))
        }
    }

    func testTheStoreReadsSystemUntilAChoiceIsWrittenAndUnknownTextIsLeftAsItIs() throws {
        XCTAssertEqual(AppearanceChoice.read(in: store), .system)
        try AppearanceChoice.write(.light, in: store)
        XCTAssertEqual(try store.text(forKey: StoredKey.appearance.rawKey), "\"light\"")
        XCTAssertEqual(AppearanceChoice.read(in: store), .light)
        try store.setText("\"sepia\"", forKey: StoredKey.appearance.rawKey, origin: .native)
        XCTAssertEqual(AppearanceChoice.read(in: store), .system)
        XCTAssertEqual(try store.text(forKey: StoredKey.appearance.rawKey), "\"sepia\"", "reading never rewrites")
    }

    /// The data of both earlier releases has no `tl_appearance`: an upgrade follows the system.
    func testTheEarlierReleasesDataReadsAsSystem() throws {
        for name in ["preferences-1.0.json", "preferences-1.1.json"] {
            let dump = try XCTUnwrap(JSONSerialization.jsonObject(with: try SharedFixture.data(named: name)) as? [String: String], name)
            XCTAssertNil(dump[StoredKey.appearance.rawKey], name)
            for (key, text) in dump {
                try store.setText(text, forKey: key, origin: .web)
            }
            XCTAssertEqual(AppearanceChoice.read(in: store), .system, name)
            _ = store.reset(origin: .native)
        }
    }

    func testTheChoiceMapsToTheWindowsStyleAndTheColourScheme() {
        XCTAssertEqual(AppearanceChoice.system.interfaceStyle, .unspecified)
        XCTAssertEqual(AppearanceChoice.light.interfaceStyle, .light)
        XCTAssertEqual(AppearanceChoice.dark.interfaceStyle, .dark)
        XCTAssertNil(AppearanceChoice.system.colorScheme)
        XCTAssertEqual(AppearanceChoice.light.colorScheme, .light)
        XCTAssertEqual(AppearanceChoice.dark.colorScheme, .dark)
    }
}

// MARK: - The Appearance, mirrored for the widget (P3-10b)

/// `WidgetAppearance` (ios/App/Shared/TaskLockShared.swift): the App Group's copy of `tl_appearance` the widget reads.
/// Each test runs on its own suite, never the App Group itself.
final class WidgetAppearanceMirrorTests: XCTestCase {
    private let suite = "test.tasklock.widget-appearance"
    private let storeSuite = "test.tasklock.widget-appearance.store"
    private var group: UserDefaults!
    private var defaults: UserDefaults!
    private var store: PersistedStore!

    override func setUp() {
        super.setUp()
        group = UserDefaults(suiteName: suite)
        group.removePersistentDomain(forName: suite)
        defaults = UserDefaults(suiteName: storeSuite)
        defaults.removePersistentDomain(forName: storeSuite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
    }

    override func tearDown() {
        group.removePersistentDomain(forName: suite)
        defaults.removePersistentDomain(forName: storeSuite)
        super.tearDown()
    }

    /// The app hands over `AppearanceChoice`'s raw values: each must name the same choice in the mirror.
    func testEveryChoiceOfTheAppHasTheSameValueInTheMirror() {
        XCTAssertEqual(AppearanceChoice.allCases.map(\.rawValue), WidgetAppearance.allCases.map(\.rawValue))
        for choice in AppearanceChoice.allCases {
            XCTAssertEqual(WidgetAppearance.parse(choice.rawValue).rawValue, choice.rawValue)
        }
        XCTAssertEqual(WidgetAppearance.storageKey, "tasklock.appearance")
    }

    /// Absent (every install before P3-10b, a fresh one, a reset) and unreadable values read as System: the widget follows the iPhone.
    func testAbsentAndUnreadableValuesReadAsSystem() {
        XCTAssertEqual(WidgetAppearance.load(from: group), .system)
        XCTAssertEqual(WidgetAppearance.load(from: nil), .system)
        for raw in [nil, "", "Dark", "LIGHT", "sepia", "\"dark\"", " light"] as [String?] {
            XCTAssertEqual(WidgetAppearance.parse(raw), .system, String(describing: raw))
        }
        group.set(Data("dark".utf8), forKey: WidgetAppearance.storageKey)
        XCTAssertEqual(WidgetAppearance.load(from: group), .system, "a value of another type")
        group.set(true, forKey: WidgetAppearance.storageKey)
        XCTAssertEqual(WidgetAppearance.load(from: group), .system, "a value of another type")
    }

    /// Light and Dark are stored as their raw value, System as no value; the result says whether the widget must reload.
    func testSavingStoresTheRawValueAndSystemAsNoValue() {
        XCTAssertTrue(WidgetAppearance.save(.light, to: group))
        XCTAssertEqual(group.string(forKey: WidgetAppearance.storageKey), "light")
        XCTAssertEqual(WidgetAppearance.load(from: group), .light)
        XCTAssertFalse(WidgetAppearance.save(.light, to: group), "no change, no reload")
        XCTAssertTrue(WidgetAppearance.save(.dark, to: group))
        XCTAssertEqual(group.string(forKey: WidgetAppearance.storageKey), "dark")
        XCTAssertTrue(WidgetAppearance.save(.system, to: group))
        XCTAssertNil(group.object(forKey: WidgetAppearance.storageKey))
        XCTAssertEqual(WidgetAppearance.load(from: group), .system)
        XCTAssertFalse(WidgetAppearance.save(.system, to: group), "no change, no reload")
        XCTAssertFalse(WidgetAppearance.save(.dark, to: nil), "no App Group, nothing saved")
    }

    /// What `AppDelegate.applyAppearance` does on each change of `tl_appearance`, a "Reset app data" included: the reset
    /// removes the key, which reads as System, and System is mirrored as no value, as on a fresh install.
    func testTheMirrorFollowsTheSettingAndAResetClearsIt() throws {
        func applied() -> Bool { WidgetAppearance.mirror(AppearanceChoice.read(in: store).rawValue, to: group) }

        XCTAssertFalse(applied(), "a fresh install: System, nothing to store")
        XCTAssertNil(group.object(forKey: WidgetAppearance.storageKey))

        try AppearanceChoice.write(.dark, in: store)
        XCTAssertTrue(applied())
        XCTAssertEqual(WidgetAppearance.load(from: group), .dark)

        try AppearanceChoice.write(.light, in: store)
        XCTAssertTrue(applied())
        XCTAssertEqual(WidgetAppearance.load(from: group), .light)

        XCTAssertTrue(store.reset(origin: .native).contains(StoredKey.appearance.rawKey))
        XCTAssertTrue(applied())
        XCTAssertNil(group.object(forKey: WidgetAppearance.storageKey))
        XCTAssertEqual(WidgetAppearance.load(from: group), .system)

        try store.setText("\"sepia\"", forKey: StoredKey.appearance.rawKey, origin: .native)
        XCTAssertFalse(applied(), "an unknown stored value is System: still nothing stored")
        XCTAssertNil(group.object(forKey: WidgetAppearance.storageKey))
        XCTAssertFalse(WidgetAppearance.mirror("sepia", to: group))
    }
}

// MARK: - The palette (P3-10)

/// Each token's dark value is what the screens drew before P3-10 (the literals and system colours they replaced), and its light value is the one the palette names.
final class PaletteTests: XCTestCase {
    private let dark = UITraitCollection(userInterfaceStyle: .dark)
    private let light = UITraitCollection(userInterfaceStyle: .light)

    /// The literals the screens' theme enums held, `Color(red: r / 255, …)`, by token.
    private let previousDarkLiterals: [PaletteToken: (Int, Int, Int)] = [
        .accent: (255, 107, 53),   // ShellTheme, TasksTheme, ItemsTheme, StatsTheme
        .accentText: (255, 107, 53), // the same accent where it was small text
        .glow: (255, 153, 51),     // the paywall badge: Color(red: 1, green: 0.6, blue: 0.2)
        .orange: (249, 115, 22),   // SettingsTheme.orange
        .done: (52, 211, 153),     // ShellTheme, TasksTheme, BlockerTheme.green, ItemsTheme.barcode, StatsTheme
        .warning: (245, 158, 11),  // TasksTheme
        .danger: (239, 68, 68),    // ShellTheme, TasksTheme, ItemsTheme
        .streak: (251, 146, 60),   // ItemsTheme
        .sky: (56, 189, 248),      // the streak toast, ItemsTheme.time and .frozen, SettingsTheme
        .amber: (251, 191, 36),    // BlockerTheme, StatsTheme, the habits gradient
        .purple: (168, 85, 247),   // BlockerTheme
        .muted: (107, 114, 128),   // TasksTheme's low priority
        .onAccent: (255, 255, 255), // `.white` on a fill
        // The house (P3-22): the first run's own, the same in both appearances.
        .house: (0x0B, 0x09, 0x08),
        .houseRaised: (0x1C, 0x19, 0x17),
        .houseScreen: (0xF4, 0xF3, 0xF0),
    ]

    /// The system colours the screens used, by token.
    private let previousDarkSystemColours: [PaletteToken: UIColor] = [
        .page: .systemBackground,
        .groupedPage: .systemGroupedBackground,
        .surface: .secondarySystemBackground,
        .card: .secondarySystemGroupedBackground,
        .inset: .tertiarySystemBackground,
        .control: .tertiarySystemFill,
        .mark: .tertiarySystemFill,
        .alert: .systemRed,        // `.red` on error lines and the reset row
        .caution: .systemOrange,   // `.orange` on the starter's Premium tag
    ]

    private func rgba(_ color: UIColor) -> [Int] {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        XCTAssertTrue(color.getRed(&r, green: &g, blue: &b, alpha: &a))
        return [r, g, b, a].map { Int(($0 * 255).rounded()) }
    }

    func testEveryTokenIsInOneTable() {
        XCTAssertEqual(Set(previousDarkLiterals.keys).union(previousDarkSystemColours.keys), Set(PaletteToken.allCases))
        XCTAssertTrue(Set(previousDarkLiterals.keys).isDisjoint(with: previousDarkSystemColours.keys))
    }

    func testTheDarkValuesAreThePreviousLiterals() {
        for (token, (r, g, b)) in previousDarkLiterals {
            XCTAssertEqual(token.dark, .rgb(PaletteRGB(UInt32(r << 16 | g << 8 | b))), "\(token)")
            XCTAssertEqual(rgba(token.uiColor.resolvedColor(with: dark)), [r, g, b, 255], "\(token)")
        }
    }

    func testTheDarkNeutralsAreThePreviousSystemColours() {
        let elevated = dark.modifyingTraits { $0.userInterfaceLevel = .elevated }
        let contrast = dark.modifyingTraits { $0.accessibilityContrast = .high }
        for (token, system) in previousDarkSystemColours {
            for traits in [dark, elevated, contrast] {
                XCTAssertEqual(rgba(token.uiColor.resolvedColor(with: traits)), rgba(system.resolvedColor(with: traits)), "\(token)")
            }
        }
    }

    func testTheLightValues() {
        let expected: [PaletteToken: UInt32] = [
            .page: 0xE6E2DA, .groupedPage: 0xE6E2DA, .inset: 0xDED9CF, .control: 0xEAE6DF, .mark: 0xCFC8BC, .surface: 0xFFFFFF, .card: 0xFFFFFF,
            .accent: 0xCC400B, .accentText: 0xA03608, .alert: 0xB91C1C, .caution: 0x92400E, .glow: 0xEA580C, .orange: 0xEA580C, .done: 0x046C4E, .warning: 0x92400E,
            .danger: 0xB91C1C, .streak: 0x9A3412, .sky: 0x075985, .amber: 0x92400E, .purple: 0x7E22CE,
            .muted: 0x4B5160, .onAccent: 0xFFFFFF,
            .house: 0x0B0908, .houseRaised: 0x1C1917, .houseScreen: 0xF4F3F0,
        ]
        XCTAssertEqual(Set(expected.keys), Set(PaletteToken.allCases))
        for (token, hex) in expected {
            XCTAssertEqual(token.light, PaletteRGB(hex), "\(token)")
            let rgb = PaletteRGB(hex)
            XCTAssertEqual(rgba(token.uiColor.resolvedColor(with: light)), [Int(rgb.red), Int(rgb.green), Int(rgb.blue), 255], "\(token)")
        }
        XCTAssertEqual(PaletteText.lightSecondary, PaletteRGB(0x45434A))
        XCTAssertEqual(PaletteText.lightTertiary, PaletteRGB(0x55535A))
    }

    /// WCAG 2 contrast: every token that colours text at least 4.5:1 on the light page and on a light card; the accent fill, which carries icons and white labels, at least 3:1.
    func testTheLightTextTokensPassAA() {
        func luminance(_ c: PaletteRGB) -> Double {
            func channel(_ v: UInt8) -> Double {
                let s = Double(v) / 255
                return s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * channel(c.red) + 0.7152 * channel(c.green) + 0.0722 * channel(c.blue)
        }
        func ratio(_ a: PaletteRGB, _ b: PaletteRGB) -> Double {
            let (x, y) = (luminance(a), luminance(b))
            return (max(x, y) + 0.05) / (min(x, y) + 0.05)
        }
        // P3-26: the dark ranks, on black, on a card and on a sheet's card.
        for colour in [PaletteText.darkSecondary, PaletteText.darkTertiary] {
            for background in [PaletteRGB(0x000000), PaletteRGB(0x1C1C1E), PaletteRGB(0x2C2C2E)] {
                XCTAssertGreaterThanOrEqual(ratio(colour, background), 4.5, "\(colour) on \(background)")
            }
        }
        let backgrounds = [PaletteToken.page.light, PaletteToken.card.light]
        // P3-26: a card stands out from the page, and an empty mark from the card.
        XCTAssertGreaterThanOrEqual(ratio(PaletteToken.card.light, PaletteToken.page.light), 1.25)
        XCTAssertGreaterThanOrEqual(ratio(PaletteToken.mark.light, PaletteToken.card.light), 1.6)
        // The inset box differs from the page it sits on, and its secondary and tertiary text stay at AA.
        XCTAssertNotEqual(PaletteToken.inset.light, PaletteToken.page.light)
        XCTAssertNotEqual(PaletteToken.inset.light, PaletteToken.card.light)
        for colour in [PaletteText.lightSecondary, PaletteText.lightTertiary] {
            XCTAssertGreaterThanOrEqual(ratio(colour, PaletteToken.inset.light), 4.5, "\(colour) on inset")
            XCTAssertGreaterThanOrEqual(ratio(colour, PaletteToken.control.light), 4.5, "\(colour) on a control")
        }
        let textTokens: [PaletteToken] = [.accentText, .done, .warning, .danger, .alert, .caution, .streak, .sky, .amber, .purple, .muted]
        let text: [PaletteRGB] = [PaletteText.lightSecondary, PaletteText.lightTertiary] + textTokens.map(\.light)
        for background in backgrounds {
            for colour in text {
                XCTAssertGreaterThanOrEqual(ratio(colour, background), 4.5, "\(colour) on \(background)")
            }
            XCTAssertGreaterThanOrEqual(ratio(PaletteToken.accent.light, background), 3.0)
        }
        // White on the accent and status fills.
        for fill in [PaletteToken.accent, .done, .danger] {
            XCTAssertGreaterThanOrEqual(ratio(PaletteToken.onAccent.light, fill.light), 4.5, "\(fill)")
        }
    }

    @MainActor
    func testTheTextRanksFollowTheAppearance() {
        let expected: [(PaletteText.Rank, ColorScheme, PaletteRGB)] = [
            (.secondary, .light, PaletteText.lightSecondary), (.secondary, .dark, PaletteText.darkSecondary),
            (.secondaryColor, .light, PaletteText.lightSecondary), (.secondaryColor, .dark, PaletteText.darkSecondary),
            (.tertiary, .light, PaletteText.lightTertiary), (.tertiary, .dark, PaletteText.darkTertiary),
        ]
        for (rank, scheme, colour) in expected {
            var environment = EnvironmentValues()
            environment.colorScheme = scheme
            XCTAssertEqual(PaletteText(rank: rank).resolve(in: environment), Color(uiColor: colour.uiColor), "\(rank) in \(scheme)")
        }
    }

    /// The first run's house (P3-22): the same in both appearances, and its text passes AA on every surface it is drawn on. The accent, done and alert are the dark values, since the first run's cover is shown in the dark style.
    func testTheHouseIsTheSameInBothAppearancesAndItsTextPassesAA() {
        func luminance(_ c: PaletteRGB) -> Double {
            func channel(_ v: UInt8) -> Double {
                let s = Double(v) / 255
                return s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * channel(c.red) + 0.7152 * channel(c.green) + 0.0722 * channel(c.blue)
        }
        func ratio(_ a: PaletteRGB, _ b: PaletteRGB) -> Double {
            let (x, y) = (luminance(a), luminance(b))
            return (max(x, y) + 0.05) / (min(x, y) + 0.05)
        }
        for token in [PaletteToken.house, .houseRaised, .houseScreen] {
            guard case .rgb(let fixed) = token.dark else { return XCTFail("\(token): the house is a fixed colour") }
            XCTAssertEqual(token.light, fixed, "\(token): not the same in light")
        }
        let house = PaletteToken.house.light
        let raised = PaletteToken.houseRaised.light
        let screen = PaletteToken.houseScreen.light
        XCTAssertGreaterThanOrEqual(ratio(screen, house), 7, "text on the house")
        XCTAssertGreaterThanOrEqual(ratio(house, screen), 7, "a button's text on the screen")
        XCTAssertGreaterThanOrEqual(ratio(screen, raised), 7, "text on a row")
        XCTAssertNotEqual(house, raised, "a row must stand out from the house")
        /// The token as the first run's cover draws it: its dark value.
        func asDrawn(_ token: PaletteToken) -> PaletteRGB {
            let a = rgba(token.uiColor.resolvedColor(with: dark))
            return PaletteRGB(UInt32(a[0] << 16 | a[1] << 8 | a[2]))
        }
        for token in [PaletteToken.accent, .done, .glow, .alert] {
            XCTAssertGreaterThanOrEqual(ratio(asDrawn(token), house), 4.5, "\(token) as text on the house")
        }
        // The check of a chosen row: the house on the accent.
        XCTAssertGreaterThanOrEqual(ratio(house, asDrawn(.accent)), 4.5, "a check on the accent")
    }
}

// MARK: - Screenshots, on demand

/// Draws the kit's screens into PNG files for a person to look at. It runs
/// only when the run names a folder in `SCREENSHOT_DIR`: the "Screenshots"
/// workflow passes `TEST_RUNNER_SCREENSHOT_DIR`, and xcodebuild hands it to
/// the test without the prefix. Everywhere else it is skipped. It asserts
/// nothing about the look.
///
/// The App target cannot run on a simulator (no Screen Time frameworks
/// there), but these screens live in the kit. Each one is drawn with sample
/// items, in light and dark, twice: once at a phone's size, and once tall
/// enough to show the whole scroll.
@MainActor
final class ScreenshotTests: XCTestCase {
    private let suite = "ScreenshotTests"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var telemetry: Telemetry!
    /// A stand-in for the display name, which the app takes from `AppBrand.displayName` (the name itself is never written in code).
    private let appName = "App"

    private var folder: URL? {
        guard let path = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    override func setUp() async throws {
        try await super.setUp()
        guard folder != nil else { throw XCTSkip("SCREENSHOT_DIR is not set: screenshots are taken on demand only.") }
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        telemetry = Telemetry(store: store, makeTransport: { FakeCaptureTransport() })
        _ = telemetry.configure(Telemetry.Config(aptabaseKey: "", isDebug: false, appVersion: "1.1.0", postHogKey: "", context: .nothingKnown))
        try seed()
    }

    override func tearDown() async throws {
        defaults?.removePersistentDomain(forName: suite)
        try await super.tearDown()
    }

    /// Items like the ones on the device screenshot of 2026-12-11, with titles long enough to test wrapping.
    private func seed() throws {
        let now = Date()
        func day(_ ago: Int) -> String {
            TasksFormat.localDay(Calendar.current.date(byAdding: .day, value: -ago, to: now)!)
        }
        let everyDay = [0, 1, 2, 3, 4, 5, 6]
        // Lists are written as the stored text, as the model tests seed them (`write` refuses a list key).
        try store.setText(StoredJSON.encode([
            Daily(id: "d1", title: "Read 10 pages before bed", emoji: "📖", targetDays: everyDay, time: "22:00", isLocking: true, completedDates: [day(1), day(5)], frozenDates: [day(4)]),
            Daily(id: "d2", title: "Make the bed", emoji: "🛏️", targetDays: everyDay, time: "08:00", isLocking: false, completedDates: [day(1)]),
            Daily(id: "d3", title: "Take vitamins with breakfast", emoji: "💊", targetDays: everyDay, time: "09:00", isLocking: true, barcode: "4006381333931", completedDates: [day(1)]),
        ]), forKey: StoredKey.dailies.rawValue, origin: .web)
    }

    func testDailies() async throws {
        let model = DailiesModel(store: store, telemetry: telemetry)
        try await shoot("dailies", tall: 1400) { DailiesScreen(model: model, appName: self.appName) }
    }

    /// P3-19's tabs: Today (the dailies segment; the to-dos screen is the App target's, not drawable here), Blocks, Stats and Sleep. Profile is `testSettings`.
    func testTabs() async throws {
        let dailies = DailiesModel(store: store, telemetry: telemetry)
        try await shoot("today", tall: 1400) {
            TodayScreen(section: .constant(.dailies), label: { $0 == .dailies ? "Dailies" : "To-Dos" }) {
                DailiesScreen(model: dailies, appName: self.appName)
            } tasks: {
                Color.clear
            }
        }
        let blocker = BlockerModel(store: store, telemetry: telemetry, appName: appName, onMac: false)
        let engagement = EngagementModel(store: store, telemetry: telemetry)
        try await shoot("blocks", tall: 2200) { BlocksScreen(model: blocker, engagement: engagement) }
        try await shoot("sleep", tall: 900) { SleepScreen(model: blocker) }
        let reminders = ReminderScheduler(store: store, center: QuietReminderCenter(), telemetry: telemetry)
        let stats = SettingsModel(
            store: store, reminders: reminders, telemetry: telemetry,
            appName: appName, premiumName: appName + " Premium", version: "1.1.0",
            links: SettingsLinks(privacyPolicy: URL(string: "https://example.test/privacy")!, termsOfUse: URL(string: "https://example.test/terms")!, manageSubscription: URL(string: "https://example.test/manage")!),
            isPremium: { false }
        )
        stats.engagement = engagement
        try await shoot("stats", tall: 1400) { StatsTabScreen(model: stats) }
    }

    func testBlocker() async throws {
        let today = TasksFormat.localDay(Date())
        try store.setText(StoredJSON.encode([
            ToDo(id: "t1", title: "Reply to the landlord about the lease", completed: false, date: today, priority: .high, isLocking: true),
            ToDo(id: "t2", title: "Send the invoice", completed: true, date: today, priority: .medium, isLocking: true),
            ToDo(id: "t3", title: "Buy milk", completed: false, date: today, priority: .low, isLocking: false),
        ]), forKey: StoredKey.tasks.rawValue, origin: .web)
        let model = BlockerModel(store: store, telemetry: telemetry, appName: appName)
        try await shoot("blocker", tall: 2000) { BlockerScreen(model: model) }
    }

    func testSettings() async throws {
        let reminders = ReminderScheduler(store: store, center: QuietReminderCenter(), telemetry: telemetry)
        let links = SettingsLinks(
            privacyPolicy: URL(string: "https://example.test/privacy")!,
            termsOfUse: URL(string: "https://example.test/terms")!,
            manageSubscription: URL(string: "https://example.test/manage")!
        )
        let model = SettingsModel(
            store: store, reminders: reminders, telemetry: telemetry,
            appName: appName, premiumName: appName + " Premium", version: "1.1.0", links: links,
            isPremium: { false }
        )
        try await shoot("settings", tall: 3200) { SettingsScreen(model: model) }
        try await shoot("settings-block-screen", tall: 1200) { NavigationStack { SettingsBlockScreenPage(model: model) } }
        try await shoot("settings-backup", tall: 1200) { NavigationStack { SettingsBackupPage(model: model) } }
        try await shoot("settings-about", tall: 1200) { NavigationStack { SettingsAboutPage(model: model) } }
        // The billing banner, in both states (a renewal payment that failed).
        for (name, state) in [("settings-billing-grace", BillingIssueState.inGracePeriod), ("settings-billing-lapsed", .lapsed)] {
            let billing = SettingsModel(
                store: store, reminders: reminders, telemetry: telemetry,
                appName: appName, premiumName: appName + " Premium", version: "1.1.0", links: links,
                isPremium: { state == .inGracePeriod }, billingIssue: { state }
            )
            try await shoot(name, tall: 1400) { SettingsScreen(model: billing) }
        }
    }

    // MARK: iPad

    /// The 13-inch iPad's screen in points (2064 × 2752 px at 2×), portrait; landscape is the same turned.
    private static let pad = CGSize(width: 1032, height: 1376)

    /// The shell's wide layout as an iPad in full screen shows it: the sidebar with the Dailies, Blocker and Profile screens beside it, and the Blocker as a Mac shows it.
    func testIPad() async throws {
        let dailies = DailiesModel(store: store, telemetry: telemetry)
        let today = TasksFormat.localDay(Date())
        try store.setText(StoredJSON.encode([
            ToDo(id: "t1", title: "Reply to the landlord about the lease", completed: false, date: today, priority: .high, isLocking: true),
            ToDo(id: "t2", title: "Send the invoice", completed: true, date: today, priority: .medium, isLocking: true),
        ]), forKey: StoredKey.tasks.rawValue, origin: .web)
        let blocker = BlockerModel(store: store, telemetry: telemetry, appName: appName, onMac: false)
        let mac = BlockerModel(store: store, telemetry: telemetry, appName: appName, onMac: true)
        let reminders = ReminderScheduler(store: store, center: QuietReminderCenter(), telemetry: telemetry)
        let settings = SettingsModel(
            store: store, reminders: reminders, telemetry: telemetry,
            appName: appName, premiumName: appName + " Premium", version: "1.1.0",
            links: SettingsLinks(privacyPolicy: URL(string: "https://example.test/privacy")!, termsOfUse: URL(string: "https://example.test/terms")!, manageSubscription: URL(string: "https://example.test/manage")!),
            isPremium: { false }
        )
        try await shootPad("ipad-dailies", tab: .today) { DailiesScreen(model: dailies, appName: self.appName) }
        try await shootPad("ipad-blocker", tab: .blocks) { BlockerScreen(model: blocker) }
        try await shootPad("ipad-settings", tab: .profile) { SettingsScreen(model: settings) }
        try await shootPad("mac-blocker", tab: .blocks) { BlockerScreen(model: mac) }
        // The two cards on their own, as the To-Dos list (App target, not drawable here) and the onboarding show them.
        try await shootPad("ipad-cards", tab: .today) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    IPadTipCard {}
                    MacNoticeCard()
                }
                .padding(16)
                .readableWidth(600)
            }
            .background(Palette.page)
        }
        // A narrow width (Slide Over, a narrow split) keeps the phone layout: the screen with no sidebar, as on an iPhone.
        try await shoot("ipad-narrow-dailies", tall: 852) { DailiesScreen(model: dailies, appName: self.appName) }
    }

    /// Writes `<name>-<light|dark>-<portrait|landscape>.png` at 2×: the screen in the shell's sidebar layout, in a window of the 13-inch iPad's size with a regular width.
    private func shootPad<V: View>(_ name: String, tab: ShellTab, @ViewBuilder _ make: @escaping () -> V) async throws {
        guard let folder else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let only = ProcessInfo.processInfo.environment["SCREENSHOT_STYLE"]
        let styles: [UIUserInterfaceStyle] = only == "light" ? [.light] : only == "dark" ? [.dark] : [.light, .dark]
        let labels: [ShellTab: String] = [.today: "Today", .blocks: "Blocks", .stats: "Stats", .sleep: "Sleep", .profile: "Profile"]
        let symbols: [ShellTab: String] = [.today: "checklist", .blocks: "shield", .stats: "chart.bar", .sleep: "moon.zzz", .profile: "person.crop.circle"]
        for style in styles {
            let scheme = style == .dark ? "dark" : "light"
            for (label, size) in [("portrait", Self.pad), ("landscape", CGSize(width: Self.pad.height, height: Self.pad.width))] {
                let shell = ShellSplitView(
                    selection: tab,
                    select: { _ in },
                    title: appName,
                    label: { labels[$0] ?? "" },
                    symbol: { symbols[$0] ?? "" },
                    tint: { $0 == .blocks ? Palette.danger : Palette.accent },
                    badge: { $0 == .blocks ? 1 : 0 },
                    accessibilityLabel: { labels[$0] ?? "" }
                ) {
                    make()
                }
                .environment(\.wideLayout, true)
                .environment(\.horizontalSizeClass, .regular)
                let host = UIHostingController(rootView: shell)
                host.traitOverrides.horizontalSizeClass = .regular
                host.traitOverrides.verticalSizeClass = .regular
                host.overrideUserInterfaceStyle = style
                let window = UIWindow(frame: CGRect(origin: .zero, size: size))
                window.overrideUserInterfaceStyle = style
                window.rootViewController = host
                window.isHidden = false
                host.view.frame = window.bounds
                host.view.layoutIfNeeded()
                try await Task.sleep(for: .milliseconds(1200))
                host.view.layoutIfNeeded()
                let format = UIGraphicsImageRendererFormat()
                format.scale = 2
                let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
                    if !window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) {
                        window.layer.render(in: context.cgContext)
                    }
                }
                try image.pngData()?.write(to: folder.appendingPathComponent("\(name)-\(scheme)-\(label).png"))
                window.isHidden = true
            }
        }
    }

    // MARK: Drawing

    private static let phone = CGSize(width: 393, height: 852)

    /// Writes `<name>-<light|dark>-<phone|tall>.png`, drawn through a window as on
    /// a device. `SCREENSHOT_STYLE` (light or dark) picks one style: the workflow
    /// sets the simulator's own appearance to match, because a window with no
    /// scene takes some colours (the navigation bar's title) from the system.
    private func shoot<V: View>(_ name: String, tall: CGFloat, @ViewBuilder _ make: @escaping () -> V) async throws {
        guard let folder else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let only = ProcessInfo.processInfo.environment["SCREENSHOT_STYLE"]
        let styles: [UIUserInterfaceStyle] = only == "light" ? [.light] : only == "dark" ? [.dark] : [.light, .dark]
        for style in styles {
            let scheme = style == .dark ? "dark" : "light"
            for (label, size) in [("phone", Self.phone), ("tall", CGSize(width: Self.phone.width, height: tall))] {
                let host = UIHostingController(rootView: make())
                host.overrideUserInterfaceStyle = style
                let window = UIWindow(frame: CGRect(origin: .zero, size: size))
                window.overrideUserInterfaceStyle = style
                window.rootViewController = host
                window.isHidden = false
                host.view.frame = window.bounds
                host.view.layoutIfNeeded()
                try await Task.sleep(for: .milliseconds(800))
                host.view.layoutIfNeeded()
                let image = UIGraphicsImageRenderer(size: size).image { context in
                    if !window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) {
                        window.layer.render(in: context.cgContext)
                    }
                }
                try image.pngData()?.write(to: folder.appendingPathComponent("\(name)-\(scheme)-\(label).png"))
                window.isHidden = true
            }
        }
    }
}

/// A notification center that never shows anything, for the Settings screenshot.
@MainActor
private final class QuietReminderCenter: TaskReminderCenter {
    func authorizationStatus() async -> TrialReminder.Permission { .prompt }
    func pendingIdentifiers() async -> [String] { [] }
    func cancelReminders(withIdentifiers identifiers: [String]) async {}
    func addReminder(identifier: String, content: ReminderContent, trigger: ReminderTrigger) async -> Bool { true }
    func requestAuthorization() async -> TrialReminder.Permission? { .granted }
}

// MARK: - Store screenshots, on demand

/// Draws the App Store's screenshots (6.9-inch display, 1320 × 2868 px) for
/// one language: five frames, each a short headline over one of the kit's
/// screens with sample items in that language. It runs only when the run
/// names a folder in `STORE_SCREENSHOT_DIR` and a locale in `STORE_LOCALE`
/// (en-US, tr, de-DE, es-ES or fr-FR): the "Screenshots" workflow's store job
/// passes both with the `TEST_RUNNER_` prefix, once per language, with
/// `-testLanguage` and `-testRegion` to match. Everywhere else it is skipped.
///
/// The test bundle has no host app, so `Bundle.main` is the test runner's and
/// holds no String Catalog: the kit's `String(localized:)` would fall back to
/// English whatever `-testLanguage` says. So the workflow compiles the App's
/// catalog (`ios/App/App/Localizable.xcstrings`) into `<lang>.lproj` folders
/// and puts them next to the test runner, in its main bundle, before the
/// runs; the test checks that the kit's strings came out in the run's
/// language, so every screen shows the strings the app shows. The headlines
/// are store art, not app UI: they live in `StoreCopy` below, not in the
/// catalog. Files: `<locale>/<n>-<name>.png`.
@MainActor
final class StoreScreenshotTests: XCTestCase {
    private let suite = "StoreScreenshotTests"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var telemetry: Telemetry!
    private var locale: StoreLocale!
    private var catalog: [String: String] = [:]

    /// The clock every model reads: today at 21:41, so the evening routine already locks and the morning ones are done, whenever the run happens. The status bar shows it as 9:41 in English and 21:41 elsewhere.
    private let now: Date = Calendar.current.date(bySettingHour: 21, minute: 41, second: 0, of: Date())!

    private var folder: URL? {
        guard let path = ProcessInfo.processInfo.environment["STORE_SCREENSHOT_DIR"], !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    override func setUp() async throws {
        try await super.setUp()
        guard folder != nil else { throw XCTSkip("STORE_SCREENSHOT_DIR is not set: store screenshots are taken on demand only.") }
        let code = ProcessInfo.processInfo.environment["STORE_LOCALE"] ?? "en-US"
        locale = try XCTUnwrap(StoreLocale.all.first { $0.folder == code }, "Unknown STORE_LOCALE \(code)")
        catalog = try StoreCatalog.strings(language: locale.language)
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        telemetry = Telemetry(store: store, makeTransport: { FakeCaptureTransport() })
        _ = telemetry.configure(Telemetry.Config(aptabaseKey: "", isDebug: false, appVersion: "1.1.0", postHogKey: "", context: .nothingKnown))
        try seed()
    }

    override func tearDown() async throws {
        defaults?.removePersistentDomain(forName: suite)
        try await super.tearDown()
    }

    /// Believable items in the run's language, with a few weeks of history so the streaks and the weekly card have something to show.
    private func seed() throws {
        let copy = locale.copy
        func day(_ ago: Int) -> String {
            TasksFormat.localDay(Calendar.current.date(byAdding: .day, value: -ago, to: now)!)
        }
        func days(_ range: ClosedRange<Int>, except: Set<Int> = []) -> [String] {
            range.filter { !except.contains($0) }.map(day)
        }
        let everyDay = [0, 1, 2, 3, 4, 5, 6]
        var tasks = [
            ToDo(id: "t1", title: copy.todos[0], completed: true, date: day(0), priority: .high, isLocking: true),
            ToDo(id: "t2", title: copy.todos[1], completed: false, date: day(0), priority: .medium, isLocking: true),
            ToDo(id: "t3", title: copy.todos[2], completed: false, date: day(0), priority: .low, isLocking: false),
        ]
        // Earlier days' finished to-dos, for the weekly card's bars.
        for ago in [1, 2, 3, 5] {
            tasks.append(ToDo(id: "p\(ago)", title: copy.todos[ago % 3], completed: true, date: day(ago), priority: .medium, isLocking: true))
        }
        try store.setText(StoredJSON.encode(tasks), forKey: StoredKey.tasks.rawValue, origin: .web)
        try store.setText(StoredJSON.encode([
            Daily(id: "d1", title: copy.dailies[0], emoji: "🏃", targetDays: everyDay, time: "07:00", isLocking: true, completedDates: days(0...12, except: [6]), frozenDates: [day(6)]),
            Daily(id: "d2", title: copy.dailies[1], emoji: "💊", targetDays: everyDay, time: "08:00", isLocking: true, barcode: "4006381333931", completedDates: days(0...20)),
            Daily(id: "d3", title: copy.dailies[2], emoji: "📖", targetDays: everyDay, time: "19:00", isLocking: true, completedDates: days(1...9)),
            Daily(id: "d4", title: copy.dailies[3], emoji: "📝", targetDays: everyDay, isLocking: false, completedDates: [day(1), day(2), day(4)]),
        ]), forKey: StoredKey.dailies.rawValue, origin: .web)
        try store.write(true, for: .screenTimeEnabled)
        try store.write(1, for: .freezesUsed)
        try store.write("ocean", for: .shieldTheme)
        try store.write(copy.blockMessage, for: .shieldMessage)
    }

    func testStoreSet() async throws {
        let root = try XCTUnwrap(folder)
        let folders = StoreFolders(
            iPhone: root.appendingPathComponent(locale.folder, isDirectory: true),
            duo: root.appendingPathComponent("duo/\(locale.folder)", isDirectory: true)
        )
        let headerFolder = root.appendingPathComponent("header", isDirectory: true)
        for folder in [folders.iPhone, folders.duo, headerFolder] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        let fixed = now

        // The kit's own strings must be the catalog's in this language, or the screens would not be the app's.
        XCTAssertEqual(
            SettingsText.title, catalog["profile.title"],
            "The kit's String(localized:) is not in \(locale.language): no \(locale.language).lproj in the runner's main bundle at \(Bundle.main.bundlePath) (localizations \(Bundle.main.localizations))"
        )

        let blocker = BlockerModel(store: store, telemetry: telemetry, screenTime: StoreScreenTime(), appName: AppBrand.displayName, now: { fixed })
        let dailies = DailiesModel(store: store, telemetry: telemetry, now: { fixed })
        // Reminders on and allowed, as on a set-up phone.
        try store.write(true, for: .notificationsEnabled)
        let reminders = ReminderScheduler(store: store, center: StoreReminderCenter(), telemetry: telemetry)
        await reminders.refreshPermission()
        let settings = SettingsModel(
            store: store,
            reminders: reminders,
            telemetry: telemetry,
            appName: AppBrand.displayName, premiumName: AppBrand.displayName + " Premium", version: "1.1.0",
            links: SettingsLinks(
                privacyPolicy: URL(string: "https://example.test/privacy")!,
                termsOfUse: URL(string: "https://example.test/terms")!,
                manageSubscription: URL(string: "https://example.test/manage")!
            ),
            isPremium: { true },
            now: { fixed }
        )
        settings.engagement = EngagementModel(store: store, telemetry: telemetry, now: { fixed })
        let left = blocker.lockingLeft
        XCTAssertFalse(blocker.allLockingDone, "The Blocker frame must show Apps Locked")

        let headlines = locale.copy.headlines
        // The tabs since P3-19: Today (0), Blocks (1), Stats (2), Sleep (3), Profile (4).
        let blockerScreen = try await frame(1, "blocker", headlines[0], tab: 1, lockingLeft: left, top: Palette.groupedPage, to: folders) {
            BlockerScreen(model: blocker)
        }
        let strings = catalog
        let dailiesScreen = try await frame(2, "dailies", headlines[1], tab: 0, lockingLeft: left, top: Palette.page, to: folders) {
            TodayScreen(section: .constant(.dailies), label: { strings[$0 == .dailies ? "shell.tab.dailies" : "shell.tab.tasks"] ?? "" }) {
                DailiesScreen(model: dailies, appName: AppBrand.displayName)
            } tasks: {
                Color.clear
            }
        }
        // The navigation bar's empty inline band above the large title is trimmed.
        let sleepScreen = try await frame(3, "sleep", headlines[2], tab: 3, lockingLeft: left, top: Palette.groupedPage, trim: 54, to: folders) {
            SleepScreen(model: blocker)
        }
        // As above, and the list ends on its last whole group.
        try await frame(4, "this-week", headlines[3], tab: 2, lockingLeft: left, top: Palette.groupedPage, trim: 54, endOnWholeGroup: true, to: folders) {
            StatsTabScreen(model: settings)
        }
        try await frame(5, "block-screen", headlines[4], tab: 4, lockingLeft: left, top: Palette.groupedPage, to: folders) {
            // The inline navigation title draws white in a window with no scene, so the bar is hidden and its title and back chevron drawn plainly above the page.
            NavigationStack {
                VStack(spacing: 0) {
                    ZStack {
                        Text(SettingsText.blockScreen).font(.headline)
                        HStack {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(Palette.accent)
                            Spacer()
                        }
                        .padding(.horizontal, 20)
                    }
                    .frame(height: 52)
                    .frame(maxWidth: .infinity)
                    .background(Palette.groupedPage)
                    SettingsBlockScreenPage(model: settings)
                }
                .toolbar(.hidden, for: .navigationBar)
            }
        }

        // The product page header: frame 1's headline beside the Blocks, Today and Sleep phones.
        let header = ImageRenderer(content: StoreHeader(headline: headlines[0], screens: [blockerScreen, dailiesScreen, sleepScreen]).environment(\.colorScheme, .light))
        header.scale = 2
        header.isOpaque = true
        header.proposedSize = ProposedViewSize(StoreHeader.canvas)
        let banner = try XCTUnwrap(header.uiImage, "The header did not render")
        XCTAssertEqual(banner.size.width * banner.scale, 3840)
        XCTAssertEqual(banner.size.height * banner.scale, 1646)
        try XCTUnwrap(banner.pngData()).write(to: headerFolder.appendingPathComponent("\(locale.folder).png"))
    }

    /// The app's own screens with nothing around them, for the store set in `docs/app-store/screenshots/` (P3-26): `raw/<locale>/<light|dark>-<phone|duo|ipad>-<name>.png`, each at the device's full screen. The to-dos list, the screen time report and the shield itself are not here: the App target, an extension and the system draw them.
    func testRawScreens() async throws {
        guard ProcessInfo.processInfo.environment["STORE_RAW"] == "1" else { throw XCTSkip("STORE_RAW is not set: the workflow's raw job draws these.") }
        let dark = ProcessInfo.processInfo.environment["STORE_STYLE"] == "dark"
        let folder = try XCTUnwrap(self.folder).appendingPathComponent("raw/\(locale.folder)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let fixed = now
        let attempts = [9, 14, 11, 6, 17, 12, 8, 21, 18, 24, 15, 19, 22, 16]
        var blocked: [String: Int] = [:]
        for (ago, count) in attempts.enumerated() {
            blocked[TasksFormat.localDay(Calendar.current.date(byAdding: .day, value: -ago, to: fixed)!)] = count
        }
        let days = blocked
        func models(blocking: Bool) async throws -> (BlockerModel, DailiesModel, EngagementModel, SettingsModel) {
            let engagement = EngagementModel(store: store, telemetry: telemetry, readBlockedDays: { days }, now: { fixed })
            let reminders = ReminderScheduler(store: store, center: StoreReminderCenter(), telemetry: telemetry)
            await reminders.refreshPermission()
            let settings = SettingsModel(
                store: store, reminders: reminders, telemetry: telemetry,
                appName: AppBrand.displayName, premiumName: AppBrand.displayName + " Premium", version: "1.2.0",
                links: SettingsLinks(privacyPolicy: URL(string: "https://example.test/privacy")!, termsOfUse: URL(string: "https://example.test/terms")!, manageSubscription: URL(string: "https://example.test/manage")!),
                isPremium: { true }, now: { fixed }
            )
            settings.engagement = engagement
            engagement.foreground()
            return (
                BlockerModel(store: store, telemetry: telemetry, screenTime: StoreScreenTime(blocking: blocking), appName: AppBrand.displayName, now: { fixed }),
                DailiesModel(store: store, telemetry: telemetry, now: { fixed }), engagement, settings
            )
        }
        let strings = catalog
        var (blocker, dailies, engagement, settings) = try await models(blocking: true)
        // The sleep lock before it is on: the two times to set.
        try await raw("sleep-setup", .sleep, blocker.lockingLeft, dark, to: folder) { SleepScreen(model: blocker) }
        blocker.saveSleep(SleepSettings(enabled: true, bedtime: "23:00", wake: "07:00", blockId: blocker.sleep.blockId, unknownFields: blocker.sleep.unknownFields), label: EngagementText.sleepLabel)
        let left = blocker.lockingLeft
        func today(_ dailies: DailiesModel) -> some View {
            TodayScreen(section: .constant(.dailies), label: { strings[$0 == .dailies ? "shell.tab.dailies" : "shell.tab.tasks"] ?? "" }) {
                DailiesScreen(model: dailies, appName: AppBrand.displayName)
            } tasks: {
                Color.clear
            }
        }
        try await raw("blocks", .blocks, left, dark, to: folder) { BlockerScreen(model: blocker, engagement: engagement) }
        try await raw("today", .today, left, dark, to: folder) { today(dailies) }
        try await raw("sleep", .sleep, left, dark, to: folder) { SleepScreen(model: blocker) }
        try await raw("stats", .stats, left, dark, to: folder) { StatsTabScreen(model: settings) }
        try await raw("block-stats", .stats, left, dark, to: folder) { BlockStatsPage(model: engagement) }
        try await raw("milestones", .stats, left, dark, to: folder) { MilestonesPage(model: engagement) }
        try await raw("block-screen", .profile, left, dark, to: folder) { SettingsBlockScreenPage(model: settings) }
        try await raw("about", .profile, left, dark, to: folder) { SettingsAboutPage(model: settings) }

        // Everything that locks is done: the apps are open again.
        let day = TasksFormat.localDay(fixed)
        let doneTasks = locale.copy.todos.enumerated().map { ToDo(id: "t\($0.offset)", title: $0.element, completed: true, date: day, priority: .medium, isLocking: $0.offset < 2) }
        try store.setText(StoredJSON.encode(doneTasks), forKey: StoredKey.tasks.rawValue, origin: .web)
        let week = (0...9).map { TasksFormat.localDay(Calendar.current.date(byAdding: .day, value: -$0, to: fixed)!) }
        let times = ["07:00", "08:00", "19:00"]
        try store.setText(StoredJSON.encode(zip(locale.copy.dailies, ["🏃", "💊", "📖"]).enumerated().map { index, item in
            Daily(id: "d\(index)", title: item.0, emoji: item.1, targetDays: [0, 1, 2, 3, 4, 5, 6], time: times[index], isLocking: true, completedDates: week)
        }), forKey: StoredKey.dailies.rawValue, origin: .web)
        (blocker, dailies, engagement, settings) = try await models(blocking: false)
        XCTAssertTrue(blocker.allLockingDone, "The unlocked frame must show Apps Unlocked")
        try await raw("blocks-done", .blocks, 0, dark, to: folder) { BlockerScreen(model: blocker, engagement: engagement) }
        try await raw("today-done", .today, 0, dark, to: folder) { today(dailies) }
    }

    /// One screen of `testRawScreens`, on every device: on a phone under the status bar and with the tab bar over it, on an iPad beside the sidebar.
    private func raw<V: View>(_ name: String, _ tab: ShellTab, _ left: Int, _ dark: Bool, to folder: URL, @ViewBuilder _ make: @escaping () -> V) async throws {
        let labels = Dictionary(uniqueKeysWithValues: ShellTab.allCases.map { ($0, catalog["shell.tab.\($0.rawValue)"] ?? $0.rawValue) })
        let symbols: [ShellTab: String] = [.today: "checklist", .blocks: "shield", .stats: "chart.bar", .sleep: "moon.zzz", .profile: "person.crop.circle"]
        let page = tab == .today ? Palette.page : Palette.groupedPage
        let tint = tab == .blocks ? (left > 0 ? Palette.danger : Palette.done) : Palette.accent
        for (device, size, scale) in [("phone", CGSize(width: 402, height: 874), 3.0), ("duo", CGSize(width: 669, height: 951), 3.0), ("ipad", CGSize(width: 1032, height: 1376), 2.0)] {
            let pad = device == "ipad"
            let view = VStack(spacing: 0) {
                StoreStatusBar(time: statusTime, colour: dark ? .white : .black)
                if pad {
                    ShellSplitView(
                        selection: tab, select: { _ in }, title: AppBrand.displayName,
                        label: { labels[$0] ?? "" }, symbol: { symbols[$0] ?? "" },
                        tint: { $0 == tab ? tint : Palette.accent }, badge: { $0 == .blocks ? left : 0 }, accessibilityLabel: { labels[$0] ?? "" }
                    ) { make() }
                    .environment(\.wideLayout, true)
                    .environment(\.horizontalSizeClass, .regular)
                } else {
                    make().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(page)
            .overlay(alignment: .bottom) {
                if !pad { StoreFloatingBar(labels: labels, symbols: symbols, active: tab, tint: tint, left: left, dark: dark) }
            }
            let image = try await drawRaw(view, size: size, scale: scale, dark: dark, pad: pad)
            try XCTUnwrap(image.pngData()).write(to: folder.appendingPathComponent("\(dark ? "dark" : "light")-\(device)-\(name).png"))
        }
    }

    private func drawRaw<V: View>(_ view: V, size: CGSize, scale: CGFloat, dark: Bool, pad: Bool) async throws -> UIImage {
        let style: UIUserInterfaceStyle = dark ? .dark : .light
        let host = UIHostingController(rootView: view)
        host.safeAreaRegions = []
        host.overrideUserInterfaceStyle = style
        if pad {
            host.traitOverrides.horizontalSizeClass = .regular
            host.traitOverrides.verticalSizeClass = .regular
        }
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.overrideUserInterfaceStyle = style
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(700))
        // Laid out once more at another width and back: on iOS 18 a list first draws each row with corners of its own.
        host.view.frame = window.bounds.insetBy(dx: 2, dy: 0)
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(200))
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(400))
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            if !window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) {
                window.layer.render(in: context.cgContext)
            }
        }
    }

    /// The headlines' own rules, checked in every store run: short, and French with a no-break space before `: ; ! ?`.
    func testTheHeadlinesAreShortAndTypesetForTheirLanguage() {
        for locale in StoreLocale.all {
            XCTAssertEqual(locale.copy.headlines.count, 5, locale.folder)
            for line in locale.copy.headlines {
                XCTAssertLessThanOrEqual(line.title.split(separator: " ").count, 6, "\(locale.folder): \(line.title)")
                XCTAssertFalse(line.title.isEmpty || line.subtitle.isEmpty, locale.folder)
                if locale.language == "fr" {
                    for text in [line.title, line.subtitle] {
                        for (index, character) in text.enumerated() where ":;!?".contains(character) {
                            XCTAssertTrue(index > 0 && Array(text)[index - 1] == "\u{00A0}", "French needs a no-break space before \(character): \(text)")
                        }
                    }
                }
            }
        }
    }

    // MARK: Drawing

    /// Draws the screen as on a phone (a status bar, the screen, the tab bar), then the frame around it, for each device: the 6.9-inch iPhone (`<locale>/<n>-<name>.png`, 1320 × 2868) and iPhone Duo (`duo/<locale>/<n>-<name>.png`, 2007 × 2853). Answers the iPhone screen, for the header.
    @discardableResult
    private func frame<V: View>(
        _ number: Int, _ name: String, _ headline: StoreHeadline, tab: Int, lockingLeft: Int, top: Color,
        trim: CGFloat = 0, endOnWholeGroup: Bool = false,
        to folders: StoreFolders, @ViewBuilder _ make: @escaping () -> V
    ) async throws -> UIImage {
        let labels = ["shell.tab.today", "shell.tab.blocks", "shell.tab.stats", "shell.tab.sleep", "shell.tab.profile"].map { catalog[$0] ?? $0 }
        let phone = VStack(spacing: 0) {
            StoreStatusBar(time: statusTime)
            make()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            StoreTabBar(labels: labels, active: tab, lockingLeft: lockingLeft)
        }
        .background(top)
        var iPhoneScreen: UIImage?
        for device in StoreDevice.all {
            let screen = try await drawScreen(phone, size: device.screen, trim: trim, endOnWholeGroup: endOnWholeGroup ? UIColor(top) : nil)
            if device.name == "iPhone" { iPhoneScreen = screen }
            let renderer = ImageRenderer(content: StoreFrame(headline: headline, screen: screen, device: device).environment(\.colorScheme, .light))
            renderer.scale = 3
            renderer.isOpaque = true
            renderer.proposedSize = ProposedViewSize(device.canvas)
            let image = try XCTUnwrap(renderer.uiImage, "\(name) did not render on \(device.name)")
            XCTAssertEqual(image.size.width * image.scale, device.pixels.width, "\(device.name) \(name)")
            XCTAssertEqual(image.size.height * image.scale, device.pixels.height, "\(device.name) \(name)")
            let folder = device.name == "iPhone" ? folders.iPhone : folders.duo
            try XCTUnwrap(image.pngData()).write(to: folder.appendingPathComponent("\(number)-\(name).png"))
        }
        return try XCTUnwrap(iPhoneScreen)
    }

    /// The status bar's clock: the models' clock, as the phone shows it (no AM/PM, 12-hour in English, so 9:41 there).
    private var statusTime: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: locale.language)
        formatter.dateFormat = locale.language == "en" ? "h:mm" : "H:mm"
        return formatter.string(from: now)
    }

    /// Every switch in a view's tree.
    private static func switches(in view: UIView) -> [UISwitch] {
        (view as? UISwitch).map { [$0] } ?? view.subviews.flatMap { switches(in: $0) }
    }

    /// The bottom of a list's last whole group, and the bottom of the list, in window coordinates; nil when the window holds no list.
    private static func lastWholeGroup(in window: UIWindow) -> (end: CGFloat, bottom: CGFloat, list: CGRect)? {
        func find(_ view: UIView) -> UICollectionView? {
            (view as? UICollectionView) ?? view.subviews.lazy.compactMap(find).first
        }
        guard let list = find(window) else { return nil }
        let frame = list.convert(list.bounds, to: window)
        var end: CGFloat?
        for section in 0..<list.numberOfSections {
            let count = list.numberOfItems(inSection: section)
            guard count > 0, let last = list.layoutAttributesForItem(at: IndexPath(item: count - 1, section: section)) else { continue }
            let bottom = list.convert(last.frame, to: window).maxY
            if bottom <= frame.maxY - 4 { end = bottom }
        }
        return end.map { (end: $0, bottom: frame.maxY, list: frame) }
    }

    /// The screen, drawn through a window at `size` (the device's screen in points), in light, at 3×. `trim`: the window is that much taller, and the band of that height under the status bar is cut out of the drawing (the navigation bar's empty inline band above a large title). `endOnWholeGroup`: a list's rows below its last whole group are covered with this colour, so no row is cut at the tab bar.
    private func drawScreen<V: View>(_ view: V, size screen: CGSize, trim: CGFloat = 0, endOnWholeGroup cover: UIColor? = nil) async throws -> UIImage {
        let size = CGSize(width: screen.width, height: screen.height + trim)
        let host = UIHostingController(rootView: view)
        host.safeAreaRegions = []
        host.overrideUserInterfaceStyle = .light
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = host
        window.isHidden = false
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(900))
        host.view.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            if !window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) {
                window.layer.render(in: context.cgContext)
            }
            // A switch's knob is a glass material that an offscreen drawing leaves out: it is drawn back in, white with a soft shadow, where the switch has it.
            for control in Self.switches(in: window) {
                let track = control.convert(control.bounds, to: window)
                // Only a switch the list actually shows: one scrolled out of its list's frame draws nothing.
                var holder = control.superview
                while let view = holder, !(view is UIScrollView) { holder = view.superview }
                if let list = holder, !list.convert(list.bounds, to: window).contains(track) { continue }
                let height = track.height - 4
                let width = min(track.width - 4, height * 1.55)
                let knob = CGRect(x: control.isOn ? track.maxX - 2 - width : track.minX + 2, y: track.minY + 2, width: width, height: height)
                let cg = context.cgContext
                cg.saveGState()
                cg.setShadow(offset: CGSize(width: 0, height: 1), blur: 3, color: UIColor.black.withAlphaComponent(0.18).cgColor)
                UIColor.white.setFill()
                UIBezierPath(roundedRect: knob, cornerRadius: height / 2).fill()
                cg.restoreGState()
            }
            if let cover, let group = Self.lastWholeGroup(in: window), group.bottom > group.end + 1 {
                cover.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)).setFill()
                UIRectFill(CGRect(x: group.list.minX, y: group.end + 1, width: group.list.width, height: group.bottom - group.end - 1))
            }
        }
        window.isHidden = true
        guard trim > 0 else { return image }
        let statusBar = StoreStatusBar.height
        return UIGraphicsImageRenderer(size: screen, format: format).image { _ in
            image.draw(at: .zero)
            image.draw(at: CGPoint(x: 0, y: -trim))
            // The status bar again, over the moved drawing.
            let cg = UIGraphicsGetCurrentContext()!
            cg.saveGState()
            cg.clip(to: CGRect(x: 0, y: 0, width: screen.width, height: statusBar))
            image.draw(at: .zero)
            cg.restoreGState()
        }
    }
}

/// Where a run's frames go: the iPhone set and the iPhone Duo set.
private struct StoreFolders {
    let iPhone: URL
    let duo: URL
}

/// A device the store set is drawn for: the canvas in points (drawn at 3×), the store's size in pixels, the app's screen in points, and the frame's measures. The screen is the device's width and shorter than its display, so no frame ends in a long empty stretch (the block screen editor's content is short); the same for every frame of a device.
private struct StoreDevice {
    let name: String
    let canvas: CGSize
    let pixels: CGSize
    let screen: CGSize
    /// The screen's width on the canvas.
    let shown: CGFloat
    let corner: CGFloat
    let title: CGFloat
    let subtitle: CGFloat
    let top: CGFloat
    let header: CGFloat
    let gap: CGFloat

    /// The 6.9-inch display: 440 × 956 pt, 1320 × 2868 px.
    static let iPhone = StoreDevice(
        name: "iPhone", canvas: CGSize(width: 440, height: 956), pixels: CGSize(width: 1320, height: 2868),
        screen: CGSize(width: 440, height: 720), shown: 396, corner: 44, title: 38, subtitle: 19, top: 60, header: 140, gap: 22
    )
    /// iPhone Duo, portrait 2007 × 2853 px (669 × 951 pt at 3×). Its point size is not known, so the app is drawn at a wider logical width (640 pt) in a generic rounded frame.
    static let duo = StoreDevice(
        name: "Duo", canvas: CGSize(width: 669, height: 951), pixels: CGSize(width: 2007, height: 2853),
        screen: CGSize(width: 640, height: 760), shown: 560, corner: 52, title: 50, subtitle: 24, top: 56, header: 170, gap: 20
    )
    static let all = [iPhone, duo]
}

/// One store frame: the headline and its line on a calm tint of the accent, the screen below with rounded corners and a soft shadow.
private struct StoreFrame: View {
    let headline: StoreHeadline
    let screen: UIImage
    let device: StoreDevice

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: device.subtitle * 0.6) {
                Text(headline.title)
                    .font(.system(size: device.title, weight: .bold))
                    .foregroundStyle(StoreInk.title)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                Text(headline.subtitle)
                    .font(.system(size: device.subtitle, weight: .regular))
                    .foregroundStyle(StoreInk.subtitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 30)
            .frame(maxWidth: .infinity)
            .frame(height: device.header, alignment: .top)
            .padding(.top, device.top)
            StorePhone(screen: screen, width: device.shown, corner: device.corner)
                .padding(.top, device.gap)
            Spacer(minLength: 0)
        }
        .frame(width: device.canvas.width, height: device.canvas.height)
        .background(StoreInk.background)
    }
}

/// The store art's colours: near-black and grey text on a calm tint of the accent.
private enum StoreInk {
    static let title = Color(red: 0.07, green: 0.07, blue: 0.09)
    static let subtitle = Color(red: 0.36, green: 0.36, blue: 0.40)
    static var background: some View { Color.white.overlay(Palette.accent.opacity(0.07)) }
}

/// A screen in a generic rounded frame with a hairline and a soft shadow.
private struct StorePhone: View {
    let screen: UIImage
    let width: CGFloat
    let corner: CGFloat

    var body: some View {
        Image(uiImage: screen)
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: width)
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(Color.black.opacity(0.07), lineWidth: 1))
            .shadow(color: .black.opacity(0.13), radius: corner * 0.55, x: 0, y: corner * 0.27)
    }
}

/// The product page header, 3840 × 1646 px (1920 × 823 pt at 2×): the headline and its line on one side, the Blocks phone in front of Today and Sleep on the other.
private struct StoreHeader: View {
    static let canvas = CGSize(width: 1920, height: 823)
    let headline: StoreHeadline
    /// Blocks, Today, Sleep.
    let screens: [UIImage]

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 24) {
                Text(headline.title)
                    .font(.system(size: 84, weight: .bold))
                    .foregroundStyle(StoreInk.title)
                    .lineLimit(3)
                    .minimumScaleFactor(0.6)
                Text(headline.subtitle)
                    .font(.system(size: 34, weight: .regular))
                    .foregroundStyle(StoreInk.subtitle)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
            }
            .multilineTextAlignment(.leading)
            .frame(width: 680, alignment: .leading)
            Spacer(minLength: 40)
            ZStack {
                StorePhone(screen: screens[1], width: 360, corner: 40).offset(x: -300)
                StorePhone(screen: screens[2], width: 360, corner: 40).offset(x: 300)
                StorePhone(screen: screens[0], width: 390, corner: 44)
            }
            .frame(width: 1000)
        }
        .padding(.horizontal, 90)
        .frame(width: Self.canvas.width, height: Self.canvas.height)
        .background(StoreInk.background)
    }
}

/// A phone's status bar, drawn plainly with system symbols.
private struct StoreStatusBar: View {
    static let height: CGFloat = 54
    let time: String
    var colour: Color = .black

    var body: some View {
        HStack {
            Text(verbatim: time)
                .font(.system(size: 17, weight: .semibold))
                .monospacedDigit()
            Spacer()
            HStack(spacing: 6) {
                Image(systemName: "cellularbars")
                Image(systemName: "wifi")
                Image(systemName: "battery.100percent")
            }
            .font(.system(size: 15, weight: .semibold))
        }
        .foregroundStyle(colour)
        .padding(.horizontal, 34)
        .frame(height: Self.height)
    }
}

/// The phone's iOS 26 tab bar (`ShellTabBar`) for the raw screens: its glass is a system material an offscreen drawing leaves out, with some of the symbols on it, so the capsule is drawn here with a solid fill in the same place and measures.
private struct StoreFloatingBar: View {
    let labels: [ShellTab: String]
    let symbols: [ShellTab: String]
    let active: ShellTab
    let tint: Color
    let left: Int
    let dark: Bool

    var body: some View {
        HStack(spacing: 0) {
            ForEach(ShellTab.allCases) { tab in
                VStack(spacing: 3) {
                    Image(systemName: symbols[tab] ?? "")
                        .font(.system(size: 22))
                        .overlay(alignment: .topTrailing) {
                            if tab == .blocks, left > 0 {
                                Text(verbatim: String(left))
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(Palette.onAccent)
                                    .padding(4)
                                    .background(Circle().fill(Palette.danger))
                                    .offset(x: 7, y: -7)
                            }
                        }
                    Text(labels[tab] ?? "")
                        .font(.caption2.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                }
                .foregroundStyle(tab == active ? AnyShapeStyle(tint) : AnyShapeStyle(Palette.textSecondary))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .background { if tab == active { Capsule().fill(tint.opacity(0.14)) } }
            }
        }
        .padding(6)
        .background(Capsule().fill(dark ? Color(white: 0.13) : Color(white: 0.985)))
        .overlay(Capsule().strokeBorder((dark ? Color.white : Color.black).opacity(0.1), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
        .padding(.horizontal, 12)
        .padding(.bottom, 26)
    }
}

/// The App target's tab bar (`ShellView.swift`'s `TabBar`, which the kit cannot reach), drawn the same way: the five tabs with their symbols and catalog labels, the active one in the accent (the Blocker red while locked), and the Blocker's badge.
private struct StoreTabBar: View {
    let labels: [String]
    let active: Int
    let lockingLeft: Int

    private static let symbols = ["checklist", "shield", "chart.bar", "moon.zzz", "person.crop.circle"]

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 0) {
                ForEach(0..<5, id: \.self) { index in
                    VStack(spacing: 3) {
                        Image(systemName: Self.symbols[index])
                            .font(.system(size: 22))
                            .overlay(alignment: .topTrailing) {
                                if index == 1, lockingLeft > 0 {
                                    Text(verbatim: String(lockingLeft))
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(Palette.onAccent)
                                        .padding(4)
                                        .background(Circle().fill(Palette.danger))
                                        .offset(x: 7, y: -7)
                                }
                            }
                        Text(labels[index])
                            .font(.caption2.weight(.semibold))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(colour(index))
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 4)
            .padding(.top, 10)
            .padding(.bottom, 4)
            Capsule()
                .fill(Color.black)
                .frame(width: 140, height: 5)
                .padding(.top, 14)
                .padding(.bottom, 8)
        }
        .frame(maxWidth: .infinity)
        .background(Color(red: 0.98, green: 0.98, blue: 0.98))
    }

    private func colour(_ index: Int) -> Color {
        guard index == active else { return Color(red: 0.56, green: 0.56, blue: 0.58) }
        if index == 1 { return lockingLeft > 0 ? Palette.danger : Palette.done }
        return Palette.accent
    }
}

/// A notification center where reminders are allowed, for the This Week frame's Reminders switch.
@MainActor
private final class StoreReminderCenter: TaskReminderCenter {
    func authorizationStatus() async -> TrialReminder.Permission { .granted }
    func pendingIdentifiers() async -> [String] { [] }
    func cancelReminders(withIdentifiers identifiers: [String]) async {}
    func addReminder(identifier: String, content: ReminderContent, trigger: ReminderTrigger) async -> Bool { true }
    func requestAuthorization() async -> TrialReminder.Permission? { .granted }
}

/// Screen Time as the Blocker frame shows it: access given, a selection of apps, the task lock shielding.
@MainActor
private final class StoreScreenTime: BlockerScreenTime {
    private let blocking: Bool
    init(blocking: Bool = true) { self.blocking = blocking }
    func status() -> ShieldSync.Status {
        ShieldSync.Status(authorization: .approved, selectionCount: 9, tasksBlocking: blocking, scheduleBlocking: false, focusBlocking: false)
    }
    func requestAccess(completion: @escaping @MainActor (BlockerAuthAnswer) -> Void) {}
    func chooseApps(type: BlockerRules.PickerType, completion: @escaping @MainActor (Int) -> Void) {}
    func setEnabled(_ value: Bool) {}
    func startEmergencyPass(minutes: Int) {}
    func startFocus(id: String, endsAt: String, tryNow: Bool) -> Bool { false }
    func cancelFocus(id: String) {}
}

/// The App's String Catalog, read from the checkout: every key's text in one language.
private enum StoreCatalog {
    static func strings(language: String) throws -> [String: String] {
        let url = SharedFixture.repositoryRoot.appendingPathComponent("ios/App/App/Localizable.xcstrings")
        let root = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        let strings = root?["strings"] as? [String: Any] ?? [:]
        var out: [String: String] = [:]
        for (key, entry) in strings {
            guard let localizations = (entry as? [String: Any])?["localizations"] as? [String: Any],
                  let unit = (localizations[language] as? [String: Any])?["stringUnit"] as? [String: Any],
                  let value = unit["value"] as? String else { continue }
            out[key] = value
        }
        return out
    }
}

/// A frame's headline and the line under it.
private struct StoreHeadline {
    let title: String
    let subtitle: String
}

/// What a store frame says and the sample items it shows, in one language. Store art, not app UI: written for the store from scratch, true to what this build does (docs/app-store/metadata/README.md), at most about five words a headline. Turkish says "siz" as the product page does; German says "du"; French says "tu" and puts a no-break space before `: ; ! ?`.
private struct StoreCopy {
    /// Blocker, Dailies, Habits, This Week, Block Screen.
    let headlines: [StoreHeadline]
    /// Today's to-dos: a locking one done, a locking one open, one that does not lock.
    let todos: [String]
    /// A morning workout (07:00), vitamins (08:00), reading (19:00), planning (no time).
    let dailies: [String]
    /// The custom block screen message.
    let blockMessage: String
}

/// A store locale: the folder App Store Connect's language goes in, and the catalog's language.
private struct StoreLocale {
    let folder: String
    let language: String
    let copy: StoreCopy

    static let all: [StoreLocale] = [
        StoreLocale(folder: "en-US", language: "en", copy: StoreCopy(
            headlines: [
                StoreHeadline(title: "Apps locked until it’s done", subtitle: "Finish your list and they open again"),
                StoreHeadline(title: "Routines that lock on time", subtitle: "From the start time until it’s done"),
                StoreHeadline(title: "Sleep without the scroll", subtitle: "Your apps lock at bedtime"),
                StoreHeadline(title: "Your week at a glance", subtitle: "Streak freezes rescue a missed day"),
                StoreHeadline(title: "Make the block screen yours", subtitle: "Pick a color, write your own message"),
            ],
            todos: ["Finish the slides", "Study for 30 minutes", "Buy groceries"],
            dailies: ["Morning workout", "Take vitamins", "Read 20 pages", "Plan tomorrow"],
            blockMessage: "Work first, scroll later"
        )),
        StoreLocale(folder: "tr", language: "tr", copy: StoreCopy(
            headlines: [
                StoreHeadline(title: "İş bitene kadar uygulamalar kilitli", subtitle: "Listenizi bitirin, uygulamalar açılsın"),
                StoreHeadline(title: "Saatinde kilitlenen rutinler", subtitle: "Başlangıç saatinden iş bitene kadar"),
                StoreHeadline(title: "Gece kaydırmaya son", subtitle: "Uyku saatinde uygulamalar kilitlenir"),
                StoreHeadline(title: "Haftanız tek bakışta", subtitle: "Seri korumaları kaçan bir günü kurtarır"),
                StoreHeadline(title: "Engelleme ekranı size özel", subtitle: "Bir renk seçin, kendi mesajınızı yazın"),
            ],
            todos: ["Sunumu bitir", "30 dakika ders çalış", "Market alışverişi"],
            dailies: ["Sabah sporu", "Vitamin al", "20 sayfa oku", "Yarını planla"],
            blockMessage: "Önce işler, sonra ekran"
        )),
        StoreLocale(folder: "de-DE", language: "de", copy: StoreCopy(
            headlines: [
                StoreHeadline(title: "Gesperrt, bis alles erledigt ist", subtitle: "Liste abhaken, Apps wieder frei"),
                StoreHeadline(title: "Routinen, die pünktlich sperren", subtitle: "Ab der Startzeit, bis sie erledigt ist"),
                StoreHeadline(title: "Schlafen statt scrollen", subtitle: "Zur Schlafenszeit sind Apps gesperrt"),
                StoreHeadline(title: "Deine Woche auf einen Blick", subtitle: "Serienschutz rettet einen verpassten Tag"),
                StoreHeadline(title: "Deine Farbe, deine Nachricht", subtitle: "Gestalte den Bildschirm für blockierte Apps"),
            ],
            todos: ["Präsentation fertigstellen", "30 Minuten lernen", "Einkaufen"],
            dailies: ["Morgensport", "Vitamine nehmen", "20 Seiten lesen", "Morgen planen"],
            blockMessage: "Erst die Arbeit, dann scrollen"
        )),
        StoreLocale(folder: "es-ES", language: "es", copy: StoreCopy(
            headlines: [
                StoreHeadline(title: "Apps bloqueadas hasta terminar", subtitle: "Completa tu lista y tus apps vuelven a abrirse"),
                StoreHeadline(title: "Rutinas que bloquean a su hora", subtitle: "Desde la hora de inicio hasta que termines"),
                StoreHeadline(title: "Duerme sin pantallas", subtitle: "Tus apps se bloquean al irte a dormir"),
                StoreHeadline(title: "Tu semana de un vistazo", subtitle: "Las protecciones salvan un día perdido"),
                StoreHeadline(title: "Tu color, tu mensaje", subtitle: "Personaliza la pantalla de restricción de apps"),
            ],
            todos: ["Terminar la presentación", "Estudiar 30 minutos", "Hacer la compra"],
            dailies: ["Ejercicio por la mañana", "Tomar vitaminas", "Leer 20 páginas", "Planificar mañana"],
            blockMessage: "Primero el trabajo, luego el móvil"
        )),
        StoreLocale(folder: "fr-FR", language: "fr", copy: StoreCopy(
            headlines: [
                StoreHeadline(title: "Finis d’abord, tes apps ensuite", subtitle: "Coche ta liste et tes apps se rouvrent"),
                StoreHeadline(title: "Des routines à heure fixe", subtitle: "Bloquées dès l’heure choisie"),
                StoreHeadline(title: "Dors sans scroller", subtitle: "Tes apps se bloquent au coucher"),
                StoreHeadline(title: "Ta semaine en un coup d’œil", subtitle: "Un jour manqué\u{00A0}? Une protection le rattrape"),
                StoreHeadline(title: "Ta couleur, ton message", subtitle: "Personnalise l’écran d’app bloquée"),
            ],
            todos: ["Finir la présentation", "Réviser 30 minutes", "Faire les courses"],
            dailies: ["Sport du matin", "Prendre ses vitamines", "Lire 20 pages", "Préparer demain"],
            blockMessage: "D’abord le travail, ensuite l’écran"
        )),
    ]
}

// MARK: - The annual plan's saving

final class PaywallSavingsTests: XCTestCase {
    func testTheSavingIsRoundedDown() {
        // 12 × 4.99 = 59.88; 29.99 saves 49.92…%, shown as 49.
        XCTAssertEqual(PaywallSavings.annualPercent(annual: 29.99, monthly: 4.99), 49)
    }

    func testNoSavingIsNoBadge() {
        XCTAssertNil(PaywallSavings.annualPercent(annual: 60, monthly: 5))
        XCTAssertNil(PaywallSavings.annualPercent(annual: 70, monthly: 5))
        XCTAssertNil(PaywallSavings.annualPercent(annual: 59.9, monthly: 5))
    }

    func testAMissingPriceIsNoBadge() {
        XCTAssertNil(PaywallSavings.annualPercent(annual: 0, monthly: 4.99))
        XCTAssertNil(PaywallSavings.annualPercent(annual: 29.99, monthly: 0))
    }
}

// MARK: - iCloud sync: the merge, the ledger, the records

/// `SyncMerge`, `SyncReconciler` and `CloudSyncRecords` (CloudSyncModel.swift, CloudSync.swift): the rules of iCloud sync without iCloud. Two devices are two reconcilers, each with its own list; iCloud is what each hands the other.
final class CloudSyncTests: XCTestCase {
    private let suite = "test.tasklock.cloud-sync"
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

    // MARK: Helpers

    private func habit(_ id: String, title: String = "Meditate", done: [String]? = nil, extra: [String: JSONValue] = [:]) -> [String: JSONValue] {
        var members: [String: JSONValue] = [
            "id": .string(id), "title": .string(title), "emoji": .string("🧘"),
            "color": .string("#FF6B35"), "targetDays": .array([1, 2, 3].map { .number($0) }),
        ]
        if let done { members["completedDates"] = .array(done.map(JSONValue.string)) }
        for (key, value) in extra { members[key] = value }
        return members
    }

    private func remote(_ members: [String: JSONValue], kind: SyncItemKind = .habit, at modifiedAt: Double) throws -> SyncRemoteItem {
        guard case .string(let id)? = members["id"] else { throw XCTSkip("no id") }
        return try XCTUnwrap(SyncRemoteItem(recordName: SyncRecordName.make(kind, id: id), kind: kind, payload: .object(members), modifiedAt: modifiedAt, systemFields: nil))
    }

    /// What a device sends for an owed save, read back as iCloud returns it.
    private func sent(_ reconciler: inout SyncReconciler, _ name: String) throws -> SyncRemoteItem {
        let outgoing = try XCTUnwrap(reconciler.outgoing(name), "nothing owed for \(name)")
        let payload = try XCTUnwrap(JSONValue.parse(outgoing.payloadText))
        reconciler.didSave(recordName: name, payload: payload, modifiedAt: outgoing.modifiedAt, systemFields: nil)
        return try XCTUnwrap(SyncRemoteItem(recordName: name, kind: outgoing.kind, payload: payload, modifiedAt: outgoing.modifiedAt, systemFields: nil))
    }

    private func object(_ value: JSONValue?) -> [String: JSONValue] {
        if case .object(let members)? = value { return members }
        return [:]
    }

    // MARK: The merge

    func testFieldsEditedOnOneSideEachAreBothKept() {
        let base = habit("h1", title: "Meditate", done: ["2026-12-01"])
        var local = base
        local["title"] = .string("Meditate 10 min")
        var remote = base
        remote["color"] = .string("#38BDF8")
        let merged = SyncMerge.merge(base: base, local: local, localModifiedAt: 100, remote: remote, remoteModifiedAt: 50)
        XCTAssertEqual(merged["title"], .string("Meditate 10 min"))
        XCTAssertEqual(merged["color"], .string("#38BDF8"))
    }

    func testAFieldEditedOnBothSidesGoesToTheLaterEditAndATieIsTheSameOnBothDevices() {
        let base = habit("h1", title: "Meditate")
        let a = habit("h1", title: "A")
        let b = habit("h1", title: "B")
        XCTAssertEqual(SyncMerge.merge(base: base, local: a, localModifiedAt: 100, remote: b, remoteModifiedAt: 200)["title"], .string("B"))
        XCTAssertEqual(SyncMerge.merge(base: base, local: a, localModifiedAt: 300, remote: b, remoteModifiedAt: 200)["title"], .string("A"))
        let onA = SyncMerge.merge(base: base, local: a, localModifiedAt: 100, remote: b, remoteModifiedAt: 100)
        let onB = SyncMerge.merge(base: base, local: b, localModifiedAt: 100, remote: a, remoteModifiedAt: 100)
        XCTAssertEqual(onA, onB, "both devices settle on one value")
    }

    func testTheHistoryIsAUnionWithoutABaseAndThreeWayWithOne() {
        let local = habit("h1", done: ["2026-12-01", "2026-12-03"])
        let remote = habit("h1", done: ["2026-12-02", "2026-12-03"])
        XCTAssertEqual(
            SyncMerge.merge(base: nil, local: local, localModifiedAt: 0, remote: remote, remoteModifiedAt: 0)["completedDates"],
            .array(["2026-12-01", "2026-12-02", "2026-12-03"].map(JSONValue.string))
        )
        // From a base of 1 and 2: here 2 was unchecked and 4 checked; there 3 was checked.
        let base = habit("h1", done: ["2026-12-01", "2026-12-02"])
        let here = habit("h1", done: ["2026-12-01", "2026-12-04"])
        let there = habit("h1", done: ["2026-12-01", "2026-12-02", "2026-12-03"])
        XCTAssertEqual(
            SyncMerge.merge(base: base, local: here, localModifiedAt: 1, remote: there, remoteModifiedAt: 2)["completedDates"],
            .array(["2026-12-01", "2026-12-03", "2026-12-04"].map(JSONValue.string)),
            "a day added on either side stays; a day unchecked on one side goes"
        )
    }

    func testFieldsThisBuildDoesNotKnowAreKept() {
        let local = habit("h1", extra: ["note": .string("kept")])
        let remote = habit("h1", extra: ["future": .bool(true)])
        let merged = SyncMerge.merge(base: nil, local: local, localModifiedAt: 0, remote: remote, remoteModifiedAt: 1)
        XCTAssertEqual(merged["note"], .string("kept"))
        XCTAssertEqual(merged["future"], .bool(true))
    }

    // MARK: Two devices

    func testAnEditOnOneDeviceReachesTheOtherAndBothSettle() throws {
        var phone = SyncReconciler()
        var pad = SyncReconciler()
        var phoneList: [JSONValue] = [.object(habit("h1", done: ["2026-12-01"]))]
        var padList: [JSONValue] = []
        XCTAssertEqual(phone.noteLocal(.habit, items: phoneList, now: 10), [.save("habit.h1")])
        let first = try sent(&phone, "habit.h1")
        XCTAssertFalse(pad.applyRemote(first, to: &padList))
        XCTAssertEqual(padList, phoneList)
        XCTAssertTrue(pad.noteLocal(.habit, items: padList, now: 11).isEmpty, "a write from iCloud is no change made here")

        // Both check a different day before either syncs.
        phoneList = [.object(habit("h1", done: ["2026-12-01", "2026-12-02"]))]
        padList = [.object(habit("h1", done: ["2026-12-01", "2026-12-03"]))]
        phone.noteLocal(.habit, items: phoneList, now: 20)
        pad.noteLocal(.habit, items: padList, now: 21)
        let fromPhone = try sent(&phone, "habit.h1")
        // The pad's own save is refused (the record changed): it merges the phone's version and owes the merge.
        XCTAssertTrue(pad.applyRemote(fromPhone, to: &padList))
        let fromPad = try sent(&pad, "habit.h1")
        XCTAssertFalse(phone.applyRemote(fromPad, to: &phoneList))
        let both = JSONValue.array(["2026-12-01", "2026-12-02", "2026-12-03"].map(JSONValue.string))
        XCTAssertEqual(object(phoneList.first)["completedDates"], both)
        XCTAssertEqual(object(padList.first)["completedDates"], both)
        XCTAssertTrue(phone.allPending.isEmpty)
        XCTAssertTrue(pad.allPending.isEmpty)
    }

    func testApplyingTheSameChangeTwiceChangesNothingMore() throws {
        var device = SyncReconciler()
        var list: [JSONValue] = [.object(habit("h1", title: "Mine"))]
        device.noteLocal(.habit, items: list, now: 5)
        let change = try remote(habit("h1", title: "Theirs", done: ["2026-12-02"]), at: 10)
        device.applyRemote(change, to: &list)
        let once = (list, device)
        device.applyRemote(change, to: &list)
        XCTAssertEqual(list, once.0)
        XCTAssertEqual(device, once.1)
        XCTAssertEqual(list.count, 1)
    }

    func testAnEditWinsOverADeleteEitherWayRound() throws {
        // Deleted here, edited there: it comes back.
        var here = SyncReconciler()
        var list: [JSONValue] = [.object(habit("h1"))]
        here.noteLocal(.habit, items: list, now: 1)
        _ = try sent(&here, "habit.h1")
        list = []
        XCTAssertEqual(here.noteLocal(.habit, items: list, now: 2), [.delete("habit.h1")])
        here.applyRemote(try remote(habit("h1", title: "Edited there"), at: 3), to: &list)
        XCTAssertEqual(object(list.first)["title"], .string("Edited there"))
        XCTAssertFalse(here.owesDelete("habit.h1"), "the delete is no longer owed")

        // Deleted there, edited here: it stays, and is owed again.
        var other = SyncReconciler()
        var otherList: [JSONValue] = [.object(habit("h2"))]
        other.noteLocal(.habit, items: otherList, now: 1)
        _ = try sent(&other, "habit.h2")
        otherList = [.object(habit("h2", title: "Edited here"))]
        other.noteLocal(.habit, items: otherList, now: 2)
        XCTAssertTrue(other.applyRemoteDeletion(recordName: "habit.h2", to: &otherList))
        XCTAssertEqual(object(otherList.first)["title"], .string("Edited here"))
        XCTAssertNotNil(other.outgoing("habit.h2"))
        XCTAssertNil(other.outgoing("habit.h2")?.systemFields, "the record is created again")
    }

    func testADeleteThereRemovesAnItemNotEditedHereAndADeleteHereReachesThere() throws {
        var device = SyncReconciler()
        var list: [JSONValue] = [.object(habit("h1")), .object(habit("h2"))]
        device.noteLocal(.habit, items: list, now: 1)
        _ = try sent(&device, "habit.h1")
        _ = try sent(&device, "habit.h2")
        XCTAssertFalse(device.applyRemoteDeletion(recordName: "habit.h1", to: &list))
        XCTAssertEqual(list.compactMap { object($0)["id"] }, [.string("h2")])
        XCTAssertNil(device.ledger.entries["habit.h1"])

        list = []
        XCTAssertEqual(device.noteLocal(.habit, items: list, now: 2), [.delete("habit.h2")])
        device.didDelete(recordName: "habit.h2")
        XCTAssertTrue(device.allPending.isEmpty)
        // An item that never reached iCloud is not deleted there.
        list = [.object(habit("h3"))]
        device.noteLocal(.habit, items: list, now: 3)
        XCTAssertTrue(device.noteLocal(.habit, items: [], now: 4).isEmpty)
        XCTAssertTrue(device.allPending.isEmpty)
    }

    func testTheFirstSyncOfTwoDevicesWithDataMergesAndDeletesNothing() throws {
        // iCloud has h1 (with a history) and h2; this device has its own h1 and h3, of unknown age.
        var device = SyncReconciler()
        var list: [JSONValue] = [.object(habit("h1", title: "Old title", done: ["2026-12-01"])), .object(habit("h3"))]
        XCTAssertEqual(Set(device.noteLocal(.habit, items: list, now: 0)), [.save("habit.h1"), .save("habit.h3")])
        XCTAssertTrue(device.applyRemote(try remote(habit("h1", title: "New title", done: ["2026-12-02"]), at: 1_000), to: &list))
        XCTAssertFalse(device.applyRemote(try remote(habit("h2"), at: 1_000), to: &list))
        XCTAssertEqual(list.count, 3)
        let h1 = object(list.first)
        XCTAssertEqual(h1["title"], .string("New title"), "iCloud's copy wins a plain field")
        XCTAssertEqual(h1["completedDates"], .array(["2026-12-01", "2026-12-02"].map(JSONValue.string)), "the histories are united")
        XCTAssertEqual(Set(device.allPending), [.save("habit.h1"), .save("habit.h3")])
    }

    func testARemoteItemThisBuildCannotReadIsNotWritten() throws {
        var device = SyncReconciler()
        var list: [JSONValue] = []
        let broken = try XCTUnwrap(SyncRemoteItem(recordName: "habit.h9", kind: .habit, payload: .object(["id": .string("h9")]), modifiedAt: 1, systemFields: nil))
        XCTAssertFalse(device.applyRemote(broken, to: &list))
        XCTAssertTrue(list.isEmpty)
        XCTAssertNil(SyncRemoteItem(recordName: "habit.other", kind: .habit, payload: .object(habit("h9")), modifiedAt: 1, systemFields: nil), "a name that is not the item's")
        // An element here that no model reads keeps its place, and is neither sent nor deleted.
        list = [.object(["id": .string("h9"), "title": .number(3)])]
        XCTAssertTrue(device.noteLocal(.habit, items: list, now: 1).isEmpty)
        XCTAssertFalse(device.applyRemote(try remote(habit("h9"), at: 2), to: &list))
        XCTAssertEqual(list, [.object(["id": .string("h9"), "title": .number(3)])])
    }

    func testRecordNamesAreTheKindAndTheIdOrAHashOfAnIdCloudKitCannotCarry() {
        XCTAssertEqual(SyncRecordName.make(.todo, id: "a1f0d2c4-6b7e"), "todo.a1f0d2c4-6b7e")
        XCTAssertEqual(SyncRecordName.make(.daily, id: "d1"), "daily.d1")
        let odd = SyncRecordName.make(.habit, id: "ü.1 /x")
        XCTAssertTrue(odd.hasPrefix("habit.h."))
        XCTAssertEqual(odd.count, "habit.h.".count + 64)
        XCTAssertEqual(odd, SyncRecordName.make(.habit, id: "ü.1 /x"))
        XCTAssertNotEqual(SyncRecordName.make(.todo, id: "x"), SyncRecordName.make(.habit, id: "x"))
    }

    func testRebaseOwesEverythingAgainAndDeletesNothing() throws {
        var device = SyncReconciler()
        let list: [JSONValue] = [.object(habit("h1")), .object(habit("h2"))]
        device.noteLocal(.habit, items: list, now: 1)
        _ = try sent(&device, "habit.h1")
        _ = try sent(&device, "habit.h2")
        device.noteLocal(.habit, items: [list[0]], now: 2)
        XCTAssertEqual(device.rebaseAll(), [.save("habit.h1")])
        XCTAssertNil(device.ledger.entries["habit.h2"])
    }

    // MARK: The stored formats: no migration

    /// The lists of both earlier releases (1.0 and 1.1) and the per-key fixtures, as stored: a first sync reads them, owes every item exactly as stored, and leaves every byte of the store as it was. Sync adds no field to an item; its bookkeeping is its own file.
    func testTheStoredListsOfEarlierReleasesSyncAsTheyAreAndStayUnchanged() throws {
        var dumps: [[String: String]] = []
        for name in ["preferences-1.0.json", "preferences-1.1.json"] {
            dumps.append(try XCTUnwrap(JSONSerialization.jsonObject(with: try SharedFixture.data(named: name)) as? [String: String]))
        }
        var fixtures: [String: String] = [:]
        for kind in SyncItemKind.allCases { fixtures[kind.key.rawKey] = try TaskLockFixture.text(kind.key.rawKey) }
        dumps.append(fixtures)

        for dump in dumps {
            defaults.removePersistentDomain(forName: suite)
            for (key, text) in dump { defaults.set(text, forKey: "CapacitorStorage." + key) }
            let before = SyncItemKind.allCases.map { try? store.text(forKey: $0.key.rawKey) }
            var device = SyncReconciler()
            var owed = 0
            for kind in SyncItemKind.allCases {
                let items = BackupArchive.array(try store.text(forKey: kind.key.rawKey))
                let readable = items.filter(kind.reads)
                let pending = device.noteLocal(kind, items: items, now: 0)
                XCTAssertEqual(pending.count, readable.count, "\(kind): every item is owed")
                owed += pending.count
                var answers: [SyncRemoteItem] = []
                for item in readable {
                    guard case .string(let id)? = object(item)["id"] else { return XCTFail("an item without an id") }
                    let name = SyncRecordName.make(kind, id: id)
                    let outgoing = try XCTUnwrap(device.outgoing(name))
                    XCTAssertEqual(JSONValue.parse(outgoing.payloadText), item, "sent exactly as stored")
                    XCTAssertEqual(outgoing.modifiedAt, 0)
                    answers.append(try sent(&device, name))
                }
                // iCloud's answers are the same items: applying them writes nothing.
                try store.updateJSONList(for: kind.key) { list in
                    for answer in answers { device.applyRemote(answer, to: &list) }
                }
            }
            XCTAssertGreaterThan(owed, 0)
            XCTAssertEqual(SyncItemKind.allCases.map { try? store.text(forKey: $0.key.rawKey) }, before, "the store is untouched")
            XCTAssertNotNil(store.list(ToDo.self, for: .tasks))
            XCTAssertTrue(device.allPending.isEmpty)
        }
    }

    // MARK: The store's JSON writer

    func testTheJSONWriterKeepsWhatNoModelReadsWritesNothingUnchangedAndRefusesANonList() throws {
        var calls = 0
        let observation = store.observe { _ in calls += 1 }
        defer { observation.cancel() }
        try store.setText(##"[{"id":"h9","title":3},{"id":"h1","title":"Meditate","emoji":"🧘","color":"#FF6B35","targetDays":[1]}]"##, forKey: StoredKey.habits.rawKey, origin: .web)
        calls = 0
        try store.updateJSONList(for: .habits) { _ in }
        XCTAssertEqual(calls, 0, "no change, no write")
        try store.updateJSONList(for: .habits) { list in list.append(.object(self.habit("h2"))) }
        XCTAssertEqual(calls, 1)
        let list = BackupArchive.array(try store.text(forKey: StoredKey.habits.rawKey))
        XCTAssertEqual(list.count, 3)
        XCTAssertEqual(list.first, .object(["id": .string("h9"), "title": .number(3)]), "the unreadable element is where it was")

        try store.setText("{}", forKey: StoredKey.tasks.rawKey, origin: .web)
        XCTAssertThrowsError(try store.updateJSONList(for: .tasks) { $0.append(.null) })
        XCTAssertEqual(try store.text(forKey: StoredKey.tasks.rawKey), "{}")
        XCTAssertThrowsError(try store.updateJSONList(for: .focus) { _ in })
    }

    // MARK: A restore tells sync

    func testARestoreIsAnnouncedBeforeAndAfterItsWrites() throws {
        var seen: [String] = []
        let center = NotificationCenter.default
        let tokens = [CloudSyncNotice.listsWillBeReplaced, .listsWereReplaced].map { notice in
            center.addObserver(forName: notice.name, object: store, queue: nil) { _ in seen.append(notice.rawValue) }
        }
        let observation = store.observe { change in seen.append(change.key) }
        defer {
            for token in tokens { center.removeObserver(token) }
            observation.cancel()
        }
        try BackupArchive.restore(BackupArchive.Backup(exportedAt: nil, tasks: [], habits: [], dailies: []), in: store)
        XCTAssertEqual(seen, [CloudSyncNotice.listsWillBeReplaced.rawValue, "tl_tasks", "tl_habits", "tl_dailies", CloudSyncNotice.listsWereReplaced.rawValue])
    }

    func testABackupTheUserPickedSaysSoAndWinsOverICloudsFields() throws {
        var chosen: [Bool] = []
        let token = NotificationCenter.default.addObserver(forName: CloudSyncNotice.listsWereReplaced.name, object: store, queue: nil) { chosen.append(CloudSyncNotice.chosen($0)) }
        defer { NotificationCenter.default.removeObserver(token) }
        let backup = BackupArchive.Backup(exportedAt: nil, tasks: [], habits: [], dailies: [])
        try BackupArchive.restore(backup, in: store)
        try BackupArchive.restore(backup, in: store, chosen: true)
        XCTAssertEqual(chosen, [false, true])

        // What the two do with an item iCloud holds too, and with one only iCloud has.
        for (stamp, title) in [(300.0, "Backup"), (0, "iCloud")] {
            var device = SyncReconciler()
            var list: [JSONValue] = [.object(habit("h1", title: "Backup", done: ["2026-12-01"]))]
            device.noteLocal(.habit, items: list, now: stamp)
            device.applyRemote(try remote(habit("h1", title: "iCloud", done: ["2026-12-02"]), at: 200), to: &list)
            device.applyRemote(try remote(habit("h2", title: "Only there"), at: 200), to: &list)
            XCTAssertEqual(object(list.first)["title"], .string(title))
            XCTAssertEqual(object(list.first)["completedDates"], .array(["2026-12-01", "2026-12-02"].map(JSONValue.string)), "no day is lost")
            XCTAssertEqual(list.count, 2)
        }
    }

    // MARK: The records

    func testARecordCarriesTheItemAndReadsBackAsIt() throws {
        let payload = habit("h1", done: ["2026-12-01"])
        let outgoing = SyncOutgoing(kind: .habit, id: "h1", payloadText: try StoredJSON.encode(JSONValue.object(payload)), modifiedAt: 1_765_000_000_000, systemFields: nil)
        let record = CloudSyncRecords.record(outgoing, recordName: "habit.h1")
        XCTAssertEqual(record.recordType, "Item")
        XCTAssertEqual(record.recordID.zoneID.zoneName, "Items")
        XCTAssertEqual(record["itemId"] as? String, "h1")
        let item = try XCTUnwrap(CloudSyncRecords.remoteItem(record))
        XCTAssertEqual(item.payload, payload)
        XCTAssertEqual(item.kind, .habit)
        XCTAssertEqual(item.modifiedAt, 1_765_000_000_000, accuracy: 1)
        // The system fields come back as the same record.
        let again = try XCTUnwrap(CloudSyncRecords.record(fromSystemFields: CloudSyncRecords.systemFields(of: record)))
        XCTAssertEqual(again.recordID, record.recordID)
    }

    func testOnlyAnotherAccountStopsSync() {
        XCTAssertFalse(SyncAccountRule.isAnother("_a", than: nil))
        XCTAssertFalse(SyncAccountRule.isAnother("_a", than: "_a"))
        XCTAssertTrue(SyncAccountRule.isAnother("_b", than: "_a"))
    }

    func testTheStatusLinesAreTheirOwn() {
        let all: [CloudSyncStatus] = [.off, .syncing, .upToDate, .waiting, .unavailable, .storageFull, .accountChanged]
        XCTAssertEqual(Set(all.map(CloudSyncText.status)).count, all.count)
    }
}

/// The tab bar's slide: which tab a place is in, and where the pill stands under the finger.
final class TabSlideTests: XCTestCase {
    func testAPlaceBeyondAnEndIsTheEndsTab() {
        XCTAssertEqual(TabSlide.index(at: -40, width: 350, count: 5), 0)
        XCTAssertEqual(TabSlide.index(at: 69, width: 350, count: 5), 0)
        XCTAssertEqual(TabSlide.index(at: 71, width: 350, count: 5), 1)
        XCTAssertEqual(TabSlide.index(at: 350, width: 350, count: 5), 4)
        XCTAssertEqual(TabSlide.index(at: 900, width: 350, count: 5), 4)
        XCTAssertNil(TabSlide.index(at: 10, width: 0, count: 5))
    }

    func testThePillFollowsTheFingerAndStaysInTheRow() {
        XCTAssertEqual(TabSlide.pillCentre(finger: 123, width: 350, count: 5), 123)
        XCTAssertEqual(TabSlide.pillCentre(finger: -10, width: 350, count: 5), 35)
        XCTAssertEqual(TabSlide.pillCentre(finger: 400, width: 350, count: 5), 315)
        XCTAssertEqual(TabSlide.centre(of: 0, width: 350, count: 5), 35)
        XCTAssertEqual(TabSlide.centre(of: 4, width: 350, count: 5), 315)
    }
}

// MARK: - The phone's bar over every tab

/// Every tab's screen under the real tab bar (`ShellTabBar`, placed by
/// `shellPhoneBar` as the app places it), in a window of an iPhone 15 Pro's
/// size with its safe areas. Scrolled to its end, no tab's content may end
/// under the bar: what the bar covers there can never be read (Ali's report
/// of 2026-12-21, the Stats tab's milestones in Turkish). Checked at two
/// text sizes, because a longer language is a taller page, as a larger text
/// size is; the "Screenshots" workflow runs it once per language too.
///
/// With `SCREENSHOT_DIR` set it also writes what it checked:
/// `layout/<language>-<tab>-<size>-rest.png`.
@MainActor
final class ShellLayoutTests: XCTestCase {
    private let suite = "ShellLayoutTests"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var telemetry: Telemetry!
    private let appName = "App"

    /// The iPhone 15 Pro: 393 × 852 points, the Dynamic Island's top inset and the home indicator's bottom one.
    private static let phone = CGSize(width: 393, height: 852)
    private static let safeArea = UIEdgeInsets(top: 59, left: 0, bottom: 34, right: 0)

    override func setUp() async throws {
        try await super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        telemetry = Telemetry(store: store, makeTransport: { FakeCaptureTransport() })
        _ = telemetry.configure(Telemetry.Config(aptabaseKey: "", isDebug: false, appVersion: "1.2.0", postHogKey: "", context: .nothingKnown))
        let today = TasksFormat.localDay(Date())
        try store.setText(StoredJSON.encode([
            Daily(id: "d1", title: "Read 10 pages before bed", emoji: "📖", targetDays: [0, 1, 2, 3, 4, 5, 6], time: "22:00", isLocking: true, completedDates: [today]),
            Daily(id: "d2", title: "Make the bed", emoji: "🛏️", targetDays: [0, 1, 2, 3, 4, 5, 6], time: "08:00", isLocking: false),
        ]), forKey: StoredKey.dailies.rawValue, origin: .web)
    }

    override func tearDown() async throws {
        defaults?.removePersistentDomain(forName: suite)
        try await super.tearDown()
    }

    private var folder: URL? {
        guard let path = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true).appendingPathComponent("layout", isDirectory: true)
    }

    private var language: String { Bundle.main.preferredLocalizations.first ?? "en" }

    /// The tab's label from the App's catalog, as the bar shows it (the workflow puts the catalog next to the runner; English otherwise).
    private nonisolated static func label(_ tab: ShellTab) -> String {
        let english = ["today": "Today", "blocks": "Blocks", "stats": "Stats", "sleep": "Sleep", "profile": "Profile"]
        return Bundle.main.localizedString(forKey: "shell.tab.\(tab.rawValue)", value: english[tab.rawValue], table: nil)
    }

    private func screens() -> [(ShellTab, AnyView)] {
        let dailies = DailiesModel(store: store, telemetry: telemetry)
        let blocker = BlockerModel(store: store, telemetry: telemetry, appName: appName, onMac: false)
        let engagement = EngagementModel(store: store, telemetry: telemetry)
        let reminders = ReminderScheduler(store: store, center: QuietReminderCenter(), telemetry: telemetry)
        let settings = SettingsModel(
            store: store, reminders: reminders, telemetry: telemetry,
            appName: appName, premiumName: appName + " Premium", version: "1.2.0",
            links: SettingsLinks(privacyPolicy: URL(string: "https://example.test/privacy")!, termsOfUse: URL(string: "https://example.test/terms")!, manageSubscription: URL(string: "https://example.test/manage")!),
            isPremium: { false }
        )
        settings.engagement = engagement
        return [
            (.today, AnyView(TodayScreen(section: .constant(.dailies), label: { $0 == .dailies ? "Dailies" : "To-Dos" }) {
                DailiesScreen(model: dailies, appName: self.appName)
            } tasks: {
                Color.clear
            })),
            (.blocks, AnyView(BlocksScreen(model: blocker, engagement: engagement))),
            (.stats, AnyView(StatsTabScreen(model: settings))),
            (.sleep, AnyView(SleepScreen(model: blocker))),
            (.profile, AnyView(SettingsScreen(model: settings))),
        ]
    }

    func testNoTabEndsUnderTheBar() async throws {
        var failures: [String] = []
        for size in [DynamicTypeSize.large, .xxxLarge] {
            for (tab, screen) in screens() {
                if let failure = try await check(tab, screen, size: size) { failures.append(failure) }
            }
        }
        XCTAssert(failures.isEmpty, "In \(language), content ends under the bar:\n" + failures.joined(separator: "\n"))
    }

    /// Where the bar is, in the window's points.
    private final class BarFrame {
        var rect: CGRect = .zero
    }

    /// Draws the tab with the bar, scrolls its main scroll view to the end, and returns what is wrong, if anything.
    private func check(_ tab: ShellTab, _ screen: AnyView, size: DynamicTypeSize) async throws -> String? {
        let bar = BarFrame()
        let root = screen
            .shellPhoneBar {
                ShellTabBar(
                    selection: tab, select: { _ in },
                    title: Self.label,
                    symbol: { ["today": "checklist", "blocks": "shield", "stats": "chart.bar", "sleep": "moon.zzz", "profile": "person.crop.circle"][$0.rawValue] ?? "circle" },
                    activeColour: { _ in Palette.accent },
                    badgeCount: { $0 == .blocks ? 1 : 0 },
                    spokenLabel: Self.label
                )
                .background {
                    GeometryReader { proxy in
                        Color.clear
                            .onAppear { bar.rect = proxy.frame(in: .global) }
                            .onChange(of: proxy.frame(in: .global)) { _, rect in bar.rect = rect }
                    }
                }
            }
            .environment(\.dynamicTypeSize, size)
        let host = UIHostingController(rootView: root)
        host.additionalSafeAreaInsets = Self.safeArea
        let window = UIWindow(frame: CGRect(origin: .zero, size: Self.phone))
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(900))
        host.view.layoutIfNeeded()
        let name = "\(language)-\(tab.rawValue)-\(size == .large ? "large" : "xxxl")"
        try write(window, "\(name)-rest")

        guard let scroll = mainScrollView(in: host.view) else { return "\(name): no scroll view found" }
        let inset = scroll.adjustedContentInset
        let maxOffset = max(-inset.top, scroll.contentSize.height + inset.bottom - scroll.bounds.height)
        scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: maxOffset), animated: false)
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(400))
        host.view.layoutIfNeeded()

        // A list (Form) lays its content margins out inside its content size, so its end is its last row's; any other scroll's is its content size's.
        let contentEnd: CGFloat
        if let list = scroll as? UICollectionView, let last = list.visibleCells.map({ $0.convert($0.bounds, to: window).maxY }).max() {
            contentEnd = last
        } else {
            contentEnd = scroll.convert(CGPoint(x: 0, y: scroll.contentSize.height), to: window).y
        }
        let frame = scroll.convert(scroll.bounds, to: window)
        print("[layout] \(name): scroll \(frame.integral), content \(scroll.contentSize.height.rounded()), insets top \(inset.top.rounded()) bottom \(inset.bottom.rounded()), content ends at \(contentEnd.rounded()), bar \(bar.rect.integral)")
        guard bar.rect.height > 0 else { return "\(name): the bar was not laid out" }
        // The last of the content, scrolled as far as it goes, must end above the bar (half a point of slack for rounding).
        if contentEnd > bar.rect.minY + 0.5 {
            return "\(name): content ends at \(contentEnd.rounded()), the bar starts at \(bar.rect.minY.rounded())"
        }
        return nil
    }

    /// The tallest vertical scroll view: the tab's list or scroll.
    private func mainScrollView(in view: UIView) -> UIScrollView? {
        var found: [UIScrollView] = []
        func walk(_ view: UIView) {
            if let scroll = view as? UIScrollView, scroll.bounds.height > 200 { found.append(scroll) }
            view.subviews.forEach(walk)
        }
        walk(view)
        return found.max { $0.bounds.height < $1.bounds.height }
    }

    private func write(_ window: UIWindow, _ name: String) throws {
        guard let folder else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { context in
            // Only the picture at rest: a scrolled window comes back blank in a test with no host app ("Render server returned error"), from the render server and from its layers alike. The numbers in the [layout] line are the scrolled check.
            if !window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) {
                window.layer.render(in: context.cgContext)
            }
        }
        try image.pngData()?.write(to: folder.appendingPathComponent("\(name).png"))
    }
}
