import Foundation
import XCTest
import TaskLockKit

/// `TrialReminderScheduler` makes the device match the decision (roadmap
/// P2-05b, plan section 4.3): the request and the record it leaves for each
/// decision, the permission ask and its event, and that one decision runs at a
/// time. The decisions themselves are `TrialReminderTests`' business; a
/// notification center that only records stands in for iOS's.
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
        // The launch's own two events are Telemetry's business (TelemetryTests); these tests read what came after.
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

    /// A 7-day trial bought now that will renew.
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

    // MARK: The decisions

    func testScheduleAddsTheRequestAndWritesTheRecord() async throws {
        center.status = .granted
        let decision = await scheduler.reconcile(subscription: trial)
        guard case .schedule(let wanted) = decision else { return XCTFail("expected schedule, got \(decision)") }
        // The reminder day is day 5: four days after the start day, at 10:00 local.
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
        // The reminder's events are the permission ask's alone.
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

    func testKeepIgnoresThePermissionBecauseIosThenSimplyDoesNotShowIt() async {
        center.status = .granted
        _ = await scheduler.reconcile(subscription: trial)
        // The permission is taken away afterwards (denied in Settings).
        center.status = .denied
        let decision = await scheduler.reconcile(subscription: trial)
        if case .keep = decision {} else { return XCTFail("expected keep, got \(decision)") }
        XCTAssertEqual(center.schedules, 1)
        XCTAssertEqual(center.cancels, 0)
        XCTAssertNotNil(record)
    }

    func testCancelRemovesTheRequestEvenWithNoRecord() async throws {
        center.status = .granted
        // A request left over from a record that is gone (Clear data).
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
        // The same trial seen on its billing day.
        clock.advance(days: 7.5)
        var later = trial
        later.startedAt = clock.now.timeIntervalSince1970 * 1000 - TrialTimeline.dayMs * 7.5
        later.endsAt = clock.now.timeIntervalSince1970 * 1000 + 1000
        let decision = await scheduler.reconcile(subscription: later)
        XCTAssertEqual(decision, .cancel)
        // A restore on day 6: the reminder's time has passed, so none is scheduled.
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
            // Whatever was on record goes, and nothing is added: nothing may be promised that will not be delivered.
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
        // The next decision tries again.
        _ = await scheduler.reconcile(subscription: trial)
        XCTAssertEqual(center.schedules, 1)
        XCTAssertNotNil(record)
    }

    func testTheReminderFollowsTheSystemPermissionAndNotTheRemindersSwitch() async throws {
        center.status = .granted
        // The in-app switch for task reminders is off; the trial reminder is still scheduled.
        try store.setText("false", forKey: StoredKey.notificationsEnabled.rawKey, origin: .web)
        _ = await scheduler.reconcile(subscription: trial)
        XCTAssertEqual(center.schedules, 1)
        XCTAssertEqual(try store.text(forKey: StoredKey.notificationsEnabled.rawKey), "false")
        XCTAssertNotNil(record)
    }

    // MARK: One decision at a time

    func testACallThatArrivesDuringADecisionMakesItRunAgainWithTheNewestState() async throws {
        center.status = .granted
        center.holdNextStatus = true
        let first = Task { await self.scheduler.reconcile(subscription: self.trial) }
        // The first decision is now waiting inside the center.
        while center.gate == nil { await Task.yield() }
        let during = await scheduler.reconcile(subscription: nil)
        XCTAssertEqual(during, .cancel, "A caller during a decision gets the last one's answer")
        XCTAssertEqual(center.schedules, 0)
        center.release()
        let final = await first.value
        XCTAssertEqual(final, .cancel, "The newest state had the last word")
        // The run in flight added its request before the rerun; the rerun removed it, so nothing is pending or on record.
        XCTAssertEqual(center.schedules, 1)
        XCTAssertEqual(center.cancels, 1)
        XCTAssertNil(center.pending[TrialReminder.id])
        XCTAssertNil(try store.text(forKey: StoredKey.trialReminder.rawKey))
    }

    // MARK: The permission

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
        // A second ask after a grant returns the earlier answer without a dialog, and sends nothing.
        _ = await scheduler.askPermission()
        XCTAssertEqual(center.authorizationRequests, 1)
        XCTAssertEqual(sink.events.count, 1)
        // Nor after a denial.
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

/// The notification center as a record: what was asked of it, and what is pending.
@MainActor
private final class FakeReminderCenter: ReminderCenter {
    var status: TrialReminder.Permission = .prompt
    /// What `requestAuthorization` will answer; nil: the center fails.
    var answer: TrialReminder.Permission? = .granted
    var pending: [String: TrialReminderContent] = [:]
    var scheduledAt: [String: Double] = [:]
    var cancels = 0
    var schedules = 0
    var authorizationRequests = 0
    var refuseNext = false
    /// Holds the next status read inside the center until `release()`.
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
