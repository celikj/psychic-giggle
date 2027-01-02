import CloudKit
import SwiftUI
@testable import TaskLockKit
import UIKit
import XCTest

final class TaskLockKitTests: XCTestCase {

    func testThereAreFiftyOneKeysAndTheFirstReleasesMarkersAreAmongThem() {
        XCTAssertEqual(StoredKey.allCases.count, 51)
        XCTAssertEqual(
            StoredKey.allCases.filter(\.isLegacyMarker).map(\.rawKey),
            ["tl_track_apps_selected", "tl_track_authorized", "tl_track_first_locking"]
        )
        XCTAssertTrue(StoredKey.allCases.allSatisfy { $0.rawKey.hasPrefix("tl_") })
        XCTAssertEqual(StoredKey.tasks.rawValue, "tl_tasks")
        XCTAssertEqual(StoredKey.pageSession.rawValue, "tl_page_session")
        XCTAssertEqual(Set(StoredKey.allCases.map(\.rawKey)).count, StoredKey.allCases.count)
    }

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
        XCTAssertEqual(StoredJSON.decode(Bool.self, try TaskLockFixture.text("tl_track_first_locking")), true)
        XCTAssertEqual(StoredJSON.decode(FirstLockingMarker.self, try TaskLockFixture.text("tl_first_locking")), FirstLockingMarker(userSet: true))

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

final class MotionTests: XCTestCase {
    func testTheRawValuesAreWhatThePassChose() {
        XCTAssertEqual(Motion.pressSeconds, 0.5)
        XCTAssertEqual(Motion.pressBounce, 0.3, accuracy: 0.0001)
        XCTAssertEqual(Motion.slideSeconds, 0.3)
        XCTAssertEqual(Motion.slideBounce, 0, accuracy: 0.0001)
        XCTAssertEqual(Motion.quickSeconds, 0.15)
        XCTAssertEqual(Motion.settleSeconds, 0.2)
        XCTAssertEqual(Motion.easeSeconds, 0.25)
        XCTAssertEqual(Motion.fillSeconds, 0.7)
        XCTAssertEqual(Motion.ringSweepSeconds, 0.4)
    }

    func testTheLocksMoodFollowsTheLight() {
        XCTAssertEqual(LockMood.of(lit: 0, open: false), .locked)
        XCTAssertEqual(LockMood.of(lit: 0.2, open: false), .started, "one item of five is already seen")
        XCTAssertEqual(LockMood.of(lit: 0.5, open: false), .started)
        XCTAssertEqual(LockMood.of(lit: 2.0 / 3, open: false), .almost)
        XCTAssertEqual(LockMood.of(lit: 1, open: false), .almost, "only an open lock lets it out")
        XCTAssertEqual(LockMood.of(lit: 0, open: true), .open)
    }

    func testTheLocksMoodFollowsWhatIsLeft() {
        XCTAssertEqual([0, 1, 2, 3, 9].map { LockMood.of(itemsLeft: $0) }, [.open, .almost, .started, .locked, .locked])
    }

    func testAStreakDressesTheLock() {
        XCTAssertEqual([0, 6, 7, 29, 30, 99, 100, 400].map { LockWear.of(streak: $0) }, [.nothing, .nothing, .scarf, .scarf, .beanie, .beanie, .crown, .crown])
        for kind in MilestoneKind.allCases where [.scarf, .beanie, .crown].contains(kind.newWear) {
            XCTAssertEqual(kind.newWear, LockWear.of(streak: kind.target), "\(kind): the celebration shows what the streak puts on")
        }
    }

    func testTheHatIsWornInJanuaryAndTheStreakDressesPeekAgainAfterIt() {
        let days = ["2026-12-31", "2027-01-01", "2027-01-31", "2027-02-01", "2028-01-15"]
        XCTAssertEqual(days.map { LockWear.worn(streak: 30, hat: .january, on: $0) }, [.beanie, .hat, .hat, .beanie, .hat])
        XCTAssertEqual(days.map { LockWear.worn(streak: 0, hat: .january, on: $0) }, [.nothing, .hat, .hat, .nothing, .hat])
        XCTAssertEqual(days.map { LockWear.worn(streak: 30, hat: .always, on: $0) }, Array(repeating: .hat, count: 5))
        XCTAssertEqual(days.map { LockWear.worn(streak: 30, hat: nil, on: $0) }, Array(repeating: .beanie, count: 5))
        XCTAssertFalse(PeekHat.isJanuary(""))
        XCTAssertFalse(PeekHat.isJanuary("2026-11-01"))
    }

    @MainActor
    func testNothingPeekWearsIsCutOffInAnyPoseOrSize() throws {
        func picture(_ view: some View) throws -> Data {
            try XCTUnwrap(ImageRenderer(content: view.padding(40)).uiImage?.pngData())
        }
        for size in [28, 48, 96] as [CGFloat] {
            for wear in LockWear.allCases {
                for mood in LockMood.allCases {
                    let lock = HouseLock(size: size, mood: mood, wear: wear)
                    XCTAssertEqual(try picture(lock.withHeadroom().clipped()), try picture(lock.withHeadroom()), "\(wear), \(mood), \(size)")
                }
            }
        }
        let bare = HouseLock(size: 96, mood: .started, wear: .hat)
        XCTAssertNotEqual(try picture(bare.clipped()), try picture(bare), "without the headroom a list row cuts the hat")
    }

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
        XCTAssertGreaterThan(Motion.unlockOpenSeconds, whole)
        XCTAssertNil(Motion.adjusted(Motion.unlock, reduceMotion: true))
    }

    func testReduceMotionDropsTheAnimationAndOtherwiseKeepsIt() {
        XCTAssertNil(Motion.adjusted(Motion.press, reduceMotion: true))
        XCTAssertNil(Motion.adjusted(Motion.slide, reduceMotion: true))
        XCTAssertNil(Motion.adjusted(.easeInOut(duration: Motion.fillSeconds), reduceMotion: true))
        XCTAssertNotNil(Motion.adjusted(Motion.press, reduceMotion: false))
        XCTAssertNotNil(Motion.adjusted(Motion.slide, reduceMotion: false))
        XCTAssertNotNil(Motion.adjusted(.easeInOut(duration: Motion.settleSeconds), reduceMotion: false))
    }

    func testTheStripSScrollIsOfTheVocabularyAndGated() {
        XCTAssertNotNil(Motion.adjusted(Motion.scroll, reduceMotion: false))
        XCTAssertNil(Motion.adjusted(Motion.scroll, reduceMotion: true))
    }
}

final class AppPileTests: XCTestCase {
    func testTheAppsStayOnTheScreenAndClearOfPeek() {
        for size in [CGSize(width: 350, height: 300), CGSize(width: 390, height: 270), CGSize(width: 390, height: 140), CGSize(width: 320, height: 96), CGSize(width: 1000, height: 300)] {
            for opened in [false, true] {
                let layout = AppPileLayout(size: size, opened: opened)
                for index in 0..<layout.count {
                    XCTAssertLessThan(abs(layout.offset(index).width), size.width / 2, "\(size) \(index)")
                    XCTAssertLessThan(abs(layout.offset(index).height), size.height / 2, "\(size) \(index)")
                }
            }
        }
        let strip = AppPileLayout(size: CGSize(width: 390, height: 140), opened: true)
        for index in 0..<strip.count {
            XCTAssertGreaterThan(abs(strip.offset(index).width), strip.lock * 0.7, "\(index) sits on Peek")
        }
        XCTAssertEqual(AppPileLayout(size: CGSize(width: 390, height: 270), opened: true).count, 9)
        XCTAssertEqual(strip.count, 8, "no app above Peek where there is no room")
    }
}

final class TouchTests: XCTestCase {
    func testARowFollowsTheFingerAndGivesWayPastItsEnd() {
        XCTAssertEqual(RowSwipe.offset(12, canCheck: true), 0, "it starts under the finger, without a jump")
        XCTAssertEqual(RowSwipe.progress(0), 0)
        XCTAssertEqual(RowSwipe.progress(-40), 0, "a delete fills nothing")
        XCTAssertEqual(RowSwipe.progress(36), 0.5, accuracy: 0.0001)
        XCTAssertEqual(RowSwipe.progress(RowSwipe.threshold), 1, "the ring closes where letting go checks it off")
        XCTAssertEqual(RowSwipe.progress(RowSwipe.limit), 1)
        XCTAssertLessThan(FirstCheckTip.travel, RowSwipe.threshold, "showing the swipe never looks like a check")
        XCTAssertEqual(RowSwipe.offset(62, canCheck: true), 50)
        XCTAssertEqual(RowSwipe.offset(-62, canCheck: true), -50)
        XCTAssertEqual(RowSwipe.offset(120, canCheck: true), RowSwipe.limit)
        let past = RowSwipe.offset(220, canCheck: true)
        XCTAssertGreaterThan(past, RowSwipe.limit)
        XCTAssertLessThan(past, RowSwipe.limit + 100 * RubberBand.stiffness)
        XCTAssertEqual(RowSwipe.offset(-220, canCheck: true), -past, accuracy: 0.0001)
        XCTAssertGreaterThan(RowSwipe.offset(420, canCheck: true), past)
    }

    func testARowThatIsNotDueGivesWayButCannotBeChecked() {
        XCTAssertGreaterThan(RowSwipe.offset(100, canCheck: false), 0)
        XCTAssertLessThan(RowSwipe.offset(100, canCheck: false), RowSwipe.threshold)
        XCTAssertNil(RowSwipe.armed(90, canCheck: false))
        XCTAssertNil(RowSwipe.outcome(400, predicted: 900, canCheck: false))
        XCTAssertEqual(RowSwipe.outcome(-100, predicted: -100, canCheck: false), .delete)
    }

