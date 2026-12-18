// The native Tasks tab's model (P3-01b): the paywall throttle, the screen's dates and
// percentage, and `TasksModel` over a real `PersistedStore`. They lived at the end of
// TaskRulesTests.swift until the registration commit of that task. The shell's rules
// (`ShellRulesTests`) are at the end of this file: the fix for review 6211070890 added
// them without registering a test file of their own.

import Foundation
import XCTest
import TaskLockKit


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

    /// Review 6215913513, finding 8: a cover the router refused gives back the view the request counted and the held-back count it had cleared; a request that was held back has nothing to give back.
    func testACoverThatNeverAppearedGivesItsViewAndItsHeldBackCountBack() {
        let throttle = TasksPaywallThrottle()
        _ = throttle.request(.firstUnlock, trigger: .proactive, now: 0)
        throttle.dismissed(.firstUnlock, now: 0)
        XCTAssertEqual(throttle.request(.firstUnlock, trigger: .proactive, now: 1000), .heldBack)
        // The window is over: it opens, saying one request was held back and one view came before.
        let refused = throttle.request(.firstUnlock, trigger: .proactive, now: 10_000 + window)
        XCTAssertEqual(refused, .open(throttled: 1, sessionViews: 1))
        // The router refused that cover: as if it had never been asked.
        throttle.uncount(refused, for: .firstUnlock)
        XCTAssertEqual(throttle.request(.settings, trigger: .user, now: 20_000), .open(throttled: 0, sessionViews: 1))
        throttle.dismissed(.firstUnlock, now: 25_000)
        XCTAssertEqual(throttle.request(.firstUnlock, trigger: .proactive, now: 30_000), .heldBack)
        XCTAssertEqual(throttle.request(.firstUnlock, trigger: .proactive, now: 25_000 + window), .open(throttled: 2, sessionViews: 2))
        // A request that was held back has nothing to give back.
        throttle.uncount(.heldBack, for: .firstUnlock)
        XCTAssertEqual(throttle.request(.daily, trigger: .limit, now: 40_000), .open(throttled: 0, sessionViews: 3))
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

    /// The locale of the app's strings (`getDeviceLanguageTag`): the user's first preferred language in the app's language, with its region; the app's language alone when the user lists none in it. One helper for the four screens that format dates and numbers (the final audit's F20).
    func testTheAppSLocaleIsTheUserSFirstLanguageInTheAppSLanguage() {
        XCTAssertEqual(TasksFormat.locale(appLanguage: "de", preferredLanguages: ["en-US", "de-AT"]).identifier, "de-AT")
        XCTAssertEqual(TasksFormat.locale(appLanguage: "DE", preferredLanguages: ["de", "en"]).identifier, "de")
        // French in Canada is not French in France: the first one listed wins.
        XCTAssertEqual(TasksFormat.locale(appLanguage: "fr", preferredLanguages: ["fr-CA", "fr-FR"]).identifier, "fr-CA")
        // Nothing on the user's list is in the app's language: the language itself.
        XCTAssertEqual(TasksFormat.locale(appLanguage: "tr", preferredLanguages: ["en-US", "de-DE"]).identifier, "tr")
        XCTAssertEqual(TasksFormat.locale(appLanguage: "en", preferredLanguages: []).identifier, "en")
        // A language is matched whole, or with its region: never as the start of another tag.
        XCTAssertEqual(TasksFormat.locale(appLanguage: "de", preferredLanguages: ["dew-US"]).identifier, "de")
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
    var successes = 0

    func tick() { ticks += 1 }
    func delete() { deletes += 1 }
    func success() { successes += 1 }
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

    private func makeModel(throttle: TasksPaywallThrottle? = nil, openSettings: @escaping @MainActor () -> Void = {}) -> TasksModel {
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
            throttle: throttle,
            newId: { self.ids.isEmpty ? "new" : self.ids.removeFirst() },
            now: { clock.now },
            openSettings: openSettings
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

    func testTheSessionsOneThrottleIsSharedWithTheDailiesTab() throws {
        // The App target hands the Tasks and Dailies tabs one throttle, as the web layer has one per session: a view the Dailies tab had counts here.
        let shared = TasksPaywallThrottle()
        XCTAssertEqual(shared.request(.daily, trigger: .limit, now: 0), .open(throttled: 0, sessionViews: 0))
        try seed([task("one", date: today, locking: true)])
        let model = makeModel(throttle: shared)
        model.startAdding()
        model.setEditorTitle("Second")
        model.toggleEditorLocking()
        model.submitEditor()
        XCTAssertEqual(paywall.requests.first?.sessionViews, 1)
        XCTAssertEqual(shared.request(.daily, trigger: .user, now: 1), .open(throttled: 0, sessionViews: 2))
    }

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
        // The store is the one that knows: the list is not fully readable, so it will refuse to replace it.
        XCTAssertEqual(store.list(ToDo.self, for: .tasks)?.isFullyReadable, false)
        XCTAssertEqual(model.tasks.count, 1, "the elements that can be read still show")

        model.startAdding()
        model.setEditorTitle("Keep me")
        model.submitEditor()
        XCTAssertEqual(model.alert, .listNotReadable)
        XCTAssertEqual(model.editor?.title, "Keep me", "the text as typed is not lost")
        XCTAssertEqual(try store.text(forKey: "tl_tasks"), text, "nothing was written over")
        XCTAssertEqual(events, ["app_error"], "nothing of the item's; the refusal is reported")

        model.dismissAlert()
        model.requestDelete(model.tasks[0])
        XCTAssertEqual(model.alert, .listNotReadable)
        XCTAssertEqual(model.tasks.count, 1)
        XCTAssertEqual(events, ["app_error"], "the same refusal once per session")

        // Text that is not a list at all is refused the same way.
        try store.setText("{\"oops\":1}", forKey: "tl_tasks", origin: .web)
        XCTAssertNil(store.list(ToDo.self, for: .tasks))
        XCTAssertTrue(model.tasks.isEmpty)
    }

    /// A refused save is `app_error` (`SaveRefusal`): the store's own case for its name, once per kind and name per session, with nothing of the key or the item in it, and the review prompt's error reading. The alert of a list this build cannot read offers the Settings tab, and its button opens it.
    func testARefusedSaveIsReportedOnceASessionAndTheAlertOpensSettings() throws {
        try store.setText("[{\"id\":\"x\"}]", forKey: "tl_tasks", origin: .web)
        var opened = 0
        let model = makeModel(openSettings: { opened += 1 })
        XCTAssertNil(telemetry.lastErrorAtMs)

        model.startAdding()
        model.setEditorTitle("Keep me")
        model.submitEditor()
        XCTAssertEqual(model.alert, .listNotReadable)
        XCTAssertEqual(events, ["app_error"])
        let reported = try XCTUnwrap(sink.events.first { $0.event == "app_error" })
        XCTAssertEqual(reported.props["kind"], .string("store"))
        XCTAssertEqual(reported.props["name"], .string("list_not_fully_readable"))
        XCTAssertFalse(reported.props.keys.contains("key"), "the store's key is not sent")
        XCTAssertNotNil(telemetry.lastErrorAtMs, "the review prompt's error reading")

        // Said on screen again, not sent again.
        model.dismissAlert()
        model.startAdding()
        model.setEditorTitle("Again")
        model.submitEditor()
        XCTAssertEqual(model.alert, .listNotReadable)
        XCTAssertEqual(events, ["app_error"])

        // Other failures keep today's message.
        XCTAssertEqual(SaveRefusal.message(for: PersistedStore.StoreError.valueNotReadable(.focus)), .couldNotSave)
        XCTAssertEqual(SaveRefusal.message(for: URLError(.badURL)), .couldNotSave)

        model.openSettings()
        XCTAssertEqual(opened, 1)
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
        XCTAssertEqual(haptics.successes, 0)

        model.toggle(model.tasks[0])
        XCTAssertTrue(model.celebrating)
        // The celebration's beginning is `hapticSuccess` (App.tsx), once.
        XCTAssertEqual(haptics.successes, 1)

        // Unchecked right after: gone at once, and no second success on the way down.
        model.toggle(model.tasks[0])
        XCTAssertFalse(model.celebrating)
        XCTAssertEqual(haptics.successes, 1)

        // All done with nothing locking today is no unlock.
        try seed([task("done", date: today, done: true)])
        XCTAssertFalse(model.celebrating)

        // A launch never celebrates, not even with every locking to-do done (App.tsx starts from the stored state).
        try seed([task("done", date: today, locking: true, done: true)])
        XCTAssertFalse(makeModel().celebrating)

        // A locking daily counts too: done on the web's Dailies tab, it is the last item, and the rule sees it.
        // (The test keeps the first model alive, and both read the same store, so each fires the success:
        // the delta is what the hold is - once per unlock per model, as App.tsx's one effect is.)
        let successesBefore = haptics.successes
        let weekday = TasksFormat.weekday(clock.now)
        try seed([])
        try store.setText("[{\"id\":\"r\",\"title\":\"Routine\",\"emoji\":\"x\",\"targetDays\":[\(weekday)],\"isLocking\":true,\"completedDates\":[]}]", forKey: "tl_dailies", origin: .web)
        let withRoutine = makeModel()
        XCTAssertFalse(withRoutine.allLockingDone)
        try store.setText("[{\"id\":\"r\",\"title\":\"Routine\",\"emoji\":\"x\",\"targetDays\":[\(weekday)],\"isLocking\":true,\"completedDates\":[\"\(model.today)\"]}]", forKey: "tl_dailies", origin: .web)
        XCTAssertTrue(withRoutine.celebrating)
        XCTAssertGreaterThan(haptics.successes, successesBefore)
    }
}

// MARK: - The Dailies and Habits tabs' models (P3-02)

@MainActor
private final class FakeItemsPaywall: ItemsPaywall {
    struct Request: Equatable {
        let source: TasksPaywallThrottle.Source
        let trigger: TasksPaywallThrottle.Trigger
        let withoutLockingLabel: String?
    }

    var requests: [Request] = []
    /// The item type of each stats paywall, in order.
    var itemTypes: [String] = []
    private var completions: [@MainActor (TasksModel.PaywallOutcome?) -> Void] = []

    func presentLimitPaywall(source: TasksPaywallThrottle.Source, trigger: TasksPaywallThrottle.Trigger, throttled: Int, sessionViews: Int, withoutLockingLabel: String?, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void) {
        requests.append(Request(source: source, trigger: trigger, withoutLockingLabel: withoutLockingLabel))
        completions.append(completion)
    }

    func presentStatsPaywall(itemType: String, throttled: Int, sessionViews: Int, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void) {
        requests.append(Request(source: .stats, trigger: .user, withoutLockingLabel: nil))
        itemTypes.append(itemType)
        completions.append(completion)
    }

    func finish(with outcome: TasksModel.PaywallOutcome?) {
        guard !completions.isEmpty else { return }
        completions.removeFirst()(outcome)
    }
}

@MainActor
private final class FakeDailiesScanner: DailiesScanner {
    var purposes: [DailyScanPurpose] = []
    private var completions: [@MainActor (String?) -> Void] = []

    func scan(_ purpose: DailyScanPurpose, completion: @escaping @MainActor (String?) -> Void) {
        purposes.append(purpose)
        completions.append(completion)
    }

    func read(_ code: String?) {
        guard !completions.isEmpty else { return }
        completions.removeFirst()(code)
    }
}

@MainActor
private final class FakeDailiesNotifications: DailiesNotifications {
    var canAskForReminders = true
    var enabled = 0
    func enableReminders() { enabled += 1 }
}

/// `DailiesModel` and `HabitsModel` over a real `PersistedStore`, as DailiesView.tsx, HabitsView.tsx and useStore.ts decide (plan section 2). Every write goes through the one writer of its key; the events are the web's, once each.
@MainActor
final class ItemsModelTests: XCTestCase {
    private let suiteName = "test.tasklock.items-model"
    private let identitySuite = "test.tasklock.items-model.identity"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var sink: RecordingTelemetrySink!
    private var telemetry: Telemetry!
    private var clock: ManualClock!
    private var paywall: FakeItemsPaywall!
    private var scanner: FakeDailiesScanner!
    private var notifications: FakeDailiesNotifications!
    private var premium = false
    private var ids: [String] = []
    /// The clock's day, a Sunday (weekday 0), wherever the simulator runs.
    private var today: String { TasksFormat.localDay(clock.now) }

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suiteName)
        UserDefaults(suiteName: identitySuite)?.removePersistentDomain(forName: identitySuite)
        defaults.removePersistentDomain(forName: suiteName)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        sink = RecordingTelemetrySink()
        telemetry = Telemetry(store: store, identityDefaults: UserDefaults(suiteName: identitySuite), makeTransport: { FakeCaptureTransport() })
        telemetry.attach(sink)
        _ = telemetry.configure(Telemetry.Config(aptabaseKey: "", isDebug: false, appVersion: "1.1.0", postHogKey: "", context: .nothingKnown))
        telemetry.processLaunched(inForeground: false)
        sink.events = []
        clock = ManualClock()
        clock.now = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date(timeIntervalSince1970: 1_796_558_400)) ?? Date()
        paywall = FakeItemsPaywall()
        scanner = FakeDailiesScanner()
        notifications = FakeDailiesNotifications()
        premium = false
        ids = []
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        UserDefaults(suiteName: identitySuite)?.removePersistentDomain(forName: identitySuite)
        super.tearDown()
    }

    private var events: [String] { sink.events.map(\.event) }

    private let templates = [
        DailyTemplate(emoji: "🪥", title: "Brush teeth", subtitle: "Every night", targetDays: [0, 1, 2, 3, 4, 5, 6], time: "21:00", isLocking: true),
        DailyTemplate(emoji: "🐕", title: "Walk the dog", subtitle: "Every day", targetDays: [0, 1, 2, 3, 4, 5, 6], time: nil, isLocking: false),
    ]

    private func dailies() -> DailiesModel {
        let clock = self.clock!
        return DailiesModel(
            store: store, telemetry: telemetry, paywall: paywall, scanner: scanner, notifications: notifications,
            templates: templates, isPremium: { self.premium },
            withoutLockingLabel: { $0 ? "Save without locking" : "Add without locking" },
            templateWithoutLockingLabel: { "Add \"\($0)\" without locking" },
            newId: { self.ids.isEmpty ? "new" : self.ids.removeFirst() },
            now: { clock.now }
        )
    }

    private func habits() -> HabitsModel {
        let clock = self.clock!
        return HabitsModel(
            store: store, telemetry: telemetry, paywall: paywall, isPremium: { self.premium },
            templates: [HabitTemplate(emoji: "🧘", title: "Meditate", subtitle: "Every day", color: "#A78BFA", targetDays: [0, 1, 2, 3, 4, 5, 6])],
            newId: { self.ids.isEmpty ? "new" : self.ids.removeFirst() },
            now: { clock.now }
        )
    }

    private func seed(_ dailies: [Daily]) throws {
        try store.setText(StoredJSON.encode(dailies), forKey: StoredKey.dailies.rawKey, origin: .web)
    }

    private func daily(_ id: String, days: [Int] = [0, 1, 2, 3, 4, 5, 6], locking: Bool = false, done: [String] = [], barcode: String? = nil, time: String? = nil) -> Daily {
        Daily(id: id, title: "Daily \(id)", emoji: "📚", targetDays: days, time: time, isLocking: locking, barcode: barcode, completedDates: done)
    }

    // MARK: Dailies

    func testTheListSplitsDueTodayLockingFirstAndCountsWhatIsDone() throws {
        try seed([daily("a"), daily("b", locking: true), daily("c", days: [3]), daily("d", done: [today])])
        let model = dailies()
        XCTAssertEqual(model.dueToday.map(\.id), ["b", "a", "d"])
        XCTAssertEqual(model.otherDays.map(\.id), ["c"])
        XCTAssertEqual(model.doneCount, 1)
        XCTAssertEqual(model.percentDone, 33)
        XCTAssertFalse(model.showsEmptyState)
        XCTAssertEqual(model.last7Days.last, today)
        XCTAssertEqual(model.last7Days.count, 7)
    }

    func testCheckingADailyTogglesItThroughTheStoreAndSendsTheWebsEvents() throws {
        try seed([daily("a", locking: true), daily("c", days: [3])])
        let model = dailies()
        model.check(model.dailies[0])
        XCTAssertTrue(model.isDone(model.dailies[0]))
        model.check(model.dailies[0])
        XCTAssertFalse(model.isDone(model.dailies[0]))
        // Not due today: nothing.
        model.check(model.dailies[1])
        XCTAssertEqual(events, ["checkoffDaily", "item_unchecked"])
        XCTAssertEqual(sink.events[0].props["isLocking"], .string("true"))
    }

    func testABarcodeDailyIsCheckedOffOnlyWithItsCode() throws {
        try seed([daily("a", barcode: "42")])
        let model = dailies()
        model.check(model.dailies[0])
        XCTAssertEqual(scanner.purposes, [.verify(title: "Daily a", expected: "42")])
        XCTAssertFalse(model.isDone(model.dailies[0]))
        scanner.read("41")
        XCTAssertFalse(model.isDone(model.dailies[0]))
        model.openScanner(forDailyId: "a")
        scanner.read("42")
        XCTAssertTrue(model.isDone(model.dailies[0]))
        // Unchecking is always free.
        model.check(model.dailies[0])
        XCTAssertFalse(model.isDone(model.dailies[0]))
        XCTAssertEqual(scanner.purposes.count, 2)
    }

    /// Review 6211499273: a scan completes, it never toggles. A reply that lands after the daily was checked off elsewhere leaves it done and sends nothing.
    func testAScanReplyAfterTheDailyWasCheckedOffElsewhereLeavesItDone() throws {
        try seed([daily("a", barcode: "42")])
        let model = dailies()
        model.check(model.dailies[0])
        try ItemRules.apply(ItemRules.DailyAction.complete(id: "a", today: model.today), to: store)
        XCTAssertTrue(model.isDone(model.dailies[0]))
        sink.events = []
        scanner.read("42")
        XCTAssertTrue(model.isDone(model.dailies[0]))
        XCTAssertEqual(events, [])
    }

    /// P3-05: Apple's scanner reads the same bars as a 13-digit EAN-13, where the web layer registered a UPC-A as 12 digits. The read verifies, and nothing stored changes.
    func testAThirteenDigitReadCompletesADailyWhoseStoredCodeHasTwelveDigits() throws {
        try seed([daily("a", barcode: "012345678905")])
        let model = dailies()
        model.check(model.dailies[0])
        XCTAssertEqual(scanner.purposes, [.verify(title: "Daily a", expected: "012345678905")])
        XCTAssertFalse(model.isDone(model.dailies[0]))
        scanner.read("0012345678905")
        XCTAssertTrue(model.isDone(model.dailies[0]))
        XCTAssertEqual(events, ["checkoffDaily"])
        XCTAssertEqual(store.list(Daily.self, for: .dailies)?.items.first?.barcode, "012345678905", "the stored code is not rewritten")
    }

    func testAWrongReadCompletesNothingAndLeavesTheDailyUndone() throws {
        try seed([daily("a", barcode: "012345678905")])
        let model = dailies()
        model.check(model.dailies[0])
        scanner.read("0012345678906")
        XCTAssertFalse(model.isDone(model.dailies[0]))
        XCTAssertEqual(events, [])
        // A code that merely shares its digits with another is wrong too.
        model.check(model.dailies[0])
        scanner.read("012345678901")
        XCTAssertFalse(model.isDone(model.dailies[0]))
        XCTAssertEqual(events, [])
    }

    /// The scanner answers as `BarcodeRules` stores it; the model makes sure of it.
    func testRegisteringStoresTheCodeAsTheRuleWritesIt() throws {
        let model = dailies()
        model.startAdding()
        model.setTitle("Floss")
        model.registerBarcode()
        scanner.read(" 0012345678905 ")
        XCTAssertEqual(model.editor?.barcode, "012345678905")
        // A code that is not a UPC-A stays as read.
        model.removeBarcode()
        model.registerBarcode()
        scanner.read(" 4006381333931 ")
        XCTAssertEqual(model.editor?.barcode, "4006381333931")
        // A read of nothing is nothing.
        model.removeBarcode()
        model.registerBarcode()
        scanner.read("  ")
        XCTAssertNil(model.editor?.barcode)
    }

    func testAClosedScannerChangesNothing() throws {
        try seed([daily("a", barcode: "012345678905")])
        let model = dailies()
        model.check(model.dailies[0])
        scanner.read(nil)
        XCTAssertFalse(model.isDone(model.dailies[0]))
        XCTAssertEqual(events, [])
        model.startAdding()
        model.registerBarcode()
        scanner.read(nil)
        XCTAssertNil(model.editor?.barcode)
        XCTAssertNotNil(model.editor, "the editor stays open")
    }

    func testTheEditorAddsWhatTheFormHoldsAndAsksAboutRemindersOnceForTheFirstTimedLockingDaily() throws {
        premium = true
        let model = dailies()
        model.startAdding()
        model.setTitle("  Floss  ")
        model.toggleDay(0)
        model.setUseTime(true)
        model.setTime("21:30")
        model.toggleLocking()
        model.registerBarcode()
        scanner.read("777")
        ids = ["f1"]
        model.submitEditor()
        XCTAssertNil(model.editor)
        let saved = try XCTUnwrap(store.list(Daily.self, for: .dailies)?.items.first)
        XCTAssertEqual(saved, Daily(id: "f1", title: "Floss", emoji: "🎯", targetDays: [1, 2, 3, 4, 5, 6], time: "21:30", isLocking: true, barcode: "777", completedDates: []))
        XCTAssertEqual(events, ["addDaily", "first_block_created"])
        XCTAssertEqual(model.notificationPrompt, .init(title: "Floss", time: "21:30"))
        XCTAssertEqual(store.value(Bool.self, for: .notifPrompted), true)
        model.enableReminders()
        XCTAssertEqual(notifications.enabled, 1)
        XCTAssertNil(model.notificationPrompt)

        // Once: the second timed locking daily asks nothing.
        model.startAdding()
        model.setTitle("Read")
        model.setUseTime(true)
        model.toggleLocking()
        model.submitEditor()
        XCTAssertNil(model.notificationPrompt)
    }

    func testAnEditKeepsTheDoneDaysAndClearsTheTimeWhenTheToggleIsOff() throws {
        try seed([Daily(id: "a", title: "Read", emoji: "📖", targetDays: [0], time: "08:00", isLocking: false, completedDates: ["2026-12-01"], frozenDates: ["2026-11-30"])])
        let model = dailies()
        model.startEditing(model.dailies[0])
        model.setUseTime(false)
        model.setTitle("Read more")
        model.submitEditor()
        let saved = try XCTUnwrap(model.dailies.first)
        XCTAssertNil(saved.time)
        XCTAssertEqual(saved.title, "Read more")
        XCTAssertEqual(saved.completedDates, ["2026-12-01"])
        XCTAssertEqual(saved.frozenDates, ["2026-11-30"])
        XCTAssertEqual(events, ["item_edited"])
    }

    func testTheFreeLimitOpensThePaywallAndItsWayOutKeepsTheDailyWithoutLocking() throws {
        try seed([daily("lock", locking: true)])
        let model = dailies()
        model.startAdding()
        model.setTitle("Second")
        model.toggleLocking()
        XCTAssertTrue(model.atLockingLimit)
        model.submitEditor()
        XCTAssertEqual(paywall.requests, [.init(source: .daily, trigger: .limit, withoutLockingLabel: "Add without locking")])
        paywall.finish(with: .dismissed(.withoutLocking))
        XCTAssertEqual(model.dailies.map(\.isLocking), [true, false])
        XCTAssertNil(model.editor)

        // Right after a dismiss, the limit is explained inline instead.
        model.startAdding()
        model.setTitle("Third")
        model.toggleLocking()
        model.submitEditor()
        XCTAssertEqual(paywall.requests.count, 1)
        XCTAssertEqual(model.editor?.limitNotice, true)
        // "See Premium" is a deliberate tap: never held back.
        model.seePremium()
        XCTAssertEqual(paywall.requests.last?.trigger, .user)
    }

    func testAQuickStartSuggestionOverTheLimitOffersItWithoutLocking() throws {
        try seed([daily("lock", locking: true)])
        let model = dailies()
        XCTAssertEqual(model.remainingTemplates.map(\.title), ["Brush teeth", "Walk the dog"])
        model.addTemplate(templates[0])
        XCTAssertEqual(paywall.requests.last, .init(source: .daily, trigger: .limit, withoutLockingLabel: "Add \"Brush teeth\" without locking"))
        paywall.finish(with: .dismissed(.close))
        model.addTemplate(templates[0])
        XCTAssertEqual(model.quickStartNotice, templates[0])
        model.addTemplateWithoutLocking(templates[0])
        XCTAssertNil(model.quickStartNotice)
        XCTAssertEqual(model.remainingTemplates.map(\.title), ["Walk the dog"])
        XCTAssertEqual(sink.events.last?.props["source"], .string("chip"))
        model.hideQuickStart()
        XCTAssertFalse(model.showsQuickStart)
        XCTAssertEqual(store.value(Bool.self, for: .quickstartDailiesHidden), true)
    }

    func testDeletingALockingDailyAsksFirstStrictModeRefusesAndUndoBringsItBack() throws {
        try seed([daily("a", locking: true), daily("b")])
        let model = dailies()
        model.requestDelete(model.dailies[0])
        XCTAssertEqual(model.deleteConfirmation?.id, "a")
        model.confirmDelete()
        XCTAssertEqual(model.dailies.map(\.id), ["b"])
        XCTAssertEqual(model.pendingUndo?.id, "a")
        model.undoDelete()
        XCTAssertEqual(model.dailies.map(\.id), ["b", "a"])
        XCTAssertEqual(events, ["item_deleted", "item_delete_undone"])

        try store.write(true, for: .strict)
        XCTAssertTrue(model.strict.isActive)
        XCTAssertTrue(model.deleteIsStrictBlocked(model.dailies[1]))
        model.requestDelete(model.dailies[1])
        XCTAssertEqual(model.alert, .strictBlocksDelete)
        model.dismissAlert()
        model.startEditing(model.dailies[1])
        model.toggleLocking()
        XCTAssertEqual(model.alert, .strictBlocksRemovingLocking)
        XCTAssertEqual(model.editor?.isLocking, true)
        // A plain daily is deleted at once.
        model.requestDelete(model.dailies[0])
        XCTAssertEqual(model.dailies.map(\.id), ["a"])
    }

    func testAListThisBuildCannotReadIsNeverWrittenAndTheScreenIsTold() throws {
        try store.setText("[{\"id\":\"a1\",\"x\":1}]", forKey: StoredKey.dailies.rawKey, origin: .web)
        let model = dailies()
        model.startAdding()
        model.setTitle("Read")
        model.submitEditor()
        XCTAssertEqual(model.alert, .listNotReadable)
        XCTAssertNotNil(model.editor)
        XCTAssertEqual(try store.text(forKey: StoredKey.dailies.rawKey), "[{\"id\":\"a1\",\"x\":1}]")
        // Nothing of the item's; the refusal is `app_error`, named after the store's case.
        XCTAssertEqual(events, ["app_error"])
        XCTAssertEqual(sink.events.first?.props["name"], .string("list_not_fully_readable"))
    }

    /// A row's stats are native from P3-03 on: the sheet over the daily as the row showed it, and "See Premium" opens the paywall with source `stats`, trigger `user` and the item's type.
    func testStatsOpenTheNativeSheetAndItsPaywall() throws {
        try seed([daily("a")])
        let model = dailies()
        model.openStats(model.dailies[0])
        let stats = try XCTUnwrap(model.stats)
        XCTAssertEqual(stats.kind, .daily)
        XCTAssertEqual(stats.title, model.dailies[0].title)
        XCTAssertEqual(stats.month, String(today.prefix(7)))
        stats.previous()
        XCTAssertTrue(stats.showsUpsell)
        stats.seePremium()
        stats.seePremium()
        XCTAssertEqual(paywall.requests, [FakeItemsPaywall.Request(source: .stats, trigger: .user, withoutLockingLabel: nil)], "one paywall at a time")
        XCTAssertEqual(paywall.itemTypes, ["daily"])
        // Bought: Premium is read again, the note goes and past months open.
        premium = true
        paywall.finish(with: .converted)
        XCTAssertFalse(stats.showsUpsell)
        stats.previous()
        XCTAssertNotEqual(stats.month, String(today.prefix(7)))
        model.closeStats()
        XCTAssertNil(model.stats)
        XCTAssertEqual(events, [], "the sheet sends nothing of its own")
    }

    func testAHabitsStatsAskForThePaywallAsAHabit() throws {
        let model = habits()
        model.startAdding()
        model.setTitle("Run")
        ids = ["r"]
        model.submitEditor()
        model.openStats(try XCTUnwrap(model.habits.first))
        let stats = try XCTUnwrap(model.stats)
        XCTAssertEqual(stats.kind, .habit)
        stats.seePremium()
        XCTAssertEqual(paywall.itemTypes, ["habit"])
        paywall.finish(with: .dismissed(.close))
        XCTAssertTrue(stats.isPremium == false)
        model.closeStats()
        XCTAssertNil(model.stats)
    }

    // MARK: Habits

    func testHabitsToggleEditDeleteAndUndoThroughTheStore() throws {
        let model = habits()
        XCTAssertTrue(model.showsEmptyState)
        model.startAdding()
        model.setTitle(" Run ")
        model.toggleDay(3)
        model.setColor("#34D399")
        ids = ["r"]
        model.submitEditor()
        XCTAssertEqual(model.habits, [Habit(id: "r", title: "Run", emoji: "🎯", completedDates: [], color: "#34D399", targetDays: [0, 1, 2, 4, 5, 6])])
        model.toggle(model.habits[0])
        XCTAssertEqual(model.doneCount, 1)
        XCTAssertEqual(model.percentDone, 100)
        XCTAssertEqual(model.streak(model.habits[0]), 1)
        let yesterday = try XCTUnwrap(TasksFormat.day(today, offsetBy: -1))
        model.toggle(model.habits[0], on: yesterday)
        XCTAssertEqual(model.streak(model.habits[0]), 2)
        XCTAssertEqual(model.longestStreak(model.habits[0]), 2)
        model.startEditing(model.habits[0])
        model.toggleDay(3)
        model.submitEditor()
        XCTAssertEqual(model.habits[0].targetDays, [0, 1, 2, 3, 4, 5, 6])
        model.delete(model.habits[0])
        XCTAssertTrue(model.habits.isEmpty)
        model.undoDelete()
        XCTAssertEqual(model.habits.map(\.id), ["r"])
        XCTAssertEqual(events, ["addHabit", "checkoffHabit", "checkoffHabit", "item_edited", "item_deleted", "item_delete_undone"])
    }

    func testHabitQuickStartAddsATemplateAndHides() throws {
        let model = habits()
        XCTAssertTrue(model.showsQuickStart)
        model.addTemplate(model.templates[0])
        XCTAssertEqual(model.habits.map(\.title), ["Meditate"])
        XCTAssertFalse(model.showsQuickStart)
        XCTAssertEqual(events, ["addHabit"])
        model.hideQuickStart()
        XCTAssertEqual(store.value(Bool.self, for: .quickstartHabitsHidden), true)
    }

    func testTheLongestStreakCountsConsecutiveDays() {
        XCTAssertEqual(ItemsFormat.longestStreak([]), 0)
        XCTAssertEqual(ItemsFormat.longestStreak(["2026-12-03", "2026-12-01", "2026-12-02", "2026-12-05"]), 3)
        XCTAssertEqual(ItemsFormat.longestStreak(["2026-02-28", "2026-03-01"]), 2)
        XCTAssertEqual(ItemsFormat.longestStreak(["2026-12-01", "2026-12-01"]), 1)
    }

    func testTheTimeIsWrittenAsTheLocaleWritesIt() {
        XCTAssertEqual(ItemsFormat.time("21:30", locale: Locale(identifier: "en_US")).replacingOccurrences(of: "\u{202F}", with: " "), "9:30 PM")
        XCTAssertTrue(ItemsFormat.time("07:05", locale: Locale(identifier: "de_DE")).hasSuffix("7:05"))
        XCTAssertEqual(ItemsFormat.time("soon"), "soon")
    }
}

