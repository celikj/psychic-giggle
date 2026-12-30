import Foundation
import XCTest
import TaskLockKit

@MainActor
final class TrialReminderSchedulerTests: XCTestCase {
    private let suite = "test.tasklock.trial-reminder.scheduler"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var clock: ManualClock!
    private var transport: FakeCaptureTransport!
    private var sink: RecordingTelemetrySink!
    private var telemetry: Telemetry!
    private var center: FakeReminderCenter!
    private var scheduler: TrialReminderScheduler!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        clock = ManualClock()
        transport = FakeCaptureTransport()
        sink = RecordingTelemetrySink()
        let clock = self.clock!
        let transport = self.transport!
        telemetry = Telemetry(store: store, makeTransport: { transport }, now: { clock.now })
        telemetry.attach(sink)
        XCTAssertTrue(telemetry.configure(Telemetry.Config(
            aptabaseKey: "A-0000000000", isDebug: false, appVersion: "1.1.0", postHogKey: "",
            context: TelemetryContext(build: "42", iosMajor: "26", distribution: .appStore)
        )))
        telemetry.processLaunched(inForeground: true)
        sink.events = []
        center = FakeReminderCenter()
        let clockForContent = self.clock!
        scheduler = TrialReminderScheduler(store: store, center: center, telemetry: telemetry, now: { clockForContent.now }) { _, timeline in
            TrialReminderContent.make(timeline: timeline, premiumName: "App Premium", product: nil)
        }
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private var trial: TrialReminder.Subscription {
        let start = clock.now.timeIntervalSince1970 * 1000
        return TrialReminder.Subscription(
            active: true, trial: true, willRenew: true,
            startedAt: start, endsAt: start + TrialTimeline.dayMs * 7,
            ownership: .purchased, productIdentifier: "tasklock_premium_annual"
        )
    }

    private var record: TrialReminder.Record? {
        TrialReminder.Record.parse((try? store.text(forKey: StoredKey.trialReminder.rawKey)) ?? nil)
    }

    func testScheduleAddsTheRequestAndWritesTheRecord() async throws {
        center.status = .granted
        let decision = await scheduler.reconcile(subscription: trial)
        guard case .schedule(let wanted) = decision else { return XCTFail("expected schedule, got \(decision)") }
        XCTAssertEqual(record, wanted)
        XCTAssertEqual(try store.text(forKey: StoredKey.trialReminder.rawKey), wanted.encoded)
        XCTAssertEqual(center.scheduledAt[TrialReminder.id], wanted.remindAt)
        XCTAssertEqual(center.schedules, 1)
        XCTAssertEqual(center.cancels, 0)
        XCTAssertEqual(scheduler.outcome, .scheduled(wanted))
        XCTAssertEqual(scheduler.permission, .granted)
        let content = try XCTUnwrap(center.pending[TrialReminder.id])
        XCTAssertEqual(content.title, "Your free trial ends on " + PaywallDates.date(try XCTUnwrap(trial.endsAt)))
        XCTAssertTrue(content.body.hasPrefix("Unless you've cancelled, App Premium renews on"), content.body)
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testTheNextDecisionKeepsAReminderThatIsAlreadyTheWantedOne() async throws {
        center.status = .granted
        _ = await scheduler.reconcile(subscription: trial)
        let decision = await scheduler.reconcile(subscription: trial)
        XCTAssertEqual(decision, .keep(try XCTUnwrap(record)))
        XCTAssertEqual(center.schedules, 1)
        XCTAssertEqual(center.cancels, 0)
    }

    func testARecordedReminderThatIosNoLongerHoldsIsAddedAgain() async throws {
        center.status = .granted
        _ = await scheduler.reconcile(subscription: trial)
        let wanted = try XCTUnwrap(record)
        center.pending = [:]
        let decision = await scheduler.reconcile(subscription: trial)
        XCTAssertEqual(decision, .schedule(wanted))
        XCTAssertNotNil(center.pending[TrialReminder.id])
        XCTAssertEqual(center.schedules, 2)
        XCTAssertEqual(record, wanted)
        XCTAssertEqual(scheduler.outcome, .scheduled(wanted))
    }

    func testALostReminderIsNotPromisedWithoutPermissionOrWhenIosRefusesIt() async throws {
        center.status = .granted
        _ = await scheduler.reconcile(subscription: trial)
        let wanted = try XCTUnwrap(record)
        center.pending = [:]
        center.refuseNext = true
        _ = await scheduler.reconcile(subscription: trial)
        XCTAssertNil(record)
        XCTAssertEqual(scheduler.outcome, .none)
        _ = await scheduler.reconcile(subscription: trial)
        XCTAssertEqual(record, wanted)
        center.pending = [:]
        center.status = .denied
        let denied = await scheduler.reconcile(subscription: trial)
        XCTAssertEqual(denied, .blocked(wanted))
        XCTAssertNil(record)
        XCTAssertEqual(scheduler.outcome, .blocked(wanted))
    }

    func testKeepIgnoresThePermissionBecauseIosThenSimplyDoesNotShowIt() async {
        center.status = .granted
        _ = await scheduler.reconcile(subscription: trial)
        center.status = .denied
        let decision = await scheduler.reconcile(subscription: trial)
        if case .keep = decision {} else { return XCTFail("expected keep, got \(decision)") }
        XCTAssertEqual(center.schedules, 1)
        XCTAssertEqual(center.cancels, 0)
        XCTAssertNotNil(record)
    }

    func testCancelRemovesTheRequestEvenWithNoRecord() async throws {
        center.status = .granted
        center.pending[TrialReminder.id] = TrialReminderContent(title: "old", body: "old")
        let decision = await scheduler.reconcile(subscription: nil)
        XCTAssertEqual(decision, .cancel)
        XCTAssertEqual(center.cancels, 1)
        XCTAssertNil(center.pending[TrialReminder.id])
        XCTAssertNil(try store.text(forKey: StoredKey.trialReminder.rawKey))
        XCTAssertEqual(scheduler.outcome, .none)
    }

    func testCancelRemovesTheRecordWhenTheSubscriptionWillNotRenew() async throws {
        center.status = .granted
        _ = await scheduler.reconcile(subscription: trial)
        XCTAssertNotNil(record)
        var cancelled = trial
        cancelled.willRenew = false
        let decision = await scheduler.reconcile(subscription: cancelled)
        XCTAssertEqual(decision, .cancel)
        XCTAssertNil(center.pending[TrialReminder.id])
        XCTAssertNil(try store.text(forKey: StoredKey.trialReminder.rawKey))
        XCTAssertEqual(center.cancels, 1)
    }

    func testCancelWhenTheTrialIsOverOrItsReminderAlreadyPassed() async {
        center.status = .granted
        clock.advance(days: 7.5)
        var later = trial
        later.startedAt = clock.now.timeIntervalSince1970 * 1000 - TrialTimeline.dayMs * 7.5
        later.endsAt = clock.now.timeIntervalSince1970 * 1000 + 1000
        let decision = await scheduler.reconcile(subscription: later)
        XCTAssertEqual(decision, .cancel)
        clock.advance(days: -1)
        let daySix = await scheduler.reconcile(subscription: TrialReminder.Subscription(
            active: true, trial: true, willRenew: true,
            startedAt: clock.now.timeIntervalSince1970 * 1000 - TrialTimeline.dayMs * 6,
            endsAt: clock.now.timeIntervalSince1970 * 1000 + TrialTimeline.dayMs,
            ownership: .purchased
        ))
        XCTAssertEqual(daySix, .cancel)
        XCTAssertEqual(center.schedules, 0)
    }

    func testBlockedWhenThePermissionIsNotGranted() async throws {
        for status in [TrialReminder.Permission.prompt, .denied] {
            center.status = status
            center.pending[TrialReminder.id] = TrialReminderContent(title: "stale", body: "stale")
            try store.setText(TrialReminder.Record(trialEndsAt: 1, remindAt: 2).encoded, forKey: StoredKey.trialReminder.rawKey, origin: .native)
            let decision = await scheduler.reconcile(subscription: trial)
            guard case .blocked(let wanted) = decision else { return XCTFail("expected blocked, got \(decision)") }
            XCTAssertEqual(center.schedules, 0)
            XCTAssertNil(center.pending[TrialReminder.id])
            XCTAssertNil(try store.text(forKey: StoredKey.trialReminder.rawKey))
            XCTAssertEqual(scheduler.outcome, .blocked(wanted))
        }
    }

    func testOnlyASubscriptionThisAppleIDBoughtGetsAReminder() async {
        center.status = .granted
        for ownership in [TrialReminder.Subscription.Ownership.familyShared, .unknown] {
            var shared = trial
            shared.ownership = ownership
            let decision = await scheduler.reconcile(subscription: shared)
            XCTAssertEqual(decision, .cancel)
        }
        var noDates = trial
        noDates.endsAt = nil
        let decision = await scheduler.reconcile(subscription: noDates)
        XCTAssertEqual(decision, .cancel)
        XCTAssertEqual(center.schedules, 0)
    }

    func testARequestTheCenterRefusedIsNotRecorded() async throws {
        center.status = .granted
        center.refuseNext = true
        _ = await scheduler.reconcile(subscription: trial)
        XCTAssertEqual(center.schedules, 0)
        XCTAssertNil(try store.text(forKey: StoredKey.trialReminder.rawKey))
        XCTAssertEqual(scheduler.outcome, .none)
        _ = await scheduler.reconcile(subscription: trial)
        XCTAssertEqual(center.schedules, 1)
        XCTAssertNotNil(record)
    }

    func testTheReminderFollowsTheSystemPermissionAndNotTheRemindersSwitch() async throws {
        center.status = .granted
        try store.setText("false", forKey: StoredKey.notificationsEnabled.rawKey, origin: .web)
        _ = await scheduler.reconcile(subscription: trial)
        XCTAssertEqual(center.schedules, 1)
        XCTAssertEqual(try store.text(forKey: StoredKey.notificationsEnabled.rawKey), "false")
        XCTAssertNotNil(record)
    }

    func testACallThatArrivesDuringADecisionMakesItRunAgainWithTheNewestState() async throws {
        center.status = .granted
        center.holdNextStatus = true
        let first = Task { await self.scheduler.reconcile(subscription: self.trial) }
        while center.gate == nil { await Task.yield() }
        let during = await scheduler.reconcile(subscription: nil)
        XCTAssertEqual(during, .cancel, "A caller during a decision gets the last one's answer")
        XCTAssertEqual(center.schedules, 0)
        center.release()
        let final = await first.value
        XCTAssertEqual(final, .cancel, "The newest state had the last word")
        XCTAssertEqual(center.schedules, 1)
        XCTAssertEqual(center.cancels, 1)
        XCTAssertNil(center.pending[TrialReminder.id])
        XCTAssertNil(try store.text(forKey: StoredKey.trialReminder.rawKey))
    }

    func testTheAskShowsTheDialogOnceAndTracksTheAnswer() async {
        center.status = .prompt
        center.answer = .granted
        XCTAssertEqual(scheduler.permission, .prompt)
        let result = await scheduler.askPermission()
        XCTAssertEqual(result, .granted)
        XCTAssertEqual(center.authorizationRequests, 1)
        XCTAssertEqual(scheduler.permission, .granted)
        XCTAssertEqual(sink.events.map(\.event), ["notification_permission_result"])
        let props = sink.events[0].props
        XCTAssertEqual(props["result"], .string("granted"))
        XCTAssertEqual(props["prior"], .string("prompt"))
        XCTAssertEqual(props["source"], .string("trial_reminder"))
        _ = await scheduler.askPermission()
        XCTAssertEqual(center.authorizationRequests, 1)
        XCTAssertEqual(sink.events.count, 1)
        center.status = .denied
        _ = await scheduler.askPermission()
        XCTAssertEqual(center.authorizationRequests, 1)
        XCTAssertEqual(sink.events.count, 1)
        XCTAssertEqual(scheduler.permission, .denied)
    }

    func testADeniedAnswerAndAFailedAskAreTracked() async {
        center.status = .prompt
        center.answer = .denied
        let denied = await scheduler.askPermission()
        XCTAssertEqual(denied, .denied)
        center.status = .prompt
        center.answer = nil
        let failed = await scheduler.askPermission()
        XCTAssertEqual(failed, .prompt)
        let tracked = sink.events.map { event in
            ["result", "prior", "source"].map { event.props[$0]?.anyValue as? String ?? "" }
        }
        XCTAssertEqual(tracked, [["denied", "prompt", "trial_reminder"], ["error", "prompt", "trial_reminder"]])
    }

    func testReadingThePermissionAgain() async {
        center.status = .denied
        await scheduler.refreshPermission()
        XCTAssertEqual(scheduler.permission, .denied)
        XCTAssertTrue(sink.events.isEmpty)
    }
}

@MainActor
private final class FakeReminderCenter: ReminderCenter {
    var status: TrialReminder.Permission = .prompt
    var answer: TrialReminder.Permission? = .granted
    var pending: [String: TrialReminderContent] = [:]
    var scheduledAt: [String: Double] = [:]
    var cancels = 0
    var schedules = 0
    var authorizationRequests = 0
    var refuseNext = false
    var holdNextStatus = false
    private(set) var gate: CheckedContinuation<Void, Never>?