    func testTheReleaseGoesWhereTheFingerWasGoing() {
        XCTAssertEqual(RowSwipe.outcome(84, predicted: 84, canCheck: true), .check)
        XCTAssertNil(RowSwipe.outcome(83, predicted: 83, canCheck: true))
        XCTAssertEqual(RowSwipe.outcome(40, predicted: 200, canCheck: true), .check, "a short flick counts")
        XCTAssertNil(RowSwipe.outcome(30, predicted: 400, canCheck: true), "a brush does not")
        XCTAssertEqual(RowSwipe.outcome(90, predicted: 80, canCheck: true), .check, "a finger that rolls back as it lifts still acts")
        XCTAssertNil(RowSwipe.outcome(100, predicted: 20, canCheck: true), "a flick back takes it back")
        XCTAssertNil(RowSwipe.outcome(-100, predicted: 300, canCheck: true))
        XCTAssertEqual(RowSwipe.outcome(-40, predicted: -200, canCheck: true), .delete)
        XCTAssertEqual(RowSwipe.armed(RowSwipe.threshold, canCheck: true), .check)
        XCTAssertEqual(RowSwipe.armed(-RowSwipe.threshold, canCheck: true), .delete)
        XCTAssertNil(RowSwipe.armed(71, canCheck: true))
    }

    func testTheWayHomeStartsAtTheFingersSpeed() {
        XCTAssertEqual(ReleaseSpring.velocity(from: 100, finger: -500), 5, accuracy: 0.0001)
        XCTAssertEqual(ReleaseSpring.velocity(from: 100, finger: 500), -5, accuracy: 0.0001)
        XCTAssertEqual(ReleaseSpring.velocity(from: 2, finger: 5000), -ReleaseSpring.fastest)
        XCTAssertEqual(ReleaseSpring.velocity(from: 0, finger: 500), 0)
    }

    func testAToastLeavesDownwardsOnly() {
        XCTAssertEqual(ToastPull.offset(30), 30)
        XCTAssertGreaterThan(ToastPull.offset(-60), -60)
        XCTAssertLessThan(ToastPull.offset(-60), 0)
        XCTAssertTrue(ToastPull.leaves(40, predicted: 40))
        XCTAssertTrue(ToastPull.leaves(12, predicted: 120))
        XCTAssertFalse(ToastPull.leaves(40, predicted: 5))
        XCTAssertFalse(ToastPull.leaves(-40, predicted: 60))
    }

    func testAPressIsFeltOnceAndNotWhenItWasAScroll() {
        let size = CGSize(width: 200, height: 50)
        let middle = CGPoint(x: 100, y: 25)
        var held = PressTouch()
        held.move(to: middle, translation: .zero, size: size)
        XCTAssertTrue(held.sinks)
        XCTAssertTrue(held.feelsHeld())
        XCTAssertFalse(held.feelsLifted(), "once per touch")
        var brushed = PressTouch()
        brushed.move(to: middle, translation: CGSize(width: 0, height: 7), size: size)
        XCTAssertFalse(brushed.feelsHeld())
        XCTAssertTrue(brushed.feelsLifted())
        var sloppy = PressTouch()
        sloppy.move(to: middle, translation: CGSize(width: 60, height: 4), size: size)
        XCTAssertTrue(sloppy.feelsLifted(), "a button that acts is felt")
        var scrolled = PressTouch()
        scrolled.scroll()
        XCTAssertFalse(scrolled.sinks)
        XCTAssertFalse(scrolled.feelsHeld())
        XCTAssertFalse(scrolled.feelsLifted())
        var away = PressTouch()
        away.move(to: CGPoint(x: 100, y: 90), translation: CGSize(width: 0, height: 65), size: size)
        XCTAssertFalse(away.sinks)
        away.move(to: middle, translation: .zero, size: size)
        XCTAssertTrue(away.sinks, "coming back presses it again")
    }

    func testTheUnlockCardComesFromThePadlockWhenItIsOnScreen() {
        let size = CGSize(width: 400, height: 800)
        XCTAssertEqual(UnlockPath.offset(from: CGRect(x: 10, y: 20, width: 40, height: 40), in: size), CGSize(width: -170, height: -360))
        XCTAssertNil(UnlockPath.offset(from: CGRect(x: 10, y: -90, width: 40, height: 40), in: size), "scrolled away")
        XCTAssertNil(UnlockPath.offset(from: nil, in: size))
    }
}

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

    func testEveryChoiceOfTheAppHasTheSameValueInTheMirror() {
        XCTAssertEqual(AppearanceChoice.allCases.map(\.rawValue), WidgetAppearance.allCases.map(\.rawValue))
        for choice in AppearanceChoice.allCases {
            XCTAssertEqual(WidgetAppearance.parse(choice.rawValue).rawValue, choice.rawValue)
        }
        XCTAssertEqual(WidgetAppearance.storageKey, "tasklock.appearance")
    }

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

final class PaletteTests: XCTestCase {
    private let dark = UITraitCollection(userInterfaceStyle: .dark)
    private let light = UITraitCollection(userInterfaceStyle: .light)

    private let darkValues: [PaletteToken: UInt32] = [
        .page: 0x12100F, .groupedPage: 0x12100F, .surface: 0x211D1C, .card: 0x211D1C, .inset: 0x2E2827, .control: 0x2E2827, .mark: 0x3A3332,
        .accent: 0xFF6B7D, .accentText: 0xFF6B7D, .lock: 0xD4213D, .lockText: 0xFFB3BC, .peek: 0xE5304C, .orange: 0xF97316, .done: 0x34D399, .warning: 0xF59E0B,
        .danger: 0xEF4444, .streak: 0xFB923C, .sky: 0x38BDF8, .amber: 0xFBBF24, .alert: 0xFBBF24, .caution: 0xFBBF24, .purple: 0xA855F7,
        .muted: 0x6B7280, .onAccent: 0x1E0A11,
        .house: 0x12100F, .houseRaised: 0x211D1C, .houseScreen: 0xFBF1E8,
        .visitor: 0xFFD27A, .visitorGlow: 0xF59A4A,
    ]

    private func rgba(_ color: UIColor) -> [Int] {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        XCTAssertTrue(color.getRed(&r, green: &g, blue: &b, alpha: &a))
        return [r, g, b, a].map { Int(($0 * 255).rounded()) }
    }

    func testTheDarkValues() {
        XCTAssertEqual(Set(darkValues.keys), Set(PaletteToken.allCases))
        for (token, hex) in darkValues {
            let rgb = PaletteRGB(hex)
            XCTAssertEqual(token.dark, rgb, "\(token)")
            XCTAssertEqual(rgba(token.uiColor.resolvedColor(with: dark)), [Int(rgb.red), Int(rgb.green), Int(rgb.blue), 255], "\(token)")
        }
    }

    func testTheLightValues() {
        let expected: [PaletteToken: UInt32] = [
            .page: 0xE8E5E3, .groupedPage: 0xE8E5E3, .inset: 0xDFDAD7, .control: 0xEFEDEB, .mark: 0xCAC4C1, .surface: 0xFFFFFF, .card: 0xFFFFFF,
            .accent: 0xD4213D, .accentText: 0xB3152F, .lock: 0xD4213D, .lockText: 0xFFFFFF, .peek: 0xD4213D, .alert: 0x92400E, .caution: 0x92400E, .orange: 0xEA580C,
            .done: 0x046C4E, .warning: 0x92400E, .danger: 0xB91C1C, .streak: 0x9A3412, .sky: 0x075985, .amber: 0x92400E, .purple: 0x7E22CE,
            .muted: 0x4B5160, .onAccent: 0xFFFFFF,
            .house: 0x12100F, .houseRaised: 0x211D1C, .houseScreen: 0xFBF1E8,
            .visitor: 0xFFD27A, .visitorGlow: 0xF59A4A,
        ]
        XCTAssertEqual(Set(expected.keys), Set(PaletteToken.allCases))
        for (token, hex) in expected {
            XCTAssertEqual(token.light, PaletteRGB(hex), "\(token)")
            let rgb = PaletteRGB(hex)
            XCTAssertEqual(rgba(token.uiColor.resolvedColor(with: light)), [Int(rgb.red), Int(rgb.green), Int(rgb.blue), 255], "\(token)")
        }
        XCTAssertEqual(PaletteText.lightSecondary, PaletteRGB(0x5E5355))
        XCTAssertEqual(PaletteText.lightTertiary, PaletteRGB(0x675B5E))
    }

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
        for colour in [PaletteText.darkSecondary, PaletteText.darkTertiary] {
            for background in [PaletteToken.page.dark, PaletteToken.card.dark, PaletteToken.control.dark] {
                XCTAssertGreaterThanOrEqual(ratio(colour, background), 4.5, "\(colour) on \(background)")
            }
        }
        let backgrounds = [PaletteToken.page.light, PaletteToken.card.light]
        XCTAssertGreaterThanOrEqual(ratio(PaletteToken.card.light, PaletteToken.page.light), 1.25)
        XCTAssertGreaterThanOrEqual(ratio(PaletteToken.mark.light, PaletteToken.card.light), 1.6)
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
        for fill in [PaletteToken.accent, .done, .danger, .sky, .purple] {
            XCTAssertGreaterThanOrEqual(ratio(PaletteToken.onAccent.light, fill.light), 4.5, "\(fill)")
            XCTAssertGreaterThanOrEqual(ratio(PaletteToken.onAccent.dark, fill.dark), 4.5, "\(fill) in dark")
        }
        for text in [PaletteRGB(0xFFFFFF), PaletteToken.houseScreen.light] {
            XCTAssertGreaterThanOrEqual(ratio(text, PaletteToken.lock.light), 4.5, "text on the lock's card and buttons")
        }
        XCTAssertEqual(PaletteToken.lock.dark, PaletteToken.lock.light)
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
        for token in [PaletteToken.house, .houseRaised, .houseScreen, .visitor, .visitorGlow] {
            XCTAssertEqual(token.light, token.dark, "\(token): not the same in light")
        }
        let house = PaletteToken.house.light
        let raised = PaletteToken.houseRaised.light
        let screen = PaletteToken.houseScreen.light
        XCTAssertGreaterThanOrEqual(ratio(screen, house), 7, "text on the house")
        XCTAssertGreaterThanOrEqual(ratio(house, screen), 7, "a button's text on the screen")
        XCTAssertGreaterThanOrEqual(ratio(screen, raised), 7, "text on a row")
        func faded(_ top: UInt8, _ under: UInt8) -> UInt32 { UInt32((Double(top) * 0.6 + Double(under) * 0.4).rounded()) }
        let terms = PaletteRGB(faded(screen.red, house.red) << 16 | faded(screen.green, house.green) << 8 | faded(screen.blue, house.blue))
        XCTAssertGreaterThanOrEqual(ratio(terms, house), 4.5, "the paywall's terms on the house")
        XCTAssertNotEqual(house, raised, "a row must stand out from the house")
        func asDrawn(_ token: PaletteToken) -> PaletteRGB {
            let a = rgba(token.uiColor.resolvedColor(with: dark))
            return PaletteRGB(UInt32(a[0] << 16 | a[1] << 8 | a[2]))
        }
        for token in [PaletteToken.accent, .done, .alert] {
            XCTAssertGreaterThanOrEqual(ratio(asDrawn(token), house), 4.5, "\(token) as text on the house")
        }
        XCTAssertGreaterThanOrEqual(ratio(house, asDrawn(.accent)), 4.5, "a check on the accent")
    }
}