/// `ShellRules` (P3-01b): what the shell shows for the tab on screen. Until P3-08 the rule also had the web layer's web front (a sheet over the shell showed the web view) and the tab-change announcement to the web layer's mirror; both went with the web layer, and the rule is one mapping now. The state is the test's own: `ShellModel` (App target) keeps the tab and reads the same rule.
final class ShellRulesTests: XCTestCase {
    /// The shell's state as the bar and the native screens move it, read through the rule.
    private struct State {
        var tab = ShellTab.tasks
        var content: ShellContent { ShellRules.content(tab: tab) }
    }

    func testTheTasksTabShowsTheNativeScreenAndIsTheLaunchTab() {
        XCTAssertEqual(ShellRules.content(tab: .tasks), .tasksScreen)
        XCTAssertEqual(State().content, .tasksScreen, "the app launches on it")
    }

    func testEveryTabShowsItsNativeScreen() {
        // No tab is the web layer's any more (P3-06), and since P3-08 there is no web view at all.
        for tab in ShellTab.allCases {
            XCTAssertEqual(ShellRules.content(tab: tab).isNative, true, tab.rawValue)
        }
        XCTAssertEqual(ShellRules.content(tab: .settings), .settingsScreen)
        XCTAssertEqual(ShellRules.content(tab: .dailies), .dailiesScreen)
        XCTAssertEqual(ShellRules.content(tab: .habits), .habitsScreen)
        XCTAssertEqual(ShellRules.content(tab: .blocker), .blockerScreen)
        XCTAssertTrue(ShellContent.dailiesScreen.isNative)
        XCTAssertTrue(ShellContent.habitsScreen.isNative)
        XCTAssertTrue(ShellContent.tasksScreen.isNative)
    }

