import Foundation
import XCTest
import TaskLockKit


@MainActor
final class TasksPaywallThrottleTests: XCTestCase {
    private let window = TasksPaywallThrottle.repeatWindowMs

    func testTheWindowIsFiveMinutes() {
        XCTAssertEqual(window, 5 * 60 * 1000)
    }

    func testOpensFreelyUntilADismiss() {
        let throttle = TasksPaywallThrottle()
        XCTAssertEqual(throttle.request(.locking, trigger: .limit, now: 0), .open(throttled: 0))
        XCTAssertEqual(throttle.request(.locking, trigger: .limit, now: 1000), .open(throttled: 0))
    }

    func testHoldsTheSameSourceBackForTheWindowAfterADismissThenSaysHowOften() {
        let throttle = TasksPaywallThrottle()
        _ = throttle.request(.locking, trigger: .limit, now: 0)
        throttle.dismissed(.locking, now: 10_000)

        XCTAssertEqual(throttle.request(.locking, trigger: .limit, now: 20_000), .heldBack)
        XCTAssertEqual(throttle.request(.locking, trigger: .limit, now: 10_000 + window - 1), .heldBack)

        XCTAssertEqual(throttle.request(.locking, trigger: .limit, now: 10_000 + window), .open(throttled: 2))
        throttle.dismissed(.locking, now: 10_000 + window)
        XCTAssertEqual(throttle.request(.locking, trigger: .limit, now: 20_000 + 2 * window), .open(throttled: 0))
    }

    func testIsPerSource() {
        let throttle = TasksPaywallThrottle()
        _ = throttle.request(.locking, trigger: .limit, now: 0)
        throttle.dismissed(.locking, now: 0)
        XCTAssertEqual(throttle.request(.daily, trigger: .limit, now: 1000), .open(throttled: 0))
        XCTAssertEqual(throttle.request(.locking, trigger: .limit, now: 1000), .heldBack)
    }

    func testNeverHoldsBackADeliberateTap() {
        let throttle = TasksPaywallThrottle()
        _ = throttle.request(.settings, trigger: .user, now: 0)
        throttle.dismissed(.settings, now: 0)
        XCTAssertEqual(throttle.request(.settings, trigger: .user, now: 1000), .open(throttled: 0))

        _ = throttle.request(.locking, trigger: .limit, now: 0)
        throttle.dismissed(.locking, now: 0)
        XCTAssertEqual(throttle.request(.locking, trigger: .limit, now: 1000), .heldBack)
        XCTAssertEqual(throttle.request(.locking, trigger: .user, now: 2000), .open(throttled: 1))
    }

    func testAfterTheOnboardingOfferNoSourceOffersUnaskedForAnHour() {
        let throttle = TasksPaywallThrottle()
        let pause = TasksPaywallThrottle.offerPauseMs
        XCTAssertEqual(pause, 60 * 60 * 1000)
        throttle.pauseOffers(now: 1000)
        XCTAssertEqual(throttle.request(.firstUnlock, trigger: .proactive, now: 2000), .heldBack)
        XCTAssertEqual(throttle.request(.weeklyReport, trigger: .proactive, now: 1000 + pause - 1), .heldBack)
        XCTAssertNotEqual(throttle.request(.locking, trigger: .limit, now: 3000), .heldBack, "a limit the user met still shows it")
        XCTAssertNotEqual(throttle.request(.settings, trigger: .user, now: 3000), .heldBack)
        XCTAssertNotEqual(throttle.request(.firstUnlock, trigger: .proactive, now: 1000 + pause), .heldBack)
    }

    func testASessionStartsFresh() {
        let first = TasksPaywallThrottle()
        _ = first.request(.daily, trigger: .limit, now: 0)
        first.dismissed(.daily, now: 0)
        XCTAssertEqual(first.request(.daily, trigger: .limit, now: 1000), .heldBack)
        XCTAssertEqual(TasksPaywallThrottle().request(.daily, trigger: .limit, now: 1000), .open(throttled: 0))
    }

    func testACoverThatNeverAppearedGivesItsHeldBackCountBack() {
        let throttle = TasksPaywallThrottle()
        _ = throttle.request(.firstUnlock, trigger: .proactive, now: 0)
        throttle.dismissed(.firstUnlock, now: 0)
        XCTAssertEqual(throttle.request(.firstUnlock, trigger: .proactive, now: 1000), .heldBack)
        let refused = throttle.request(.firstUnlock, trigger: .proactive, now: 10_000 + window)
        XCTAssertEqual(refused, .open(throttled: 1))
        throttle.uncount(refused, for: .firstUnlock)
        XCTAssertEqual(throttle.request(.settings, trigger: .user, now: 20_000), .open(throttled: 0))
        throttle.dismissed(.firstUnlock, now: 25_000)
        XCTAssertEqual(throttle.request(.firstUnlock, trigger: .proactive, now: 30_000), .heldBack)
        XCTAssertEqual(throttle.request(.firstUnlock, trigger: .proactive, now: 25_000 + window), .open(throttled: 2))
        throttle.uncount(.heldBack, for: .firstUnlock)
        XCTAssertEqual(throttle.request(.daily, trigger: .limit, now: 40_000), .open(throttled: 0))
    }
}

final class TasksFormatTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC")!
    private let us = Locale(identifier: "en_US")

    func testTheHeadersDatesAsTheWebWritesThem() {
        XCTAssertEqual(TasksFormat.headerDate("2026-12-06", locale: us, timeZone: utc), "Dec 6")
        XCTAssertEqual(TasksFormat.overdueDate("2026-12-06", locale: us, timeZone: utc), "Sun, Dec 6")
        XCTAssertEqual(TasksFormat.fullDate("2026-12-06", locale: us, timeZone: utc), "Sunday, December 6")
        XCTAssertEqual(TasksFormat.monthLabel(of: "2026-12-06", today: "2026-12-06", locale: us, timeZone: utc), "December")
        XCTAssertEqual(TasksFormat.monthLabel(of: "2027-01-02", today: "2026-12-06", locale: us, timeZone: utc), "January 2027")

        XCTAssertEqual(TasksFormat.headerDate("soon", locale: us, timeZone: utc), "soon")
        XCTAssertEqual(TasksFormat.overdueDate("soon", locale: us, timeZone: utc), "soon")
    }

    func testThePercentageFollowsTheLocale() {
        XCTAssertEqual(TasksFormat.percent(0, locale: us), "0%")
        XCTAssertEqual(TasksFormat.percent(33, locale: us), "33%")
        XCTAssertEqual(TasksFormat.percent(50, locale: us), "50%")
        XCTAssertEqual(TasksFormat.percent(100, locale: us), "100%")
        XCTAssertEqual(TasksFormat.percent(50, locale: Locale(identifier: "tr_TR")).filter(\.isNumber), "50")
        XCTAssertTrue(TasksFormat.percent(50, locale: Locale(identifier: "tr_TR")).contains("%"))
        XCTAssertTrue(TasksFormat.percent(50, locale: Locale(identifier: "fr_FR")).contains("50"))
    }

    func testTheAppSLocaleIsTheUserSFirstLanguageInTheAppSLanguage() {
        XCTAssertEqual(TasksFormat.locale(appLanguage: "de", preferredLanguages: ["en-US", "de-AT"]).identifier, "de-AT")
        XCTAssertEqual(TasksFormat.locale(appLanguage: "DE", preferredLanguages: ["de", "en"]).identifier, "de")
        XCTAssertEqual(TasksFormat.locale(appLanguage: "fr", preferredLanguages: ["fr-CA", "fr-FR"]).identifier, "fr-CA")
        XCTAssertEqual(TasksFormat.locale(appLanguage: "tr", preferredLanguages: ["en-US", "de-DE"]).identifier, "tr")
        XCTAssertEqual(TasksFormat.locale(appLanguage: "en", preferredLanguages: []).identifier, "en")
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
        XCTAssertEqual(TasksFormat.day("2026-03-07", offsetBy: 1, timeZone: newYork), "2026-03-08")
        XCTAssertEqual(TasksFormat.day("2026-03-08", offsetBy: 1, timeZone: newYork), "2026-03-09")
        XCTAssertEqual(TasksFormat.day("2026-12-31", offsetBy: 1, timeZone: utc), "2027-01-01")
        XCTAssertEqual(TasksFormat.day("2026-12-06", offsetBy: -7, timeZone: utc), "2026-11-29")
        XCTAssertNil(TasksFormat.date(ofLocalDay: "soon"))
        XCTAssertNil(TasksFormat.day("7 March", offsetBy: 1))
        XCTAssertNil(TasksFormat.day("soon", offsetBy: 1))
    }

    func testTheWeekdayAndTheMinutesReadLikeJavaScript() {
        let date = Date(timeIntervalSince1970: 1_796_515_200 + 13 * 3600 + 30 * 60)
        XCTAssertEqual(TasksFormat.weekday(date, timeZone: utc), 0)
        XCTAssertEqual(TasksFormat.minutesOfDay(date, timeZone: utc), 810)
        XCTAssertEqual(TasksFormat.localDay(date, timeZone: utc), "2026-12-06")
        XCTAssertEqual(TasksFormat.localDay(date, timeZone: TimeZone(identifier: "Pacific/Kiritimati")!), "2026-12-07")
        XCTAssertTrue(TasksFormat.isLocalDate("2026-02-30"))
        XCTAssertFalse(TasksFormat.isLocalDate("2026-2-3"))
    }
}

@MainActor
private final class FakeTasksPaywall: TasksPaywall {
    struct Request: Equatable {
        let trigger: TasksPaywallThrottle.Trigger
        let throttled: Int
        let withoutLockingLabel: String?
    }

    var requests: [Request] = []
    private var completions: [@MainActor (TasksModel.PaywallOutcome?) -> Void] = []

    func presentLimitPaywall(trigger: TasksPaywallThrottle.Trigger, throttled: Int, withoutLockingLabel: String?, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void) {
        requests.append(Request(trigger: trigger, throttled: throttled, withoutLockingLabel: withoutLockingLabel))
        completions.append(completion)
    }