@MainActor
final class ScreenshotTests: XCTestCase {
    private let suite = "ScreenshotTests"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var telemetry: Telemetry!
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

    private func seed() throws {
        let now = Date()
        func day(_ ago: Int) -> String {
            TasksFormat.localDay(Calendar.current.date(byAdding: .day, value: -ago, to: now)!)
        }
        let everyDay = [0, 1, 2, 3, 4, 5, 6]
        try store.setText(StoredJSON.encode([
            Daily(id: "d1", title: "Read 10 pages before bed", emoji: "📖", targetDays: everyDay, time: "22:00", isLocking: true, completedDates: [day(1), day(5)], frozenDates: [day(4)]),
            Daily(id: "d2", title: "Make the bed", emoji: "🛏️", targetDays: everyDay, time: "08:00", isLocking: false, completedDates: [day(1)]),
            Daily(id: "d3", title: "Take vitamins with breakfast", emoji: "💊", targetDays: everyDay, time: "09:00", isLocking: true, barcode: "4006381333931", completedDates: [day(1)]),
        ]), forKey: StoredKey.dailies.rawValue, origin: .web)
    }

    func testDailies() async throws {
        let model = DailiesModel(store: store, telemetry: telemetry)
        let tasks = TasksModel(store: store, telemetry: telemetry, setupStatus: { TasksModel.SetupStatus(approved: true, selectionCount: 1) })
        try await shoot("dailies", tall: 1400) { TodayScreen(tasks: tasks, dailies: model, appName: self.appName) }
    }