    func testTheBlockerTabShowsItsNativeScreen() {
        XCTAssertEqual(ShellRules.content(tab: .blocker), .blockerScreen)
        XCTAssertTrue(ShellContent.blockerScreen.isNative)
        var state = State(tab: .blocker)
        XCTAssertEqual(state.content, .blockerScreen)
        state.tab = .dailies
        XCTAssertEqual(state.content, .dailiesScreen)
        state.tab = .blocker
        XCTAssertEqual(state.content, .blockerScreen)
    }
}

// MARK: - The first unlock (P3-02b, D11)

/// `FirstUnlockRules`, held to src/lib/__fixtures__/first-unlock.json, which paywallTiming.ts generates (`stepUnlockWatch`, `shouldOfferAfterUnlock`, `countCompletedLocking`).
final class FirstUnlockRulesTests: XCTestCase {
    private struct Watch: Decodable {
        let armed: Bool
        let completedAtArm: Int?
        var rule: FirstUnlockRules.Watch { armed ? .armed(completedAtArm: completedAtArm ?? 0) : .disarmed }
    }
    private struct Observation: Decodable {
        let lockingPending: Bool
        let completedLocking: Int
        let taskShield: Bool
        let otherShield: Bool
    }
    private struct Step: Decodable {
        struct Expect: Decodable { let next: Watch; let unlocked: Bool }
        let prev: Watch
        let obs: Observation
        let expect: Expect
    }
    private struct Offer: Decodable {
        struct Input: Decodable { let shown: Bool; let legacyOnboardingOfferShown: Bool; let isPremium: Bool; let onboardingVisible: Bool }
        let input: Input
        let expect: Bool
    }
    private struct Count: Decodable {
        struct Case: Decodable { let today: String; let expect: Int }
        let tasks: [ToDo]
        let dailies: [Daily]
        let cases: [Case]
    }
    private struct Fixture: Decodable {
        let offerDelayMs: Double
        let steps: [Step]
        let offers: [Offer]
        let count: Count
    }