    func authorizationStatus() async -> TrialReminder.Permission {
        if holdNextStatus {
            holdNextStatus = false
            await withCheckedContinuation { gate = $0 }
        }
        return status
    }

    func release() {
        gate?.resume()
        gate = nil
    }

    func hasPendingReminder() async -> Bool { pending[TrialReminder.id] != nil }

    func cancelReminder() async {
        cancels += 1
        pending[TrialReminder.id] = nil
    }

    @discardableResult
    func scheduleReminder(_ content: TrialReminderContent, at remindAt: Double) async -> Bool {
        if refuseNext {
            refuseNext = false
            return false
        }
        schedules += 1
        pending[TrialReminder.id] = content
        scheduledAt[TrialReminder.id] = remindAt
        return true
    }

    func requestAuthorization() async -> TrialReminder.Permission? {
        authorizationRequests += 1
        guard let answer else { return nil }
        status = answer
        return answer
    }
}

private func reminderLabel(_ message: ReminderMessage) -> String {
    switch message {
    case .lead: return "lead"
    case .eveningNudge: return "evening"
    case .nextEvening: return "next evening"
    case .emergencyPassEnded: return "pass"
    case .scheduleSoon: return "schedule soon"
    case .scheduleStarted: return "schedule started"
    case .scheduleEnded: return "schedule ended"
    case .focusEnded: return "focus ended"
    case .passEndingSoon: return "pass soon"
    case .streakAtRisk: return "streak"
    case .planTomorrow: return "plan"
    }
}

@MainActor
final class ReminderSchedulerTests: XCTestCase {
    private let suite = "test.tasklock.reminders.scheduler"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var clock: ManualClock!
    private var transport: FakeCaptureTransport!
    private var sink: RecordingTelemetrySink!
    private var telemetry: Telemetry!
    private var center: FakeTaskReminderCenter!
    private var scheduler: ReminderScheduler!
    private let zone = TimeZone(identifier: "America/New_York")!

    private static let daily = #"[{"id":"d1","title":"Read","emoji":"📖","targetDays":[0,1,2,3,4,5,6],"time":"09:00","isLocking":true,"completedDates":[]}]"#

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        clock = ManualClock()
        transport = FakeCaptureTransport()
        sink = RecordingTelemetrySink()
        let clock = self.clock!
        let transport = self.transport!
        telemetry = Telemetry(store: store, makeTransport: { transport }, now: { clock.now })
        telemetry.attach(sink)
        XCTAssertTrue(telemetry.configure(Telemetry.Config(
            aptabaseKey: "A-0000000000", isDebug: false, appVersion: "1.1.0", postHogKey: "",
            context: TelemetryContext(build: "42", iosMajor: "26", distribution: .appStore)
        )))
        telemetry.processLaunched(inForeground: true)
        sink.events = []
        center = FakeTaskReminderCenter()
        let zone = self.zone
        scheduler = ReminderScheduler(
            store: store, center: center, telemetry: telemetry, now: { clock.now }, timeZone: { zone }, locale: { Locale(identifier: "en_US") },
            texts: { message, _ in ReminderContent(title: reminderLabel(message), body: "body") }
        )
        try? store.setText(Self.p306Kinds, forKey: StoredKey.notificationPrefs.rawKey, origin: .web)
    }