    func testTabs() async throws {
        let day = TasksFormat.localDay(Date())
        try store.setText(StoredJSON.encode([
            ToDo(id: "t1", title: "Finish chapter 4 notes", completed: false, date: day, priority: .medium, isLocking: true),
            ToDo(id: "t2", title: "Call the dentist", completed: false, date: day, priority: .medium, isLocking: false),
            ToDo(id: "t3", title: "Pay the phone bill", completed: true, date: day, priority: .medium, isLocking: true),
        ]), forKey: StoredKey.tasks.rawValue, origin: .web)
        let dailies = DailiesModel(store: store, telemetry: telemetry)
        let tasks = TasksModel(store: store, telemetry: telemetry, setupStatus: { TasksModel.SetupStatus(approved: true, selectionCount: 1) })
        try await shoot("today", tall: 1400) {
            TodayScreen(tasks: tasks, dailies: dailies, appName: self.appName)
        }
        let keptDailies = try store.text(forKey: StoredKey.dailies.rawValue) ?? "[]"
        let keptTasks = try store.text(forKey: StoredKey.tasks.rawValue) ?? "[]"
        try store.setText("[]", forKey: StoredKey.dailies.rawValue, origin: .web)
        try store.setText(StoredJSON.encode([
            ToDo(id: "t1", title: "Finish chapter 4 notes", completed: true, date: day, priority: .medium, isLocking: true),
        ]), forKey: StoredKey.tasks.rawValue, origin: .web)
        let open = TasksModel(store: store, telemetry: telemetry, setupStatus: { TasksModel.SetupStatus(approved: true, selectionCount: 1) })
        XCTAssertTrue(open.asksForTomorrow)
        try await shoot("today-tomorrow", tall: 900) {
            TodayScreen(tasks: open, dailies: DailiesModel(store: self.store, telemetry: self.telemetry), appName: self.appName)
        }
        open.planTomorrow("Finish chapter 4 notes")
        XCTAssertTrue(open.canUndoTomorrow)
        try await shoot("today-tomorrow-planned", tall: 900) {
            TodayScreen(tasks: open, dailies: DailiesModel(store: self.store, telemetry: self.telemetry), appName: self.appName)
        }
        try store.setText(keptDailies, forKey: StoredKey.dailies.rawValue, origin: .web)
        try store.setText(keptTasks, forKey: StoredKey.tasks.rawValue, origin: .web)
        let blocker = BlockerModel(store: store, telemetry: telemetry, appName: appName, onMac: false)
        let engagement = EngagementModel(store: store, telemetry: telemetry)
        try await shoot("blocks", tall: 2200) { BlocksScreen(model: blocker, engagement: engagement) }
        try await shoot("sleep", tall: 900) { NavigationStack { SleepScreen(model: blocker) } }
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

    func testFirstCheck() async throws {
        try store.setText("[]", forKey: StoredKey.dailies.rawValue, origin: .web)
        try store.setText(StoredJSON.encode([
            ToDo(id: "t1", title: "Work on my project for an hour", completed: false, date: TasksFormat.localDay(Date()), priority: .medium, isLocking: true),
        ]), forKey: StoredKey.tasks.rawValue, origin: .web)
        let tasks = TasksModel(store: store, telemetry: telemetry, setupStatus: { TasksModel.SetupStatus(approved: true, selectionCount: 1) })
        let dailies = DailiesModel(store: store, telemetry: telemetry)
        for (name, wait) in [("today-first-check", 0), ("today-first-check-shown", 1700)] {
            let host = UIHostingController(rootView: TodayScreen(tasks: tasks, dailies: dailies, appName: self.appName))
            let window = UIWindow(frame: CGRect(origin: .zero, size: Self.phone))
            window.overrideUserInterfaceStyle = .dark
            window.rootViewController = host
            window.isHidden = false
            defer { window.isHidden = true }
            host.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(800 + wait))
            let image = UIGraphicsImageRenderer(size: Self.phone).image { context in
                if !window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) { window.layer.render(in: context.cgContext) }
            }
            guard let folder else { return }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try image.pngData()?.write(to: folder.appendingPathComponent("\(name)-dark-phone.png"))
        }
    }

    func testTheJanuaryHat() async throws {
        let january = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 4, hour: 12)))
        let streak = (1...12).map { TasksFormat.localDay(Calendar.current.date(byAdding: .day, value: -$0, to: january)!) }
        try store.setText(StoredJSON.encode([
            ToDo(id: "t1", title: "Finish chapter 4 notes", completed: false, date: "2027-01-04", priority: .medium, isLocking: true),
        ]), forKey: StoredKey.tasks.rawValue, origin: .web)
        try store.setText(StoredJSON.encode([
            Daily(id: "d1", title: "Read 10 pages", emoji: "📖", targetDays: [0, 1, 2, 3, 4, 5, 6], isLocking: true, completedDates: streak),
        ]), forKey: StoredKey.dailies.rawValue, origin: .web)
        let engagement = EngagementModel(store: store, telemetry: telemetry, now: { january })
        engagement.foreground()
        XCTAssertEqual(engagement.wear, .hat)
        let chrome = ShellChrome(showsPremium: false, wear: engagement.wear, openPremium: {}, openProfile: {})
        let tasks = TasksModel(store: store, telemetry: telemetry, setupStatus: { TasksModel.SetupStatus(approved: true, selectionCount: 1) }, now: { january })
        let dailies = DailiesModel(store: store, telemetry: telemetry, now: { january })
        try await shoot("hat-today", tall: 900) {
            TodayScreen(tasks: tasks, dailies: dailies, appName: self.appName).environment(\.shellChrome, chrome)
        }
        try await shoot("hat-milestones", tall: 1200) { NavigationStack { MilestonesPage(model: engagement) } }
        try await shoot("hat-moment", tall: 600) { MilestoneCelebration(kinds: [.januaryHat], onClose: {}) }
        let moods: [LockMood] = [.locked, .started, .almost, .open, .strict, .asleep]
        try await shoot("hat-sizes", tall: 900) {
            VStack(spacing: 28) {
                ForEach([104, 64, 36, 28] as [CGFloat], id: \.self) { size in
                    HStack(spacing: size > 64 ? 0 : 12) {
                        ForEach(size > 64 ? Array(moods.prefix(3)) : moods, id: \.self) { HouseLock(size: size, mood: $0, wear: .hat) }
                    }
                }
                HStack { ForEach(moods.suffix(3), id: \.self) { HouseLock(size: 104, mood: $0, wear: .hat) } }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Palette.groupedPage)
        }
    }

    private static let pretendApps: [AppListItem] = [
        ("camera.fill", "Photogram", Color.pink), ("music.note", "Clipclap", .black), ("bird.fill", "Chirper", .blue),
        ("play.rectangle.fill", "Vidtube", .red), ("bubble.left.fill", "Chatter", .green), ("gamecontroller.fill", "Blockrush", .purple), ("cart.fill", "Shoply", .orange),
    ].map { symbol, name, colour in
        AppListItem(
            id: name,
            icon: AnyView(Image(systemName: symbol).font(.system(size: 14)).foregroundStyle(.white).frame(width: 28, height: 28).background(RoundedRectangle(cornerRadius: 6).fill(colour))),
            name: AnyView(Text(verbatim: name))
        )
    }

    func testRedesign() async throws {
        let day = TasksFormat.localDay(Date())
        let everyDay = [0, 1, 2, 3, 4, 5, 6]
        let streak = (1...12).map { TasksFormat.localDay(Calendar.current.date(byAdding: .day, value: -$0, to: Date())!) }
        try store.setText(StoredJSON.encode([
            ToDo(id: "t1", title: "Finish chapter 4 notes", completed: false, date: day, priority: .medium, isLocking: true),
            ToDo(id: "t2", title: "Call the dentist", completed: false, date: day, priority: .medium, isLocking: false),
            ToDo(id: "t3", title: "Pay the phone bill", completed: true, date: day, priority: .medium, isLocking: true),
        ]), forKey: StoredKey.tasks.rawValue, origin: .web)
        try store.setText(StoredJSON.encode([
            Daily(id: "d1", title: "Take vitamins", emoji: "💊", targetDays: everyDay, time: "00:01", isLocking: true, completedDates: streak),
            Daily(id: "d2", title: "Read 10 pages", emoji: "📖", targetDays: everyDay, time: "22:00", isLocking: false, completedDates: streak),
        ]), forKey: StoredKey.dailies.rawValue, origin: .web)
        try store.write(true, for: .screenTimeEnabled)
        let chrome = ShellChrome(showsPremium: true, wear: .scarf, openPremium: {}, openProfile: {})
        let apps = LockedAppsBuilder { Self.pretendApps }
        let dailies = DailiesModel(store: store, telemetry: telemetry)
        let tasks = TasksModel(store: store, telemetry: telemetry, setupStatus: { TasksModel.SetupStatus(approved: true, selectionCount: 7) })
        let blocker = BlockerModel(store: store, telemetry: telemetry, screenTime: StoreScreenTime(blocking: true), appName: appName, onMac: false)
        let engagement = EngagementModel(store: store, telemetry: telemetry)
        let settings = SettingsModel(
            store: store, reminders: ReminderScheduler(store: store, center: QuietReminderCenter(), telemetry: telemetry), telemetry: telemetry,
            appName: appName, premiumName: appName + " Premium", version: "1.2.0",
            links: SettingsLinks(privacyPolicy: URL(string: "https://example.test/privacy")!, termsOfUse: URL(string: "https://example.test/terms")!, manageSubscription: URL(string: "https://example.test/manage")!),
            isPremium: { false }
        )
        settings.engagement = engagement
        func framed<V: View>(_ tab: ShellTab, @ViewBuilder _ make: @escaping () -> V) -> some View {
            make()
                .shellPhoneBar {
                    ShellTabBar(
                        selection: tab, select: { _ in }, title: { ["today": "Today", "blocks": "Blocks", "stats": "Progress"][$0.rawValue] ?? "" },
                        symbol: { ["today": "checklist", "blocks": "shield", "stats": "chart.bar"][$0.rawValue] ?? "" },
                        activeColour: { _ in Palette.accent }, badgeCount: { $0 == .blocks ? 2 : 0 }, spokenLabel: { $0.rawValue }
                    ) { AddBarButton(tasks: tasks, dailies: dailies) {} }
                }
                .environment(\.shellChrome, chrome)
                .environment(\.lockedApps, apps)
        }
        try await shoot("redesign-today", tall: 852) { framed(.today) { TodayScreen(tasks: tasks, dailies: dailies, appName: self.appName) } }
        try await shoot("redesign-blocks", tall: 1000) { framed(.blocks) { BlocksScreen(model: blocker, engagement: engagement) } }
        try await shootScrolled("redesign-today-scrolled", by: 190) { framed(.today) { TodayScreen(tasks: tasks, dailies: dailies, appName: self.appName) } }
        try await shootScrolled("redesign-blocks-scrolled", by: 90) { framed(.blocks) { BlocksScreen(model: blocker, engagement: engagement) } }
        try store.write(false, for: .screenTimeEnabled)
        let off = BlockerModel(store: store, telemetry: telemetry, screenTime: StoreScreenTime(blocking: false), appName: appName, onMac: false)
        try await shoot("redesign-blocks-off", tall: 1000) { framed(.blocks) { BlocksScreen(model: off, engagement: engagement) } }
        try await shoot("redesign-progress", tall: 1000) { framed(.stats) { StatsTabScreen(model: settings) } }
        try await shoot("redesign-profile", tall: 852) { SettingsScreen(model: settings) {} }
        try await shoot("redesign-apps", tall: 700) {
            AppListScreen(title: AppListText.mainTitle, items: Array(Self.pretendApps.prefix(4)), suggestions: Array(Self.pretendApps.suffix(3)), startsInCatalog: false, add: { _ in }, remove: { _ in }, cancel: {}, save: {}, catalogOpened: {}) { Color.clear }
        }
    }

    func testCalendar() async throws {
        let now = Date()
        func at(_ hours: Double) -> Date { Date(timeIntervalSince1970: ((now.timeIntervalSince1970 + hours * 3600) / 1800).rounded() * 1800) }
        func event(_ title: String, _ calendar: String, _ start: Double, _ length: Double) -> CalendarEventInput {
            CalendarEventInput(identifier: title, title: title, calendarId: calendar, start: at(start), end: at(start + length))
        }
        let access = FakeCalendarAccess()
        access.current = .granted
        access.list = [
            CalendarInfo(id: "school", title: "School", rgb: [0.2, 0.5, 0.95]), CalendarInfo(id: "home", title: "Home", rgb: [0.95, 0.6, 0.1]),
        ]
        access.items = [
            event("Algorithms lecture", "school", -0.5, 2), event("Dentist", "home", 4, 1), event("Physics lab", "school", 22, 2),
            event("Study group", "school", 27, 1.5), event("Dinner with Sam", "home", 52, 2),
        ]
        try store.setText("[]", forKey: StoredKey.dailies.rawValue, origin: .web)
        try store.write(true, for: .screenTimeEnabled)
        let engagement = EngagementModel(store: store, telemetry: telemetry, calendarAccess: access, canCelebrate: { false })
        await engagement.setCalendarLock(true)
        engagement.toggleEvent(try XCTUnwrap(engagement.calendarEvents.last).id)
        let blocker = BlockerModel(store: store, telemetry: telemetry, screenTime: StoreScreenTime(blocking: false, inAnEvent: true), appName: appName, onMac: false)
        XCTAssertTrue(blocker.calendarRuns)
        try await shoot("calendar-page", tall: 1100) { NavigationStack { CalendarLockPage(model: engagement, blocker: blocker) } }
        try await shoot("calendar-blocks", tall: 1000) {
            BlocksScreen(model: blocker, engagement: engagement)
                .environment(\.shellChrome, ShellChrome(showsPremium: false, wear: .nothing, openPremium: {}, openProfile: {}))
                .environment(\.lockedApps, LockedAppsBuilder { Self.pretendApps })
        }
        for (name, goal, connected, planned) in [("study", OnboardingGoal.study, false, true), ("work", .work, false, true), ("connected", .study, true, true), ("empty", .study, true, false)] {
            OnboardingProgress.write(OnboardingProgress(mode: .firstRun, skippedPlan: false, step: .calendar, answers: OnboardingAnswers(goals: [goal])), in: store)
            let services = FakeOnboardingServices()
            services.authorization = .approved
            services.selectionCount = 3
            services.calendarEvents = planned ? engagement.calendarEvents : []
            let model = OnboardingModel(mode: .firstRun, services: services, store: store, telemetry: telemetry)
            model.appear()
            XCTAssertEqual(model.state.step, .calendar)
            if connected { await model.connectCalendar() }
            try await shoot("setup-calendar-\(name)", tall: 667) { OnboardingScreen(model: model) }
        }
    }

    func testPractice() async throws {
        for (name, done) in [("practice", false), ("practice-open", true)] {
            try await shoot(name, tall: 420) {
                LockPractice(task: "Work on my project for an hour", hint: "Swipe the task right, or tap it.", finished: "That's how your apps open.", locked: "Locked", unlocked: "Open", done: done)
                    .padding(16)
                    .background(Palette.houseRaised)
                    .frame(maxHeight: .infinity)
                    .background(Palette.house)
            }
        }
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
        for (name, state) in [("settings-billing-grace", BillingIssueState.inGracePeriod), ("settings-billing-lapsed", .lapsed)] {
            let billing = SettingsModel(
                store: store, reminders: reminders, telemetry: telemetry,
                appName: appName, premiumName: appName + " Premium", version: "1.1.0", links: links,
                isPremium: { state == .inGracePeriod }, billingIssue: { state }
            )
            try await shoot(name, tall: 1400) { SettingsScreen(model: billing) }
        }
    }

    private static let pad = CGSize(width: 1032, height: 1376)

    func testIPad() async throws {
        let dailies = DailiesModel(store: store, telemetry: telemetry)
        let tasks = TasksModel(store: store, telemetry: telemetry, setupStatus: { TasksModel.SetupStatus(approved: true, selectionCount: 1) })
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
        try await shootPad("ipad-dailies", tab: .today) { TodayScreen(tasks: tasks, dailies: dailies, appName: self.appName) }
        try await shootPad("ipad-blocker", tab: .blocks) { BlockerScreen(model: blocker) }
        try await shootPad("ipad-settings", tab: .today) { SettingsScreen(model: settings) }
        try await shootPad("mac-blocker", tab: .blocks) { BlockerScreen(model: mac) }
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
        try await shoot("ipad-narrow-dailies", tall: 852) { TodayScreen(tasks: tasks, dailies: dailies, appName: self.appName) }
    }

    private func shootPad<V: View>(_ name: String, tab: ShellTab, @ViewBuilder _ make: @escaping () -> V) async throws {
        guard let folder else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let only = ProcessInfo.processInfo.environment["SCREENSHOT_STYLE"]
        let styles: [UIUserInterfaceStyle] = only == "light" ? [.light] : only == "dark" ? [.dark] : [.light, .dark]
        let labels: [ShellTab: String] = [.today: "Today", .blocks: "Blocks", .stats: "Progress"]
        let symbols: [ShellTab: String] = [.today: "checklist", .blocks: "shield", .stats: "chart.bar"]
        for style in styles {
            let scheme = style == .dark ? "dark" : "light"
            for (label, size) in [("portrait", Self.pad), ("landscape", CGSize(width: Self.pad.height, height: Self.pad.width))] {
                let shell = ShellSplitView(
                    selection: tab,
                    select: { _ in },
                    title: appName,
                    label: { labels[$0] ?? "" },
                    symbol: { symbols[$0] ?? "" },
                    tint: { _ in Palette.accent },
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

    private static let phone = CGSize(width: 393, height: 852)

    private func shootScrolled<V: View>(_ name: String, by offset: CGFloat, @ViewBuilder _ make: @escaping () -> V) async throws {
        guard let folder else { return }
        let style: UIUserInterfaceStyle = ProcessInfo.processInfo.environment["SCREENSHOT_STYLE"] == "light" ? .light : .dark
        let host = UIHostingController(rootView: make())
        let window = UIWindow(frame: CGRect(origin: .zero, size: CGSize(width: Self.phone.width, height: 600)))
        window.overrideUserInterfaceStyle = style
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(600))
        var queue: [UIView] = [host.view]
        while !queue.isEmpty {
            let view = queue.removeFirst()
            if let scroll = view as? UIScrollView, scroll.bounds.height > 200 {
                scroll.setContentOffset(CGPoint(x: 0, y: offset - scroll.adjustedContentInset.top), animated: false)
                break
            }
            queue += view.subviews
        }
        try await Task.sleep(for: .milliseconds(600))
        let image = UIGraphicsImageRenderer(size: window.bounds.size).image { context in window.layer.render(in: context.cgContext) }
        try image.pngData()?.write(to: folder.appendingPathComponent("\(name)-\(style == .dark ? "dark" : "light")-tall.png"))
    }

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

@MainActor
private final class QuietReminderCenter: TaskReminderCenter {
    func authorizationStatus() async -> TrialReminder.Permission { .prompt }
    func pendingIdentifiers() async -> [String] { [] }
    func cancelReminders(withIdentifiers identifiers: [String]) async {}
    func addReminder(identifier: String, content: ReminderContent, trigger: ReminderTrigger) async -> Bool { true }
    func requestAuthorization() async -> TrialReminder.Permission? { .granted }
}

@MainActor
final class StoreScreenshotTests: XCTestCase {
    private let suite = "StoreScreenshotTests"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var telemetry: Telemetry!
    private var locale: StoreLocale!
    private var catalog: [String: String] = [:]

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

        XCTAssertEqual(
            SettingsText.title, catalog["profile.title"],
            "The kit's String(localized:) is not in \(locale.language): no \(locale.language).lproj in the runner's main bundle at \(Bundle.main.bundlePath) (localizations \(Bundle.main.localizations))"
        )

        let blocker = BlockerModel(store: store, telemetry: telemetry, screenTime: StoreScreenTime(), appName: AppBrand.displayName, now: { fixed })
        let dailies = DailiesModel(store: store, telemetry: telemetry, now: { fixed })
        let tasks = TasksModel(store: store, telemetry: telemetry, setupStatus: { TasksModel.SetupStatus(approved: true, selectionCount: 1) }, now: { fixed })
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
        let blockerScreen = try await frame(1, "blocker", headlines[0], tab: 1, lockingLeft: left, top: Palette.groupedPage, to: folders) {
            BlockerScreen(model: blocker)
        }
        let dailiesScreen = try await frame(2, "dailies", headlines[1], tab: 0, lockingLeft: left, top: Palette.page, to: folders) {
            TodayScreen(tasks: tasks, dailies: dailies, appName: AppBrand.displayName)
        }
        let sleepScreen = try await frame(3, "sleep", headlines[2], tab: 1, lockingLeft: left, top: Palette.groupedPage, trim: 54, to: folders) {
            NavigationStack { SleepScreen(model: blocker) }
        }
        try await frame(4, "this-week", headlines[3], tab: 2, lockingLeft: left, top: Palette.groupedPage, trim: 54, endOnWholeGroup: true, to: folders) {
            StatsTabScreen(model: settings)
        }
        try await frame(5, "block-screen", headlines[4], tab: nil, lockingLeft: left, top: Palette.groupedPage, to: folders) {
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

        let header = ImageRenderer(content: StoreHeader(headline: headlines[0], screens: [blockerScreen, dailiesScreen, sleepScreen]).environment(\.colorScheme, .light))
        header.scale = 2
        header.isOpaque = true
        header.proposedSize = ProposedViewSize(StoreHeader.canvas)
        let banner = try XCTUnwrap(header.uiImage, "The header did not render")
        XCTAssertEqual(banner.size.width * banner.scale, 3840)
        XCTAssertEqual(banner.size.height * banner.scale, 1646)
        try XCTUnwrap(banner.pngData()).write(to: headerFolder.appendingPathComponent("\(locale.folder).png"))
    }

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
        var (blocker, dailies, engagement, settings) = try await models(blocking: true)
        try await raw("sleep-setup", .blocks, blocker.lockingLeft, dark, to: folder) { NavigationStack { SleepScreen(model: blocker) } }
        blocker.saveSleep(SleepSettings(enabled: true, bedtime: "23:00", wake: "07:00", blockId: blocker.sleep.blockId, unknownFields: blocker.sleep.unknownFields), label: EngagementText.sleepLabel)
        let left = blocker.lockingLeft
        func today(_ dailies: DailiesModel) -> some View {
            TodayScreen(
                tasks: TasksModel(store: store, telemetry: telemetry, setupStatus: { TasksModel.SetupStatus(approved: true, selectionCount: 1) }, now: { fixed }),
                dailies: dailies, appName: AppBrand.displayName
            )
        }
        try await raw("blocks", .blocks, left, dark, to: folder) { BlockerScreen(model: blocker, engagement: engagement) }
        try await raw("today", .today, left, dark, to: folder) { today(dailies) }
        try await raw("sleep", .blocks, left, dark, to: folder) { NavigationStack { SleepScreen(model: blocker) } }
        try await raw("stats", .stats, left, dark, to: folder) { StatsTabScreen(model: settings) }
        try await raw("block-stats", .stats, left, dark, to: folder) { BlockStatsPage(model: engagement, daysUnlocked: true) {} }
        try await raw("milestones", .stats, left, dark, to: folder) { MilestonesPage(model: engagement) }
        try await raw("block-screen", nil, left, dark, to: folder) { SettingsBlockScreenPage(model: settings) }
        try await raw("about", nil, left, dark, to: folder) { SettingsAboutPage(model: settings) }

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

    private func raw<V: View>(_ name: String, _ tab: ShellTab?, _ left: Int, _ dark: Bool, to folder: URL, @ViewBuilder _ make: @escaping () -> V) async throws {
        let labels = Dictionary(uniqueKeysWithValues: ShellTab.allCases.map { ($0, catalog["shell.tab.\($0.rawValue)"] ?? $0.rawValue) })
        let symbols: [ShellTab: String] = [.today: "checklist", .blocks: "shield", .stats: "chart.bar"]
        let page = tab == .today ? Palette.page : Palette.groupedPage
        let tint = tab == .blocks ? (left > 0 ? Palette.accent : Palette.done) : Palette.accent
        for (device, size, scale) in [("phone", CGSize(width: 402, height: 874), 3.0), ("duo", CGSize(width: 669, height: 951), 3.0), ("ipad", CGSize(width: 1032, height: 1376), 2.0)] {
            let pad = device == "ipad"
            let view = VStack(spacing: 0) {
                StoreStatusBar(time: statusTime, colour: dark ? .white : .black)
                if pad {
                    ShellSplitView(
                        selection: tab ?? .today, select: { _ in }, title: AppBrand.displayName,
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
                if !pad, let tab { StoreFloatingBar(labels: labels, symbols: symbols, active: tab, tint: tint, left: left, dark: dark) }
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

    @discardableResult
    private func frame<V: View>(
        _ number: Int, _ name: String, _ headline: StoreHeadline, tab: Int?, lockingLeft: Int, top: Color,
        trim: CGFloat = 0, endOnWholeGroup: Bool = false,
        to folders: StoreFolders, @ViewBuilder _ make: @escaping () -> V
    ) async throws -> UIImage {
        let labels = ["shell.tab.today", "shell.tab.blocks", "shell.tab.stats"].map { catalog[$0] ?? $0 }
        let phone = VStack(spacing: 0) {
            StoreStatusBar(time: statusTime)
            make()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if let tab { StoreTabBar(labels: labels, active: tab, lockingLeft: lockingLeft) }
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

    private var statusTime: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: locale.language)
        formatter.dateFormat = locale.language == "en" ? "h:mm" : "H:mm"
        return formatter.string(from: now)
    }

    private static func switches(in view: UIView) -> [UISwitch] {
        (view as? UISwitch).map { [$0] } ?? view.subviews.flatMap { switches(in: $0) }
    }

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
            for control in Self.switches(in: window) {
                let track = control.convert(control.bounds, to: window)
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
            let cg = UIGraphicsGetCurrentContext()!
            cg.saveGState()
            cg.clip(to: CGRect(x: 0, y: 0, width: screen.width, height: statusBar))
            image.draw(at: .zero)
            cg.restoreGState()
        }
    }
}

private struct StoreFolders {
    let iPhone: URL
    let duo: URL
}

private struct StoreDevice {
    let name: String
    let canvas: CGSize
    let pixels: CGSize
    let screen: CGSize
    let shown: CGFloat
    let corner: CGFloat
    let title: CGFloat
    let subtitle: CGFloat
    let top: CGFloat
    let header: CGFloat
    let gap: CGFloat

    static let iPhone = StoreDevice(
        name: "iPhone", canvas: CGSize(width: 440, height: 956), pixels: CGSize(width: 1320, height: 2868),
        screen: CGSize(width: 440, height: 720), shown: 396, corner: 44, title: 38, subtitle: 19, top: 60, header: 140, gap: 22
    )
    static let duo = StoreDevice(
        name: "Duo", canvas: CGSize(width: 669, height: 951), pixels: CGSize(width: 2007, height: 2853),
        screen: CGSize(width: 640, height: 760), shown: 560, corner: 52, title: 50, subtitle: 24, top: 56, header: 170, gap: 20
    )
    static let all = [iPhone, duo]
}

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

private enum StoreInk {
    static let title = Color(red: 0.07, green: 0.07, blue: 0.09)
    static let subtitle = Color(red: 0.36, green: 0.36, blue: 0.40)
    static var background: some View { Color.white.overlay(Palette.accent.opacity(0.07)) }
}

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

private struct StoreHeader: View {
    static let canvas = CGSize(width: 1920, height: 823)
    let headline: StoreHeadline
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
                                    .background(Circle().fill(Palette.lock))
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
        .padding(.trailing, 68)
        .overlay(alignment: .trailing) {
            Image(systemName: "plus")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Palette.onAccent)
                .frame(width: 58, height: 58)
                .background(Circle().fill(Palette.accent))
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 26)
    }
}

private struct StoreTabBar: View {
    let labels: [String]
    let active: Int
    let lockingLeft: Int

    private static let symbols = ["checklist", "shield", "chart.bar"]

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 0) {
                ForEach(0..<3, id: \.self) { index in
                    VStack(spacing: 3) {
                        Image(systemName: Self.symbols[index])
                            .font(.system(size: 22))
                            .overlay(alignment: .topTrailing) {
                                if index == 1, lockingLeft > 0 {
                                    Text(verbatim: String(lockingLeft))
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(Palette.onAccent)
                                        .padding(4)
                                        .background(Circle().fill(Palette.lock))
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
        if index == 1 { return lockingLeft > 0 ? Palette.accent : Palette.done }
        return Palette.accent
    }
}

@MainActor
private final class StoreReminderCenter: TaskReminderCenter {
    func authorizationStatus() async -> TrialReminder.Permission { .granted }
    func pendingIdentifiers() async -> [String] { [] }
    func cancelReminders(withIdentifiers identifiers: [String]) async {}
    func addReminder(identifier: String, content: ReminderContent, trigger: ReminderTrigger) async -> Bool { true }
    func requestAuthorization() async -> TrialReminder.Permission? { .granted }
}

@MainActor
private final class StoreScreenTime: BlockerScreenTime {
    private let blocking: Bool
    private let inAnEvent: Bool
    init(blocking: Bool = true, inAnEvent: Bool = false) {
        self.blocking = blocking
        self.inAnEvent = inAnEvent
    }
    func status() -> ShieldSync.Status {
        ShieldSync.Status(authorization: .approved, selectionCount: 9, tasksBlocking: blocking, scheduleBlocking: inAnEvent, focusBlocking: false)
    }
    func requestAccess(completion: @escaping @MainActor (BlockerAuthAnswer) -> Void) {}
    func chooseApps(type: BlockerRules.PickerType, addsOnly: Bool, completion: @escaping @MainActor (Int) -> Void) {}
    func setEnabled(_ value: Bool) {}
    func startEmergencyPass(minutes: Int) {}
    func startFocus(id: String, endsAt: String, tryNow: Bool) -> BlockerFocusStart { .needsApps }
    func cancelFocus(id: String) {}
}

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

private struct StoreHeadline {
    let title: String
    let subtitle: String
}

private struct StoreCopy {
    let headlines: [StoreHeadline]
    let todos: [String]
    let dailies: [String]
    let blockMessage: String
}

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

final class PaywallSavingsTests: XCTestCase {
    func testTheSavingIsRoundedDown() {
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

        phoneList = [.object(habit("h1", done: ["2026-12-01", "2026-12-02"]))]
        padList = [.object(habit("h1", done: ["2026-12-01", "2026-12-03"]))]
        phone.noteLocal(.habit, items: phoneList, now: 20)
        pad.noteLocal(.habit, items: padList, now: 21)
        let fromPhone = try sent(&phone, "habit.h1")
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
        var here = SyncReconciler()
        var list: [JSONValue] = [.object(habit("h1"))]
        here.noteLocal(.habit, items: list, now: 1)
        _ = try sent(&here, "habit.h1")
        list = []
        XCTAssertEqual(here.noteLocal(.habit, items: list, now: 2), [.delete("habit.h1")])
        here.applyRemote(try remote(habit("h1", title: "Edited there"), at: 3), to: &list)
        XCTAssertEqual(object(list.first)["title"], .string("Edited there"))
        XCTAssertFalse(here.owesDelete("habit.h1"), "the delete is no longer owed")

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
        list = [.object(habit("h3"))]
        device.noteLocal(.habit, items: list, now: 3)
        XCTAssertTrue(device.noteLocal(.habit, items: [], now: 4).isEmpty)
        XCTAssertTrue(device.allPending.isEmpty)
    }

    func testAListThatCannotBeReadIsNoDeletion() throws {
        for unreadable in [nil, "", "[{", #"{"a":1}"#, "null"] {
            XCTAssertNil(SyncItemKind.storedItems(unreadable), unreadable ?? "missing")
        }
        XCTAssertEqual(SyncItemKind.storedItems("[]"), [])

        var device = SyncReconciler()
        device.noteLocal(.habit, items: [.object(habit("h1"))], now: 1)
        _ = try sent(&device, "habit.h1")
        let items = try XCTUnwrap(SyncItemKind.storedItems("[]"))
        XCTAssertEqual(device.noteLocal(.habit, items: items, now: 2), [.delete("habit.h1")], "a list emptied on purpose still deletes")
    }

    private func stateFile() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("cloud-sync-\(UUID().uuidString)")
    }

    @MainActor
    func testAStateFileThatCannotBeReadIsLeftAlone() throws {
        let url = stateFile()
        defer { try? FileManager.default.removeItem(at: url) }
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let sync = CloudSync(store: store, stateURL: url)
        sync.start()
        XCTAssertFalse(sync.isEnabled)
        sync.setEnabled(true)
        XCTAssertFalse(sync.isEnabled, "nothing is written over a choice that wasn't read")
        var isFolder: ObjCBool = false
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder))
        XCTAssertTrue(isFolder.boolValue)
    }

    @MainActor
    func testSyncTurnedOffStaysOffWhenItsHistoryIsDamaged() throws {
        let url = stateFile()
        defer { try? FileManager.default.removeItem(at: url) }
        for text in [#"{"enabled":false,"ledger":{"entries":{}}}"#, #"{"enabled":false,"ledger":{"entries":{"x":7}}}"#] {
            try Data(text.utf8).write(to: url)
            let sync = CloudSync(store: store, stateURL: url)
            sync.start()
            XCTAssertFalse(sync.isEnabled, text)
            XCTAssertEqual(sync.status, .off, text)
        }
    }

    func testTheSyncHistoryOf12KeepsWhatItOwes() throws {
        struct State: Decodable { let ledger: SyncLedger }
        let state = try JSONDecoder().decode(State.self, from: try SharedFixture.data(named: "cloud-sync-1.2.json"))
        let dump = try XCTUnwrap(JSONSerialization.jsonObject(with: try SharedFixture.data(named: "preferences-1.2.json")) as? [String: String])
        var device = SyncReconciler(ledger: state.ledger)
        XCTAssertEqual(device.ledger.entries.count, 5)
        let owed = device.allPending
        XCTAssertEqual(owed.filter { if case .delete = $0 { return true } else { return false } }, [.delete("todo.deleted-1")])
        XCTAssertEqual(owed.count, 3)
        for kind in SyncItemKind.allCases {
            device.noteLocal(kind, items: try XCTUnwrap(SyncItemKind.storedItems(dump[kind.key.rawKey])), now: 1_765_200_000_000)
        }
        for pending in owed { XCTAssertTrue(device.allPending.contains(pending), "\(pending) is still owed") }
        XCTAssertFalse(device.allPending.contains { if case .delete(let name) = $0 { return name != "todo.deleted-1" } else { return false } })
        let again = try JSONDecoder().decode(SyncLedger.self, from: try JSONEncoder().encode(device.ledger))
        XCTAssertEqual(again, device.ledger)
    }

    @MainActor
    func testWorkWaitsUntilTheStoredDataCanBeRead() {
        var readable = false
        var ran: [String] = []
        let center = NotificationCenter()
        let gate = StorageGate(center: center) { readable }
        gate.whenOpen { ran.append("first") }
        gate.whenOpen { ran.append("second") }
        center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        XCTAssertFalse(gate.isOpen)
        XCTAssertEqual(ran, [])
        readable = true
        center.post(name: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil)
        XCTAssertTrue(gate.isOpen)
        XCTAssertEqual(ran, ["first", "second"])
        readable = false
        gate.whenOpen { ran.append("third") }
        center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        XCTAssertEqual(ran, ["first", "second", "third"], "once open it stays open, and nothing runs twice")
    }

    func testWhatChangedWhileSyncWasOffIsKeptWhenItIsOnAgain() throws {
        var device = SyncReconciler()
        var list: [JSONValue] = [.object(habit("h1", done: ["2026-12-01"])), .object(habit("h2")), .object(habit("h3"))]
        device.noteLocal(.habit, items: list, now: 1)
        for name in ["habit.h1", "habit.h2", "habit.h3"] { _ = try sent(&device, name) }
        XCTAssertTrue(device.hasHistory)
        device = SyncReconciler(ledger: try JSONDecoder().decode(SyncLedger.self, from: try JSONEncoder().encode(device.ledger)))

        list = [.object(habit("h1", done: ["2026-12-01", "2026-12-02"])), .object(habit("h3"))]
        XCTAssertEqual(Set(device.noteLocal(.habit, items: list, now: 50)), [.save("habit.h1"), .delete("habit.h2")])
        device.applyRemote(try remote(habit("h1", done: ["2026-12-01"]), at: 1), to: &list)
        device.applyRemote(try remote(habit("h2"), at: 1), to: &list)
        XCTAssertEqual(object(list.first)["completedDates"], .array(["2026-12-01", "2026-12-02"].map(JSONValue.string)), "the completion stays")
        XCTAssertEqual(list.count, 2, "the deleted item does not come back")
        XCTAssertEqual(Set(device.allPending), [.save("habit.h1"), .delete("habit.h2")])
    }

    func testSigningInAgainSendsEverythingButKeepsTheHistory() throws {
        var device = SyncReconciler()
        var list: [JSONValue] = [.object(habit("h1")), .object(habit("h2"))]
        device.noteLocal(.habit, items: list, now: 1)
        XCTAssertFalse(device.hasHistory)
        _ = try sent(&device, "habit.h1")
        _ = try sent(&device, "habit.h2")
        list = [list[0]]
        device.noteLocal(.habit, items: list, now: 2)
        device.sendEverythingAgain()
        XCTAssertEqual(device.allPending, [.save("habit.h1"), .delete("habit.h2")])
        device.applyRemote(try remote(habit("h1", title: "Edited there"), at: 5), to: &list)
        XCTAssertEqual(object(list.first)["title"], .string("Edited there"), "nothing was edited here")
        XCTAssertEqual(device.allPending, [.delete("habit.h2")])
    }

    func testAnItemDeletedDuringItsFirstUploadIsDeletedThereToo() throws {
        var device = SyncReconciler()
        var list: [JSONValue] = [.object(habit("h1"))]
        device.noteLocal(.habit, items: list, now: 1)
        let outgoing = try XCTUnwrap(device.outgoing("habit.h1"))
        device.willSend("habit.h1")
        list = []
        XCTAssertEqual(device.noteLocal(.habit, items: list, now: 2), [.delete("habit.h1")])

        var early = device
        early.applyRemote(try remote(habit("h1"), at: outgoing.modifiedAt), to: &list)
        XCTAssertEqual(list, [], "the copy that reached iCloud does not come back")
        XCTAssertTrue(early.owesDelete("habit.h1"))

        let payload = try XCTUnwrap(JSONValue.parse(outgoing.payloadText))
        XCTAssertTrue(device.didSave(recordName: "habit.h1", payload: payload, modifiedAt: 1, systemFields: Data([1])))
        XCTAssertTrue(device.owesDelete("habit.h1"))
        device.didDelete(recordName: "habit.h1")
        XCTAssertTrue(device.ledger.entries.isEmpty)
    }

    func testUndoDuringTheFirstUploadKeepsTheItem() throws {
        var device = SyncReconciler()
        let list: [JSONValue] = [.object(habit("h1"))]
        device.noteLocal(.habit, items: list, now: 1)
        device.willSend("habit.h1")
        device.noteLocal(.habit, items: [], now: 2)
        XCTAssertEqual(device.noteLocal(.habit, items: list, now: 3), [.save("habit.h1")])
        XCTAssertFalse(device.owesDelete("habit.h1"))
        XCTAssertFalse(device.didSave(recordName: "habit.h1", payload: list[0], modifiedAt: 1, systemFields: nil))
        XCTAssertTrue(device.allPending.isEmpty)

        var never = SyncReconciler()
        never.noteLocal(.habit, items: list, now: 1)
        XCTAssertTrue(never.noteLocal(.habit, items: [], now: 2).isEmpty, "nothing was sent, so nothing is owed")
    }

    func testTheHistoryOf12IsUpgradedOnceAndTreatsAnOpenUploadAsSent() throws {
        struct State: Decodable { let ledger: SyncLedger }
        let old = try JSONDecoder().decode(State.self, from: try SharedFixture.data(named: "cloud-sync-1.2.json")).ledger
        XCTAssertNil(old.version)
        var device = SyncReconciler(ledger: old)
        XCTAssertEqual(device.ledger.version, SyncLedger.currentVersion)
        let open = try XCTUnwrap(device.ledger.entries.first { $0.value.base == nil }?.key)
        XCTAssertNotNil(device.ledger.entries[open]?.sent)
        XCTAssertEqual(device.ledger.entries.filter { $0.value.sent != nil }.count, 1)
        XCTAssertEqual(device.noteLocal(.habit, items: [], now: 5), [.delete(open)])
        let written = try JSONDecoder().decode(SyncLedger.self, from: try JSONEncoder().encode(device.ledger))
        XCTAssertEqual(SyncReconciler(ledger: written), device)
    }

    @MainActor
    func testReplacingOrResettingTheListsWhileSyncIsOffForgetsTheHistory() throws {
        let url = stateFile()
        defer { try? FileManager.default.removeItem(at: url) }
        struct State: Decodable { let enabled: Bool?; let account: String?; let ledger: SyncLedger }
        var device = SyncReconciler()
        device.noteLocal(.habit, items: [.object(habit("h1"))], now: 1)
        _ = try sent(&device, "habit.h1")
        let ledger = String(decoding: try JSONEncoder().encode(device.ledger), as: UTF8.self)
        let changes: [(String, () throws -> Void, Bool)] = [
            ("an edit", { try self.store.setText("[]", forKey: StoredKey.habits.rawKey, origin: .native) }, true),
            ("a restore", { try BackupArchive.restore(BackupArchive.Backup(exportedAt: nil, tasks: [], habits: [], dailies: []), in: self.store) }, false),
            ("a reset", { self.store.reset(origin: .native) }, false),
        ]
        for (name, change, keeps) in changes {
            try Data(#"{"enabled":false,"account":"_a","ledger":\#(ledger)}"#.utf8).write(to: url)
            try store.setText("[]", forKey: StoredKey.habits.rawKey, origin: .native)
            let sync = CloudSync(store: store, stateURL: url)
            sync.start()
            try change()
            let state = try JSONDecoder().decode(State.self, from: try Data(contentsOf: url))
            XCTAssertEqual(state.ledger.entries.isEmpty, !keeps, name)
            XCTAssertEqual(state.enabled, false, name)
            XCTAssertEqual(state.account, "_a", name)
            withExtendedLifetime(sync) {}
        }
    }

    func testTheFirstSyncOfTwoDevicesWithDataMergesAndDeletesNothing() throws {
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
        let again = try XCTUnwrap(CloudSyncRecords.record(fromSystemFields: CloudSyncRecords.systemFields(of: record)))
        XCTAssertEqual(again.recordID, record.recordID)
    }

    func testOnlyAnotherAccountStopsSync() {
        XCTAssertFalse(SyncAccountRule.isAnother("_a", than: nil))
        XCTAssertFalse(SyncAccountRule.isAnother("_a", than: "_a"))
        XCTAssertTrue(SyncAccountRule.isAnother("_b", than: "_a"))
    }

    func testASaveICloudRefusedIsStillOwed() throws {
        var device = SyncReconciler()
        XCTAssertFalse(device.owesAnything)
        device.noteLocal(.habit, items: [.object(habit("h1"))], now: 1)
        XCTAssertTrue(device.owesAnything)
        _ = try sent(&device, "habit.h1")
        XCTAssertFalse(device.owesAnything)
        device.noteLocal(.habit, items: [], now: 2)
        XCTAssertTrue(device.owesAnything, "a delete is owed too")
        device.didDelete(recordName: "habit.h1")
        XCTAssertFalse(device.owesAnything)
    }

    func testAnErrorTheEngineRetriesIsNotReported() {
        let retried: [CKError.Code] = [.networkFailure, .networkUnavailable, .zoneBusy, .serviceUnavailable, .requestRateLimited]
        for code in retried { XCTAssertNil(SyncErrorRule.kind(code)) }
        XCTAssertEqual(SyncErrorRule.kind(.quotaExceeded), "quota")
        XCTAssertEqual(SyncErrorRule.kind(.permissionFailure), "account")
        XCTAssertEqual(SyncErrorRule.kind(.zoneNotFound), "zone")
        XCTAssertEqual(SyncErrorRule.kind(.invalidArguments), "other")
        XCTAssertEqual(CKError.Code.invalidArguments.rawValue, 12)
    }

    func testTheStatusLinesAreTheirOwn() {
        let all: [CloudSyncStatus] = [.off, .syncing, .upToDate, .waiting, .unavailable, .storageFull, .accountChanged]
        XCTAssertEqual(Set(all.map(CloudSyncText.status)).count, all.count)
    }
}

final class TabSlideTests: XCTestCase {
    func testAPlaceBeyondAnEndIsTheEndsTab() {
        XCTAssertEqual(TabSlide.index(at: -40, width: 350, count: 5), 0)
        XCTAssertEqual(TabSlide.index(at: 69, width: 350, count: 5), 0)
        XCTAssertEqual(TabSlide.index(at: 71, width: 350, count: 5), 1)
        XCTAssertEqual(TabSlide.index(at: 350, width: 350, count: 5), 4)
        XCTAssertEqual(TabSlide.index(at: 900, width: 350, count: 5), 4)
        XCTAssertNil(TabSlide.index(at: 10, width: 0, count: 5))
    }

    func testTheHighlightFollowsTheFingerAndGivesAtTheEnds() {
        XCTAssertEqual(TabSlide.centre(of: 0, width: 300, count: 3), 50)
        XCTAssertEqual(TabSlide.centre(of: 2, width: 300, count: 3), 250)
        XCTAssertEqual(TabSlide.lens(at: 123, width: 300, count: 3), 123)
        let past = TabSlide.lens(at: 330, width: 300, count: 3)
        XCTAssertGreaterThan(past, 250)
        XCTAssertLessThan(past, 265)
        XCTAssertLessThan(TabSlide.lens(at: -40, width: 300, count: 3), 50)
        XCTAssertEqual(TabSlide.lens(at: 40, width: 0, count: 3), 0)
    }

    func testAFlickCarriesTheHighlightOnAndASlowReleaseDoesNot() {
        XCTAssertEqual(TabSlide.carry(1000), 99, accuracy: 0.01)
        XCTAssertEqual(TabSlide.carry(-500), -49.5, accuracy: 0.01)
        XCTAssertEqual(TabSlide.carry(0), 0)
    }

    func testDraggingAwayFromTheBarCancels() {
        XCTAssertFalse(TabSlide.leaves(-40))
        XCTAssertTrue(TabSlide.leaves(-90))
        XCTAssertTrue(TabSlide.leaves(90))
    }

    func testTheBarShrinksWhileThePageScrollsAwayAndGrowsBackOnTheWayUp() {
        var scroll = BarScroll()
        scroll.moved(to: 200, atTop: true)
        scroll.moved(to: -10, atTop: false)
        XCTAssertTrue(scroll.isSmall)
        scroll.moved(to: -300, atTop: false)
        scroll.moved(to: -294, atTop: false)
        XCTAssertTrue(scroll.isSmall, "a small tremble is not a way back")
        scroll.moved(to: -286, atTop: false)
        XCTAssertFalse(scroll.isSmall)
        scroll.moved(to: -300, atTop: false)
        XCTAssertFalse(scroll.isSmall, "not yet far enough")
        scroll.moved(to: -312, atTop: false)
        XCTAssertTrue(scroll.isSmall)
        scroll.moved(to: 60, atTop: true)
        XCTAssertFalse(scroll.isSmall, "at the top the bar is always whole")
    }
}

@MainActor
final class AfterSheetTests: XCTestCase {
    @MainActor
    private final class Count {
        var closes = 0
        var runs = 0
    }

    func testWorkRunsAtOnceWithNoSheetUp() {
        let after = AfterSheet()
        let count = Count()
        after.run(closing: { count.closes += 1 }) { count.runs += 1 }
        XCTAssertEqual([count.closes, count.runs], [0, 1])
    }

    func testWorkWaitsForTheSheetToCloseAndRunsOnce() async throws {
        let after = AfterSheet(patience: 0.05)
        let count = Count()
        after.opened()
        after.run(closing: { count.closes += 1 }) { count.runs += 1 }
        XCTAssertEqual([count.closes, count.runs], [1, 0])
        after.closed()
        XCTAssertEqual(count.runs, 1)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(count.runs, 1)
        after.run(closing: { count.closes += 1 }) { count.runs += 1 }
        XCTAssertEqual([count.closes, count.runs], [1, 2])
    }

    func testWorkStillRunsWhenTheSheetNeverSaysItClosed() async throws {
        let after = AfterSheet(patience: 0.05)
        let count = Count()
        after.opened()
        after.run(closing: {}) { count.runs += 1 }
        XCTAssertEqual(count.runs, 0)
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(count.runs, 1)
    }
}

@MainActor
final class TallStepLayoutTests: XCTestCase {
    private func screens() -> [(String, AnyView)] {
        [
            ("streak intro", AnyView(StreakIntroScreen(state: .noStreak, streak: 0, onDone: { _ in }))),
            ("waiting room", AnyView(WaitingRoomView(seconds: 30, finish: { _ in }))),
            ("milestones", AnyView(MilestoneCelebration(kinds: Array(MilestoneKind.allCases.prefix(3)), onClose: {}))),
        ]
    }

    private func scroll(in screen: AnyView, size: CGSize, type: DynamicTypeSize) async throws -> UIScrollView? {
        let host = UIHostingController(rootView: screen.environment(\.dynamicTypeSize, type))
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(300))
        host.view.layoutIfNeeded()
        var found: [UIScrollView] = []
        func walk(_ view: UIView) {
            if let scroll = view as? UIScrollView { found.append(scroll) }
            view.subviews.forEach(walk)
        }
        walk(host.view)
        return found.max { $0.bounds.height < $1.bounds.height }
    }

    func testASmallPhoneWithLargeTypeScrollsAboveThePinnedButton() async throws {
        let size = CGSize(width: 375, height: 667)
        for (name, screen) in screens() {
            let found = try await scroll(in: screen, size: size, type: .accessibility3)
            let scroll = try XCTUnwrap(found, "\(name): nothing scrolls")
            XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height, name)
            XCTAssertLessThan(scroll.bounds.height, size.height - 60, "\(name): the button has no room of its own")
        }
    }

    func testAnOrdinaryPhoneShowsItAllWithoutScrolling() async throws {
        for (name, screen) in screens() {
            guard let scroll = try await scroll(in: screen, size: CGSize(width: 393, height: 852), type: .large) else { continue }
            XCTAssertLessThanOrEqual(scroll.contentSize.height, scroll.bounds.height + 1, name)
        }
    }
}

@MainActor
final class PullDownCoverTests: XCTestCase {
    func testAPullTellsTheScreenOnce() throws {
        var pulls = 0
        let host = PullDownHost(Color.red) { pulls += 1 }
        XCTAssertEqual(host.modalPresentationStyle, .pageSheet)
        XCTAssertEqual(host.sheetPresentationController?.prefersGrabberVisible, true)
        XCTAssertFalse(host.isPulledDown)
        let sheet = try XCTUnwrap(host.presentationController)
        host.presentationControllerDidDismiss(sheet)
        host.presentationControllerDidDismiss(sheet)
        XCTAssertTrue(host.isPulledDown)
        XCTAssertEqual(pulls, 1)
    }

    func testWhatFollowsAClosedScreenRunsOnce() {
        var runs = 0
        let gone = OnceGone { runs += 1 }
        gone()
        gone()
        XCTAssertEqual(runs, 1)
    }

    func testAShownCoverListensForThePullAndIsFoundUnderneath() async throws {
        let root = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 393, height: 852))
        window.rootViewController = root
        window.isHidden = false
        defer { window.isHidden = true }
        XCTAssertFalse(root.isUnderPullDownCover)
        let host = PullDownHost(Color.red) {}
        root.present(host, animated: false)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertTrue(host.presentationController?.delegate === host)
        XCTAssertTrue(root.isUnderPullDownCover)
    }
}

@MainActor
final class BackSwipeEdgeTests: XCTestCase {
    private static let size = CGSize(width: 393, height: 852)

    private func shown(_ screen: some View) async throws -> UIWindow {
        let window = UIWindow(frame: CGRect(origin: .zero, size: Self.size))
        window.rootViewController = UIHostingController(rootView: AnyView(screen))
        window.isHidden = false
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(300))
        return window
    }

    private func edges(in view: UIView) -> [BackSwipeEdgeView] {
        (view as? BackSwipeEdgeView).map { [$0] } ?? view.subviews.flatMap(edges)
    }

    private func checkEdge(in window: UIWindow, file: StaticString = #filePath, line: UInt = #line) throws {
        let found = edges(in: window)
        XCTAssertEqual(found.count, 1, file: file, line: line)
        let edge = try XCTUnwrap(found.first, file: file, line: line)
        let frame = edge.convert(edge.bounds, to: window)
        XCTAssertEqual(frame.minX, 0, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(frame.width, BackSwipeEdgeView.width, accuracy: 0.5, file: file, line: line)
        XCTAssertGreaterThan(frame.height, 400, file: file, line: line)
        XCTAssertTrue(window.hitTest(CGPoint(x: 8, y: frame.midY), with: nil) === edge, file: file, line: line)
        XCTAssertFalse(window.hitTest(CGPoint(x: 60, y: frame.midY), with: nil) === edge, file: file, line: line)
    }

    func testTheScreenTimeReportLeavesTheEdgeToTheBackSwipe() async throws {
        let builder = ScreenTimeReportBuilder(isAuthorized: { true }, report: { _, _ in AnyView(SystemDrawn()) }, card: { _ in AnyView(SystemDrawn()) })
        let window = try await shown(NavigationStack { ScreenTimePage() }.environment(\.screenTimeReport, builder))
        defer { window.isHidden = true }
        try checkEdge(in: window)
    }

    func testApplesAppPickerLeavesTheEdgeToTheBackSwipe() async throws {
        let window = try await shown(AppListScreen(
            title: "Apps", items: [], suggestions: [], startsInCatalog: true,
            add: { _ in }, remove: { _ in }, cancel: {}, save: {}, catalogOpened: {}
        ) { SystemDrawn() })
        defer { window.isHidden = true }
        try checkEdge(in: window)
    }

    func testADragUpOrDownTheEdgeNeverReachesTheSheetAround() {
        XCTAssertTrue(BackSwipeEdgeView.staysHere(CGPoint(x: 40, y: 600)))
        XCTAssertTrue(BackSwipeEdgeView.staysHere(CGPoint(x: -40, y: -600)))
        XCTAssertFalse(BackSwipeEdgeView.staysHere(CGPoint(x: 600, y: 40)))
        XCTAssertEqual(BackSwipeEdgeView().gestureRecognizers?.count, 1)
    }

    func testTheEdgeIsPaintedSoTouchesAreNotTakenByWhatLiesUnderIt() throws {
        var alpha: CGFloat = 0
        try XCTUnwrap(BackSwipeEdgeView().backgroundColor).getWhite(nil, alpha: &alpha)
        XCTAssertGreaterThan(alpha, 0)
        XCTAssertLessThan(alpha, 0.01)
    }

    private struct SystemDrawn: UIViewRepresentable {
        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            view.backgroundColor = .systemBackground
            return view
        }

        func updateUIView(_ view: UIView, context: Context) {}
    }
}

@MainActor
final class ShellLayoutTests: XCTestCase {
    private let suite = "ShellLayoutTests"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var telemetry: Telemetry!
    private let appName = "App"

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

    private nonisolated static func label(_ tab: ShellTab) -> String {
        let english = ["today": "Today", "blocks": "Blocks", "stats": "Progress"]
        return Bundle.main.localizedString(forKey: "shell.tab.\(tab.rawValue)", value: english[tab.rawValue], table: nil)
    }

    private func screens() -> [(ShellTab, AnyView)] {
        let dailies = DailiesModel(store: store, telemetry: telemetry)
        let tasks = TasksModel(store: store, telemetry: telemetry, setupStatus: { TasksModel.SetupStatus(approved: true, selectionCount: 1) })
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
            (.today, AnyView(TodayScreen(tasks: tasks, dailies: dailies, appName: self.appName))),
            (.blocks, AnyView(BlocksScreen(model: blocker, engagement: engagement))),
            (.stats, AnyView(StatsTabScreen(model: settings))),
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

    private final class BarFrame {
        var rect: CGRect = .zero
    }

    private func check(_ tab: ShellTab, _ screen: AnyView, size: DynamicTypeSize) async throws -> String? {
        let bar = BarFrame()
        let root = screen
            .shellPhoneBar {
                ShellTabBar(
                    selection: tab, select: { _ in },
                    title: Self.label,
                    symbol: { ["today": "checklist", "blocks": "shield", "stats": "chart.bar"][$0.rawValue] ?? "circle" },
                    activeColour: { _ in Palette.accent },
                    badgeCount: { $0 == .blocks ? 1 : 0 },
                    spokenLabel: Self.label
                ) { Circle().fill(Palette.lock).frame(width: 63, height: 63) }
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

        let contentEnd: CGFloat
        if let list = scroll as? UICollectionView, let last = list.visibleCells.map({ $0.convert($0.bounds, to: window).maxY }).max() {
            contentEnd = last
        } else {
            contentEnd = scroll.convert(CGPoint(x: 0, y: scroll.contentSize.height), to: window).y
        }
        let frame = scroll.convert(scroll.bounds, to: window)
        print("[layout] \(name): scroll \(frame.integral), content \(scroll.contentSize.height.rounded()), insets top \(inset.top.rounded()) bottom \(inset.bottom.rounded()), content ends at \(contentEnd.rounded()), bar \(bar.rect.integral)")
        guard bar.rect.height > 0 else { return "\(name): the bar was not laid out" }
        if contentEnd > bar.rect.minY + 0.5 {
            return "\(name): content ends at \(contentEnd.rounded()), the bar starts at \(bar.rect.minY.rounded())"
        }
        return nil
    }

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
            if !window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) {
                window.layer.render(in: context.cgContext)
            }
        }
        try image.pngData()?.write(to: folder.appendingPathComponent("\(name).png"))
    }
}