    private func fixture() throws -> Fixture {
        try JSONDecoder().decode(Fixture.self, from: try SharedFixture.data(named: "first-unlock.json"))
    }

    func testEveryStepOfTheWatchMatchesTheTypeScript() throws {
        let f = try fixture()
        XCTAssertFalse(f.steps.isEmpty)
        for c in f.steps {
            let o = c.obs
            let got = FirstUnlockRules.step(c.prev.rule, .init(lockingPending: o.lockingPending, completedLocking: o.completedLocking, taskShield: o.taskShield, otherShield: o.otherShield))
            XCTAssertEqual(got.next, c.expect.next.rule, "\(c)")
            XCTAssertEqual(got.unlocked, c.expect.unlocked, "\(c)")
        }
    }

    func testEveryOfferDecisionCountAndTheDelayMatchTheTypeScript() throws {
        let f = try fixture()
        for c in f.offers {
            let i = c.input
            XCTAssertEqual(FirstUnlockRules.shouldOffer(shown: i.shown, legacyOnboardingOfferShown: i.legacyOnboardingOfferShown, isPremium: i.isPremium, onboardingVisible: i.onboardingVisible), c.expect, "\(i)")
        }
        for c in f.count.cases {
            XCTAssertEqual(FirstUnlockRules.countCompletedLocking(tasks: f.count.tasks, dailies: f.count.dailies, today: c.today), c.expect, c.today)
        }
        XCTAssertEqual(FirstUnlockRules.offerDelaySeconds * 1000, f.offerDelayMs, accuracy: 0.001)
    }
}

/// `FirstUnlockWatch`, `useFirstUnlockOffer` natively: armed by the shield over a pending locking item, it offers the paywall once after the celebration, records `tl_first_unlock_paywall_shown` only once the paywall is on screen, and holds back for the legacy flag, an item un-checked meanwhile, and the onboarding.
@MainActor
final class FirstUnlockWatchTests: XCTestCase {
    private let suite = "test.tasklock.first-unlock"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var taskShield = true
    private var visible = false
    private var opens: Bool? = true
    private var offers = 0
    private var later: [(TimeInterval, @MainActor () -> Void)] = []
    private let now = Date(timeIntervalSince1970: 1_796_644_800) // 2026-12-07 12:00 UTC; the test reads the local day of it
    private var today: String { TasksFormat.localDay(now) }

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        taskShield = true
        visible = false
        opens = true
        offers = 0
        later = []
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func makeWatch() -> FirstUnlockWatch {
        FirstUnlockWatch(
            store: store,
            shields: { [unowned self] in .init(task: taskShield, other: false) },
            isPremium: { false },
            onboardingVisible: { [unowned self] in visible },
            offer: { [unowned self] opened in
                offers += 1
                if let opens { opened(opens) }
            },
            now: { [now] in now },
            after: { [unowned self] delay, work in later.append((delay, work)) }
        )
    }

    private func setTask(done: Bool) throws {
        try store.setText(#"[{"id":"t","title":"Call","completed":\#(done),"date":"\#(today)","priority":"medium","isLocking":true}]"#, forKey: StoredKey.tasks.rawKey, origin: .web)
    }

    /// The task is done and the web layer's sync lifts the shield a moment later.
    private func unlock(_ watch: FirstUnlockWatch) throws {
        try setTask(done: true)
        XCTAssertTrue(later.isEmpty, "done with the shield still on waits")
        taskShield = false
        watch.step()
    }

    private func runLater() {
        let work = later
        later = []
        for (delay, run) in work {
            XCTAssertEqual(delay, FirstUnlockRules.offerDelaySeconds)
            run()
        }
    }

    func testTheFirstUnlockOffersOnceAndRecordsItOnceOnScreen() throws {
        try setTask(done: false)
        let watch = makeWatch()
        watch.start()
        XCTAssertEqual(watch.watch, .armed(completedAtArm: 0))
        try unlock(watch)
        XCTAssertTrue(watch.pending)
        runLater()
        XCTAssertEqual(offers, 1)
        XCTAssertEqual(try store.text(forKey: StoredKey.firstUnlockPaywallShown.rawKey), "true")

        // The next unlock: already shown.
        taskShield = true
        try setTask(done: false)
        try unlock(watch)
        runLater()
        XCTAssertEqual(offers, 1)
    }

    /// Review 6215581983, note 2: the refusal leaves the flag, and the watch arms again, so the next unlock offers a second time and the flag is written then.
    func testAPaywallThatDidNotOpenLeavesItForTheNextUnlock() throws {
        opens = false
        try setTask(done: false)
        let watch = makeWatch()
        watch.start()
        XCTAssertEqual(watch.watch, .armed(completedAtArm: 0))
        try unlock(watch)
        runLater()
        XCTAssertEqual(offers, 1)
        XCTAssertNil(try store.text(forKey: StoredKey.firstUnlockPaywallShown.rawKey))

        // The next locking item under the shield arms the watch again; the next unlock offers, the paywall opens this time, and the flag is written once it is on screen.
        opens = true
        taskShield = true
        try setTask(done: false)
        XCTAssertEqual(watch.watch, .armed(completedAtArm: 0))
        try unlock(watch)
        runLater()
        XCTAssertEqual(offers, 2)
        XCTAssertEqual(try store.text(forKey: StoredKey.firstUnlockPaywallShown.rawKey), "true")

        // Shown once: a third unlock offers nothing more.
        taskShield = true
        try setTask(done: false)
        try unlock(watch)
        runLater()
        XCTAssertEqual(offers, 2)
    }

    func testUncheckedDuringTheCelebrationTheLegacyOfferAndTheOnboardingHoldItBack() throws {
        try setTask(done: false)
        let watch = makeWatch()
        watch.start()
        try unlock(watch)
        try setTask(done: false)
        runLater()
        XCTAssertEqual(offers, 0)

        taskShield = true
        watch.step()
        visible = true
        try unlock(watch)
        runLater()
        XCTAssertEqual(offers, 0)

        visible = false
        try store.setText("true", forKey: StoredKey.onboardingPaywallShown.rawKey, origin: .web)
        taskShield = true
        try setTask(done: false)
        try unlock(watch)
        runLater()
        XCTAssertEqual(offers, 0)
        XCTAssertEqual(try store.text(forKey: StoredKey.onboardingPaywallShown.rawKey), "true")
    }

    func testACorruptShownFlagIsOfferedAndReplacedOnce() throws {
        try store.setText("{bad", forKey: StoredKey.firstUnlockPaywallShown.rawKey, origin: .web)
        try setTask(done: false)
        let watch = makeWatch()
        watch.start()
        try unlock(watch)
        runLater()
        XCTAssertEqual(offers, 1)
        XCTAssertEqual(try store.text(forKey: StoredKey.firstUnlockPaywallShown.rawKey), "true")
        taskShield = true
        try setTask(done: false)
        try unlock(watch)
        runLater()
        XCTAssertEqual(offers, 1)
    }

    func testTheShieldLiftingWithItemsStillPendingDisarms() throws {
        try setTask(done: false)
        let watch = makeWatch()
        watch.start()
        taskShield = false
        watch.step()
        XCTAssertEqual(watch.watch, .disarmed)
        try setTask(done: true)
        watch.step()
        XCTAssertTrue(later.isEmpty)
    }
}

// MARK: - The Blocker model (P3-04b)

/// Stands in for the App target's Screen Time glue (`TasksEnvironment.swift`): the status, the picker, the access prompt, and the coordinator's calls, each recorded.
@MainActor
private final class FakeBlockerScreenTime: BlockerScreenTime {
    struct FocusStart: Equatable {
        let id: String
        let endsAt: String
        let tryNow: Bool
    }

    /// What `status()` answers; a test moves it as the OS would.
    var current: ShieldSync.Status
    /// What `startFocus` answers.
    var starts = true
    /// What the picker answers.
    var picked = 0
    /// True: the access prompt stays up until the test answers it.
    var holds = false
    var switches: [Bool] = []
    /// The switch key (`tl_screentime_enabled`) as stored at each `setEnabled`, when the test gave the store: the order of a switch-off is pinned against it (the key first, then the release).
    var switchKeyWhenAsked: [Bool?] = []
    weak var store: PersistedStore?
    var passes: [Int] = []
    var focusStarts: [FocusStart] = []
    var focusCancels: [String] = []
    var pickerTypes: [BlockerRules.PickerType] = []
    private var held: [@MainActor (BlockerAuthAnswer) -> Void] = []

    init(_ current: ShieldSync.Status) { self.current = current }

    func status() -> ShieldSync.Status { current }

    func requestAccess(completion: @escaping @MainActor (BlockerAuthAnswer) -> Void) {
        if holds {
            held.append(completion)
        } else {
            completion(BlockerAuthAnswer(approved: true, statusAfter: .approved))
        }
    }

    /// Ends the oldest prompt the test left open with `answer`.
    func answer(_ answer: BlockerAuthAnswer) {
        guard !held.isEmpty else { return }
        held.removeFirst()(answer)
    }

    func chooseApps(type: BlockerRules.PickerType, completion: @escaping @MainActor (Int) -> Void) {
        pickerTypes.append(type)
        completion(picked)
    }

    func setEnabled(_ value: Bool) {
        switches.append(value)
        switchKeyWhenAsked.append(store?.value(Bool.self, for: .screenTimeEnabled))
    }
    func startEmergencyPass(minutes: Int) { passes.append(minutes) }

    func startFocus(id: String, endsAt: String, tryNow: Bool) -> Bool {
        focusStarts.append(FocusStart(id: id, endsAt: endsAt, tryNow: tryNow))
        return starts
    }

    func cancelFocus(id: String) { focusCancels.append(id) }
}

@MainActor
private final class RecordingBlockerHaptics: BlockerHaptics {
    var ticks = 0
    var warnings = 0