    func finish(with outcome: TasksModel.PaywallOutcome?) {
        guard !completions.isEmpty else { return }
        completions.removeFirst()(outcome)
    }
}

@MainActor
private final class RecordingTasksShell: TasksShell {
    var blocker = 0

    func openBlockerTab() { blocker += 1 }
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

@MainActor
final class TasksModelTests: XCTestCase {
    private let suiteName = "test.tasklock.tasks-model"
    private let identitySuite = "test.tasklock.tasks-model.identity"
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
    private var ids: [String] = []

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suiteName)
        UserDefaults(suiteName: identitySuite)?.removePersistentDomain(forName: identitySuite)
        defaults.removePersistentDomain(forName: suiteName)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        sink = RecordingTelemetrySink()
        let transport = FakeCaptureTransport()
        telemetry = Telemetry(store: store, identityDefaults: UserDefaults(suiteName: identitySuite), makeTransport: { transport })
        telemetry.attach(sink)
        _ = telemetry.configure(Telemetry.Config(aptabaseKey: "", isDebug: false, appVersion: "1.1.0", postHogKey: "", context: .nothingKnown))
        telemetry.processLaunched(inForeground: false)
        sink.events = []
        clock = ManualClock()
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

    private func task(_ id: String, _ title: String = "Task", date: String, locking: Bool = false, done: Bool = false, priority: Priority = .medium, extra: [String: JSONValue] = [:]) -> ToDo {
        ToDo(id: id, title: title, completed: done, date: date, priority: priority, isLocking: locking, unknownFields: extra)
    }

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

    private func own(_ event: (event: String, props: [String: TelemetryProp])?) -> [String: TelemetryProp]? {
        event?.props.filter { ["isLocking", "source", "type", "is_locking", "locking_changed", "user_set"].contains($0.key) }
    }

    private func storedTasks() throws -> [ToDo] {
        try XCTUnwrap(store.list(ToDo.self, for: .tasks)?.items)
    }

    func testOnceTheAppsAreOpenTodayAsksWhatOpensThemTomorrow() throws {
        try seed([task("a", "Write the report", date: today, locking: true), task("b", "Errands", date: today)])
        let model = makeModel()
        XCTAssertFalse(model.asksForTomorrow, "Nothing is asked while the apps are locked")
        model.toggle(try XCTUnwrap(model.tasks.first { $0.id == "a" }))
        XCTAssertTrue(model.asksForTomorrow)
        XCTAssertEqual(model.tomorrowSuggestions.first, "Write the report")
        XCTAssertEqual(model.tomorrowSuggestions.count, TomorrowIdeas.limit)
        model.tomorrowTitle = "   "
        XCTAssertFalse(model.canPlanTomorrow)
        model.planTomorrow()
        XCTAssertEqual(try storedTasks().count, 2)
        sink.events = []
        model.tomorrowTitle = " Call the bank "
        model.planTomorrow()
        let added = try XCTUnwrap(try storedTasks().first { $0.id == "new" })
        XCTAssertEqual(added.title, "Call the bank")
        XCTAssertEqual(added.date, TasksFormat.day(today, offsetBy: 1))
        XCTAssertTrue(added.isLocking)
        XCTAssertEqual(own(sink.events.first { $0.event == "addTask" }), ["isLocking": .string("true"), "source": .string("tomorrow")])
        XCTAssertTrue(paywall.requests.isEmpty, "The free plan's one locking to-do is counted per day")
        XCTAssertFalse(model.asksForTomorrow)
        XCTAssertEqual(model.plannedTomorrow, "Call the bank")
        XCTAssertTrue(model.allLockingDone, "Tomorrow's to-do locks nothing today")
        clock.now = clock.now.addingTimeInterval(86_400)
        model.checkTheTime()
        XCTAssertNil(model.plannedTomorrow)
        XCTAssertEqual(model.lockingLeft, 1)
    }

    func testTomorrowsPickCanBeUndone() throws {
        try seed([task("a", "Write the report", date: today, locking: true, done: true)])
        let model = makeModel()
        XCTAssertFalse(model.canUndoTomorrow)
        model.planTomorrow("Write the report")
        XCTAssertEqual(model.plannedTomorrow, "Write the report")
        XCTAssertFalse(model.asksForTomorrow)
        XCTAssertTrue(model.canUndoTomorrow)
        model.undoTomorrow()
        XCTAssertNil(model.plannedTomorrow)
        XCTAssertEqual(try storedTasks().map(\.id), ["a"], "Only tomorrow's to-do goes")
        XCTAssertTrue(model.asksForTomorrow, "The question is back")
        model.planTomorrow("Call the bank")
        clock.now = clock.now.addingTimeInterval(86_400)
        model.checkTheTime()
        XCTAssertFalse(model.canUndoTomorrow, "A new day's lock is not undone from here")
        model.undoTomorrow()
        XCTAssertEqual(try storedTasks().count, 2)
    }

    func testTomorrowsIdeasStartWithWhatWasFinishedLast() {
        let tasks = [
            task("a", "Run", date: "2026-12-01", locking: true, done: true),
            task("b", "Write the report", date: today, locking: true, done: true),
            task("c", " write the report ", date: "2026-12-02", locking: true, done: true),
            task("d", "Errands", date: today, done: true),
            task("e", "Left open", date: today, locking: true),
        ]
        XCTAssertEqual(TomorrowIdeas.titles(tasks: tasks, today: today, spare: ["Read", "RUN", "Cook"]), ["Write the report", "Run", "Read"])
        XCTAssertEqual(TomorrowIdeas.titles(tasks: [], today: today, spare: ["Read"]), ["Read"])
    }

    func testTomorrowIsNotAskedWithoutAReason() throws {
        try seed([task("b", "Errands", date: today, done: true)])
        XCTAssertFalse(makeModel().asksForTomorrow, "Nothing locked today")
        try seed([task("a", date: today, locking: true, done: true)])
        let model = makeModel()
        XCTAssertTrue(model.asksForTomorrow)
        model.selectDate("2026-12-01")
        XCTAssertFalse(model.asksForTomorrow)
        model.selectDate(today)
        model.hideTomorrow()
        XCTAssertFalse(model.asksForTomorrow)
        setup = TasksModel.SetupStatus(approved: true, selectionCount: 0)
        XCTAssertFalse(makeModel().asksForTomorrow, "No app is chosen, so nothing locks tomorrow either")
        setup = TasksModel.SetupStatus(approved: true, selectionCount: 3)
        try store.setText(StoredJSON.encode([
            Daily(id: "d", title: "Read", emoji: "📖", targetDays: [0, 1, 2, 3, 4, 5, 6], isLocking: true, completedDates: [today]),
        ]), forKey: StoredKey.dailies.rawValue, origin: .web)
        XCTAssertFalse(makeModel().asksForTomorrow, "A daily already locks tomorrow")
    }

    func testTheListHasThreeGroupsEachInStoredOrder() throws {
        try seed([
            task("a1", "Errands", date: today),
            task("b2", "Write", date: today, locking: true),
            task("z", "Read", date: today, done: true),
            task("b1", "Call", date: today, locking: true),
            task("other", date: "2026-12-05"),
        ])
        let model = makeModel()

        XCTAssertEqual(model.groups.openLocking.map(\.id), ["b2", "b1"])
        XCTAssertEqual(model.groups.openOther.map(\.id), ["a1"])
        XCTAssertEqual(model.groups.completed.map(\.id), ["z"])
        XCTAssertEqual(model.tasks(in: .openLocking).map(\.id), ["b2", "b1"])
        XCTAssertEqual(model.tasks(in: .openOther).map(\.id), ["a1"])
        XCTAssertEqual(model.completedCount, 1)
        XCTAssertEqual(model.percentDone, 25)
        XCTAssertFalse(model.showsEmptyState)

        model.selectDate("2026-12-05")
        XCTAssertEqual(model.groups.openOther.map(\.id), ["other"])
        XCTAssertEqual(model.percentDone, 0)
        model.selectDate("2026-12-07")
        XCTAssertTrue(model.showsEmptyState)
        model.selectDate("yesterday")
        XCTAssertEqual(model.selectedDate, "2026-12-07")
    }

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

        model.moveToToday(model.overdue[1])
        XCTAssertEqual(model.overdue.map(\.id), ["older"])
        XCTAssertEqual(model.tasks.first { $0.id == "late" }?.date, today)
        XCTAssertEqual(model.tasks.first { $0.id == "wasDone" }?.date, "2026-12-02", "a done to-do is neither overdue nor moved")
        XCTAssertEqual(events, [], "moving sends nothing")

