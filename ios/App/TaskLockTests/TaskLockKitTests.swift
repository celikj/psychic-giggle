import XCTest
import TaskLockKit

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