    func hapticTick() { ticks += 1 }
    func hapticWarning() { warnings += 1 }
}

/// The web layer's own names for what the screen derives, as the fixture spells them.
private extension BlockerScreenRules.HeaderLine {
    var name: String {
        switch self {
        case .finishItem: return "finishItem"
        case .lockAgainAt: return "lockAgainAt"
        case .appsOpen: return "appsOpen"
        case .noLockingItems: return "noLockingItems"
        }
    }
}

private extension BlockerScreenRules.SwitchLine {
    var name: String {
        switch self {
        case .off: return "off"
        case .lockedNow: return "lockedNow"
        case .unlockedAllDone: return "unlockedAllDone"
        }
    }
}

private extension BlockerScreenRules.LockPill {
    var name: String {
        switch self {
        case .locked: return "locked"
        case .unlocked: return "unlocked"
        }
    }
}

private extension BlockerScreenRules.AuthProblem {
    var name: String? {
        switch self {
        case .result: return "result"
        case .denied: return "denied"
        }
    }
}

/// `BlockerScreenRules` and `BlockerModel` (roadmap P3-04b; docs/research/native-blocker-plan.md, section 5): what the native Blocker tab derives from the store, held to the `screen` cases of `src/lib/__fixtures__/blocker-rules.json` that src/lib/blockerRules.fixture.test.ts holds the TypeScript to, and its actions over a real `PersistedStore`, with the web layer's events, once each.
@MainActor
final class BlockerModelTests: XCTestCase {
    private let suite = "test.tasklock.blocker-model"
    private let identitySuite = "test.tasklock.blocker-model.identity"
    /// The app's display name, spelled in two parts (no literal may spell it: src/lib/appName.test.ts).
    private let appName = ["Task", "Lock"].joined()
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var sink: RecordingTelemetrySink!
    private var telemetry: Telemetry!
    private var clock: ManualClock!
    private var screenTime: FakeBlockerScreenTime!
    private var haptics: RecordingBlockerHaptics!
    /// The ids `newId` hands out, in order; "new" when empty.
    private var ids: [String] = []
    /// The test's "today": the clock's day, at noon in the simulator's own time zone.
    private var today: String { TasksFormat.localDay(clock.now) }
    private var weekday: Int { TasksFormat.weekday(clock.now) }

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        UserDefaults(suiteName: identitySuite)?.removePersistentDomain(forName: identitySuite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        sink = RecordingTelemetrySink()
        // No provider key: only the recording sink is sent to.
        let transport = FakeCaptureTransport()
        telemetry = Telemetry(store: store, identityDefaults: UserDefaults(suiteName: identitySuite), makeTransport: { transport })
        telemetry.attach(sink)
        _ = telemetry.configure(Telemetry.Config(aptabaseKey: "", isDebug: false, appVersion: "1.1.0", postHogKey: "", context: .nothingKnown))
        telemetry.processLaunched(inForeground: false)
        sink.events = []
        clock = ManualClock()
        // 7 December 2026 at noon, in the simulator's own time zone (00:00 UTC that day is 1_796_601_600).
        clock.now = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date(timeIntervalSince1970: 1_796_601_600)) ?? Date()
        screenTime = FakeBlockerScreenTime(.init(authorization: .approved, selectionCount: 3, tasksBlocking: true, scheduleBlocking: false, focusBlocking: false))
        haptics = RecordingBlockerHaptics()
        ids = []
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        UserDefaults(suiteName: identitySuite)?.removePersistentDomain(forName: identitySuite)
        super.tearDown()
    }

    // MARK: Helpers

    private func makeModel(authMessage: @escaping (ScreenTimeAuthResult) -> String = { $0.message ?? "" }) -> BlockerModel {
        let store = self.store!
        let telemetry = self.telemetry!
        let screenTime = self.screenTime!
        let haptics = self.haptics!
        let clock = self.clock!
        return BlockerModel(
            store: store, telemetry: telemetry, screenTime: screenTime, haptics: haptics, appName: appName,
            newId: { [unowned self] in ids.isEmpty ? "new" : ids.removeFirst() },
            now: { clock.now },
            authMessage: authMessage
        )
    }

    /// The web layer's text, as it stored it before native wrote. A model made before this hears it as a change.
    private func seed(_ tasks: [ToDo], dailies: [Daily] = []) throws {
        try store.setText(StoredJSON.encode(tasks), forKey: StoredKey.tasks.rawValue, origin: .web)
        try store.setText(StoredJSON.encode(dailies), forKey: StoredKey.dailies.rawValue, origin: .web)
    }

    private func task(_ id: String, _ title: String, date: String, locking: Bool = false, done: Bool = false) -> ToDo {
        ToDo(id: id, title: title, completed: done, date: date, priority: .medium, isLocking: locking)
    }

    private func daily(_ id: String, _ title: String, targetDays: [Int], time: String? = nil, done: [String] = []) -> Daily {
        Daily(id: id, title: title, emoji: "📖", targetDays: targetDays, time: time, isLocking: true, completedDates: done)
    }

    /// Today: an open locking to-do, a done one and a plain one; an all-day locking routine, one timed at 21:00 and one checked off; and the switch on.
    private func seedLocking() throws {
        try seed([
            task("t-call", "Call", date: today, locking: true),
            task("t-done", "Sent", date: today, locking: true, done: true),
            task("t-plain", "Milk", date: today),
            task("t-later", "Later", date: "2027-01-01", locking: true),
        ], dailies: [
            daily("d-morning", "Morning", targetDays: [weekday]),
            daily("d-evening", "Evening", targetDays: [weekday], time: "21:00"),
            daily("d-done", "Read", targetDays: [weekday], done: [today]),
        ])
        try store.setText("true", forKey: StoredKey.screenTimeEnabled.rawValue, origin: .web)
    }

    private func text(_ key: StoredKey) throws -> String? { try store.text(forKey: key.rawValue) }

    private var events: [String] { sink.events.map(\.event) }

    /// An event's own properties, without the cohort, plan and context every event carries.
    private func own(_ index: Int) -> [String: TelemetryProp] {
        sink.events[index].props.filter { ["source", "type", "count", "enabled", "action", "blocks", "strict_mode", "code", "duration_min", "reason", "elapsed"].contains($0.key) }
    }

    // MARK: What the screen derives, against the fixture

    private struct LockingItemJSON: Decodable {
        let id: String
        let title: String
        let done: Bool
        let time: String?
    }

    private struct ScreenItemsJSON: Decodable {
        let tasks: [ToDo]
        let dailies: [Daily]
        let expect: [LockingItemJSON]
    }

    private struct ProgressJSON: Decodable, Equatable {
        let done: Int
        let total: Int
        let percent: Int
    }

    private struct ProgressCase: Decodable {
        let items: [LockingItemJSON]
        let expect: ProgressJSON
    }

    private struct NextGateJSON: Decodable {
        let time: String?
    }

    private struct HeaderLockJSON: Decodable {
        let allLockingDone: Bool
        let nextGate: NextGateJSON?
    }

    private struct HeaderCase: Decodable {
        let lock: HeaderLockJSON
        let count: Int
        let expect: String
    }

    private struct SwitchExpectJSON: Decodable {
        let line: String
        let pill: String
    }

    private struct SwitchCase: Decodable {
        let enabled: Bool
        let blocking: Bool
        let expect: SwitchExpectJSON
    }

    private struct AdvancedCase: Decodable {
        let strictEnabled: Bool
        let blocks: [JSONValue]
        let expect: Bool
    }

    /// A `last` as the fixture writes it (`ScreenTimeAuthResult` is not `Codable`: it never crosses a bridge).
    private struct AuthJSON: Decodable {
        let outcome: String
        let code: String?
        let message: String?

        var result: ScreenTimeAuthResult {
            ScreenTimeAuthResult(outcome: ScreenTimeAuthResult.Outcome(rawValue: outcome)!, code: code, message: message)
        }
    }

    private struct AuthCase: Decodable {
        let name: String
        let last: AuthJSON?
        let authorization: String
        let expect: String?
    }

    private struct ScreenJSON: Decodable {
        let today: String
        let now: Double
        let items: ScreenItemsJSON
        let progress: [ProgressCase]
        let headers: [HeaderCase]
        let switches: [SwitchCase]
        let advanced: [AdvancedCase]
        let auth: [AuthCase]
    }

    private struct Fixture: Decodable {
        let timeZone: String
        let screen: ScreenJSON
    }

    private func load() throws -> Fixture {
        try JSONDecoder().decode(Fixture.self, from: try SharedFixture.data(named: "blocker-rules.json"))
    }

    func testTheMergedListMatchesTheReference() throws {
        let f = try load()
        let zone = try XCTUnwrap(TimeZone(identifier: f.timeZone))
        let now = Date(timeIntervalSince1970: f.screen.now / 1000)
        let s = f.screen.items
        let lock = TaskRules.lockState(tasks: s.tasks, dailies: s.dailies, today: f.screen.today, weekday: TasksFormat.weekday(now, timeZone: zone), nowMinutes: TasksFormat.minutesOfDay(now, timeZone: zone))
        let got = BlockerScreenRules.lockingItemsToday(tasks: s.tasks, dailies: s.dailies, today: f.screen.today, lock: lock, isDone: { ($0.completedDates ?? []).contains(f.screen.today) })
        XCTAssertEqual(got.map(\.id), s.expect.map(\.id))
        XCTAssertEqual(got.map(\.title), s.expect.map(\.title))
        XCTAssertEqual(got.map(\.done), s.expect.map(\.done))
        XCTAssertEqual(got.map(\.time), s.expect.map(\.time))
        XCTAssertEqual(got.count, 4)
    }

    func testTheProgressMatchesTheReference() throws {
        let cases = try load().screen.progress
        XCTAssertEqual(cases.count, 5)
        for c in cases {
            let items = c.items.map { BlockerScreenRules.LockingItem(id: $0.id, title: $0.title, done: $0.done, time: $0.time) }
            let got = BlockerScreenRules.lockingProgress(items)
            XCTAssertEqual(ProgressJSON(done: got.done, total: got.total, percent: got.percent), c.expect)
        }
    }

    func testTheHeaderLinesMatchTheReference() throws {
        for c in try load().screen.headers {
            XCTAssertEqual(BlockerScreenRules.headerLine(allLockingDone: c.lock.allLockingDone, nextGateTime: c.lock.nextGate?.time, lockingItemCount: c.count).name, c.expect)
        }
    }

    func testTheSwitchLinesMatchTheReference() throws {
        for c in try load().screen.switches {
            let got = BlockerScreenRules.switchLines(enabled: c.enabled, blocking: c.blocking)
            XCTAssertEqual(got.line.name, c.expect.line)
            XCTAssertEqual(got.pill.name, c.expect.pill)
        }
    }

    func testTheDisclosureAndTheAccessWarningMatchTheReference() throws {
        let screen = try load().screen
        for c in screen.advanced {
            XCTAssertEqual(BlockerScreenRules.advancedOpenByDefault(strictEnabled: c.strictEnabled, blockCount: c.blocks.count), c.expect)
        }
        XCTAssertEqual(screen.auth.count, 7)
        for c in screen.auth {
            XCTAssertEqual(BlockerScreenRules.authProblemKind(last: c.last?.result, authorization: ScreenTimeAuthorization(rawValue: c.authorization)!)?.name, c.expect, c.name)
        }
    }

    // MARK: The model over the store