        model.moveAllOverdueToToday()
        XCTAssertTrue(model.overdue.isEmpty)
        XCTAssertFalse(model.showsOverdue)
        XCTAssertEqual(Set(model.tasks.filter { $0.date == today }.map(\.id)), ["today", "older", "late"])
        XCTAssertEqual(events, [])
    }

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

        model.toggle(model.tasks[1])
        XCTAssertEqual(sink.events.last?.event, "completeTask")
        XCTAssertEqual(own(sink.events.last), ["isLocking": .string("false")])
    }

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

        model.requestDelete(model.tasks[0])
        XCTAssertEqual(model.alert, .strictBlocksDelete)
        XCTAssertNil(model.deleteConfirmation)
        XCTAssertEqual(model.tasks.count, 3)
        XCTAssertEqual(haptics.deletes, 0)
        XCTAssertEqual(events, [])

        model.dismissAlert()
        model.deleteOverdue(model.overdue[0])
        XCTAssertEqual(model.overdue.isEmpty, true)
        XCTAssertEqual(model.tasks.map(\.id).sorted(), ["done", "lock"])
        XCTAssertEqual(haptics.deletes, 1)
        XCTAssertEqual(events, ["item_deleted"])

        model.startEditing(model.tasks[0])
        model.toggleEditorLocking()
        XCTAssertEqual(model.alert, .strictBlocksRemovingLocking)
        XCTAssertTrue(model.editor?.isLocking == true)
        model.cancelEditing()

        model.dismissAlert()
        model.requestDelete(model.tasks.first { $0.id == "done" }!)
        XCTAssertEqual(model.tasks.map(\.id), ["lock"])
        XCTAssertEqual(events.count, 2)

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

    func testTheSessionsOneThrottleIsSharedWithTheDailiesTab() throws {
        let shared = TasksPaywallThrottle()
        shared.dismissed(.locking, now: clock.now.timeIntervalSince1970 * 1000)
        try seed([task("one", date: today, locking: true)])
        let model = makeModel(throttle: shared)
        model.startAdding()
        model.setEditorTitle("Second")
        model.toggleEditorLocking()
        model.submitEditor()
        XCTAssertTrue(paywall.requests.isEmpty)
        XCTAssertEqual(shared.request(.locking, trigger: .user, now: 1), .open(throttled: 1))
    }

    func testTheFreeLimitForAFreeUser() throws {
        try seed([task("one", date: today, locking: true), task("plain", date: today)])
        let model = makeModel()

        model.startAdding()
        model.setEditorTitle("Second")
        model.toggleEditorLocking()
        XCTAssertTrue(model.atLockingLimit)
        model.submitEditor()
        XCTAssertEqual(paywall.requests.map(\.trigger), [.limit])
        XCTAssertEqual(paywall.requests.first?.throttled, 0)
        XCTAssertEqual(paywall.requests.first?.withoutLockingLabel, "Add without locking")
        XCTAssertEqual(model.tasks.count, 2)
        XCTAssertEqual(model.editor?.title, "Second")
        XCTAssertFalse(model.editor?.limitNotice ?? true)
        XCTAssertEqual(events, [])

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

        model.saveWithoutLocking()
        XCTAssertNil(model.editor)
        let added = model.tasks.first { $0.title == "Second" }
        XCTAssertEqual(added?.isLocking, false)
        XCTAssertEqual(added?.date, today)
        XCTAssertEqual(added?.priority, .medium)
        XCTAssertEqual(events, ["addTask"])
        XCTAssertEqual(own(sink.events.first), ["isLocking": .string("false"), "source": .string("form")])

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

        model.seePremium()
        XCTAssertEqual(paywall.requests.count, 2)
        XCTAssertEqual(paywall.requests.last?.trigger, .user)
        XCTAssertEqual(paywall.requests.last?.throttled, 1, "held back once since the last view")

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
        model.submitEditor()
        XCTAssertEqual(paywall.requests.count, 2)
        XCTAssertEqual(paywall.requests.last?.trigger, .limit)
        XCTAssertEqual(model.editor?.title, "Second")
        XCTAssertEqual(model.tasks.count, 1)
    }

    func testTheLimitIsJudgedForTheSelectedDayAndForAnEditByCanMakeTaskLocking() throws {
        try seed([task("one", date: today, locking: true), task("plain", date: today), task("tomorrow", date: "2026-12-07")])
        let model = makeModel()

        model.startEditing(model.tasks[1])
        model.toggleEditorLocking()
        XCTAssertTrue(model.atLockingLimit)
        XCTAssertEqual(model.withoutLockingText, "Save without locking")
        model.submitEditor()
        XCTAssertEqual(paywall.requests.last?.withoutLockingLabel, "Save without locking")
        XCTAssertEqual(model.editor?.isEditing, true)
        paywall.finish(with: .dismissed(.close))
        model.cancelEditing()

        model.startEditing(model.tasks[0])
        XCTAssertTrue(model.editor?.isLocking == true)
        XCTAssertFalse(model.atLockingLimit)
        model.cancelEditing()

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

    func testFinishingTheOpenLockingToDoFreesItsPlaceForAnotherOnTheSameDay() throws {
        try seed([task("one", date: today, locking: true)])
        let model = makeModel()

        model.toggle(model.tasks[0])
        XCTAssertEqual(model.tasks.first?.completed, true)

        model.startAdding()
        model.setEditorTitle("Second")
        model.toggleEditorLocking()
        XCTAssertFalse(model.atLockingLimit)
        model.submitEditor()
        XCTAssertEqual(paywall.requests, [])
        XCTAssertEqual(model.tasks.first { $0.title == "Second" }?.isLocking, true)

        model.startAdding()
        model.setEditorTitle("Third")
        model.toggleEditorLocking()
        XCTAssertTrue(model.atLockingLimit)
        model.cancelEditing()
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
        XCTAssertEqual(events, ["addTask", "first_block_created"])
        XCTAssertEqual(own(sink.events.last), ["type": .string("task"), "source": .string("form"), "user_set": .bool(true)])
        XCTAssertEqual(store.value(FirstLockingMarker.self, for: .firstLocking)?.userSet, true)
    }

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
        model.undoDelete()
        XCTAssertEqual(events.count, 2)

        model.requestDelete(model.tasks[0])
        model.requestDelete(model.tasks[0])
        XCTAssertEqual(model.pendingUndo?.id, "a")
        XCTAssertEqual(model.tasks.isEmpty, true)
        model.undoDelete()
        XCTAssertEqual(model.tasks.map(\.id), ["a"])
        XCTAssertEqual(events.last, "item_delete_undone")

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
        _ = try TaskRules.apply(.undoDelete(model.pendingUndo!), to: store)
        XCTAssertEqual(model.tasks.map(\.id), ["a"])
        sink.events = []

        model.undoDelete()
        XCTAssertEqual(model.tasks.map(\.id), ["a"])
        XCTAssertNil(model.pendingUndo)
        XCTAssertEqual(events, [])
    }

    func testTheSelectedDayFollowsMidnightWhenItWasToday() throws {
        let calendar = Calendar.current
        let evening = try XCTUnwrap(calendar.date(bySettingHour: 23, minute: 50, second: 0, of: Date(timeIntervalSince1970: 1_796_558_400)))
        clock.now = evening
        let startDay = TasksFormat.localDay(evening)
        try seed([task("a", date: startDay)])
        let model = makeModel()
        XCTAssertEqual(model.today, startDay)
        XCTAssertTrue(model.isTodaySelected)

        clock.now = evening.addingTimeInterval(20 * 60)
        let nextDay = try XCTUnwrap(TasksFormat.day(startDay, offsetBy: 1))
        model.checkTheTime()
        XCTAssertEqual(model.today, nextDay)
        XCTAssertEqual(model.selectedDate, nextDay, "the user was on today")
        XCTAssertEqual(model.overdue.map(\.id), ["a"], "yesterday's open to-do is overdue now")
        XCTAssertTrue(model.showsOverdue)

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
        XCTAssertEqual(model.today, TasksFormat.localDay(clock.now))
    }

    func testTheSetupNudgeShowsWhileSetupIsUnfinishedAndHidesForOneVisit() throws {
        setup = TasksModel.SetupStatus(approved: false, selectionCount: 0)
        let model = makeModel()
        XCTAssertTrue(model.showSetupNudge)
        XCTAssertEqual(model.setupNudgeText, .allowAccess)

        setup = TasksModel.SetupStatus(approved: true, selectionCount: 0)
        model.refreshSetupStatus()
        XCTAssertTrue(model.showSetupNudge)
        XCTAssertEqual(model.setupNudgeText, .chooseApps)

        model.dismissSetupNudge()
        XCTAssertFalse(model.showSetupNudge)
        model.visitBegan()
        XCTAssertTrue(model.showSetupNudge)

        setup = TasksModel.SetupStatus(approved: true, selectionCount: 2)
        model.visitBegan()
        XCTAssertFalse(model.showSetupNudge)
        XCTAssertFalse(model.setupIncomplete)

        model.openBlockerTab()
        XCTAssertEqual(shell.blocker, 1)
    }

    func testARestoreOrClearDataShowsAtOnceAndNothingIsWrittenBack() throws {
        try seed([task("a", date: today)])
        let model = makeModel()
        var changes: [PersistedStore.Change] = []
        let observation = store.observe { changes.append($0) }
        defer { observation.cancel() }

        try store.setText("true", forKey: "tl_strict", origin: .web)
        let restored = [task("r1", "Restored", date: today, locking: true), task("r2", date: "2026-12-08")]
        try store.setText(StoredJSON.encode(restored), forKey: "tl_tasks", origin: .web)

        XCTAssertEqual(model.tasks, restored, "shown at once, without a relaunch")
        XCTAssertTrue(model.strictEnabled)
        XCTAssertTrue(model.strict.isActive)
        XCTAssertEqual(model.tasks(in: .openLocking).map(\.id), ["r1"])
        XCTAssertEqual(changes.filter { $0.origin == .native }, [], "the model wrote nothing back")

        _ = store.reset(origin: .web)
        XCTAssertTrue(model.tasks.isEmpty)
        XCTAssertFalse(model.strictEnabled)
        XCTAssertFalse(model.strict.isActive)
        XCTAssertTrue(model.showsEmptyState)
        XCTAssertEqual(changes.filter { $0.origin == .native }.count, 0)
        XCTAssertEqual(try store.text(forKey: "tl_tasks"), nil)
    }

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
        let text = "[{\"id\":\"a\",\"title\":\"Task a\",\"completed\":false,\"date\":\"2026-12-06\",\"priority\":\"high\",\"isLocking\":false,\"note\":1}, {\"id\":\"x\"}]"
        try store.setText(text, forKey: "tl_tasks", origin: .web)
        let model = makeModel()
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

        try store.setText("{\"oops\":1}", forKey: "tl_tasks", origin: .web)
        XCTAssertNil(store.list(ToDo.self, for: .tasks))
        XCTAssertTrue(model.tasks.isEmpty)
    }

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

        model.dismissAlert()
        model.startAdding()
        model.setEditorTitle("Again")
        model.submitEditor()
        XCTAssertEqual(model.alert, .listNotReadable)
        XCTAssertEqual(events, ["app_error"])

        XCTAssertEqual(SaveRefusal.message(for: PersistedStore.StoreError.valueNotReadable(.focus)), .couldNotSave)
        XCTAssertEqual(SaveRefusal.message(for: URLError(.badURL)), .couldNotSave)

        model.openSettings()
        XCTAssertEqual(opened, 1)
    }

    func testALiftedRowTakesThePlaceOfARowOfItsOwnGroupOnly() throws {
        try seed([
            task("lockA", date: today, locking: true), task("lockB", date: today, locking: true), task("lockC", date: today, locking: true),
            task("other", date: today), task("done", date: today, done: true),
        ])
        let model = makeModel()

        XCTAssertTrue(model.place("lockA", onto: "lockC"))
        XCTAssertEqual(try storedTasks().map(\.id), ["lockB", "lockC", "lockA", "other", "done"])
        XCTAssertTrue(model.place("lockA", onto: "lockB"))
        XCTAssertEqual(try storedTasks().map(\.id), ["lockA", "lockB", "lockC", "other", "done"])
        XCTAssertEqual(haptics.ticks, 2)

        for (id, target) in [("lockA", "other"), ("other", "lockA"), ("lockA", "done"), ("done", "lockA"), ("lockA", "lockA"), ("gone", "lockA")] {
            XCTAssertFalse(model.place(id, onto: target), "\(id) onto \(target)")
        }
        XCTAssertEqual(try storedTasks().map(\.id), ["lockA", "lockB", "lockC", "other", "done"])
        XCTAssertEqual(haptics.ticks, 2)
        XCTAssertEqual(try storedTasks().map { model.canPlace($0) }, [true, true, true, false, false])
    }

    func testAReorderMovesWithinTheRowsOwnGroupAndTicksOnce() throws {
        try seed([
            task("lockA", date: today, locking: true), task("lockB", date: today, locking: true),
            task("otherC", date: today), task("otherD", date: today),
            task("done", date: today, done: true),
        ])
        let model = makeModel()

        model.reorder(in: .openOther, from: 0, to: 1)
        XCTAssertEqual(try storedTasks().map(\.id), ["lockA", "lockB", "otherD", "otherC", "done"])
        XCTAssertEqual(haptics.ticks, 1)

        model.reorder(in: .openLocking, from: 1, to: 0)
        XCTAssertEqual(try storedTasks().map(\.id), ["lockB", "lockA", "otherD", "otherC", "done"])
        XCTAssertEqual(haptics.ticks, 2)

        model.reorder(in: .openLocking, from: 0, to: 0)
        model.reorder(in: .openLocking, from: 0, to: 5)
        model.reorder(in: .openLocking, from: -1, to: 0)
        XCTAssertEqual(try storedTasks().map(\.id), ["lockB", "lockA", "otherD", "otherC", "done"])
        XCTAssertEqual(haptics.ticks, 2)
        XCTAssertEqual(events, [], "a reorder sends nothing")

        model.move(model.tasks[2], up: false)
        XCTAssertEqual(try storedTasks().map(\.id), ["lockB", "lockA", "otherC", "otherD", "done"])
        model.move(model.tasks[3], up: true)
        XCTAssertEqual(try storedTasks().map(\.id), ["lockB", "lockA", "otherD", "otherC", "done"])
        model.move(model.tasks[1], up: true)
        XCTAssertEqual(try storedTasks().map(\.id), ["lockA", "lockB", "otherD", "otherC", "done"])
        XCTAssertEqual(haptics.ticks, 5)
        model.move(model.tasks[0], up: true)
        XCTAssertEqual(haptics.ticks, 5)
    }

    func testTheCelebrationFollowsTheLastLockingItem() throws {
        try seed([task("a", date: today, locking: true)])
        let model = makeModel()
        XCTAssertFalse(model.celebrating)
        XCTAssertEqual(haptics.successes, 0)

        model.toggle(model.tasks[0])
        XCTAssertTrue(model.celebrating)
        XCTAssertEqual(haptics.successes, 1)

        model.toggle(model.tasks[0])
        XCTAssertFalse(model.celebrating)
        XCTAssertEqual(haptics.successes, 1)

        try seed([task("done", date: today, done: true)])
        XCTAssertFalse(model.celebrating)

        try seed([task("done", date: today, locking: true, done: true)])
        XCTAssertFalse(makeModel().celebrating)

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

@MainActor
private final class FakeItemsPaywall: ItemsPaywall {
    struct Request: Equatable {
        let source: TasksPaywallThrottle.Source
        let trigger: TasksPaywallThrottle.Trigger
        let withoutLockingLabel: String?
    }

    var requests: [Request] = []
    var itemTypes: [String] = []
    private var completions: [@MainActor (TasksModel.PaywallOutcome?) -> Void] = []

    func presentLimitPaywall(source: TasksPaywallThrottle.Source, trigger: TasksPaywallThrottle.Trigger, throttled: Int, withoutLockingLabel: String?, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void) {
        requests.append(Request(source: source, trigger: trigger, withoutLockingLabel: withoutLockingLabel))
        completions.append(completion)
    }

    func presentStatsPaywall(itemType: String, throttled: Int, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void) {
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

    private func seed(_ dailies: [Daily]) throws {
        try store.setText(StoredJSON.encode(dailies), forKey: StoredKey.dailies.rawKey, origin: .web)
    }

    private func daily(_ id: String, days: [Int] = [0, 1, 2, 3, 4, 5, 6], locking: Bool = false, done: [String] = [], barcode: String? = nil, time: String? = nil) -> Daily {
        Daily(id: id, title: "Daily \(id)", emoji: "📚", targetDays: days, time: time, isLocking: locking, barcode: barcode, completedDates: done)
    }

    func testAToDoAndADailyDeletedInEitherOrderBothKeepTheirUndo() throws {
        for todoFirst in [true, false] {
            try seed([daily("a")])
            try store.setText(StoredJSON.encode([ToDo(id: "t", title: "Write", completed: false, date: today, priority: .medium, isLocking: false)]), forKey: StoredKey.tasks.rawKey, origin: .web)
            let clock = self.clock!
            let model = dailies()
            let tasks = TasksModel(store: store, telemetry: telemetry, now: { clock.now })
            let deletes: [() -> Void] = [{ tasks.requestDelete(tasks.tasks[0]) }, { model.requestDelete(model.dailies[0]) }]
            let order: [() -> Void] = todoFirst ? deletes : deletes.reversed()
            order.forEach { $0() }
            XCTAssertEqual(tasks.pendingUndo?.id, "t", "to-do first: \(todoFirst)")
            XCTAssertEqual(model.pendingUndo?.id, "a", "to-do first: \(todoFirst)")
            tasks.undoDelete()
            XCTAssertEqual(model.pendingUndo?.id, "a", "undoing one leaves the other's undo")
            model.undoDelete()
            XCTAssertEqual(tasks.tasks.map(\.id), ["t"])
            XCTAssertEqual(model.dailies.map(\.id), ["a"])
        }
    }

    func testARowSpeaksItsTimeDaysStreakAndState() {
        let timed = RowSpoken.daily(daily("a", locking: true, time: "22:00"), done: false, scheduled: true, streak: 4)
        XCTAssertTrue(timed.contains(ItemsFormat.time("22:00", locale: TasksFormat.appLocale)), timed)
        XCTAssertTrue(timed.contains("4"), timed)
        let everyDay = RowSpoken.daily(daily("b"), done: false, scheduled: true, streak: 0)
        XCTAssertFalse(everyDay.isEmpty)
        let locking = RowSpoken.daily(daily("b", locking: true), done: false, scheduled: true, streak: 0)
        XCTAssertTrue(locking.hasSuffix(everyDay) && locking != everyDay, locking)
        XCTAssertEqual(RowSpoken.daily(daily("b", locking: true), done: true, scheduled: true, streak: 0), everyDay)
        let notDue = RowSpoken.daily(daily("c", days: [3]), done: false, scheduled: false, streak: 0)
        XCTAssertTrue(notDue.hasSuffix(StatsFormat.weekdayNames()[3]) && notDue != StatsFormat.weekdayNames()[3], notDue)
    }

    func testTheWeeklyCardSpeaksItsFigures() {
        let weekly = StatsRules.weekly(tasks: [], dailies: [daily("a", done: [today])], habits: [], today: today)
        let spoken = StatsWeeklyCard.spoken(weekly, insight: nil)
        XCTAssertTrue(spoken.contains("\(weekly.activeDays)/7"), spoken)
        XCTAssertTrue(spoken.contains(weekly.days.map { String($0.total) }.joined(separator: ", ")), spoken)
    }

    func testTheLockIsSpokenOncePerChange() {
        XCTAssertNil(LockSpoken.words(from: .locked, to: .locked, left: 1))
        XCTAssertNil(LockSpoken.words(from: .none, to: .open, left: 0))
        XCTAssertNil(LockSpoken.words(from: .paused, to: .open, left: 0))
        XCTAssertNil(LockSpoken.words(from: .open, to: .none, left: 0))
        let locked = LockSpoken.words(from: .open, to: .locked, left: 3)
        XCTAssertEqual(locked?.contains("3"), true)
        XCTAssertEqual(LockSpoken.words(from: .paused, to: .locked, left: 3), locked)
        XCTAssertNotNil(LockSpoken.words(from: .locked, to: .open, left: 0))
        XCTAssertNotNil(LockSpoken.words(from: .locked, to: .paused, left: 3))
    }

    func testOnlyACountdownThatRanOutIsSpoken() {
        XCTAssertTrue(LockSpoken.countdownEnded(from: 1, to: 0))
        XCTAssertFalse(LockSpoken.countdownEnded(from: 600, to: 0), "cancelled, or ended while the app was away")
        XCTAssertFalse(LockSpoken.countdownEnded(from: 0, to: 0))
        XCTAssertFalse(LockSpoken.countdownEnded(from: 2, to: 1))
    }

    func testUndoStaysLongerForVoiceOverAndSwitchControl() {
        XCTAssertEqual(UndoTime.seconds(assisted: false), 5)
        XCTAssertGreaterThanOrEqual(UndoTime.seconds(assisted: true), 20)
    }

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
        model.check(model.dailies[0])
        XCTAssertFalse(model.isDone(model.dailies[0]))
        XCTAssertEqual(scanner.purposes.count, 2)
    }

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
        model.check(model.dailies[0])
        scanner.read("012345678901")
        XCTAssertFalse(model.isDone(model.dailies[0]))
        XCTAssertEqual(events, [])
    }

    func testRegisteringStoresTheCodeAsTheRuleWritesIt() throws {
        let model = dailies()
        model.startAdding()
        model.setTitle("Floss")
        model.registerBarcode()
        scanner.read(" 0012345678905 ")
        XCTAssertEqual(model.editor?.barcode, "012345678905")
        model.removeBarcode()
        model.registerBarcode()
        scanner.read(" 4006381333931 ")
        XCTAssertEqual(model.editor?.barcode, "4006381333931")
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

        model.startAdding()
        model.setTitle("Third")
        model.toggleLocking()
        model.submitEditor()
        XCTAssertEqual(paywall.requests.count, 1)
        XCTAssertEqual(model.editor?.limitNotice, true)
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
        model.requestDelete(model.dailies[0])
        XCTAssertEqual(model.dailies.map(\.id), ["a"])
    }

    func testStrictModeRefusesPuttingOffADueLockingDaily() throws {
        let date = clock.now
        let weekday = TasksFormat.weekday(date), minutes = TasksFormat.minutesOfDay(date)
        func at(_ offset: Int) -> String { String(format: "%02d:%02d", (minutes + offset) / 60, (minutes + offset) % 60) }
        let started = Daily(id: "a", title: "Stretch", emoji: "🎯", targetDays: [0, 1, 2, 3, 4, 5, 6], time: at(-30), isLocking: true)
        let later = Daily(id: "b", title: "Read", emoji: "🎯", targetDays: [weekday], time: at(30), isLocking: true)
        try seed([started, later])
        try store.write(true, for: .strict)
        let model = dailies()
        XCTAssertTrue(model.strict.isActive)

        func attempt(_ daily: Daily, _ change: @MainActor (DailiesModel) -> Void) -> DailiesModel.Alert? {
            model.startEditing(daily)
            change(model)
            model.submitEditor()
            defer { model.dismissAlert(); model.cancelEditing() }
            return model.alert
        }
        XCTAssertEqual(attempt(started) { $0.setTime(at(10)) }, .strictBlocksPuttingOff)
        XCTAssertEqual(attempt(started) { $0.toggleDay(weekday) }, .strictBlocksPuttingOff)
        XCTAssertEqual(attempt(later) { $0.setTime(at(60)) }, .strictBlocksPuttingOff)
        XCTAssertEqual(model.dailies, [started, later])

        XCTAssertNil(attempt(started) { $0.setTime(at(-10)) }, "it still locks now")
        XCTAssertNil(attempt(started) { $0.toggleDay((weekday + 1) % 7) }, "another day is no way out of today")
        XCTAssertNil(attempt(started) { $0.setTitle("Stretch well") })
        XCTAssertNil(attempt(later) { $0.setTime(at(20)) }, "earlier is stricter")
        XCTAssertEqual(model.dailies.map(\.title), ["Stretch well", "Read"])

        var finished = started
        finished.completedDates = [today]
        try seed([finished, later])
        XCTAssertFalse(model.strict.isActive)
        XCTAssertNil(attempt(later) { $0.setTime(at(60)) })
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
        XCTAssertEqual(events, ["app_error"])
        XCTAssertEqual(sink.events.first?.props["name"], .string("list_not_fully_readable"))
    }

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
        premium = true
        paywall.finish(with: .converted)
        XCTAssertFalse(stats.showsUpsell)
        stats.previous()
        XCTAssertNotEqual(stats.month, String(today.prefix(7)))
        model.closeStats()
        XCTAssertNil(model.stats)
        XCTAssertEqual(events, [], "the sheet sends nothing of its own")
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

final class TodayListTests: XCTestCase {
    private let today = "2026-12-28"
    private let monday = 1

    private func task(_ id: String, locking: Bool = false, done: Bool = false, on day: String? = nil) -> ToDo {
        ToDo(id: id, title: id, completed: done, date: day ?? today, priority: .medium, isLocking: locking)
    }

    private func daily(_ id: String, days: [Int] = [0, 1, 2, 3, 4, 5, 6], time: String? = nil, locking: Bool = false, done: Bool = false) -> Daily {
        Daily(id: id, title: id, emoji: "x", targetDays: days, time: time, isLocking: locking, completedDates: done ? [today] : [])
    }

    private func list(_ tasks: [ToDo], _ dailies: [Daily], day: String? = nil, at minutes: Int = 720) -> TodayList {
        TodayList.make(
            tasks: tasks, dailies: dailies, day: day ?? today, today: today, weekday: monday,
            lock: TaskRules.lockState(tasks: tasks, dailies: dailies, today: today, weekday: monday, nowMinutes: minutes)
        )
    }

    private func ids(_ list: TodayList, _ kind: TodaySectionKind) -> [String] {
        list.sections.first { $0.kind == kind }?.items.map(\.id) ?? []
    }

    func testTheFirstSectionHoldsExactlyWhatTheTitleCounts() {
        let tasks = [task("notes", locking: true), task("call")]
        let dailies = [daily("bed", locking: true), daily("read", time: "22:00", locking: true)]
        let noon = list(tasks, dailies)
        XCTAssertEqual(ids(noon, .unlocks), ["task-notes", "daily-bed"])
        XCTAssertEqual(ids(noon, .others), ["task-call", "daily-read"], "a daily that locks later does not lock yet")
        XCTAssertEqual(ids(noon, .unlocks).count, TaskRules.lockState(tasks: tasks, dailies: dailies, today: today, weekday: monday, nowMinutes: 720).lockingLeft)
        XCTAssertEqual(ids(list(tasks, dailies, at: 22 * 60), .unlocks), ["task-notes", "daily-bed", "daily-read"])
    }

    func testTheFirstCheckTipShowsOnlyUntilSomethingWasCheckedOff() {
        func tip(_ tasks: [ToDo], _ dailies: [Daily] = []) -> String? {
            FirstCheckTip.itemId(list(tasks, dailies), tasks: tasks, dailies: dailies)
        }
        XCTAssertEqual(tip([task("call"), task("notes", locking: true), task("bill", locking: true)]), "task-notes")
        XCTAssertEqual(tip([], [daily("bed", locking: true)]), "daily-bed")
        XCTAssertNil(tip([task("call")]), "Nothing locks, so there is nothing to open")
        XCTAssertNil(tip([task("old", done: true, on: "2026-12-01"), task("notes", locking: true)]), "A to-do was checked off before")
        XCTAssertNil(tip([task("notes", locking: true)], [daily("bed", done: true)]), "A daily was checked off before")
        var scanned = daily("vitamins", locking: true)
        scanned.barcode = "4006381333931"
        XCTAssertNil(tip([], [scanned]), "A swipe opens the scanner there")
        XCTAssertEqual(tip([], [scanned, daily("bed", locking: true)]), "daily-bed")
    }

    func testDoneItemsMoveToTheirSectionAndFillTheLine() {
        let half = list([task("notes", locking: true, done: true), task("bill", done: true)], [daily("bed", locking: true)])
        XCTAssertEqual(ids(half, .done), ["task-notes", "task-bill"])
        XCTAssertEqual(half.unlockFraction, 0.5, accuracy: 0.0001)
        XCTAssertEqual(half.done, 2)
        XCTAssertEqual(half.total, 3)
        XCTAssertEqual(list([task("notes", locking: true, done: true)], [daily("bed", locking: true, done: true)]).unlockFraction, 1, accuracy: 0.0001)
    }

    func testWithNothingLockingTheLineFollowsTheWholeDay() {
        XCTAssertEqual(list([task("a", done: true), task("b")], []).unlockFraction, 0.5, accuracy: 0.0001)
        XCTAssertEqual(list([], []).unlockFraction, 0)
        XCTAssertTrue(list([], []).isEmpty)
    }

    func testAnotherDayShowsItsToDosAndNoDailies() {
        let other = list([task("later", on: "2026-12-29"), task("now")], [daily("bed"), daily("gym", days: [2])], day: "2026-12-29")
        XCTAssertEqual(other.sections.flatMap(\.items).map(\.id), ["task-later"])
    }

    func testADailyOfAnotherWeekdayIsListedButNotCounted() {
        let result = list([], [daily("gym", days: [2]), daily("bed")])
        XCTAssertEqual(ids(result, .notScheduled), ["daily-gym"])
        XCTAssertEqual(result.total, 1)
    }

    func testARowKeepsItsIdentityWhenItIsDoneAndTheEditorSplitsItsCard() {
        let open = TodayLine.lines(list([task("a"), task("b"), task("c")], []), editing: [])
        let done = TodayLine.lines(list([task("a", done: true), task("b"), task("c")], []), editing: [])
        XCTAssertTrue(open.contains { $0.id == "task-a" })
        XCTAssertTrue(done.contains { $0.id == "task-a" })
        XCTAssertEqual(Set(done.map(\.id)).count, done.count)
        let editing = TodayLine.lines(list([task("a"), task("b"), task("c")], []), editing: ["task-b"])
        XCTAssertEqual(editing[1].content, .row(.task(task("a")), scheduled: true, first: true, last: true))
        XCTAssertEqual(editing[2].content, .editor(.task(task("b"))))
        XCTAssertEqual(editing[3].content, .row(.task(task("c")), scheduled: true, first: true, last: true))
    }
}

final class AppListRulesTests: XCTestCase {
    func testNewlyAddedAppsGoToTheEndAndTheRestKeepTheirPlace() {
        XCTAssertEqual(AppListRules.ordered(["c", "a", "b"], added: []), ["a", "b", "c"])
        XCTAssertEqual(AppListRules.ordered(["c", "a", "b"], added: ["b", "a", "gone"]), ["c", "b", "a"])
    }

    func testAppsTakenOffTheListAreRememberedRightAfterTheChosenOnes() {
        XCTAssertEqual(AppListRules.remembered(chosen: ["a"], before: ["a", "b"], older: ["c", "b"]), ["a", "b", "c"])
        XCTAssertEqual(AppListRules.remembered(chosen: Array(0..<40), before: [], older: []).count, AppListRules.memoryLimit)
    }

    func testOnlyAppsThatAreNotOnTheListAreSuggested() {
        XCTAssertEqual(AppListRules.suggestions(remembered: ["a", "b", "c"], chosen: ["b"]), ["a", "c"])
        XCTAssertEqual(AppListRules.suggestions(remembered: Array(0..<20), chosen: []).count, AppListRules.suggestionLimit)
    }

    func testAStripThatIsFullGivesItsLastPlaceToTheRest() {
        XCTAssertEqual(AppListRules.strip(count: 3, room: 6).shown, 3)
        XCTAssertEqual(AppListRules.strip(count: 6, room: 6).more, 0)
        XCTAssertEqual(AppListRules.strip(count: 9, room: 6).shown, 5)
        XCTAssertEqual(AppListRules.strip(count: 9, room: 6).more, 4)
    }

    func testPeeksClothesComeAtSevenThirtyAndAHundredDays() {
        XCTAssertEqual([0, 6, 7, 29, 30, 99, 100, 400].map(LockWear.of(streak:)), [.nothing, .nothing, .scarf, .scarf, .beanie, .beanie, .crown, .crown])
        XCTAssertEqual([0, 6, 7, 30, 99].map { LockWear.daysToNext(streak: $0) }, [7, 1, 23, 70, 1])
        XCTAssertNil(LockWear.daysToNext(streak: 100))
    }
}

final class ShellRulesTests: XCTestCase {
    private struct State {
        var tab = ShellRules.launchTab
        var content: ShellContent { ShellRules.content(tab: tab) }
    }

    func testTheBarIsTodayBlocksAndStatsInThatOrder() {
        XCTAssertEqual(ShellTab.allCases, [.today, .blocks, .stats])
        XCTAssertEqual(ShellTab.allCases.map(\.rawValue), ["today", "blocks", "stats"])
    }

    func testTheAppLaunchesOnToday() {
        XCTAssertEqual(State().content, .todayScreen)
    }

    func testEveryTabShowsItsNativeScreen() {
        for tab in ShellTab.allCases {
            XCTAssertTrue(ShellRules.content(tab: tab).isNative, tab.rawValue)
        }
        XCTAssertEqual(ShellRules.content(tab: .today), .todayScreen)
        XCTAssertEqual(ShellRules.content(tab: .blocks), .blocksScreen)
        XCTAssertEqual(ShellRules.content(tab: .stats), .statsScreen)
    }

    func testTheStoredLandingNamesAreStillRead() {
        XCTAssertEqual(TodaySection(rawValue: "tasks"), .tasks)
        XCTAssertEqual(TodaySection(rawValue: "dailies"), .dailies)
        XCTAssertNil(TodaySection(rawValue: "habits"))
    }
}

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

@MainActor
final class FirstUnlockWatchTests: XCTestCase {
    private let suite = "test.tasklock.first-unlock"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var taskShield = true
    private var visible = false
    private var active = true
    private var opens: Bool? = true
    private var offers = 0
    private var later: [(TimeInterval, @MainActor () -> Void)] = []
    private let now = Date(timeIntervalSince1970: 1_796_644_800)
    private var today: String { TasksFormat.localDay(now) }

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        taskShield = true
        visible = false
        active = true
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
            isActive: { [unowned self] in active },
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

        taskShield = true
        try setTask(done: false)
        try unlock(watch)
        runLater()
        XCTAssertEqual(offers, 1)
    }

    func testAnUnlockInTheBackgroundOffersOnceTheAppIsOnScreen() throws {
        try setTask(done: false)
        let watch = makeWatch()
        watch.start()
        active = false
        try unlock(watch)
        runLater()
        XCTAssertEqual(offers, 0)
        XCTAssertNil(try store.text(forKey: StoredKey.firstUnlockPaywallShown.rawKey))
        watch.step()
        XCTAssertTrue(later.isEmpty, "still in the background")

        active = true
        watch.step()
        runLater()
        XCTAssertEqual(offers, 1)
        XCTAssertEqual(try store.text(forKey: StoredKey.firstUnlockPaywallShown.rawKey), "true")
        watch.step()
        XCTAssertTrue(later.isEmpty)
    }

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

        opens = true
        taskShield = true
        try setTask(done: false)
        XCTAssertEqual(watch.watch, .armed(completedAtArm: 0))
        try unlock(watch)
        runLater()
        XCTAssertEqual(offers, 2)
        XCTAssertEqual(try store.text(forKey: StoredKey.firstUnlockPaywallShown.rawKey), "true")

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

@MainActor
private final class FakeBlockerScreenTime: BlockerScreenTime {
    struct FocusStart: Equatable {
        let id: String
        let endsAt: String
        let tryNow: Bool
    }

    var current: ShieldSync.Status
    var starts = BlockerFocusStart.started
    var picked = 0
    var holds = false
    var switches: [Bool] = []
    var switchKeyWhenAsked: [Bool?] = []
    weak var store: PersistedStore?
    var passes: [Int] = []
    var focusStarts: [FocusStart] = []
    var focusCancels: [String] = []
    var pickerTypes: [BlockerRules.PickerType] = []
    var pickersThatOnlyAdd: [Bool] = []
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

    func answer(_ answer: BlockerAuthAnswer) {
        guard !held.isEmpty else { return }
        held.removeFirst()(answer)
    }

    func chooseApps(type: BlockerRules.PickerType, addsOnly: Bool, completion: @escaping @MainActor (Int) -> Void) {
        pickerTypes.append(type)
        pickersThatOnlyAdd.append(addsOnly)
        completion(picked)
    }

    func setEnabled(_ value: Bool) {
        switches.append(value)
        switchKeyWhenAsked.append(store?.value(Bool.self, for: .screenTimeEnabled))
    }
    func startEmergencyPass(minutes: Int) { passes.append(minutes) }

    func startFocus(id: String, endsAt: String, tryNow: Bool) -> BlockerFocusStart {
        focusStarts.append(FocusStart(id: id, endsAt: endsAt, tryNow: tryNow))
        return starts
    }

    func cancelFocus(id: String) { focusCancels.append(id) }
}

@MainActor
private final class RecordingBlockerHaptics: BlockerHaptics {
    var warnings = 0

    func hapticWarning() { warnings += 1 }
}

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

@MainActor
final class BlockerModelTests: XCTestCase {
    private let suite = "test.tasklock.blocker-model"
    private let identitySuite = "test.tasklock.blocker-model.identity"
    private let appName = ["Task", "Lock"].joined()
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var sink: RecordingTelemetrySink!
    private var telemetry: Telemetry!
    private var clock: ManualClock!
    private var screenTime: FakeBlockerScreenTime!
    private var haptics: RecordingBlockerHaptics!
    private var ids: [String] = []
    private var today: String { TasksFormat.localDay(clock.now) }
    private var weekday: Int { TasksFormat.weekday(clock.now) }

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        UserDefaults(suiteName: identitySuite)?.removePersistentDomain(forName: identitySuite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        sink = RecordingTelemetrySink()
        let transport = FakeCaptureTransport()
        telemetry = Telemetry(store: store, identityDefaults: UserDefaults(suiteName: identitySuite), makeTransport: { transport })
        telemetry.attach(sink)
        _ = telemetry.configure(Telemetry.Config(aptabaseKey: "", isDebug: false, appVersion: "1.1.0", postHogKey: "", context: .nothingKnown))
        telemetry.processLaunched(inForeground: false)
        sink.events = []
        clock = ManualClock()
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

    private func own(_ index: Int) -> [String: TelemetryProp] {
        sink.events[index].props.filter { ["source", "type", "count", "enabled", "action", "blocks", "strict_mode", "code", "duration_min", "reason", "elapsed", "outcome", "seconds", "ends"].contains($0.key) }
    }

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

    func testTheAccessWarningMatchesTheReference() throws {
        let screen = try load().screen
        XCTAssertEqual(screen.auth.count, 7)
        for c in screen.auth {
            XCTAssertEqual(BlockerScreenRules.authProblemKind(last: c.last?.result, authorization: ScreenTimeAuthorization(rawValue: c.authorization)!)?.name, c.expect, c.name)
        }
    }

    func testTheModelShowsTheStoreFollowsItAndReadsTheClock() throws {
        try seedLocking()
        let model = makeModel()

        XCTAssertEqual(model.lockingItems.map(\.id), ["t-t-call", "t-t-done", "d-d-morning", "d-d-evening", "d-d-done"])
        XCTAssertEqual(model.lockingItems.map(\.done), [false, true, false, false, true])
        XCTAssertEqual(model.lockingItems.map(\.time), [nil, nil, nil, "21:00", nil])
        XCTAssertEqual(model.progress, BlockerScreenRules.Progress(done: 2, total: 5, percent: 40))
        XCTAssertEqual(model.todaysTasks.count, 3)
        XCTAssertEqual(model.lockingLeft, 2)
        XCTAssertFalse(model.allLockingDone)
        XCTAssertEqual(model.headerLine, .finishItem)
        XCTAssertEqual(model.nextGate?.time, "21:00")
        XCTAssertEqual(model.nextGate?.title, "Evening")
        XCTAssertTrue(model.enabled)
        XCTAssertFalse(model.strictEnabled)
        XCTAssertFalse(model.strict.isActive)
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

        clock.advance(minutes: 9 * 60)
        model.checkTheTime()
        XCTAssertEqual(model.lockingLeft, 3)
        XCTAssertEqual(model.lockingItems.last?.done, true)

        try store.setText("true", forKey: StoredKey.strict.rawValue, origin: .web)
        XCTAssertTrue(model.strictEnabled)
        XCTAssertTrue(model.strict.isActive)
        XCTAssertFalse(model.strict.canToggleBlocker)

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
        try seed([], dailies: [daily("d-evening", "Evening", targetDays: [weekday], time: "21:00", done: [today])])
        XCTAssertEqual(model.headerLine, .appsOpen)
        try seed([], dailies: [])
        XCTAssertEqual(model.lockingItems, [])
        XCTAssertEqual(model.progress.percent, 100)
        XCTAssertEqual(model.headerLine, .noLockingItems)
    }

    func testTheSwitchWritesItsKeyReportsTheToggleAndLiftsTheShieldsWhenTurnedOff() throws {
        try seedLocking()
        let model = makeModel()
        model.toggleLockSwitch()
        XCTAssertEqual(try text(.screenTimeEnabled), "false")
        XCTAssertEqual(events, ["blocking_disabled"])
        XCTAssertEqual(own(0), ["source": .string("toggle")])
        XCTAssertEqual(screenTime.switches, [false])
        XCTAssertFalse(model.enabled)

        model.toggleLockSwitch()
        XCTAssertEqual(try text(.screenTimeEnabled), "true")
        XCTAssertEqual(events, ["blocking_disabled", "blocking_enabled"])
        XCTAssertEqual(own(1), ["source": .string("toggle")])
        XCTAssertEqual(screenTime.switches, [false])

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

        model.toggleLockSwitch()
        XCTAssertEqual(screenTime.switches, [false])
        XCTAssertEqual(screenTime.switchKeyWhenAsked, [false])
        XCTAssertEqual(events, ["blocking_disabled", "blocking_enabled"])
    }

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

        model.chooseMainApps()
        model.chooseFocusApps()
        XCTAssertEqual(screenTime.pickersThatOnlyAdd, [true, false], "an app can be added to the locked list, not taken off it")
        sink.events.removeLast(2)

        model.toggleStrict()
        XCTAssertEqual(model.alert, .strictIsActive)
        XCTAssertEqual(events, ["strict_mode_changed"])
        XCTAssertEqual(try text(.strict), "true")

        try seed([task("t-done", "Sent", date: today, locking: true, done: true)], dailies: [daily("d-done", "Read", targetDays: [weekday], done: [today])])
        XCTAssertTrue(model.allLockingDone)
        XCTAssertFalse(model.strict.isActive)
        model.chooseMainApps()
        XCTAssertEqual(screenTime.pickersThatOnlyAdd.last, false)
        sink.events.removeLast()
        model.toggleStrict()
        XCTAssertEqual(try text(.strict), "false")
        XCTAssertEqual(events, ["strict_mode_changed", "strict_mode_changed"])
        XCTAssertEqual(own(1), ["enabled": .bool(false)])
    }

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

        clock.advance(minutes: 14.5)
        model.checkTheTime()
        XCTAssertEqual(model.emergencySecondsLeft, 30)
        clock.advance(minutes: 0.5)
        model.checkTheTime()
        XCTAssertFalse(model.emergencyActive)
        XCTAssertEqual(model.emergencySecondsLeft, 0)
        XCTAssertTrue(model.emergencyUsedToday)

        model.askForEmergencyPass()
        model.confirmEmergencyPass()
        XCTAssertEqual(events, ["emergency_pass_used"])
        XCTAssertEqual(haptics.warnings, 2)
        XCTAssertEqual(screenTime.passes, [BlockerModel.emergencyPassMinutes])
    }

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
        model.requestAccess()
        XCTAssertTrue(model.busy)

        screenTime.answer(.init(approved: false, errorCode: "canceled", statusAfter: .denied))
        XCTAssertFalse(model.busy)
        XCTAssertEqual(events, ["screen_time_auth_requested", "screen_time_auth_denied"])
        XCTAssertEqual(own(1), ["source": .string("blocker"), "code": .string("canceled")])
        XCTAssertEqual(model.authProblem, .result)
        XCTAssertEqual(model.authProblemText, model.lastAuth?.message ?? "")
        XCTAssertTrue(model.authProblemText.contains(appName))

        model.requestAccess()
        XCTAssertTrue(model.busy)
        screenTime.answer(.init(approved: false, errorCode: "noPasscode", statusAfter: .notDetermined))
        XCTAssertEqual(events, ["screen_time_auth_requested", "screen_time_auth_denied", "screen_time_auth_requested", "screen_time_auth_failed"])
        XCTAssertEqual(own(3), ["source": .string("blocker"), "code": .string("noPasscode")])
        XCTAssertTrue(model.authProblemText.contains("passcode"))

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

        screenTime.picked = 3
        model.chooseMainApps()
        XCTAssertEqual(screenTime.pickerTypes, [.tasks])
        XCTAssertFalse(model.busy)
        XCTAssertEqual(events, ["screen_time_apps_selected", "blocking_enabled"])
        XCTAssertEqual(own(0), ["source": .string("blocker"), "type": .string("tasks"), "count": .number(3)])
        XCTAssertEqual(own(1), ["source": .string("auto")])
        XCTAssertEqual(try text(.screenTimeEnabled), "true")
        XCTAssertTrue(model.enabled)

        screenTime.current.selectionCount = 3
        model.refreshStatus()
        model.chooseScheduledApps()
        XCTAssertEqual(events, ["screen_time_apps_selected", "blocking_enabled", "screen_time_apps_selected"])
        XCTAssertEqual(own(2), ["source": .string("scheduled"), "type": .string("tasks"), "count": .number(3)])
        XCTAssertEqual(screenTime.pickerTypes, [.tasks, .tasks])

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

    func testAFocusStartSendsItsEventAndARefusedStartEndsAtOnceThenACancelReportsItsEnd() throws {
        screenTime.current = .init(authorization: .approved, selectionCount: 3, tasksBlocking: false, scheduleBlocking: false, focusBlocking: false)
        let model = makeModel()
        XCTAssertFalse(model.focusActive)

        ids = ["f1"]
        screenTime.starts = .needsApps
        model.startFocus(minutes: 25)
        XCTAssertEqual(screenTime.focusStarts, [.init(id: "f1", endsAt: BlockerRules.isoString(clock.now.addingTimeInterval(25 * 60)), tryNow: false)])
        XCTAssertEqual(events, ["focus_started", "focus_ended"])
        XCTAssertEqual(own(0), ["duration_min": .string("25")])
        XCTAssertEqual(own(1), ["reason": .string("start_failed"), "duration_min": .string("25"), "elapsed": .string("<10s")])
        XCTAssertTrue(model.startFailed)
        XCTAssertFalse(model.focusActive)
        XCTAssertEqual(store.value(FocusSession.self, for: .focus)?.completed, true)
        XCTAssertEqual(store.value(FocusTelemetryMarker.self, for: .focusTelemetry), FocusTelemetryMarker(id: "f1", ended: true))

        ids = ["full"]
        screenTime.starts = .noRoom
        model.startFocus(minutes: 25)
        XCTAssertEqual(model.startProblem, .noRoom)
        XCTAssertFalse(model.focusActive, "a session that can't end by itself does not start")
        sink.events.removeLast(2)

        ids = ["f2"]
        screenTime.starts = .started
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

        model.cancelFocus()
        XCTAssertEqual(screenTime.focusCancels, [], "a session ends after the wait")
        XCTAssertEqual(model.earlyStopSeconds, 15)
        model.finishEarlyStop(true)
        XCTAssertEqual(screenTime.focusCancels, ["f2"])
        XCTAssertEqual(events, ["focus_started", "focus_ended", "focus_started", "waiting_room_finished", "focus_ended"])
        XCTAssertEqual(own(3), ["outcome": .string("unlocked"), "seconds": .string("15"), "ends": .string("focus")])
        XCTAssertEqual(own(4), ["reason": .string("cancelled"), "duration_min": .string("50"), "elapsed": .string("30s-2m")])
        XCTAssertFalse(model.focusActive)
        XCTAssertEqual(model.focusSecondsLeft, 0)
        XCTAssertEqual(store.value(FocusSession.self, for: .focus)?.completed, true)
        XCTAssertEqual(store.value(FocusTelemetryMarker.self, for: .focusTelemetry), FocusTelemetryMarker(id: "f2", ended: true))
    }

    func testAStartAfterARunoutReportsTheEndedSessionFirstOnce() throws {
        screenTime.current = .init(authorization: .approved, selectionCount: 3, tasksBlocking: false, scheduleBlocking: false, focusBlocking: true)
        ids = ["f1"]
        let model = makeModel()
        model.startFocus(minutes: 25)
        XCTAssertEqual(events, ["focus_started"])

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

        XCTAssertNil(try BlockerRules.reportFocusEndIfDue(in: store, now: clock.now))
    }

    func testScheduledBlocksAreWrittenThroughTheOneWriterAndReportedOnce() throws {
        let model = makeModel()
        XCTAssertTrue(model.activeScheduleIds.isEmpty)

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

        model.toggleSchedule("s1")
        XCTAssertEqual(events, ["scheduled_block_changed", "scheduled_block_changed"])
        XCTAssertEqual(own(1), ["action": .string("disabled"), "blocks": .string("1")])
        XCTAssertEqual(store.list(ScheduledBlock.self, for: .schedules)?.items.first?.enabled, false)
        XCTAssertTrue(model.activeScheduleIds.isEmpty, "switched off: not active")
        model.deleteSchedule("s1")
        XCTAssertEqual(events.last, "scheduled_block_changed")
        XCTAssertEqual(own(2), ["action": .string("deleted"), "blocks": .string("0")])
        XCTAssertEqual(store.list(ScheduledBlock.self, for: .schedules)?.items, [])

        model.deleteSchedule("zzz")
        model.toggleSchedule("zzz")
        XCTAssertEqual(events.count, 3)

        model.openScheduleForm()
        for day in 1...5 { model.toggleScheduleDay(day) }
        XCTAssertFalse(model.scheduleForm?.canSave ?? true)
        model.saveSchedule()
        XCTAssertNotNil(model.scheduleForm)
        XCTAssertEqual(events.count, 3)
        model.closeScheduleForm()

        model.openScheduleForm()
        model.setScheduleStart("23:50")
        model.setScheduleEnd("00:04")
        XCTAssertEqual(model.scheduleForm?.isTooShort, true)
        XCTAssertEqual(model.scheduleForm?.canSave, false)
        model.setScheduleEnd("00:05")
        XCTAssertEqual(model.scheduleForm?.isTooShort, false)
        model.setScheduleEnd("23:50")
        XCTAssertEqual(model.scheduleForm?.isTooShort, false, "the same start and end is a whole day")
        model.closeScheduleForm()

        try store.setText(#"[{"id":"x"}]"#, forKey: StoredKey.schedules.rawValue, origin: .web)
        model.toggleSchedule("x")
        XCTAssertEqual(model.alert, .listNotReadable)
        XCTAssertEqual(events.count, 4, "nothing of the block's; the refusal is one more event")
        XCTAssertEqual(events.last, "app_error")
        XCTAssertEqual(sink.events.last?.props["kind"], .string("store"))
        XCTAssertEqual(try text(.schedules), #"[{"id":"x"}]"#)
    }

    private func seedRunning(_ blocks: [ScheduledBlock], strict: Bool = false, sleep: SleepSettings? = nil) throws {
        try store.write(true, for: .screenTimeEnabled)
        try store.write(strict, for: .strict)
        try store.updateList(ScheduledBlock.self, for: .schedules) { $0 = blocks }
        if let sleep { try store.write(sleep, for: .sleep) }
        sink.events = []
    }

    private func block(_ id: String, _ start: String = "09:00", _ end: String = "17:00") -> ScheduledBlock {
        ScheduledBlock(id: id, label: id, startTime: start, endTime: end, days: [0, 1, 2, 3, 4, 5, 6], enabled: true)
    }

    private var stored: [ScheduledBlock] { store.list(ScheduledBlock.self, for: .schedules)?.items ?? [] }

    func testARunningBlockEndsOnlyAfterAWaitThatGrowsThroughTheDay() throws {
        try seedRunning([block("a"), block("b"), block("evening", "20:00", "21:00")])
        let model = makeModel()
        XCTAssertTrue(model.scheduleRuns)

        model.toggleSchedule("evening")
        XCTAssertNil(model.earlyStop, "a block that is not running changes at once")
        XCTAssertEqual(stored.last?.enabled, false)

        model.toggleSchedule("a")
        XCTAssertEqual(model.earlyStopSeconds, 15)
        XCTAssertEqual(stored.first?.enabled, true)
        model.finishEarlyStop(false)
        XCTAssertNil(model.earlyStop)
        XCTAssertEqual(stored.first?.enabled, true, "leaving the wait changes nothing")
        XCTAssertNil(store.value(EarlyStops.self, for: .earlyStops))

        model.toggleSchedule("a")
        XCTAssertEqual(model.earlyStopSeconds, 15, "a wait that was left does not count")
        model.finishEarlyStop(true)
        XCTAssertEqual(stored.first?.enabled, false)

        model.deleteSchedule("b")
        XCTAssertEqual(model.earlyStopSeconds, 30)
        model.finishEarlyStop(true)
        XCTAssertEqual(stored.map(\.id), ["a", "evening"])
        XCTAssertEqual(store.value(EarlyStops.self, for: .earlyStops), EarlyStops(date: today, count: 2))
    }

    func testStrictModeHoldsARunningBlockAndLetsItGoOnceItIsOver() throws {
        try seedRunning([block("a")], strict: true)
        let model = makeModel()
        XCTAssertFalse(model.strict.isActive, "no task is open")
        XCTAssertTrue(model.strictHolds)

        let attempts: [@MainActor () -> Void] = [
            { model.toggleSchedule("a") }, { model.deleteSchedule("a") }, { model.askDeleteSchedule("a") }, { model.pauseSchedule("a") },
            { model.toggleLockSwitch() }, { model.toggleStrict() }, { model.chooseScheduledApps() },
        ]
        for (index, attempt) in attempts.enumerated() {
            attempt()
            XCTAssertEqual(model.alert, .strictHoldsTheLock, "attempt \(index)")
            XCTAssertNil(model.earlyStop)
            model.dismissAlert()
        }
        XCTAssertNil(model.snooze.deletionOffer)
        XCTAssertNil(model.snooze.picking)
        XCTAssertEqual(stored, [block("a")])
        XCTAssertTrue(model.enabled)
        XCTAssertTrue(model.strictEnabled)

        clock.advance(minutes: 6 * 60)
        model.checkTheTime()
        XCTAssertFalse(model.strictHolds)
        model.toggleSchedule("a")
        XCTAssertNil(model.alert)
        XCTAssertEqual(stored.first?.enabled, false)
    }

    func testABlockWithoutAGapIsNeverHeldForGood() throws {
        try seedRunning([block("always", "00:00", "23:59")], strict: true)
        let model = makeModel()
        XCTAssertTrue(model.scheduleRuns)
        XCTAssertFalse(model.strictHolds)
        model.toggleSchedule("always")
        XCTAssertNil(model.alert)
        XCTAssertEqual(model.earlyStopSeconds, 15)
        model.finishEarlyStop(true)
        XCTAssertEqual(stored.first?.enabled, false)
    }

    func testAnAllNightLockHoldsUntilWakeUpAndWindDownWaits() throws {
        let night = block("night", "11:00", "13:00")
        try seedRunning([night], sleep: SleepSettings(enabled: true, bedtime: "11:00", wake: "13:00", blockId: "night"))
        let model = makeModel()
        XCTAssertEqual(model.sleep.level, .windDown, "a lock stored before the levels existed")
        XCTAssertFalse(model.nightIsLocked)

        var off = model.sleep
        off.enabled = false
        model.saveSleep(off, label: "Sleep")
        XCTAssertEqual(model.earlyStopSeconds, 15)
        model.finishEarlyStop(false)
        XCTAssertTrue(model.sleep.enabled)

        var all = model.sleep
        all.level = .allNight
        model.saveSleep(all, label: "Sleep")
        XCTAssertNil(model.earlyStop, "tightening needs no wait")
        XCTAssertTrue(model.nightIsLocked)

        var soft = model.sleep
        soft.level = .windDown
        for change in [off, soft] {
            model.saveSleep(change, label: "Sleep")
            XCTAssertEqual(model.alert, .nightIsLocked)
            model.dismissAlert()
        }
        model.toggleSchedule("night")
        XCTAssertEqual(model.alert, .nightIsLocked)
        model.dismissAlert()
        model.toggleLockSwitch()
        XCTAssertEqual(model.alert, .nightIsLocked)
        model.dismissAlert()
        XCTAssertEqual(stored, [night])

        model.confirmEmergencyPass()
        XCTAssertEqual(screenTime.passes, [ItemRules.emergencyPassMinutes], "the pass is always a way out")

        clock.advance(minutes: 90)
        model.checkTheTime()
        XCTAssertFalse(model.nightIsLocked)
        model.saveSleep(off, label: "Sleep")
        XCTAssertFalse(model.sleep.enabled)
        XCTAssertEqual(stored, [])
    }

    func testPausingARunningBlockWaitsAfterThePickerCloses() throws {
        try seedRunning([block("a")])
        let model = makeModel()
        model.pauseSchedule("a")
        XCTAssertEqual(model.snooze.picking, "a")
        model.snooze.confirm()
        XCTAssertNil(model.snooze.picking)
        XCTAssertNil(model.snooze.confirmed)
        XCTAssertNil(model.earlyStop)
        model.snooze.pickerClosed()
        XCTAssertEqual(model.earlyStopSeconds, 15)
        model.finishEarlyStop(true)
        XCTAssertNotNil(stored.first?.snoozedUntil)
    }

    func testTheWaitsAndTheSleepLevelAreReadLeniently() throws {
        XCTAssertEqual((0...6).map(EarlyStopRules.wait), [15, 30, 60, 120, 300, 300, 300])
        XCTAssertEqual(EarlyStopRules.stops(EarlyStops(date: "2026-12-29", count: 4), on: "2026-12-30"), 0)
        XCTAssertEqual(StoredJSON.decode(SleepSettings.self, #"{"enabled":true,"bedtime":"23:00","wake":"07:00","level":"later"}"#)?.level, .windDown)
        let all = SleepSettings(enabled: true, level: .allNight)
        XCTAssertEqual(try StoredJSON.decode(SleepSettings.self, StoredJSON.encode(all)), all)
    }
}

@MainActor
final class BarcodeScannerModelTests: XCTestCase {
    private var warnings = 0
    private var answers: [String?] = []

    override func setUp() {
        super.setUp()
        warnings = 0
        answers = []
    }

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
        model.read("0012345678906")
        XCTAssertTrue(model.mismatch)
        XCTAssertEqual(warnings, 1)
        try await Task.sleep(for: .seconds(0.3))
        XCTAssertFalse(model.mismatch)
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
        model.submitTypedCode()
        XCTAssertTrue(model.mismatch)
        XCTAssertEqual(answers, [])
        model.setTypedCode(" 0012345678905 ")
        model.submitTypedCode()
        XCTAssertEqual(answers, ["012345678905"])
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
        model.cameraAvailableAgain()
        XCTAssertFalse(model.manual)
        model.cameraBecameUnavailable()
        XCTAssertTrue(model.cameraUnavailable)
        model.cameraAvailableAgain()
        XCTAssertFalse(model.cameraUnavailable)
    }

    func testASecondUnavailableReportKeepsTheRowTheFailureRaised() {
        let model = model(.verify(title: "Brush", expected: "012345678905"))
        model.cameraBecameUnavailable()
        model.cameraBecameUnavailable()
        XCTAssertTrue(model.manual)
        model.cameraAvailableAgain()
        XCTAssertFalse(model.cameraUnavailable)
        XCTAssertFalse(model.manual)
        XCTAssertTrue(model.showsManualToggle)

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
