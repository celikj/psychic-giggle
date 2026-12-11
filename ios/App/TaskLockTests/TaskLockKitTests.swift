import SwiftUI
import TaskLockKit
import UIKit
import XCTest

/// `TaskLockKit` as a whole: the list of persisted keys, and for every key a
/// fixture of real-format JSON that its model reads and writes back as the
/// same JSON.
final class TaskLockKitTests: XCTestCase {

    // MARK: The keys

    func testThereAreThirtySevenKeysAndTheFirstReleasesMarkersAreAmongThem() {
        XCTAssertEqual(StoredKey.allCases.count, 37)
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
        XCTAssertEqual(Motion.ringSweepSeconds, 0.6)
        XCTAssertEqual(Motion.ringSettleSeconds, 0.4)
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
    ]

    /// The system colours the screens used, by token.
    private let previousDarkSystemColours: [PaletteToken: UIColor] = [
        .page: .systemBackground,
        .groupedPage: .systemGroupedBackground,
        .surface: .secondarySystemBackground,
        .card: .secondarySystemGroupedBackground,
        .inset: .tertiarySystemBackground,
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
            .page: 0xF4F3F0, .groupedPage: 0xF4F3F0, .inset: 0xEFEDE9, .surface: 0xFFFFFF, .card: 0xFFFFFF,
            .accent: 0xD9480F, .accentText: 0xB83D0B, .alert: 0xC81E1E, .caution: 0xB45309, .glow: 0xEA580C, .orange: 0xEA580C, .done: 0x047857, .warning: 0xB45309,
            .danger: 0xC81E1E, .streak: 0xC2410C, .sky: 0x0369A1, .amber: 0xB45309, .purple: 0x7E22CE,
            .muted: 0x5B6170, .onAccent: 0xFFFFFF,
        ]
        XCTAssertEqual(Set(expected.keys), Set(PaletteToken.allCases))
        for (token, hex) in expected {
            XCTAssertEqual(token.light, PaletteRGB(hex), "\(token)")
            let rgb = PaletteRGB(hex)
            XCTAssertEqual(rgba(token.uiColor.resolvedColor(with: light)), [Int(rgb.red), Int(rgb.green), Int(rgb.blue), 255], "\(token)")
        }
        XCTAssertEqual(PaletteText.lightSecondary, PaletteRGB(0x5C5B62))
        XCTAssertEqual(PaletteText.lightTertiary, PaletteRGB(0x6B6A70))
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
        let backgrounds = [PaletteToken.page.light, PaletteToken.card.light]
        // The inset box differs from the page it sits on, and its secondary and tertiary text stay at AA.
        XCTAssertNotEqual(PaletteToken.inset.light, PaletteToken.page.light)
        XCTAssertNotEqual(PaletteToken.inset.light, PaletteToken.card.light)
        for colour in [PaletteText.lightSecondary, PaletteText.lightTertiary] {
            XCTAssertGreaterThanOrEqual(ratio(colour, PaletteToken.inset.light), 4.5, "\(colour) on inset")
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
            XCTAssertGreaterThanOrEqual(ratio(PaletteToken.onAccent.light, fill.light), 4.0, "\(fill)")
        }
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
        try store.setText(StoredJSON.encode([
            Habit(id: "h1", title: "Meditate for ten minutes", emoji: "🧘", completedDates: [day(1), day(2), day(3)], color: "#A78BFA", targetDays: everyDay),
            Habit(id: "h2", title: "Drink water", emoji: "💧", completedDates: [day(1)], color: "#4F9EF8", targetDays: everyDay),
        ]), forKey: StoredKey.habits.rawValue, origin: .web)
    }

    func testDailies() async throws {
        let model = DailiesModel(store: store, telemetry: telemetry)
        try await shoot("dailies", tall: 1400) { DailiesScreen(model: model, appName: self.appName) }
    }

    func testHabits() async throws {
        let model = HabitsModel(store: store, telemetry: telemetry)
        try await shoot("habits", tall: 1400) { HabitsScreen(model: model) }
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