    func testTheModelShowsTheStoreFollowsItAndReadsTheClock() throws {
        try seedLocking()
        let model = makeModel()

        // One merged list: today's locking to-dos in stored order, then the locking routines due today.
        XCTAssertEqual(model.lockingItems.map(\.id), ["t-t-call", "t-t-done", "d-d-morning", "d-d-evening", "d-d-done"])
        XCTAssertEqual(model.lockingItems.map(\.done), [false, true, false, false, true])
        XCTAssertEqual(model.lockingItems.map(\.time), [nil, nil, nil, "21:00", nil])
        XCTAssertEqual(model.progress, BlockerScreenRules.Progress(done: 2, total: 5, percent: 40))
        XCTAssertEqual(model.completedToday, 1)
        XCTAssertEqual(model.todaysTasks.count, 3)
        // At noon the task and the all-day routine gate; the evening one has not started.
        XCTAssertEqual(model.lockingLeft, 2)
        XCTAssertFalse(model.allLockingDone)
        XCTAssertEqual(model.headerLine, .finishItem)
        XCTAssertEqual(model.nextGate?.time, "21:00")
        XCTAssertEqual(model.nextGate?.title, "Evening")
        XCTAssertTrue(model.enabled)
        XCTAssertFalse(model.strictEnabled)
        XCTAssertFalse(model.strict.isActive)
        XCTAssertFalse(model.showAdvanced, "nothing is in use: closed")
        XCTAssertTrue(model.approved)
        XCTAssertTrue(model.hasSelection)
        XCTAssertEqual(model.switchLines.line, .lockedNow)
        XCTAssertEqual(model.switchLines.pill, .locked)
        XCTAssertNil(model.authProblem)
        XCTAssertEqual(model.authProblemText, "")
        XCTAssertFalse(model.emergencyActive)
        XCTAssertFalse(model.emergencyUsedToday)
        XCTAssertFalse(model.focusActive)
        XCTAssertEqual(model.focusSecondsLeft, 0)
        XCTAssertTrue(model.activeScheduleIds.isEmpty)

        // The evening routine starts gating at 21:00: the clock moves the lock, not the store.
        clock.advance(minutes: 9 * 60)
        model.checkTheTime()
        XCTAssertEqual(model.lockingLeft, 3)
        XCTAssertEqual(model.lockingItems.last?.done, true)

        // A write from the web layer is heard at once: Strict Mode on arms it, and opens the disclosure on the next visit.
        try store.setText("true", forKey: StoredKey.strict.rawValue, origin: .web)
        XCTAssertTrue(model.strictEnabled)
        XCTAssertTrue(model.strict.isActive)
        XCTAssertFalse(model.strict.canToggleBlocker)
        XCTAssertTrue(makeModel().showAdvanced)

        // Everything gating is done, with a timed routine still to come: the apps lock again at its time.
        clock.advance(minutes: -9 * 60)
        model.checkTheTime()
        try seed([
            task("t-done", "Sent", date: today, locking: true, done: true),
            task("t-plain", "Milk", date: today),
            task("t-later", "Later", date: "2027-01-01", locking: true),
        ], dailies: [
            daily("d-morning", "Morning", targetDays: [weekday], done: [today]),
            daily("d-evening", "Evening", targetDays: [weekday], time: "21:00"),
            daily("d-done", "Read", targetDays: [weekday], done: [today]),
        ])
        XCTAssertTrue(model.allLockingDone)
        XCTAssertEqual(model.headerLine, .lockAgainAt)
        // No routine left to start: today had its locking items, and they are done.
        try seed([], dailies: [daily("d-evening", "Evening", targetDays: [weekday], time: "21:00", done: [today])])
        XCTAssertEqual(model.headerLine, .appsOpen)
        try seed([], dailies: [])
        XCTAssertEqual(model.lockingItems, [])
        XCTAssertEqual(model.progress.percent, 100)
        XCTAssertEqual(model.headerLine, .noLockingItems)
    }

    func testTheDisclosureTogglesWithATick() throws {
        let model = makeModel()
        model.toggleAdvanced()
        XCTAssertTrue(model.showAdvanced)
        model.toggleAdvanced()
        XCTAssertFalse(model.showAdvanced)
        XCTAssertEqual(haptics.ticks, 2)
        XCTAssertEqual(events, [])
    }