    private static let p306Kinds = #"{"schedules":false,"focus":false,"streaks":false,"planning":false}"#

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func setClock(_ hour: Int, _ minute: Int = 0) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        clock.now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: hour, minute: minute))!
    }

    private func held(_ title: String = "old", at date: Date) -> (content: ReminderContent, trigger: ReminderTrigger) {
        (content: ReminderContent(title: title, body: ""), trigger: .at(date))
    }

    private func seedForeign() {
        center.pending["3000000000"] = held("trial", at: clock.now)
        center.pending["abc"] = held("other", at: clock.now)
    }

    private func waitUntil(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<1000 where !condition() { await Task.yield() }
    }

    func testASyncCancelsTheWebLayerSIdentifiersOnlyAndAddsThePlan() async throws {
        setClock(19)
        try store.setText(Self.daily, forKey: StoredKey.dailies.rawKey, origin: .web)
        try store.setText("true", forKey: StoredKey.notificationsEnabled.rawKey, origin: .web)
        center.status = .granted
        center.pending["12"] = held(at: clock.now)
        center.pending["2000000001"] = held("old pass note", at: clock.now)
        seedForeign()

        let pending = await scheduler.sync()

        XCTAssertEqual(center.cancels.count, 1)
        XCTAssertEqual(Set(center.cancels[0]), ["12", "2000000001"])
        XCTAssertNotNil(center.pending["3000000000"], "the day-5 reminder stays")
        XCTAssertNotNil(center.pending["abc"])
        let hash = ReminderRules.hashId("d1")
        let leads = (0...6).map { "\(hash * 10 + $0)" }
        XCTAssertEqual(pending.map(\.identifier), leads + [ReminderRules.eveningNudgeId, ReminderRules.nextEveningId])
        XCTAssertEqual(scheduler.pending.map(\.identifier), leads + [ReminderRules.eveningNudgeId, ReminderRules.nextEveningId])
        XCTAssertEqual(center.added.map(\.content.title), Array(repeating: "lead", count: 7) + ["evening", "next evening"])
        XCTAssertEqual(center.added.map(\.identifier), leads + [ReminderRules.eveningNudgeId, ReminderRules.nextEveningId])
        for (shifted, request) in zip(0..., pending) where ![.eveningNudge, .nextEvening].contains(request.message) {
            XCTAssertEqual(request.trigger, .weekly(weekday: shifted + 1, hour: 8, minute: 45))
        }
        XCTAssertEqual(pending.dropLast().last?.trigger, .at(clock.now.addingTimeInterval(3600)))
        XCTAssertEqual(pending.last?.trigger, .at(clock.now.addingTimeInterval(25 * 3600)))
        XCTAssertEqual(scheduler.permission, .granted)
        XCTAssertTrue(sink.events.isEmpty, "a sync sends nothing")
    }

    func testNothingIsAddedWhenTheSwitchIsOffOrThePermissionIsNotGranted() async throws {
        setClock(19)
        try store.setText(Self.daily, forKey: StoredKey.dailies.rawKey, origin: .web)
        for (enabled, status) in [(false, TrialReminder.Permission.granted), (true, .denied), (true, .prompt), (false, .prompt)] {
            try store.setText(enabled ? "true" : "false", forKey: StoredKey.notificationsEnabled.rawKey, origin: .web)
            center.status = status
            center.pending["12"] = held(at: clock.now)
            let pending = await scheduler.sync()
            XCTAssertTrue(pending.isEmpty, "\(enabled) \(status)")
            XCTAssertTrue(scheduler.pending.isEmpty)
            XCTAssertTrue(center.added.isEmpty)
            XCTAssertEqual(scheduler.permission, status)
            XCTAssertEqual(scheduler.enabled, enabled)
            XCTAssertNil(center.pending["12"], "the old reminder went")
        }
        XCTAssertEqual(center.cancels.count, 4)
    }

    func testEverySyncCancelsTheLastPlanAndAddsItAgain() async throws {
        setClock(19)
        try store.setText(Self.daily, forKey: StoredKey.dailies.rawKey, origin: .web)
        try store.setText("true", forKey: StoredKey.notificationsEnabled.rawKey, origin: .web)
        center.status = .granted
        center.pending["12"] = held(at: clock.now)
        _ = await scheduler.sync()
        XCTAssertEqual(center.cancels, [["12"]])
        let ids = Set(center.pending.keys)
        _ = await scheduler.sync()
        XCTAssertEqual(center.cancels.count, 2)
        XCTAssertEqual(Set(center.cancels[1]), ids)
        XCTAssertEqual(center.added.count, 18)
        XCTAssertEqual(Set(center.pending.keys), ids, "the same identifiers replace the same slots: no duplicates pile up")
    }

    func testASyncThatArrivesDuringAnotherRunsOnceMoreWithTheNewestState() async throws {
        setClock(19)
        try store.setText(Self.daily, forKey: StoredKey.dailies.rawKey, origin: .web)
        try store.setText("true", forKey: StoredKey.notificationsEnabled.rawKey, origin: .web)
        center.holdNextStatus = true
        let first = Task { await self.scheduler.sync() }
        while center.gate == nil { await Task.yield() }
        center.status = .denied
        let during = await scheduler.sync()
        XCTAssertTrue(during.isEmpty, "a caller during a sync gets what is on the device now")
        center.release()
        let final = await first.value
        XCTAssertTrue(final.isEmpty, "the newest state had the last word")
        XCTAssertTrue(center.added.isEmpty)
        XCTAssertEqual(center.reads, 2)
        XCTAssertEqual(scheduler.permission, .denied)
    }

    func testThePlanFollowsTheLockStateOfTheStore() async throws {
        setClock(19)
        try store.setText("true", forKey: StoredKey.notificationsEnabled.rawKey, origin: .web)
        center.status = .granted
        try store.setText(#"[{"id":"t1","title":"T","completed":false,"date":"2026-12-07","priority":"medium","isLocking":true}]"#, forKey: StoredKey.tasks.rawKey, origin: .web)
        var pending = await scheduler.sync()
        XCTAssertEqual(pending.map(\.identifier), [ReminderRules.eveningNudgeId, ReminderRules.nextEveningId])
        try store.setText(#"[{"id":"t1","title":"T","completed":true,"date":"2026-12-07","priority":"medium","isLocking":true}]"#, forKey: StoredKey.tasks.rawKey, origin: .web)
        pending = await scheduler.sync()
        XCTAssertTrue(pending.isEmpty)
        XCTAssertNil(center.pending[ReminderRules.eveningNudgeId])
        let ends = clock.now.addingTimeInterval(15 * 60)
        try store.setText(#"{"date":"2026-12-07","expiresAt":\#(ends.timeIntervalSince1970 * 1000)}"#, forKey: StoredKey.emergencyPass.rawKey, origin: .web)
        pending = await scheduler.sync()
        XCTAssertEqual(pending.map(\.identifier), [ReminderRules.emergencyEndId, ReminderRules.passSoonId])
        var fires: Date?
        if case .at(let date)? = pending.first?.trigger { fires = date }
        XCTAssertEqual(try XCTUnwrap(fires).timeIntervalSince1970, ends.timeIntervalSince1970, accuracy: 0.001)
    }

    private func routine(time: String, completed: Bool = false) -> String {
        let dates = completed ? "\"2026-12-07\"" : ""
        return #"[{"id":"d1","title":"Read","emoji":"📖","targetDays":[1],"time":"\#(time)","isLocking":true,"completedDates":[\#(dates)]}]"#
    }

    func testTheEveningNudgeIsDecidedForTheEveningAndNotForTheMomentOfTheSync() async throws {
        setClock(8)
        try store.setText("true", forKey: StoredKey.notificationsEnabled.rawKey, origin: .web)
        center.status = .granted
        for (time, nudged) in [("07:00", true), ("09:00", true), ("19:59", true), ("20:00", true), ("20:01", false), ("22:30", false)] {
            try store.setText(routine(time: time), forKey: StoredKey.dailies.rawKey, origin: .web)
            let pending = await scheduler.sync()
            XCTAssertEqual(pending.contains { $0.identifier == ReminderRules.eveningNudgeId }, nudged, time)
        }
        try store.setText(routine(time: "09:00", completed: true), forKey: StoredKey.dailies.rawKey, origin: .web)
        var pending = await scheduler.sync()
        XCTAssertFalse(pending.contains { $0.identifier == ReminderRules.eveningNudgeId }, "done before the evening")
        try store.setText(routine(time: "09:00"), forKey: StoredKey.dailies.rawKey, origin: .web)
        pending = await scheduler.sync()
        XCTAssertEqual(pending.first { $0.identifier == ReminderRules.eveningNudgeId }?.trigger, .at(clock.now.addingTimeInterval(12 * 3600)))
        setClock(20)
        pending = await scheduler.sync()
        XCTAssertFalse(pending.contains { $0.identifier == ReminderRules.eveningNudgeId }, "the hour has passed")
    }

    private func toDo(_ date: String, completed: Bool = false, locking: Bool = true) -> String {
        #"[{"id":"t1","title":"T","completed":\#(completed),"date":"\#(date)","priority":"medium","isLocking":\#(locking)}]"#
    }

    func testOneNeutralNoteWaitsForTheNextEveningAndGoesWithTheLock() async throws {
        setClock(21)
        try store.setText("true", forKey: StoredKey.notificationsEnabled.rawKey, origin: .web)
        center.status = .granted
        let cases = [
            ("2026-12-07", false, true, true), ("2026-12-08", false, true, true), ("2026-12-09", false, true, false),
            ("2026-12-07", true, true, false), ("2026-12-08", true, true, false), ("2026-12-07", false, false, false),
        ]
        for (date, completed, locking, noted) in cases {
            try store.setText(toDo(date, completed: completed, locking: locking), forKey: StoredKey.tasks.rawKey, origin: .web)
            let pending = await scheduler.sync()
            XCTAssertEqual(pending.map(\.identifier), noted ? [ReminderRules.nextEveningId] : [], "\(date) \(completed) \(locking)")
            XCTAssertEqual(Set(center.pending.keys), noted ? [ReminderRules.nextEveningId] : [], "\(date) \(completed) \(locking)")
        }
        try store.setText(toDo("2026-12-07"), forKey: StoredKey.tasks.rawKey, origin: .web)
        var pending = await scheduler.sync()
        XCTAssertEqual(pending.first?.trigger, .at(clock.now.addingTimeInterval(23 * 3600)))
        try NotificationPreferences.write(NotificationPreferences.read(in: store).setting(.routines, on: false), in: store)
        pending = await scheduler.sync()
        XCTAssertTrue(pending.isEmpty, "the kind is off")
    }

    func testAChangedRoutineTakesTheNextEveningsNoteAway() async throws {
        setClock(21)
        try store.setText("true", forKey: StoredKey.notificationsEnabled.rawKey, origin: .web)
        center.status = .granted
        for (days, time, noted) in [("1,2", "09:00", true), ("1", "09:00", false), ("2", "20:30", false), ("2", "20:00", true)] {
            try store.setText(#"[{"id":"d1","title":"Read","emoji":"📖","targetDays":[\#(days)],"time":"\#(time)","isLocking":true,"completedDates":["2026-12-07"]}]"#, forKey: StoredKey.dailies.rawKey, origin: .web)
            let pending = await scheduler.sync()
            XCTAssertEqual(pending.contains { $0.identifier == ReminderRules.nextEveningId }, noted, "\(days) \(time)")
        }
        try store.setText("[]", forKey: StoredKey.dailies.rawKey, origin: .web)
        let pending = await scheduler.sync()
        XCTAssertTrue(pending.isEmpty)
        XCTAssertTrue(center.pending.isEmpty)
    }

    func testTheNotificationsPageTurnsKindsOnAndOff() async throws {
        setClock(19)
        try store.setText("true", forKey: StoredKey.notificationsEnabled.rawKey, origin: .web)
        center.status = .granted
        try store.removeValue(forKey: StoredKey.notificationPrefs.rawKey, origin: .web)
        try store.setText(#"[{"id":"s1","label":"Deep work","startTime":"20:00","endTime":"21:00","days":[1],"enabled":true}]"#, forKey: StoredKey.schedules.rawKey, origin: .web)
        var pending = await scheduler.sync()
        XCTAssertEqual(center.added.map(\.content.title), ["schedule soon", "schedule started", "schedule ended", "plan"])
        XCTAssertTrue(pending.contains { $0.identifier == ReminderRules.planTomorrowId })
        try NotificationPreferences.write(NotificationPreferences.allOn.setting(.schedules, on: false), in: store)
        pending = await scheduler.sync()
        XCTAssertEqual(pending.map(\.identifier), [ReminderRules.planTomorrowId])
        XCTAssertEqual(Set(center.pending.keys), [ReminderRules.planTomorrowId])
        XCTAssertEqual(try store.text(forKey: StoredKey.notificationPrefs.rawKey), #"{"schedules":false}"#)
    }

    func testTodayOffersRemindersOnceAndOnlyWhileNothingWasAnswered() async throws {
        let offer = ReminderOffer(store: store, reminders: scheduler)
        XCTAssertFalse(offer.isShown(setupComplete: true, lockingItemOpen: true), "the permission is not read yet")
        await scheduler.refreshPermission()
        XCTAssertTrue(offer.isShown(setupComplete: true, lockingItemOpen: true))
        XCTAssertFalse(offer.isShown(setupComplete: false, lockingItemOpen: true))
        XCTAssertFalse(offer.isShown(setupComplete: true, lockingItemOpen: false))
        for status in [TrialReminder.Permission.granted, .denied] {
            center.status = status
            await scheduler.refreshPermission()
            XCTAssertFalse(offer.isShown(setupComplete: true, lockingItemOpen: true), "\(status)")
        }
        center.status = .prompt
        await scheduler.refreshPermission()
        offer.dismiss()
        XCTAssertFalse(offer.isShown(setupComplete: true, lockingItemOpen: true))
        XCTAssertEqual(try store.text(forKey: StoredKey.reminderOfferClosed.rawKey), "true")
        XCTAssertFalse(ReminderOffer(store: store, reminders: scheduler).unanswered, "a relaunch does not bring it back")
        XCTAssertEqual(center.authorizationRequests, 0)
        XCTAssertNil(try store.text(forKey: StoredKey.notificationsEnabled.rawKey), "not now leaves the switch as it was")
    }

    func testAnEarlierReminderChoiceSilencesTheOffer() async throws {
        await scheduler.refreshPermission()
        for (key, text) in [(StoredKey.notificationsEnabled, "false"), (.notificationsEnabled, "true"), (.notifPrompted, "true")] {
            let offer = ReminderOffer(store: store, reminders: scheduler)
            XCTAssertTrue(offer.isShown(setupComplete: true, lockingItemOpen: true))
            try store.setText(text, forKey: key.rawKey, origin: .native)
            XCTAssertFalse(offer.isShown(setupComplete: true, lockingItemOpen: true), "\(key) \(text)")
            try store.removeValue(forKey: key.rawKey, origin: .native)
        }
    }

    func testTheOfferTurnsRemindersOnFromToday() async throws {
        await scheduler.refreshPermission()
        let offer = ReminderOffer(store: store, reminders: scheduler)
        await offer.turnOn()
        XCTAssertTrue(scheduler.enabled)
        XCTAssertFalse(offer.unanswered)
        XCTAssertEqual(center.authorizationRequests, 1)
        XCTAssertEqual(sink.events.map(\.event), ["notification_permission_result"])
        XCTAssertEqual(sink.events[0].props["source"], .string("today"))
        XCTAssertEqual(try store.text(forKey: StoredKey.reminderOfferClosed.rawKey), "true")
    }

    func testARequestTheCenterRefusedIsNotOnTheDevice() async throws {
        setClock(19)
        try store.setText(Self.daily, forKey: StoredKey.dailies.rawKey, origin: .web)
        try store.setText("true", forKey: StoredKey.notificationsEnabled.rawKey, origin: .web)
        center.status = .granted
        center.refuseNext = true
        let pending = await scheduler.sync()
        XCTAssertEqual(pending.count, 8, "the first request was refused, the rest went on")
        XCTAssertEqual(scheduler.pending.count, 8)
        _ = await scheduler.sync()
        XCTAssertEqual(scheduler.pending.count, 9)
    }

    func testTheStartReadsThePermissionAndEveryChangeOfAKeyThePlanReadsSyncs() async throws {
        setClock(19)
        center.status = .denied
        scheduler.start()
        await waitUntil { self.scheduler.permission == .denied }
        XCTAssertEqual(scheduler.permission, .denied)
        XCTAssertEqual(center.cancels.count, 0, "nothing of the web layer's scheme was pending")
        try store.setText("true", forKey: StoredKey.notificationsEnabled.rawKey, origin: .native)
        await waitUntil { self.center.reads == 2 }
        XCTAssertEqual(center.reads, 2)
        center.status = .granted
        try store.setText(Self.daily, forKey: StoredKey.dailies.rawKey, origin: .web)
        await waitUntil { self.scheduler.pending.count == 9 }
        XCTAssertEqual(scheduler.pending.count, 9)
        try store.setText("true", forKey: StoredKey.strict.rawKey, origin: .web)
        let before = center.reads
        for _ in 0..<50 { await Task.yield() }
        XCTAssertEqual(center.reads, before)
        center.status = .prompt
        await scheduler.appBecameActive()
        XCTAssertEqual(scheduler.permission, .prompt)
        XCTAssertTrue(scheduler.pending.isEmpty)
    }

    func testTheSwitchAsksAndTracksAsTheWebLayerDoes() async throws {
        center.status = .prompt
        center.answer = .granted
        let granted = await scheduler.setEnabled(true, source: .settings)
        XCTAssertEqual(granted, .granted)
        XCTAssertEqual(scheduler.permission, .granted)
        XCTAssertEqual(center.authorizationRequests, 1)
        XCTAssertEqual(try store.text(forKey: StoredKey.notificationsEnabled.rawKey), "true")
        XCTAssertTrue(scheduler.enabled)
        XCTAssertEqual(sink.events.map(\.event), ["notification_permission_result"])
        XCTAssertEqual(sink.events[0].props["result"], .string("granted"))
        XCTAssertEqual(sink.events[0].props["prior"], .string("prompt"))
        XCTAssertEqual(sink.events[0].props["source"], .string("settings"))

        center.status = .prompt
        center.answer = .denied
        let denied = await scheduler.setEnabled(true, source: .settings)
        XCTAssertEqual(denied, .denied)
        XCTAssertEqual(try store.text(forKey: StoredKey.notificationsEnabled.rawKey), "false")
        XCTAssertFalse(scheduler.enabled)

        center.status = .prompt
        center.answer = nil
        let failed = await scheduler.setEnabled(true, source: .settings)
        XCTAssertEqual(failed, .prompt)
        XCTAssertEqual(try store.text(forKey: StoredKey.notificationsEnabled.rawKey), "false")

        center.status = .granted
        center.answer = .granted
        _ = await scheduler.setEnabled(true, source: .prompt)
        XCTAssertEqual(try store.text(forKey: StoredKey.notificationsEnabled.rawKey), "true")

        let off = await scheduler.setEnabled(false, source: .settings)
        XCTAssertEqual(off, .granted)
        XCTAssertEqual(try store.text(forKey: StoredKey.notificationsEnabled.rawKey), "false")
        XCTAssertEqual(center.authorizationRequests, 4)

        let tracked = sink.events.map { event in
            ["result", "prior", "source"].map { event.props[$0]?.anyValue as? String ?? "" }
        }
        XCTAssertEqual(tracked, [["granted", "prompt", "settings"], ["denied", "prompt", "settings"], ["error", "prompt", "settings"], ["granted", "granted", "prompt"]])
        XCTAssertEqual(TelemetryEvent.notificationPermissionResult.rawValue, "notification_permission_result")
        XCTAssertEqual(ReminderSource.prompt.rawValue, "prompt")
        XCTAssertEqual(ReminderSource.settings.rawValue, "settings")
        XCTAssertEqual(ReminderSource.onboarding.rawValue, "onboarding")
    }

    private var subtitle: SettingsRules.ReminderSubtitle {
        SettingsRules.reminderSubtitle(permission: scheduler.permission, enabled: scheduler.enabled)
    }

    func testAfterARefusalAGrantInTheSystemSettingsStillWaitsForTheSwitch() async throws {
        setClock(19)
        try store.setText(Self.daily, forKey: StoredKey.dailies.rawKey, origin: .web)
        center.status = .prompt
        center.answer = .denied
        _ = await scheduler.setEnabled(true, source: .onboarding)
        center.status = .denied
        await scheduler.appBecameActive()
        XCTAssertEqual(subtitle, .blockedAndOff)
        XCTAssertFalse(SettingsRules.remindersSwitchEnabled(permission: scheduler.permission))

        center.status = .granted
        await scheduler.appBecameActive()
        XCTAssertFalse(scheduler.enabled)
        XCTAssertTrue(scheduler.pending.isEmpty)
        XCTAssertEqual(subtitle, .off)
        XCTAssertTrue(SettingsRules.remindersSwitchEnabled(permission: scheduler.permission))

        center.answer = .granted
        _ = await scheduler.setEnabled(true, source: .settings)
        let pending = await scheduler.sync()
        XCTAssertTrue(scheduler.enabled)
        XCTAssertFalse(pending.isEmpty)
        XCTAssertEqual(subtitle, .on)
    }

    func testAnExplicitOffStaysOffWhateverThePermissionDoes() async throws {
        setClock(19)
        try store.setText(Self.daily, forKey: StoredKey.dailies.rawKey, origin: .web)
        center.status = .granted
        center.answer = .granted
        _ = await scheduler.setEnabled(true, source: .settings)
        _ = await scheduler.setEnabled(false, source: .settings)
        for status in [TrialReminder.Permission.denied, .granted] {
            center.status = status
            await scheduler.appBecameActive()
            XCTAssertFalse(scheduler.enabled, "\(status)")
            XCTAssertTrue(scheduler.pending.isEmpty, "\(status)")
        }
        XCTAssertEqual(try store.text(forKey: StoredKey.notificationsEnabled.rawKey), "false")
    }

    func testTheSwitchReadsTheWebLayerSDefault() throws {
        XCTAssertFalse(scheduler.enabled, "absent reads as off")
        try store.setText(#""true""#, forKey: StoredKey.notificationsEnabled.rawKey, origin: .web)
        XCTAssertFalse(scheduler.enabled, "a string is not the boolean the web hook reads")
        try store.setText("true", forKey: StoredKey.notificationsEnabled.rawKey, origin: .web)
        XCTAssertTrue(scheduler.enabled)
        XCTAssertEqual(ReminderScheduler.writtenKeys, [.notificationsEnabled])
        XCTAssertEqual(ReminderScheduler.keysRead, Set([StoredKey.tasks, .dailies, .emergencyPass, .notificationsEnabled, .schedules, .focus, .notificationPrefs].map(\.rawKey)))
    }
}

@MainActor
private final class FakeTaskReminderCenter: TaskReminderCenter {
    var status: TrialReminder.Permission = .prompt
    var answer: TrialReminder.Permission? = .granted
    var pending: [String: (content: ReminderContent, trigger: ReminderTrigger)] = [:]
    var cancels: [[String]] = []
    var added: [(identifier: String, content: ReminderContent, trigger: ReminderTrigger)] = []
    var authorizationRequests = 0
    var refuseNext = false
    var holdNextStatus = false
    private(set) var reads = 0
    private(set) var gate: CheckedContinuation<Void, Never>?

    func authorizationStatus() async -> TrialReminder.Permission {
        if holdNextStatus {
            holdNextStatus = false
            await withCheckedContinuation { gate = $0 }
        }
        return status
    }

    func release() {
        gate?.resume()
        gate = nil
    }

    func pendingIdentifiers() async -> [String] {
        reads += 1
        return Array(pending.keys)
    }

    func cancelReminders(withIdentifiers identifiers: [String]) async {
        cancels.append(identifiers)
        for identifier in identifiers { pending[identifier] = nil }
    }

    @discardableResult
    func addReminder(identifier: String, content: ReminderContent, trigger: ReminderTrigger) async -> Bool {
        if refuseNext {
            refuseNext = false
            return false
        }
        added.append((identifier, content, trigger))
        pending[identifier] = (content, trigger)
        return true
    }

    func requestAuthorization() async -> TrialReminder.Permission? {
        authorizationRequests += 1
        guard let answer else { return nil }
        status = answer
        return answer
    }
}

private struct SettingsTestFailure: Error {}

final class SettingsRulesTests: XCTestCase {
    func testTheFreezeInventoryIsComputeFreezeInventoryS() {
        XCTAssertEqual(SettingsRules.freezeInventory(isPremium: false, freezesUsed: 0), FreezeInventory(used: 0, total: 1, remaining: 1))
        XCTAssertEqual(SettingsRules.freezeInventory(isPremium: false, freezesUsed: 1), FreezeInventory(used: 1, total: 1, remaining: 0))
        XCTAssertEqual(SettingsRules.freezeInventory(isPremium: false, freezesUsed: 3), FreezeInventory(used: 3, total: 1, remaining: 0), "never fewer than none left")
        XCTAssertEqual(SettingsRules.freezeInventory(isPremium: true, freezesUsed: 0), FreezeInventory(used: 0, total: 3, remaining: 3))
        XCTAssertEqual(SettingsRules.freezeInventory(isPremium: true, freezesUsed: 1), FreezeInventory(used: 1, total: 3, remaining: 2))
        XCTAssertEqual(SettingsRules.freezeInventory(isPremium: true, freezesUsed: 0).total, PaywallLimits.premiumFreezes)
        XCTAssertEqual(SettingsRules.freezeInventory(isPremium: false, freezesUsed: 0).total, PaywallLimits.freeFreezes)
    }

    func testTheReminderSubtitleOnADevice() {
        XCTAssertEqual(SettingsRules.reminderSubtitle(permission: .denied, enabled: true), .blocked)
        XCTAssertEqual(SettingsRules.reminderSubtitle(permission: .denied, enabled: false), .blockedAndOff, "two steps are left: iOS, then the switch")
        XCTAssertEqual(SettingsRules.reminderSubtitle(permission: .prompt, enabled: true), .on)
        XCTAssertEqual(SettingsRules.reminderSubtitle(permission: .granted, enabled: true), .on)
        XCTAssertEqual(SettingsRules.reminderSubtitle(permission: .granted, enabled: false), .off)
        XCTAssertEqual(SettingsRules.reminderSubtitle(permission: .prompt, enabled: false), .off)
        XCTAssertFalse(SettingsRules.remindersSwitchEnabled(permission: .denied))
        XCTAssertTrue(SettingsRules.remindersSwitchEnabled(permission: .prompt))
        XCTAssertTrue(SettingsRules.remindersSwitchEnabled(permission: .granted))
        XCTAssertEqual(SettingsText.reminderSubtitle(.blocked), "Blocked: enable in Settings › Notifications")
        XCTAssertEqual(SettingsText.reminderSubtitle(.blockedAndOff), "Blocked: allow notifications in Settings › Notifications, then turn on Reminders here")
        XCTAssertEqual(SettingsText.reminderSubtitle(.on), "Heads-up before timed lockouts, and a nudge if still open by evening")
        XCTAssertEqual(SettingsText.reminderSubtitle(.off), "Off")
    }

    func testAPickedFileIsABackupOrIsNotOne() {
        let empty = BackupArchive.Backup(exportedAt: nil, tasks: [], habits: [], dailies: [])
        XCTAssertEqual(SettingsRules.pickedBackup(fromFileText: #"{"version":1,"tasks":[],"habits":[],"dailies":[]}"#), .backup(empty))
        XCTAssertEqual(
            SettingsRules.pickedBackup(fromFileText: #"{"tasks":[1],"habits":[],"dailies":["x"]}"#),
            .backup(BackupArchive.Backup(exportedAt: nil, tasks: [.number(1)], habits: [], dailies: [.string("x")]))
        )
        XCTAssertEqual(SettingsRules.pickedBackup(fromFileText: #"{"tasks":[],"dailies":[]}"#), .notABackup)
        XCTAssertEqual(SettingsRules.pickedBackup(fromFileText: #"{"version":1,"tasks":"[]","habits":[],"dailies":[]}"#), .notABackup)
        XCTAssertEqual(SettingsRules.pickedBackup(fromFileText: "not json"), .notABackup)
        XCTAssertEqual(SettingsRules.pickedBackup(fromFileText: "[]"), .notABackup)
        XCTAssertEqual(SettingsRules.pickedBackup(fromFileText: ""), .notABackup)
    }

    func testTheLastSavedLineAndTheSpokenFailures() throws {
        XCTAssertNil(SettingsRules.lastSaved(nil), "nothing saved yet")
        let saved = try XCTUnwrap(BlockerRules.date(fromISO: "2026-12-05T09:00:00.000Z"))
        let utc = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let english = SettingsRules.lastSaved(saved, locale: Locale(identifier: "en_US"), timeZone: utc)
        XCTAssertEqual(english?.replacingOccurrences(of: "\u{202F}", with: " ").replacingOccurrences(of: "\u{00A0}", with: " "), "12/5/26, 9:00 AM")
        let turkish = try XCTUnwrap(SettingsRules.lastSaved(saved, locale: Locale(identifier: "tr_TR"), timeZone: utc))
        XCTAssertFalse(turkish.hasPrefix("Last saved"), "in the language of the text around it")
        XCTAssertTrue(turkish.contains("5.12.") && turkish.contains("09:00"), turkish)
        XCTAssertNotNil(SettingsRules.lastSaved(saved))
        XCTAssertEqual(SettingsText.couldNotExport, "Could not export your data. Try again.")
        XCTAssertEqual(SettingsText.notABackup("App"), "That file doesn't look like a App backup.")
        XCTAssertEqual(SettingsText.couldNotImport, "Could not import that file.")
        XCTAssertEqual(SettingsText.waitingForFirstSave, "Waiting for first save…")
        XCTAssertEqual(SettingsText.lastSaved("12/5/26, 9:00 AM"), "Last saved: 12/5/26, 9:00 AM")
        XCTAssertEqual(SettingsText.themeName("ocean"), "Ocean")
        XCTAssertEqual(SettingsText.themeName("nope"), "Cherry", "the default's name")
        XCTAssertEqual(SettingsText.version("1.2.3"), "v1.2.3")
        XCTAssertEqual(SettingsText.premium("Ocean"), "Ocean (Premium)")
        XCTAssertEqual(SettingsText.preview("Cherry"), "Block screen preview, Cherry theme")
    }
}

@MainActor
final class SettingsModelTests: XCTestCase {
    private let suite = "test.tasklock.settings.model"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var clock: ManualClock!
    private var sink: RecordingTelemetrySink!
    private var telemetry: Telemetry!
    private var center: FakeTaskReminderCenter!
    private var scheduler: ReminderScheduler!
    private var model: SettingsModel!
    private let zone = TimeZone(identifier: "America/New_York")!
    private var premium = false
    private var paywalls = 0
    private var intros = 0
    private var reports = 0
    private var opened: [URL] = []
    private var exported: [(text: String, name: String)] = []
    private var exportFails = false
    private var picked: String?
    private var restoreFails = false
    private var resets = 0
    private var keysWhenReset: [String]?
    private let links = SettingsLinks(
        privacyPolicy: URL(string: "https://example.test/privacy")!,
        termsOfUse: URL(string: "https://example.test/terms")!,
        manageSubscription: URL(string: "https://example.test/manage")!
    )

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        clock = ManualClock()
        sink = RecordingTelemetrySink()
        telemetry = SharedJSON.telemetry(store: store, clock: clock, transport: FakeCaptureTransport(), sink: sink)
        center = FakeTaskReminderCenter()
        let clock = self.clock!
        let zone = self.zone
        scheduler = ReminderScheduler(
            store: store, center: center, telemetry: telemetry, now: { clock.now }, timeZone: { zone }, locale: { Locale(identifier: "en_US") },
            texts: { message, _ in ReminderContent(title: reminderLabel(message), body: "body") }
        )
        premium = false
        paywalls = 0
        intros = 0
        reports = 0
        opened = []
        exported = []
        exportFails = false
        picked = nil
        restoreFails = false
        resets = 0
        keysWhenReset = nil
        model = makeModel()
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func makeModel() -> SettingsModel {
        let clock = self.clock!
        let zone = self.zone
        return SettingsModel(
            store: store, reminders: scheduler, telemetry: telemetry,
            appName: "App", premiumName: "App Premium", version: "1.2.3", links: links,
            isPremium: { [unowned self] in premium },
            now: { clock.now }, timeZone: { zone },
            onShowPaywall: { [unowned self] in paywalls += 1 },
            onShowIntro: { [unowned self] in intros += 1 },
            onOpenWeeklyReport: { [unowned self] in reports += 1 },
            onReset: { [unowned self] in
                resets += 1
                keysWhenReset = store.keys()
            },
            openURL: { [unowned self] in opened.append($0) },
            export: { [unowned self] text, name in
                if exportFails { throw SettingsTestFailure() }
                exported.append((text, name))
            },
            pickBackup: { [unowned self] in picked },
            restore: { [unowned self] backup, store in
                if restoreFails { throw SettingsTestFailure() }
                try BackupArchive.restore(backup, in: store)
            }
        )
    }

    private func setClock(_ hour: Int) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        clock.now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: hour, minute: 0))!
    }

    private func seed() throws {
        try store.setText(#"[{"id":"t1","title":"T","completed":true,"date":"2026-12-07","priority":"medium","isLocking":false}]"#, forKey: StoredKey.tasks.rawKey, origin: .web)
        try store.setText(#"[{"id":"h1","title":"H","emoji":"","completedDates":["2026-12-07"],"frozenDates":[],"color":"F86430","targetDays":[1]}]"#, forKey: StoredKey.habits.rawKey, origin: .web)
        try store.setText("2", forKey: StoredKey.freezesUsed.rawKey, origin: .web)
        try store.setText(#""2026-12-05T09:00:00.000Z""#, forKey: StoredKey.lastBackup.rawKey, origin: .web)
    }

    private var themeKey: String { StoredKey.shieldTheme.rawKey }
    private var messageKey: String { StoredKey.shieldMessage.rawKey }

    func testTheScreenReadsTheStoreTheSchedulerAndTheTier() async throws {
        setClock(19)
        model = makeModel()
        try seed()
        XCTAssertEqual(model.tasks.map(\.id), ["t1"])
        XCTAssertEqual(store.list(Habit.self, for: .habits)?.items.map(\.id), ["h1"])
        XCTAssertEqual(model.today, "2026-12-07")
        XCTAssertEqual(model.freezesUsed, 2)
        XCTAssertEqual(model.inventory, FreezeInventory(used: 2, total: 1, remaining: 0), "free: one freeze a month, two used")
        premium = true
        XCTAssertEqual(model.inventory, FreezeInventory(used: 2, total: 3, remaining: 1))
        XCTAssertEqual(model.weekly.totalCompletions, 1, "the to-do, this week; the stored habit no longer counts (P3-19)")
        XCTAssertNotNil(model.lastSaved)
        XCTAssertFalse(model.lastSaved?.hasPrefix("Last saved") == true, "the words are the screen's")
        try store.setText("null", forKey: StoredKey.focus.rawKey, origin: .web)
        try store.setText("0", forKey: StoredKey.freezesUsed.rawKey, origin: .native)
        XCTAssertEqual(model.freezesUsed, 0)
        XCTAssertEqual(model.inventory.remaining, 3)
        XCTAssertEqual(model.reminderSubtitle, .off)
        XCTAssertTrue(model.remindersSwitchEnabled)
        try store.setText("true", forKey: StoredKey.notificationsEnabled.rawKey, origin: .web)
        center.status = .granted
        await scheduler.appBecameActive()
        XCTAssertEqual(model.reminderSubtitle, .on)
        center.status = .denied
        await scheduler.appBecameActive()
        XCTAssertEqual(model.reminderSubtitle, .blocked)
        XCTAssertFalse(model.remindersSwitchEnabled)
        center.status = .prompt
        center.answer = .granted
        await model.setReminders(true)
        XCTAssertEqual(sink.events.map(\.event), ["notification_permission_result"])
        XCTAssertEqual(sink.events[0].props["result"], .string("granted"))
        XCTAssertEqual(sink.events[0].props["prior"], .string("prompt"))
        XCTAssertEqual(sink.events[0].props["source"], .string("settings"))
        XCTAssertEqual(model.reminderSubtitle, .on)
    }

    func testTheBlockScreenSRowsGateWriteAndTrack() throws {
        model.pickTheme("ocean")
        XCTAssertEqual(paywalls, 1)
        XCTAssertNil(try store.text(forKey: themeKey))
        XCTAssertEqual(model.shownTheme, "ember")
        model.pickTheme("ember")
        XCTAssertEqual(paywalls, 1, "the default is free")
        XCTAssertNil(try store.text(forKey: themeKey))
        XCTAssertTrue(sink.events.isEmpty)
        XCTAssertFalse(model.canMessage)
        XCTAssertFalse(model.hasPremiumExtras)
        model.editDraft("Hi")
        XCTAssertTrue(model.dirty)
        model.saveMessage()
        XCTAssertNil(try store.text(forKey: messageKey))
        XCTAssertTrue(sink.events.isEmpty)
        XCTAssertEqual(model.previewLine, "A new line every day", "a free user's preview shows the daily line")
        premium = true
        XCTAssertTrue(model.hasPremiumExtras)
        model.pickTheme("ocean")
        XCTAssertEqual(try store.text(forKey: themeKey), #""ocean""#)
        XCTAssertEqual(model.shownTheme, "ocean")
        XCTAssertEqual(sink.events.map(\.event), ["shield_customized"])
        XCTAssertEqual(sink.events[0].props["setting"], .string("theme"))
        XCTAssertEqual(sink.events[0].props["theme"], .string("ocean"))
        model.editDraft("  Hi\n there ")
        XCTAssertTrue(model.dirty)
        XCTAssertEqual(model.previewLine, "Hi there")
        model.saveMessage()
        XCTAssertEqual(try store.text(forKey: messageKey), #""Hi there""#)
        XCTAssertEqual(sink.events.last?.props["setting"], .string("message"))
        XCTAssertEqual(sink.events.last?.props["has_message"], .bool(true))
        XCTAssertFalse(model.dirty, "saved")
        XCTAssertEqual(model.previewLine, "Hi there")
        model.editDraft("   ")
        XCTAssertEqual(model.previewLine, "A new line every day", "empty: the daily line")
        model.editDraft(String(repeating: "a", count: 120))
        XCTAssertEqual(model.draftCount, 100)
        XCTAssertEqual(model.draft.count, 100)
        model.pickTheme("neon")
        XCTAssertEqual(paywalls, 2)
        XCTAssertEqual(try store.text(forKey: themeKey), #""ocean""#)
    }

    func testTheDraftFollowsTheSavedMessageUnderneath() throws {
        premium = true
        XCTAssertEqual(model.draft, "")
        model.editDraft("Hi")
        model.saveMessage()
        XCTAssertEqual(model.shownMessage, "Hi")
        try store.setText(#""Bye""#, forKey: messageKey, origin: .web)
        XCTAssertEqual(model.shownMessage, "Bye")
        XCTAssertEqual(model.draft, "Bye")
        try store.setText("5", forKey: messageKey, origin: .web)
        XCTAssertEqual(model.draft, "")
        XCTAssertEqual(model.shownMessage, "")
        premium = false
        XCTAssertEqual(model.shownMessage, "", "free: no message shown")
        model.followSavedMessage()
        XCTAssertEqual(model.draft, "")
    }

    func testTheRowsGoWhereTheWebOnesDo() {
        model.replayIntro()
        model.openWeeklyReport()
        model.showPaywall()
        model.openPrivacyPolicy()
        model.openTermsOfUse()
        model.openManageSubscription()
        XCTAssertEqual(intros, 1)
        XCTAssertEqual(reports, 1)
        XCTAssertEqual(paywalls, 1)
        XCTAssertEqual(opened, [links.privacyPolicy, links.termsOfUse, links.manageSubscription])
        XCTAssertEqual(model.appName, "App")
        XCTAssertEqual(model.premiumName, "App Premium")
        XCTAssertEqual(model.version, "1.2.3")
    }

    func testExportHandsTheFileToTheShareSheetAndReportsAFailure() async throws {
        setClock(19)
        model = makeModel()
        try seed()
        await model.exportData()
        XCTAssertEqual(exported.count, 1)
        let file = SharedJSON.object(try XCTUnwrap(JSONValue.parse(exported[0].text)))
        XCTAssertEqual(file["version"], .number(1))
        XCTAssertEqual(file["exportedAt"], .string("2026-12-08T00:00:00.000Z"))
        XCTAssertEqual(exported[0].name, "App-backup-2026-12-08.json")
        XCTAssertEqual(file["tasks"], try JSONValue.parse(XCTUnwrap(store.text(forKey: StoredKey.tasks.rawKey))))
        XCTAssertEqual(file["habits"], try JSONValue.parse(XCTUnwrap(store.text(forKey: StoredKey.habits.rawKey))))
        XCTAssertEqual(file["dailies"], .array([]))
        XCTAssertNil(model.busy)
        XCTAssertNil(model.failure)
        exportFails = true
        await model.exportData()
        XCTAssertEqual(exported.count, 1, "nothing handed over")
        XCTAssertEqual(model.failure, .couldNotExport)
        XCTAssertEqual(model.failureText, "Could not export your data. Try again.")
        XCTAssertNil(model.busy)
        exportFails = false
        await model.exportData()
        XCTAssertNil(model.failure, "a good export clears the line")
        XCTAssertEqual(exported.count, 2)
    }

    func testImportAsksThenRestoresWhatWasPickedAndRefusesWhatIsNotABackup() async throws {
        try seed()
        model.confirmImport = true
        picked = nil
        await model.importData()
        XCTAssertFalse(model.confirmImport, "the question closed")
        XCTAssertNil(model.failure, "nothing picked: nothing said")
        XCTAssertEqual(model.tasks.map(\.id), ["t1"])
        picked = "not json"
        await model.importData()
        XCTAssertEqual(model.failure, .notABackup)
        XCTAssertEqual(model.failureText, "That file doesn't look like a App backup.")
        XCTAssertEqual(model.tasks.map(\.id), ["t1"], "nothing was written")
        picked = #"{"version":1,"exportedAt":"2026-11-19T20:00:00.000Z","tasks":[{"id":"t9","title":"N","completed":false,"date":"2026-12-07","priority":"medium","isLocking":true}],"habits":[],"dailies":[]}"#
        await model.importData()
        XCTAssertNil(model.failure)
        XCTAssertEqual(model.tasks.map(\.id), ["t9"], "the store was written and the screen follows")
        XCTAssertEqual(store.list(Habit.self, for: .habits)?.items, [], "the backup's habits, restored as they were")
        XCTAssertNil(model.busy)
    }

    func testABackupRestoresWhateverItsFileIsCalled() async throws {
        setClock(19)
        model = makeModel()
        try seed()
        await model.exportData()
        let file = try XCTUnwrap(exported.first)
        XCTAssertEqual(file.name, "App-backup-2026-12-08.json")
        let seededTasks = try JSONValue.parse(XCTUnwrap(store.text(forKey: StoredKey.tasks.rawKey)))
        let seededHabits = try JSONValue.parse(XCTUnwrap(store.text(forKey: StoredKey.habits.rawKey)))
        try store.setText("[]", forKey: StoredKey.tasks.rawKey, origin: .native)
        try store.setText("[]", forKey: StoredKey.habits.rawKey, origin: .native)
        model.confirmImport = true
        picked = file.text
        await model.importData()
        XCTAssertNil(model.failure)
        XCTAssertEqual(try JSONValue.parse(XCTUnwrap(store.text(forKey: StoredKey.tasks.rawKey))), seededTasks)
        XCTAssertEqual(try JSONValue.parse(XCTUnwrap(store.text(forKey: StoredKey.habits.rawKey))), seededHabits)
        XCTAssertEqual(model.tasks.map(\.id), ["t1"])
    }

    func testAFailedImportIsReportedOnceAndAFileThatIsNoBackupIsNot() async throws {
        try seed()
        sink.events = []
        picked = "not json"
        await model.importData()
        picked = nil
        await model.importData()
        XCTAssertFalse(sink.events.contains { $0.event == "app_error" }, "the user's pick is no error")

        restoreFails = true
        picked = #"{"version":1,"tasks":[],"habits":[],"dailies":[]}"#
        await model.importData()
        XCTAssertEqual(model.failure, .couldNotImport)
        XCTAssertEqual(model.tasks.map(\.id), ["t1"], "nothing was written")
        await model.importData()
        let errors = sink.events.filter { $0.event == "app_error" }
        XCTAssertEqual(errors.count, 1, "once per kind and name per session")
        XCTAssertEqual(errors.first?.props["kind"], .string("backup"))
        XCTAssertEqual(errors.first?.props["name"], .string("import_failed"))
        XCTAssertNil(errors.first?.props["key"])
        XCTAssertNotNil(telemetry.lastErrorAtMs)
        XCTAssertNil(model.busy)
    }

    func testResetAsksThenRemovesEveryKeyAndTellsTheAppOnce() async throws {
        setClock(19)
        model = makeModel()
        try seed()
        premium = true
        model.pickTheme("ocean")
        model.editDraft("Bye")
        model.saveMessage()
        exportFails = true
        await model.exportData()
        XCTAssertEqual(model.failure, .couldNotExport)
        XCTAssertEqual(model.tasks.map(\.id), ["t1"])
        XCTAssertEqual(store.list(Habit.self, for: .habits)?.items.map(\.id), ["h1"])
        XCTAssertEqual(model.freezesUsed, 2)
        XCTAssertNotNil(model.lastSaved)
        XCTAssertEqual(model.shownTheme, "ocean")
        XCTAssertEqual(model.shownMessage, "Bye")
        let before = Set(store.keys())
        XCTAssertEqual(before, Set([StoredKey.tasks, .habits, .freezesUsed, .lastBackup, .shieldTheme, .shieldMessage, .installDate, .usageStats].map(\.rawKey)))
        XCTAssertEqual(resets, 0)

        model.confirmReset = true
        model.confirmReset = false
        XCTAssertEqual(Set(store.keys()), before)
        XCTAssertEqual(resets, 0)

        model.confirmImport = true
        model.confirmReset = true
        model.resetAppData()
        XCTAssertEqual(store.keys(), [], "every tl_ key, and nothing that is not the store's")
        XCTAssertEqual(keysWhenReset, [], "the app is told with the store already empty")
        XCTAssertEqual(resets, 1)
        XCTAssertFalse(model.confirmReset, "the question closed")
        XCTAssertFalse(model.confirmImport)
        XCTAssertNil(model.failure, "the tab holds nothing of its own any more")
        XCTAssertEqual(model.tasks, [])
        XCTAssertEqual(model.dailies, [])
        XCTAssertEqual(model.freezesUsed, 0)
        XCTAssertNil(model.lastBackup)
        XCTAssertEqual(model.shownTheme, "ember", "the default theme again")
        XCTAssertEqual(model.shownMessage, "")
        XCTAssertEqual(model.draft, "", "a message not saved is gone too")
        XCTAssertFalse(model.dirty)
        XCTAssertFalse(sink.events.contains { $0.event == "app_error" }, "a reset is no error")
    }

    func testResetOnAnEmptyStoreStillTellsTheAppOnce() {
        XCTAssertEqual(Set(store.keys()), Set([StoredKey.installDate, .usageStats].map(\.rawKey)))
        model.resetAppData()
        XCTAssertEqual(resets, 1)
        XCTAssertEqual(keysWhenReset, [])
        XCTAssertEqual(store.keys(), [])
        XCTAssertEqual(model.tasks, [])
    }

    func testTheAppearanceRowSavesTheChoiceAndAResetBringsSystemBack() throws {
        XCTAssertEqual(model.appearance, .system)
        XCTAssertNil(try store.text(forKey: StoredKey.appearance.rawKey))
        sink.events = []

        model.setAppearance(.light)
        XCTAssertEqual(model.appearance, .light)
        XCTAssertEqual(try store.text(forKey: StoredKey.appearance.rawKey), "\"light\"")
        model.setAppearance(.dark)
        XCTAssertEqual(try store.text(forKey: StoredKey.appearance.rawKey), "\"dark\"")
        XCTAssertEqual(AppearanceChoice.read(in: store), .dark)
        model.setAppearance(.system)
        XCTAssertEqual(try store.text(forKey: StoredKey.appearance.rawKey), "\"system\"")
        XCTAssertTrue(sink.events.isEmpty, "the Appearance row sends no event")

        try store.setText("\"light\"", forKey: StoredKey.appearance.rawKey, origin: .native)
        XCTAssertEqual(model.appearance, .light)

        model.resetAppData()
        XCTAssertNil(try store.text(forKey: StoredKey.appearance.rawKey))
        XCTAssertEqual(model.appearance, .system)
    }
}

final class SaveRefusalTests: XCTestCase {
    private let suite = "test.tasklock.save-refusal"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var sink: RecordingTelemetrySink!
    private var telemetry: Telemetry!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        sink = RecordingTelemetrySink()
        telemetry = SharedJSON.telemetry(store: store, clock: ManualClock(), transport: FakeCaptureTransport(), sink: sink)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    func testTheMessageFollowsTheStoresCase() {
        XCTAssertEqual(SaveRefusal.message(for: PersistedStore.StoreError.listNotFullyReadable(.tasks, unreadable: 1)), .listNotReadable)
        XCTAssertEqual(SaveRefusal.message(for: PersistedStore.StoreError.listNotFullyReadable(.schedules, unreadable: 0)), .listNotReadable)
        XCTAssertEqual(SaveRefusal.message(for: PersistedStore.StoreError.valueNotReadable(.focus)), .couldNotSave)
        XCTAssertEqual(SaveRefusal.message(for: PersistedStore.StoreError.notOwnedKey("x")), .couldNotSave)
        XCTAssertEqual(SaveRefusal.message(for: PersistedStore.StoreError.useUpdateList(.tasks)), .couldNotSave)
        XCTAssertEqual(SaveRefusal.message(for: URLError(.notConnectedToInternet)), .couldNotSave)
    }

    func testTheNameIsTheCaseAndNeverWhatItCarries() {
        XCTAssertEqual(SaveRefusal.errorKind, "store")
        XCTAssertEqual(SaveRefusal.errorName(for: PersistedStore.StoreError.listNotFullyReadable(.tasks, unreadable: 3)), "list_not_fully_readable")
        XCTAssertEqual(SaveRefusal.errorName(for: PersistedStore.StoreError.valueNotReadable(.focus)), "value_not_readable")
        XCTAssertEqual(SaveRefusal.errorName(for: PersistedStore.StoreError.notOwnedKey("tl_tasks")), "other")
        XCTAssertEqual(SaveRefusal.errorName(for: PersistedStore.StoreError.useUpdateList(.dailies)), "other")
        XCTAssertEqual(SaveRefusal.errorName(for: URLError(.badURL)), "other")
        XCTAssertEqual(BackupFailure.errorKind, "backup")
        XCTAssertEqual(BackupFailure.restore, "restore_failed")
        XCTAssertEqual(BackupFailure.importFailed, "import_failed")
    }

    func testARefusalAndABackupFailureAreReportedOnceAKindAndNameASession() {
        XCTAssertNil(telemetry.lastErrorAtMs)
        SaveRefusal.report(PersistedStore.StoreError.listNotFullyReadable(.tasks, unreadable: 1), to: telemetry)
        SaveRefusal.report(PersistedStore.StoreError.listNotFullyReadable(.habits, unreadable: 2), to: telemetry)
        SaveRefusal.report(PersistedStore.StoreError.valueNotReadable(.focus), to: telemetry)
        BackupFailure.report(BackupFailure.importFailed, to: telemetry)
        BackupFailure.report(BackupFailure.importFailed, to: telemetry)
        BackupFailure.report(BackupFailure.restore, to: telemetry)

        XCTAssertEqual(sink.events.map(\.event), ["app_error", "app_error", "app_error", "app_error"])
        XCTAssertEqual(sink.events.map { $0.props["kind"] }, [.string("store"), .string("store"), .string("backup"), .string("backup")])
        XCTAssertEqual(sink.events.map { $0.props["name"] }, [.string("list_not_fully_readable"), .string("value_not_readable"), .string("import_failed"), .string("restore_failed")])
        for event in sink.events {
            XCTAssertNil(event.props["key"], "no stored key is sent")
            XCTAssertNil(event.props["unreadable"], "no count is sent")
        }
        XCTAssertNotNil(telemetry.lastErrorAtMs, "the review prompt's error reading")
    }
}