    /// Advanced is screen state, reset per visit as the web's `useState` was (plan section 5; review of #98): every visit starts with it as `advancedOpenByDefault` says, whatever the last visit left, and the toggle holds for the visit.
    func testAdvancedIsResetPerVisit() throws {
        try seedLocking()
        let model = makeModel()
        XCTAssertFalse(model.showAdvanced, "nothing is in use: a first visit starts closed")

        // Opened in one visit; the next visit starts closed again.
        model.toggleAdvanced()
        XCTAssertTrue(model.showAdvanced)
        model.appear()
        XCTAssertFalse(model.showAdvanced)

        // Once Strict Mode is in use, every visit starts open, also when the last visit closed it.
        try store.setText("true", forKey: StoredKey.strict.rawValue, origin: .web)
        model.appear()
        XCTAssertTrue(model.showAdvanced)
        model.toggleAdvanced()
        XCTAssertFalse(model.showAdvanced, "closed for this visit")
        model.appear()
        XCTAssertTrue(model.showAdvanced, "and open again at the next visit")
        model.toggleAdvanced()
        XCTAssertFalse(model.showAdvanced)

        // A block does the same; with neither, closed.
        try store.setText("false", forKey: StoredKey.strict.rawValue, origin: .web)
        try store.setText(#"[{"id":"s1","label":"Work","startTime":"09:00","endTime":"17:00","days":[1,2,3,4,5],"enabled":false}]"#, forKey: StoredKey.schedules.rawValue, origin: .web)
        model.appear()
        XCTAssertTrue(model.showAdvanced)
        try store.setText("[]", forKey: StoredKey.schedules.rawValue, origin: .web)
        model.appear()
        XCTAssertFalse(model.showAdvanced)
        // The visit reads the clock too, and sends nothing.
        XCTAssertEqual(events, [])
    }

    // MARK: The switch

    func testTheSwitchWritesItsKeyReportsTheToggleAndLiftsTheShieldsWhenTurnedOff() throws {
        try seedLocking()
        let model = makeModel()
        model.toggleLockSwitch()
        XCTAssertEqual(try text(.screenTimeEnabled), "false")
        XCTAssertEqual(events, ["blocking_disabled"])
        XCTAssertEqual(own(0), ["source": .string("toggle")])
        XCTAssertEqual(screenTime.switches, [false])
        XCTAssertFalse(model.enabled)

        // On: the key and the event; the coordinator's sync applies it, so nothing is called.
        model.toggleLockSwitch()
        XCTAssertEqual(try text(.screenTimeEnabled), "true")
        XCTAssertEqual(events, ["blocking_disabled", "blocking_enabled"])
        XCTAssertEqual(own(1), ["source": .string("toggle")])
        XCTAssertEqual(screenTime.switches, [false])

        // Strict Mode active over a pending locking item: refused, with the reason; nothing moves.
        try store.setText("true", forKey: StoredKey.strict.rawValue, origin: .web)
        let before = try text(.screenTimeEnabled)
        model.toggleLockSwitch()
        XCTAssertEqual(model.alert, .strictIsActive)
        XCTAssertEqual(try text(.screenTimeEnabled), before)
        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(screenTime.switches, [false])
        model.dismissAlert()
        XCTAssertNil(model.alert)
    }

    /// The order of a switch-off (review of #98): the key first, then the release. The fake reads the stored key at the moment it is asked to release the shields: it must already say off, as the coordinator's sync and `stopBlocking` then find it.
    func testASwitchOffWritesItsKeyBeforeTheShieldsAreReleased() throws {
        try seedLocking()
        screenTime.store = store
        let model = makeModel()
        XCTAssertTrue(model.enabled)
        XCTAssertEqual(screenTime.switchKeyWhenAsked, [])

        model.toggleLockSwitch()
        XCTAssertEqual(screenTime.switches, [false])
        XCTAssertEqual(screenTime.switchKeyWhenAsked, [false], "the key was already off when the release was asked")
        XCTAssertEqual(try text(.screenTimeEnabled), "false")

        // Turning it on asks nothing of the release, so nothing more is read.
        model.toggleLockSwitch()
        XCTAssertEqual(screenTime.switches, [false])
        XCTAssertEqual(screenTime.switchKeyWhenAsked, [false])
        XCTAssertEqual(events, ["blocking_disabled", "blocking_enabled"])
    }

    // MARK: Strict Mode

    func testStrictModeAsksFirstReportsOnceAndRefusesToTurnOffWhileActive() throws {
        try seedLocking()
        let model = makeModel()
        model.toggleStrict()
        XCTAssertEqual(model.confirmation, .enableStrict)
        XCTAssertEqual(events, [])
        model.cancelConfirmation()
        XCTAssertNil(model.confirmation)
        XCTAssertEqual(try text(.strict), nil)

        model.toggleStrict()
        model.confirmEnableStrict()
        XCTAssertNil(model.confirmation)
        XCTAssertEqual(try text(.strict), "true")
        XCTAssertEqual(events, ["strict_mode_changed"])
        XCTAssertEqual(own(0), ["enabled": .bool(true)])
        XCTAssertTrue(model.strict.isActive)

        // Off while active: the reason, nothing written.
        model.toggleStrict()
        XCTAssertEqual(model.alert, .strictIsActive)
        XCTAssertEqual(events, ["strict_mode_changed"])
        XCTAssertEqual(try text(.strict), "true")

        // The last locking item is done: off is allowed, and reported.
        try seed([task("t-done", "Sent", date: today, locking: true, done: true)], dailies: [daily("d-done", "Read", targetDays: [weekday], done: [today])])
        XCTAssertTrue(model.allLockingDone)
        XCTAssertFalse(model.strict.isActive)
        model.toggleStrict()
        XCTAssertEqual(try text(.strict), "false")
        XCTAssertEqual(events, ["strict_mode_changed", "strict_mode_changed"])
        XCTAssertEqual(own(1), ["enabled": .bool(false)])
    }

    // MARK: The emergency pass

    func testTheEmergencyPassIsRecordedOnceLiftsTheShieldsAndEndsAtItsExpiry() throws {
        try seedLocking()
        let model = makeModel()
        XCTAssertEqual(model.emergencySecondsLeft, 0)

        model.askForEmergencyPass()
        XCTAssertEqual(model.confirmation, .emergencyPass)
        model.cancelConfirmation()
        XCTAssertNil(model.confirmation)
        XCTAssertEqual(events, [])
        XCTAssertEqual(haptics.warnings, 0)

        model.askForEmergencyPass()
        model.confirmEmergencyPass()
        XCTAssertNil(model.confirmation)
        XCTAssertEqual(haptics.warnings, 1)
        XCTAssertEqual(events, ["emergency_pass_used"])
        XCTAssertEqual(own(0), ["strict_mode": .bool(false)])
        XCTAssertEqual(screenTime.passes, [BlockerModel.emergencyPassMinutes])
        XCTAssertTrue(model.emergencyActive)
        XCTAssertTrue(model.emergencyUsedToday)
        XCTAssertEqual(model.emergencySecondsLeft, 15 * 60)
        XCTAssertEqual(store.value(EmergencyPass.self, for: .emergencyPass)?.date, today)

        // The countdown follows the clock, and flips at `expiresAt` exactly.
        clock.advance(minutes: 14.5)
        model.checkTheTime()
        XCTAssertEqual(model.emergencySecondsLeft, 30)
        clock.advance(minutes: 0.5)
        model.checkTheTime()
        XCTAssertFalse(model.emergencyActive)
        XCTAssertEqual(model.emergencySecondsLeft, 0)
        XCTAssertTrue(model.emergencyUsedToday)

        // A second pass the same day: nothing recorded, nothing sent, nothing lifted.
        model.askForEmergencyPass()
        model.confirmEmergencyPass()
        XCTAssertEqual(events, ["emergency_pass_used"])
        XCTAssertEqual(haptics.warnings, 2)
        XCTAssertEqual(screenTime.passes, [BlockerModel.emergencyPassMinutes])
    }

    // MARK: Access and the picker

    func testOnAMacNothingAsksForAccessOrOpensThePickerAndTheNoticeIsCountedOncePerSession() throws {
        screenTime.current = .init(authorization: .notDetermined, selectionCount: 0, tasksBlocking: false, scheduleBlocking: false, focusBlocking: false)
        let once = SessionOnce()
        let clock = self.clock!
        let model = BlockerModel(store: store, telemetry: telemetry, screenTime: screenTime, haptics: haptics, appName: appName, now: { clock.now }, onMac: true, sessionOnce: once)
        XCTAssertTrue(model.onMac)
        model.requestAccess()
        XCTAssertFalse(model.busy)
        model.chooseMainApps()
        model.chooseFocusApps()
        XCTAssertEqual(screenTime.pickerTypes, [])
        XCTAssertEqual(events, [])

        model.macNoticeAppeared()
        model.macNoticeAppeared()
        XCTAssertEqual(events, ["mac_notice_viewed"])
        XCTAssertEqual(own(0), ["source": .string("blocker")])
        // The tab built again in the same session: nothing more.
        let again = BlockerModel(store: store, telemetry: telemetry, screenTime: screenTime, haptics: haptics, appName: appName, onMac: true, sessionOnce: once)
        again.macNoticeAppeared()
        XCTAssertEqual(events, ["mac_notice_viewed"])
    }

    func testAccessIsAskedClassifiedAndReportedAndTheExplanationFollows() throws {
        screenTime.current = .init(authorization: .notDetermined, selectionCount: 0, tasksBlocking: false, scheduleBlocking: false, focusBlocking: false)
        screenTime.holds = true
        let model = makeModel()
        XCTAssertFalse(model.approved)
        XCTAssertNil(model.authProblem)

        model.requestAccess()
        XCTAssertTrue(model.busy)
        XCTAssertEqual(events, ["screen_time_auth_requested"])
        XCTAssertEqual(own(0), ["source": .string("blocker")])
        // Busy: a second tap is dropped.
        model.requestAccess()
        XCTAssertTrue(model.busy)

        // The user said no.
        screenTime.answer(.init(approved: false, errorCode: "canceled", statusAfter: .denied))
        XCTAssertFalse(model.busy)
        XCTAssertEqual(events, ["screen_time_auth_requested", "screen_time_auth_denied"])
        XCTAssertEqual(own(1), ["source": .string("blocker"), "code": .string("canceled")])
        XCTAssertEqual(model.authProblem, .result)
        XCTAssertEqual(model.authProblemText, model.lastAuth?.message ?? "")
        XCTAssertTrue(model.authProblemText.contains(appName))

        // A device without a passcode: a new prompt, its own message and code.
        model.requestAccess()
        XCTAssertTrue(model.busy)
        screenTime.answer(.init(approved: false, errorCode: "noPasscode", statusAfter: .notDetermined))
        XCTAssertEqual(events, ["screen_time_auth_requested", "screen_time_auth_denied", "screen_time_auth_requested", "screen_time_auth_failed"])
        XCTAssertEqual(own(3), ["source": .string("blocker"), "code": .string("noPasscode")])
        XCTAssertTrue(model.authProblemText.contains("passcode"))

        // Granted: reported, the card moves on, and a status that later reads denied shows the denial's text.
        screenTime.holds = false
        screenTime.current = .init(authorization: .approved, selectionCount: 0, tasksBlocking: false, scheduleBlocking: false, focusBlocking: false)
        model.requestAccess()
        XCTAssertFalse(model.busy)
        XCTAssertTrue(model.approved)
        XCTAssertEqual(events.last, "screen_time_auth_granted")
        XCTAssertNil(model.authProblem)
        screenTime.current.authorization = .denied
        model.refreshStatus()
        XCTAssertEqual(model.authProblem, .denied)
        XCTAssertFalse(model.authProblemText.isEmpty)
    }

    /// The warning box shows the messages in the screen's language (the final audit's F9): every result's text comes from the resolver the App target passes (the onboarding's catalog lookup), and so does the denial's when the status reads denied.
    func testTheExplanationComesFromTheScreenSResolver() throws {
        screenTime.current = .init(authorization: .notDetermined, selectionCount: 0, tasksBlocking: false, scheduleBlocking: false, focusBlocking: false)
        screenTime.holds = true
        let keys = makeModel(authMessage: { "<" + (ScreenTimeAuthClassifier.messageKey(for: $0) ?? "granted") + ">" })
        XCTAssertEqual(keys.authProblemText, "", "nothing to explain yet")

        keys.requestAccess()
        screenTime.answer(.init(approved: false, errorCode: "noPasscode", statusAfter: .notDetermined))
        XCTAssertEqual(keys.authProblem, .result)
        XCTAssertEqual(keys.authProblemText, "<apple.requires.a.device.passcode.before.granting>")
        keys.requestAccess()
        screenTime.answer(.init(approved: false, errorCode: "canceled", statusAfter: .denied))
        XCTAssertEqual(keys.authProblemText, "<screen.time.access.wasn.t.allowed.so>")

        // A status that reads denied, with no tap's result on record: the denial's text, resolved too.
        screenTime.holds = false
        screenTime.current.authorization = .denied
        let denied = makeModel(authMessage: { "<" + (ScreenTimeAuthClassifier.messageKey(for: $0) ?? "granted") + ">" })
        XCTAssertEqual(denied.authProblem, .denied)
        XCTAssertEqual(denied.authProblemText, "<screen.time.access.wasn.t.allowed.so>")
    }

    func testThePickerReportsThePickAndTheFirstSelectionTurnsTheSwitchOn() throws {
        screenTime.current = .init(authorization: .approved, selectionCount: 0, tasksBlocking: false, scheduleBlocking: false, focusBlocking: false)
        let model = makeModel()
        XCTAssertFalse(model.hasSelection)

        // The Blocker card's picker: a first selection, with the switch off.
        screenTime.picked = 3
        model.chooseMainApps()
        XCTAssertEqual(screenTime.pickerTypes, [.tasks])
        XCTAssertFalse(model.busy)
        XCTAssertEqual(events, ["screen_time_apps_selected", "blocking_enabled"])
        XCTAssertEqual(own(0), ["source": .string("blocker"), "type": .string("tasks"), "count": .number(3)])
        XCTAssertEqual(own(1), ["source": .string("auto")])
        XCTAssertEqual(try text(.screenTimeEnabled), "true")
        XCTAssertTrue(model.enabled)

        // The status reads the new selection: a change reports itself and writes nothing.
        screenTime.current.selectionCount = 3
        model.refreshStatus()
        model.chooseScheduledApps()
        XCTAssertEqual(events, ["screen_time_apps_selected", "blocking_enabled", "screen_time_apps_selected"])
        XCTAssertEqual(own(2), ["source": .string("scheduled"), "type": .string("tasks"), "count": .number(3)])
        XCTAssertEqual(screenTime.pickerTypes, [.tasks, .tasks])

        // The focus list: never turns the switch on; a dismiss reports itself.
        try store.setText("false", forKey: StoredKey.screenTimeEnabled.rawValue, origin: .web)
        screenTime.picked = 5
        model.chooseFocusApps()
        XCTAssertEqual(events.last, "screen_time_apps_selected")
        XCTAssertEqual(own(3), ["source": .string("focus"), "type": .string("focus"), "count": .number(5)])
        XCTAssertEqual(try text(.screenTimeEnabled), "false")
        screenTime.picked = 0
        model.chooseMainApps()
        XCTAssertEqual(events.last, "screen_time_apps_picker_dismissed")
        XCTAssertEqual(own(4), ["source": .string("blocker"), "type": .string("tasks")])
        XCTAssertEqual(screenTime.pickerTypes, [.tasks, .tasks, .focus, .tasks])
    }

    // MARK: Focus sessions

    func testAFocusStartSendsItsEventAndARefusedStartEndsAtOnceThenACancelReportsItsEnd() throws {
        screenTime.current = .init(authorization: .approved, selectionCount: 3, tasksBlocking: false, scheduleBlocking: false, focusBlocking: false)
        let model = makeModel()
        XCTAssertFalse(model.focusActive)

        // Native refused (no focus apps chosen): the session is marked completed at once and its end reported.
        ids = ["f1"]
        screenTime.starts = false
        model.startFocus(minutes: 25)
        XCTAssertEqual(screenTime.focusStarts, [.init(id: "f1", endsAt: BlockerRules.isoString(clock.now.addingTimeInterval(25 * 60)), tryNow: false)])
        XCTAssertEqual(events, ["focus_started", "focus_ended"])
        XCTAssertEqual(own(0), ["duration_min": .string("25")])
        XCTAssertEqual(own(1), ["reason": .string("start_failed"), "duration_min": .string("25"), "elapsed": .string("<10s")])
        XCTAssertTrue(model.startFailed)
        XCTAssertFalse(model.focusActive)
        XCTAssertEqual(store.value(FocusSession.self, for: .focus)?.completed, true)
        XCTAssertEqual(store.value(FocusTelemetryMarker.self, for: .focusTelemetry), FocusTelemetryMarker(id: "f1", ended: true))

        // A start that goes through: the countdown follows the clock; the earlier error is cleared.
        ids = ["f2"]
        screenTime.starts = true
        model.startFocus(minutes: 50)
        XCTAssertFalse(model.startFailed)
        XCTAssertTrue(model.focusActive)
        XCTAssertEqual(model.focusSecondsLeft, 50 * 60)
        XCTAssertEqual(events.suffix(1).map { $0 }, ["focus_started"])
        XCTAssertEqual(own(2), ["duration_min": .string("50")])
        XCTAssertEqual(screenTime.focusStarts.last, .init(id: "f2", endsAt: BlockerRules.isoString(clock.now.addingTimeInterval(50 * 60)), tryNow: false))
        clock.advance(minutes: 1)
        model.checkTheTime()
        XCTAssertEqual(model.focusSecondsLeft, 49 * 60)

        // Cancel: the shield ends first, then the record, with the time in foreground.
        model.cancelFocus()
        XCTAssertEqual(screenTime.focusCancels, ["f2"])
        XCTAssertEqual(events, ["focus_started", "focus_ended", "focus_started", "focus_ended"])
        XCTAssertEqual(own(3), ["reason": .string("cancelled"), "duration_min": .string("50"), "elapsed": .string("30s-2m")])
        XCTAssertFalse(model.focusActive)
        XCTAssertEqual(model.focusSecondsLeft, 0)
        XCTAssertEqual(store.value(FocusSession.self, for: .focus)?.completed, true)
        XCTAssertEqual(store.value(FocusTelemetryMarker.self, for: .focusTelemetry), FocusTelemetryMarker(id: "f2", ended: true))
    }

    /// The fix round of #98: a preset tapped before the coordinator's timer settled a runout reports that end first, once, through the writer, so the session the tap writes over never loses its `focus_ended` with `completed`.
    func testAStartAfterARunoutReportsTheEndedSessionFirstOnce() throws {
        screenTime.current = .init(authorization: .approved, selectionCount: 3, tasksBlocking: false, scheduleBlocking: false, focusBlocking: true)
        ids = ["f1"]
        let model = makeModel()
        model.startFocus(minutes: 25)
        XCTAssertEqual(events, ["focus_started"])

        // It ran out with the app open: the tab shows the presets again, and nothing settled it before the next tap.
        clock.advance(minutes: 26)
        model.checkTheTime()
        XCTAssertFalse(model.focusActive)
        ids = ["f2"]
        model.startFocus(minutes: 25)
        XCTAssertEqual(events, ["focus_started", "focus_ended", "focus_started"])
        XCTAssertEqual(own(1), ["reason": .string("completed"), "duration_min": .string("25")])
        XCTAssertEqual(screenTime.focusStarts.map(\.id), ["f1", "f2"])
        XCTAssertEqual(store.value(FocusSession.self, for: .focus)?.id, "f2")
        XCTAssertEqual(store.value(FocusTelemetryMarker.self, for: .focusTelemetry), FocusTelemetryMarker(id: "f2", ended: false))
        XCTAssertTrue(model.focusActive)

        // Once: the rule finds nothing of the first now.
        XCTAssertNil(try BlockerRules.reportFocusEndIfDue(in: store, now: clock.now))
    }

    // MARK: Scheduled blocks

    func testScheduledBlocksAreWrittenThroughTheOneWriterAndReportedOnce() throws {
        let model = makeModel()
        XCTAssertTrue(model.activeScheduleIds.isEmpty)

        // The form: a new block, enabled, with a new id. Save closes it.
        ids = ["s1"]
        model.openScheduleForm()
        XCTAssertEqual(model.scheduleForm, BlockerModel.ScheduleForm())
        XCTAssertTrue(model.scheduleForm?.canSave ?? false)
        model.setScheduleLabel("Work")
        model.toggleScheduleDay(0)
        model.toggleScheduleDay(6)
        model.toggleScheduleDay(6)
        XCTAssertEqual(model.scheduleForm?.days, [0, 1, 2, 3, 4, 5])
        model.saveSchedule()
        XCTAssertNil(model.scheduleForm)
        XCTAssertEqual(events, ["scheduled_block_changed"])
        XCTAssertEqual(own(0), ["action": .string("added"), "blocks": .string("1")])
        XCTAssertEqual(store.list(ScheduledBlock.self, for: .schedules)?.items, [ScheduledBlock(id: "s1", label: "Work", startTime: "09:00", endTime: "17:00", days: [0, 1, 2, 3, 4, 5], enabled: true)])

        // The row's switch and its delete.
        model.toggleSchedule("s1")
        XCTAssertEqual(events, ["scheduled_block_changed", "scheduled_block_changed"])
        XCTAssertEqual(own(1), ["action": .string("disabled"), "blocks": .string("1")])
        XCTAssertEqual(store.list(ScheduledBlock.self, for: .schedules)?.items.first?.enabled, false)
        XCTAssertTrue(model.activeScheduleIds.isEmpty, "switched off: not active")
        model.deleteSchedule("s1")
        XCTAssertEqual(events.last, "scheduled_block_changed")
        XCTAssertEqual(own(2), ["action": .string("deleted"), "blocks": .string("0")])
        XCTAssertEqual(store.list(ScheduledBlock.self, for: .schedules)?.items, [])

        // An unknown id changes nothing and sends nothing.
        model.deleteSchedule("zzz")
        model.toggleSchedule("zzz")
        XCTAssertEqual(events.count, 3)

        // Save needs a day.
        model.openScheduleForm()
        for day in 1...5 { model.toggleScheduleDay(day) }
        XCTAssertFalse(model.scheduleForm?.canSave ?? true)
        model.saveSchedule()
        XCTAssertNotNil(model.scheduleForm)
        XCTAssertEqual(events.count, 3)
        model.closeScheduleForm()

        // A list this build cannot read: nothing written, nothing of the block's sent, and the alert says so (and reports the refusal once).
        try store.setText(#"[{"id":"x"}]"#, forKey: StoredKey.schedules.rawValue, origin: .web)
        model.toggleSchedule("x")
        XCTAssertEqual(model.alert, .listNotReadable)
        XCTAssertEqual(events.count, 4, "nothing of the block's; the refusal is one more event")
        XCTAssertEqual(events.last, "app_error")
        XCTAssertEqual(sink.events.last?.props["kind"], .string("store"))
        XCTAssertEqual(try text(.schedules), #"[{"id":"x"}]"#)
    }
}

/// `BarcodeScannerModel` (P3-05): the scanner cover's decisions, as BarcodeScanner.tsx's `handleCode` makes them, without its camera: the test hands the model what was read.
@MainActor
final class BarcodeScannerModelTests: XCTestCase {
    private var warnings = 0
    private var answers: [String?] = []

    override func setUp() {
        super.setUp()
        warnings = 0
        answers = []
    }

    /// A model whose warning haptic is counted and whose answers are kept. The default mismatch time is read inside, on the main actor.
    private func model(_ purpose: DailyScanPurpose, mismatchSeconds: TimeInterval? = nil) -> BarcodeScannerModel {
        BarcodeScannerModel(purpose: purpose, hapticWarning: { self.warnings += 1 }, mismatchSeconds: mismatchSeconds ?? BarcodeScannerModel.defaultMismatchSeconds) { self.answers.append($0) }
    }

    func testAReadOfTheExpectedCodeIsTheAnswerOnceAsStored() {
        let model = model(.verify(title: "Brush", expected: "012345678905"))
        XCTAssertEqual(model.expected, "012345678905")
        XCTAssertFalse(model.isFinished)
        model.read(" 0012345678905 ")
        XCTAssertEqual(answers, ["012345678905"])
        XCTAssertTrue(model.isFinished)
        // A second frame of the same barcode, another code, and Close during the dismissal: nothing more.
        model.read("0012345678905")
        model.read("4006381333931")
        model.close()
        XCTAssertEqual(answers.count, 1)
        XCTAssertEqual(warnings, 0)
    }

    func testRegisterAcceptsAnyCode() {
        let model = model(.register)
        XCTAssertNil(model.expected)
        model.read("0400638133393")
        XCTAssertEqual(answers, ["400638133393"])
    }

    func testCloseIsTheAnswerNilOnce() {
        let model = model(.register)
        model.close()
        model.close()
        model.read("123")
        XCTAssertEqual(answers.count, 1)
        XCTAssertNil(answers[0])
        XCTAssertTrue(model.isFinished)
    }

    func testAWrongCodeShowsTheMismatchWarnsOnceAndClears() async throws {
        let model = model(.verify(title: "Brush", expected: "012345678905"), mismatchSeconds: 0.05)
        model.read("0012345678906")
        XCTAssertTrue(model.mismatch)
        XCTAssertEqual(warnings, 1)
        XCTAssertFalse(model.isFinished)
        XCTAssertEqual(answers, [])
        // The same wrong code again while the frame is red: kept red, with the one warning.
        model.read("0012345678906")
        XCTAssertTrue(model.mismatch)
        XCTAssertEqual(warnings, 1)
        // It clears by itself.
        try await Task.sleep(for: .seconds(0.3))
        XCTAssertFalse(model.mismatch)
        // A wrong code once the frame is white again is a new warning; the right one is still the answer.
        model.read("0012345678906")
        XCTAssertEqual(warnings, 2)
        model.read("0012345678905")
        XCTAssertEqual(answers, ["012345678905"])
        XCTAssertFalse(model.mismatch)
    }

    func testAnEmptyReadIsIgnored() {
        let model = model(.register)
        model.read("")
        model.read("  \n")
        XCTAssertEqual(answers, [])
        XCTAssertEqual(warnings, 0)
        XCTAssertFalse(model.isFinished)
    }

    func testATypedCodeTakesTheSameRuleAsAScannedOne() {
        let model = model(.verify(title: "Brush", expected: "012345678905"))
        XCTAssertTrue(model.showsViewfinder)
        XCTAssertTrue(model.showsManualToggle)
        XCTAssertFalse(model.manual)
        XCTAssertFalse(model.canSubmitTypedCode)
        model.showManualEntry()
        XCTAssertTrue(model.manual)
        XCTAssertFalse(model.showsManualToggle)
        model.setTypedCode("   ")
        XCTAssertFalse(model.canSubmitTypedCode)
        model.setTypedCode(" 0012345678906 ")
        XCTAssertTrue(model.canSubmitTypedCode)
        // A wrong typed code shows the mismatch too, and is not the answer.
        model.submitTypedCode()
        XCTAssertTrue(model.mismatch)
        XCTAssertEqual(answers, [])
        model.setTypedCode(" 0012345678905 ")
        model.submitTypedCode()
        XCTAssertEqual(answers, ["012345678905"])
        // After the answer the field is closed too.
        model.setTypedCode("x")
        XCTAssertEqual(model.typedCode, " 0012345678905 ")
    }

    func testWithoutACameraThereIsNoViewfinderAndNoManualToggleAndTheTypedRowWorks() {
        let model = model(.verify(title: "Brush", expected: "012345678905"))
        model.cameraBecameUnavailable()
        XCTAssertTrue(model.cameraUnavailable)
        XCTAssertFalse(model.showsViewfinder)
        XCTAssertTrue(model.manual)
        XCTAssertFalse(model.showsManualToggle)
        // The button would have nothing left to do.
        model.showManualEntry()
        model.setTypedCode("012345678905")
        model.submitTypedCode()
        XCTAssertEqual(answers, ["012345678905"])
    }

    func testTheCameraGoingAwayEndsAMismatch() {
        let model = model(.verify(title: "Brush", expected: "012345678905"))
        model.read("1")
        XCTAssertTrue(model.mismatch)
        model.cameraBecameUnavailable()
        XCTAssertFalse(model.mismatch)
    }

    /// Review 6234282138, finding 2: the camera-unavailable state is reversible. The system saying the camera is there again (Allow at a first-run prompt) brings the viewfinder and its button back, and takes the typed row down if the camera's going away had raised it.
    func testTheCameraComingBackRestoresTheViewfinderAndTakesDownTheRowItRaised() {
        let model = model(.verify(title: "Brush", expected: "012345678905"))
        model.cameraBecameUnavailable()
        XCTAssertTrue(model.cameraUnavailable)
        XCTAssertTrue(model.manual)
        model.cameraAvailableAgain()
        XCTAssertFalse(model.cameraUnavailable)
        XCTAssertTrue(model.showsViewfinder)
        XCTAssertTrue(model.showsManualToggle)
        XCTAssertFalse(model.manual)
        // Said again with nothing to take back: nothing changes, and the camera may go away once more.
        model.cameraAvailableAgain()
        XCTAssertFalse(model.manual)
        model.cameraBecameUnavailable()
        XCTAssertTrue(model.cameraUnavailable)
        model.cameraAvailableAgain()
        XCTAssertFalse(model.cameraUnavailable)
    }

    /// Review 6236089994, finding 3: at a denied first-run prompt the camera can be reported gone twice (the delegate, then a restart). The row the first report raised is still the failure's, so the camera coming back takes it down.
    func testASecondUnavailableReportKeepsTheRowTheFailureRaised() {
        let model = model(.verify(title: "Brush", expected: "012345678905"))
        model.cameraBecameUnavailable()
        model.cameraBecameUnavailable()
        XCTAssertTrue(model.manual)
        model.cameraAvailableAgain()
        XCTAssertFalse(model.cameraUnavailable)
        XCTAssertFalse(model.manual)
        XCTAssertTrue(model.showsManualToggle)

        // A row the user asked for is still the user's after two reports.
        let asked = self.model(.register)
        asked.showManualEntry()
        asked.cameraBecameUnavailable()
        asked.cameraBecameUnavailable()
        asked.cameraAvailableAgain()
        XCTAssertTrue(asked.manual)
    }

    func testTheCameraComingBackChangesNothingWhileTheCameraNeverWentAway() {
        let model = model(.register)
        model.showManualEntry()
        model.cameraAvailableAgain()
        XCTAssertFalse(model.cameraUnavailable)
        // The row the user asked for stays, as it was.
        XCTAssertTrue(model.manual)
        XCTAssertFalse(model.showsManualToggle)
        XCTAssertEqual(model.typedCode, "")
        model.cameraBecameUnavailable()
        XCTAssertTrue(model.cameraUnavailable)
    }

    func testTheCameraComingBackKeepsARowTheUserAskedForAndItsText() {
        let model = model(.register)
        model.showManualEntry()
        model.setTypedCode("4006381333931")
        model.cameraBecameUnavailable()
        XCTAssertTrue(model.manual)
        model.cameraAvailableAgain()
        XCTAssertTrue(model.manual)
        XCTAssertFalse(model.showsManualToggle)
        XCTAssertEqual(model.typedCode, "4006381333931")
        model.submitTypedCode()
        XCTAssertEqual(answers, ["4006381333931"])
    }

    func testAfterTheAnswerTheCameraComingBackChangesNothing() {
        let model = model(.register)
        model.cameraBecameUnavailable()
        model.close()
        model.cameraAvailableAgain()
        XCTAssertTrue(model.cameraUnavailable)
        XCTAssertTrue(model.isFinished)
        XCTAssertEqual(answers.count, 1)
        XCTAssertNil(answers[0])
    }

    func testTheAnsweredHookRunsOnceJustBeforeTheCompletion() {
        var order: [String] = []
        let model = BarcodeScannerModel(purpose: .register) { _ in order.append("completion") }
        model.onAnswered = { order.append("answered") }
        model.read("123")
        model.read("456")
        model.close()
        XCTAssertEqual(order, ["answered", "completion"])
    }
}
