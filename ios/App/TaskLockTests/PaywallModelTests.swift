import Foundation
import XCTest
import TaskLockKit

/// `PaywallModel` holds the screen's rules (roadmap P2-05b, plan section 4)
/// over a store that only records: the states of the body, the double-tap
/// guard, the silent cancel, the sticky pending flag, the confirmation and
/// its reminder line, and how the cover resolves.
@MainActor
final class PaywallModelTests: XCTestCase {
    private let suite = "test.tasklock.paywall-model.scheduler"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var clock: ManualClock!
    private var sink: RecordingTelemetrySink!
    private var telemetry: Telemetry!
    private var center: RecordingReminderCenter!
    private var reminders: TrialReminderScheduler!
    private var fake: FakePaywallStore!
    private var resolutions: [PaywallActions.Resolution] = []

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
        center = RecordingReminderCenter()
        center.status = .granted
        let storeForScheduler = self.store!
        let telemetryForScheduler = self.telemetry!
        let centerForScheduler = self.center!
        reminders = TrialReminderScheduler(store: storeForScheduler, center: centerForScheduler, telemetry: telemetryForScheduler, now: { clock.now }) { _, timeline in
            TrialReminderContent.make(timeline: timeline, premiumName: "App Premium", product: nil)
        }
        fake = FakePaywallStore()
        fake.packages = [monthly, annual()]
        resolutions = []
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private var transport: FakeCaptureTransport!

    // MARK: Fixtures

    private func annual(trial: Bool = true) -> PaywallPackage {
        PaywallPackage(
            identifier: "$rc_annual", packageType: "ANNUAL",
            product: PaywallProduct(
                identifier: "tasklock_premium_annual", title: "Plan", priceString: "$29.99", price: 29.99, subscriptionPeriod: "P1Y",
                introPrice: trial ? PaywallIntroPrice(price: 0, priceString: "$0.00", cycles: 1, periodUnit: "DAY", periodNumberOfUnits: 7) : nil
            )
        )
    }

    private var monthly: PaywallPackage {
        PaywallPackage(
            identifier: "$rc_monthly", packageType: "MONTHLY",
            product: PaywallProduct(identifier: "tasklock_premium_monthly", title: nil, priceString: "$4.99", price: 4.99, subscriptionPeriod: "P1M", introPrice: nil)
        )
    }

    private var weekly: PaywallPackage {
        PaywallPackage(identifier: "$rc_weekly", packageType: "WEEKLY", product: PaywallProduct(identifier: "w", title: nil, priceString: "$1.99", price: 1.99, subscriptionPeriod: "P1W", introPrice: nil))
    }

    /// A 7-day trial that started now and will renew.
    private var trialSubscription: TrialReminder.Subscription {
        let start = clock.now.timeIntervalSince1970 * 1000
        return TrialReminder.Subscription(
            active: true, trial: true, willRenew: true, startedAt: start, endsAt: start + TrialTimeline.dayMs * 7,
            ownership: .purchased, productIdentifier: "tasklock_premium_annual"
        )
    }

    private var paidSubscription: TrialReminder.Subscription {
        let start = clock.now.timeIntervalSince1970 * 1000
        return TrialReminder.Subscription(active: true, trial: false, willRenew: true, startedAt: start, endsAt: start + TrialTimeline.dayMs * 365, ownership: .purchased)
    }

    /// Makes the store answer like RevenueCat would once a purchase or a restore unlocked Premium.
    private func unlock(_ subscription: @escaping @MainActor () -> TrialReminder.Subscription) {
        fake.onPurchase = { [weak self] in
            guard let self else { return }
            self.fake.unlock(subscription())
        }
        fake.onRestore = { [weak self] in
            guard let self else { return }
            self.fake.unlock(subscription())
        }
    }

    private func makeModel(source: String = "settings", trigger: String = "user", withoutLocking: String? = nil, itemType: String? = nil) -> PaywallModel {
        let fake = self.fake!
        let reminders = self.reminders!
        let telemetry = self.telemetry!
        let clock = self.clock!
        let model = PaywallModel(
            request: PaywallModel.Request(source: source, trigger: trigger, itemType: itemType, throttled: 2, sessionViews: 1, withoutLockingLabel: withoutLocking),
            store: fake, reminders: reminders, telemetry: telemetry, now: { clock.now }
        )
        model.onClose = { [weak self] resolution in
            self?.resolutions.append(resolution)
        }
        return model
    }

    private var events: [String] { sink.events.map(\.event) }

    // MARK: The states of the body

    func testLoadingUnavailableAndReady() {
        fake.packages = []
        let model = makeModel()
        fake.answered = false
        XCTAssertEqual(model.plans, .loading)
        fake.answered = true
        fake.offeringsLoading = true
        XCTAssertEqual(model.plans, .loading)
        fake.offeringsLoading = false
        // Answered, and nothing came (after the three attempts, or in a build with no store to ask).
        XCTAssertEqual(model.plans, .unavailable)
        fake.offeringsFailed = true
        XCTAssertEqual(model.plans, .unavailable)
        fake.packages = [monthly]
        XCTAssertEqual(model.plans, .ready)
        XCTAssertTrue(model.canPurchase)
    }

    func testPlansAreOrderedAnnualFirstAndTheAnnualIsSelected() {
        fake.packages = [weekly, monthly, annual()]
        let model = makeModel()
        XCTAssertEqual(model.packages.map(\.identifier), ["$rc_annual", "$rc_monthly", "$rc_weekly"])
        XCTAssertEqual(model.selected?.identifier, "$rc_annual")
        // An offering with only a monthly plan works too (D5).
        fake.packages = [monthly]
        XCTAssertEqual(model.selected?.identifier, "$rc_monthly")
        fake.packages = [weekly, monthly, annual()]
        model.select(weekly)
        XCTAssertEqual(model.selected?.identifier, "$rc_weekly")
        // A row that is not offered cannot be selected.
        model.select(PaywallPackage(identifier: "gone", packageType: nil, product: weekly.product))
        XCTAssertEqual(model.selected?.identifier, "$rc_weekly")
    }

    func testTheTimelineCardIsOnlyForAFreeTrialThisAppleIDCanStillGet() {
        fake.packages = [monthly, annual(trial: true)]
        let model = makeModel()
        XCTAssertNil(model.previewTimeline, "Not checked yet: nothing is promised")
        fake.introEligibility = ["tasklock_premium_annual": .eligible]
        XCTAssertEqual(model.previewTimeline?.totalDays, 7)
        XCTAssertEqual(model.previewTimeline?.reminderDayIndex, 4)
        XCTAssertEqual(model.previewTimeline?.dayNumber, 1)
        fake.introEligibility["tasklock_premium_annual"] = .ineligible
        XCTAssertNil(model.previewTimeline)
        fake.introEligibility["tasklock_premium_annual"] = .unknown
        XCTAssertNil(model.previewTimeline)
        fake.introEligibility["tasklock_premium_annual"] = .eligible
        model.select(monthly)
        XCTAssertNil(model.previewTimeline, "The selected plan has no trial")
        model.select(weekly)
        fake.packages.append(weekly)
        model.select(weekly)
        XCTAssertNil(model.previewTimeline)
    }

    func testAppearTracksTheViewOnceAndAsksAgain() async {
        fake.packages = [annual()]
        let model = makeModel(source: "stats", trigger: "user", withoutLocking: "Add without locking")
        model.appear()
        model.appear()
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(events, ["paywall_viewed"])
        let props = sink.events[0].props
        XCTAssertEqual(props["source"], .string("stats"))
        XCTAssertEqual(props["trigger"], .string("user"))
        XCTAssertEqual(props["throttled"], .number(2))
        XCTAssertEqual(props["session_views"], .number(1))
        XCTAssertNil(props["item_type"])
        XCTAssertEqual(fake.eligibilityChecks, 1)
        // The plans are there: nothing is read again.
        XCTAssertEqual(fake.fetches, 0)
    }

    func testAppearReadsThePlansAgainWhenLaunchFoundNone() async {
        fake.packages = []
        fake.answered = true
        let model = makeModel()
        model.appear()
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(fake.fetches, 1)
    }

    // MARK: Purchase

    func testAPurchaseThatStartsATrialShowsTheConfirmationAndDoneConverts() async {
        fake.packages = [monthly, annual()]
        fake.purchaseResults = [.init(outcome: .trial)]
        unlock { [weak self] in self?.trialSubscription ?? TrialReminder.Subscription.none }
        let model = makeModel()
        model.appear()
        await model.purchase()
        XCTAssertEqual(fake.purchases, ["$rc_annual"], "The annual row is the one selected when the paywall opens")
        XCTAssertEqual(model.confirmation?.started, .trial)
        XCTAssertEqual(model.confirmation?.timeline?.totalDays, 7)
        XCTAssertFalse(model.busy)
        XCTAssertNil(model.notice)
        XCTAssertTrue(resolutions.isEmpty, "The cover stays until Done")
        // The reminder was decided at once: granted, so it is promised.
        if case .promised = model.confirmationReminder {} else { return XCTFail("expected a promised reminder, got \(model.confirmationReminder)") }
        model.done()
        XCTAssertEqual(resolutions, [PaywallActions.Resolution(outcome: .converted)])
        model.done()
        model.close()
        XCTAssertEqual(resolutions.count, 1, "The cover resolves once")
    }

    func testAPaidPurchaseShowsTheConfirmationWithoutATrial() async {
        fake.purchaseResults = [.init(outcome: .purchased)]
        unlock { [weak self] in self?.paidSubscription ?? TrialReminder.Subscription.none }
        let model = makeModel()
        await model.purchase()
        XCTAssertEqual(model.confirmation, PaywallModel.Confirmation(started: .purchased, timeline: nil))
        XCTAssertEqual(model.confirmationReminder, .none)
    }

    func testACancelledPurchaseIsSilent() async {
        fake.purchaseResults = [.init(outcome: .cancelled, code: "1")]
        let model = makeModel()
        await model.purchase()
        XCTAssertNil(model.notice)
        XCTAssertNil(model.confirmation)
        XCTAssertFalse(model.busy)
        XCTAssertFalse(model.pendingPurchase)
        XCTAssertTrue(resolutions.isEmpty)
        // The button can be tapped again.
        await model.purchase()
        XCTAssertEqual(fake.purchases.count, 2)
    }

    func testAPendingPurchaseIsInformationAndStaysOpen() async {
        fake.purchaseResults = [.init(outcome: .pending, code: "20", message: PaywallMessage("your.purchase.is.waiting.for.approval.for"))]
        let model = makeModel()
        await model.purchase()
        XCTAssertEqual(model.notice, .info(PaywallMessage("your.purchase.is.waiting.for.approval.for")))
        XCTAssertTrue(model.pendingPurchase)
        XCTAssertNil(model.confirmation)
        XCTAssertTrue(resolutions.isEmpty)
        // The flag is sticky: a later close never leads into the dismiss-reason question.
        fake.purchaseResults = [.init(outcome: .cancelled, code: "1")]
        await model.purchase()
        XCTAssertTrue(model.pendingPurchase)
        model.close()
        XCTAssertEqual(resolutions, [PaywallActions.Resolution(outcome: .dismissed, via: .close, purchaseInFlight: false, purchasePending: true)])
    }

    func testAFailedPurchaseIsAnErrorInPlaceAndTheButtonWorksAgain() async {
        let offline = PaywallMessage("you.appear.to.be.offline.check.your")
        fake.purchaseResults = [.init(outcome: .failed, code: "35", message: offline)]
        let model = makeModel()
        await model.purchase()
        XCTAssertEqual(model.notice, .error(offline))
        XCTAssertFalse(model.busy)
        XCTAssertTrue(resolutions.isEmpty)
        fake.purchaseResults = [.init(outcome: .purchased)]
        unlock { [weak self] in self?.paidSubscription ?? TrialReminder.Subscription.none }
        await model.purchase()
        XCTAssertNil(model.notice)
        XCTAssertEqual(model.confirmation?.started, .purchased)
    }

    // MARK: Restore

    func testARestoreThatFindsASubscriptionConfirmsWithItsTrial() async {
        fake.restoreResults = [.init(outcome: .restored, message: PaywallMessage("premium.restored"))]
        unlock { [weak self] in self?.trialSubscription ?? TrialReminder.Subscription.none }
        let model = makeModel()
        await model.restore()
        XCTAssertEqual(model.confirmation?.started, .restored)
        XCTAssertEqual(model.confirmation?.timeline?.totalDays, 7)
        XCTAssertFalse(model.busy)
    }

    func testARestoreThatFindsNothingIsInformationAndAFailureIsAnError() async {
        fake.restoreResults = [.init(outcome: .nothingToRestore, message: PaywallMessage("no.active.subscription.was.found.for.this"))]
        let model = makeModel()
        await model.restore()
        XCTAssertEqual(model.notice, .info(PaywallMessage("no.active.subscription.was.found.for.this")))
        XCTAssertNil(model.confirmation)
        let failed = PaywallMessage("purchases.couldn.t.be.restored.please.try", ["code": "2"])
        fake.restoreResults = [.init(outcome: .failed, code: "2", message: failed)]
        await model.restore()
        XCTAssertEqual(model.notice, .error(failed))
        XCTAssertTrue(resolutions.isEmpty)
    }

    // MARK: The double-tap guard and Close while an action runs

    func testTheGateAdmitsOneStoreActionAndCloseStillWorks() async {
        fake.purchaseResults = [.init(outcome: .trial)]
        unlock { [weak self] in self?.trialSubscription ?? TrialReminder.Subscription.none }
        fake.shouldHold = true
        let model = makeModel()
        model.appear()
        let first = Task { await model.purchase() }
        while fake.held == nil { await Task.yield() }
        XCTAssertEqual(model.running, .purchase)
        XCTAssertTrue(model.busy)
        // A second tap, a restore and a row tap are ignored while the gate is taken.
        await model.purchase()
        await model.restore()
        model.select(monthly)
        XCTAssertEqual(fake.purchases.count, 1)
        XCTAssertEqual(fake.restores, 0)
        XCTAssertEqual(model.selected?.identifier, "$rc_annual")
        // Close is not: the resolution says a purchase was in flight, so no dismiss-reason question follows.
        model.close()
        XCTAssertEqual(resolutions, [PaywallActions.Resolution(outcome: .dismissed, via: .close, purchaseInFlight: true, purchasePending: false)])
        fake.release()
        await first.value
        // The result after Close shows nothing and resolves nothing more.
        XCTAssertNil(model.confirmation)
        XCTAssertNil(model.notice)
        XCTAssertFalse(model.busy)
        XCTAssertEqual(resolutions.count, 1)
        model.done()
        model.close()
        XCTAssertEqual(resolutions.count, 1)
    }

    func testEventsOfTheActionsTheGateAdmitted() async {
        fake.purchaseResults = [.init(outcome: .cancelled, code: "1")]
        fake.restoreResults = [.init(outcome: .nothingToRestore, message: PaywallMessage("no.active.subscription.was.found.for.this"))]
        let model = makeModel()
        await model.purchase()
        await model.restore()
        XCTAssertEqual(events, ["purchase_started", "restore_started"])
        XCTAssertEqual(sink.events[0].props["package"], .string("ANNUAL"))
    }

    // MARK: The events' properties (the final audit's F13)

    /// What every event of these tests carries besides its own: the cohort, the plan as last read and the build context (`TelemetryTests` holds how they are made).
    private var common: [String: TelemetryProp] {
        [
            "install_week": .string(TelemetryBuckets.isoWeek(TelemetryBuckets.localDay(clock.now)) ?? ""),
            "days_since_install": "0",
            "plan": "unknown",
            "build": "42",
            "ios_major": "26",
            "distribution": "appstore",
        ]
    }

    /// Each paywall event carries exactly what `docs/telemetry.md` lists for it, over the properties every event carries, whatever else is known.
    func testEachPaywallEventCarriesExactlyItsOwnPropertiesOverTheCommonOnes() async {
        fake.purchaseResults = [.init(outcome: .cancelled, code: "1")]
        fake.restoreResults = [.init(outcome: .nothingToRestore, message: PaywallMessage("no.active.subscription.was.found.for.this"))]
        let model = makeModel(source: "daily", trigger: "limit", itemType: "task")
        model.appear()
        model.select(monthly)
        await model.purchase()
        await model.restore()
        model.close()

        XCTAssertEqual(events, ["paywall_viewed", "purchase_started", "restore_started", "paywall_dismissed"])
        XCTAssertEqual(
            sink.events[0].props,
            common.merging(["source": "daily", "trigger": "limit", "throttled": .number(2), "session_views": .number(1), "item_type": "task"]) { _, theirs in theirs }
        )
        // The plan that was selected when the button was tapped, as its type in upper case.
        XCTAssertEqual(sink.events[1].props, common.merging(["package": "MONTHLY"]) { _, theirs in theirs })
        // The restore has no property of its own.
        XCTAssertEqual(sink.events[2].props, common)
        XCTAssertEqual(sink.events[3].props, common.merging(["source": "daily", "trigger": "limit", "via": "close"]) { _, theirs in theirs })
    }

    /// The limit's way out and a missing item type: the same dismiss event with its own `via`, and no `item_type` at all when the request has none.
    func testTheDismissEventNamesTheWayOutAndLeavesOutAnUnknownItemType() {
        let model = makeModel(source: "locking", trigger: "limit", withoutLocking: "Add without locking")
        model.continueWithoutLocking()
        XCTAssertEqual(events, ["paywall_dismissed"])
        XCTAssertEqual(sink.events[0].props, common.merging(["source": "locking", "trigger": "limit", "via": "without_locking"]) { _, theirs in theirs })
        XCTAssertNil(sink.events[0].props["item_type"])
    }

    /// A cover that converted is not dismissed: Close is refused on the confirmation, so no dismiss event goes out, and a request without an item type sends no `item_type` property.
    func testAConvertedCoverSendsNoDismissEvent() async {
        fake.purchaseResults = [.init(outcome: .purchased)]
        unlock { [weak self] in self?.paidSubscription ?? TrialReminder.Subscription.none }
        let model = makeModel(source: "stats", trigger: "user")
        model.appear()
        XCTAssertNil(sink.events[0].props["item_type"])
        await model.purchase()
        model.close()
        XCTAssertEqual(events, ["paywall_viewed", "purchase_started"])
        model.done()
        XCTAssertEqual(resolutions, [PaywallActions.Resolution(outcome: .converted)])
        XCTAssertTrue(model.confirmation != nil)
        model.close()
        XCTAssertEqual(events.count, 2, "Closed as converted: no paywall_dismissed")
    }

    // MARK: Premium arriving while the cover is open

    func testPremiumArrivingWhileOpen() async {
        fake.packages = [annual(), monthly]
        fake.purchaseResults = [.init(outcome: .trial)]
        unlock { [weak self] in self?.trialSubscription ?? TrialReminder.Subscription.none }
        let model = makeModel()
        // Nothing arrived: nothing happens.
        model.premiumArrived()
        XCTAssertTrue(resolutions.isEmpty)
        // A paid subscription arriving (an Ask to Buy approval): the cover closes as converted at once.
        fake.isPremium = true
        fake.subscription = paidSubscription
        model.premiumArrived()
        XCTAssertEqual(resolutions, [PaywallActions.Resolution(outcome: .converted)])

        // A trial arriving: the confirmation, so the reminder can be offered.
        let second = makeModel()
        fake.subscription = trialSubscription
        fake.plan = "trial"
        second.premiumArrived()
        XCTAssertEqual(second.confirmation?.started, .trial)
        XCTAssertEqual(second.confirmation?.timeline?.totalDays, 7)
        XCTAssertEqual(resolutions.count, 1)
        second.done()
        XCTAssertEqual(resolutions.count, 2)
        XCTAssertEqual(resolutions.last, PaywallActions.Resolution(outcome: .converted))

        // Our own purchase that is running brings its own confirmation when it returns.
        fake.isPremium = false
        fake.subscription = nil
        fake.plan = "free"
        fake.purchaseResults = [.init(outcome: .purchased)]
        unlock { [weak self] in self?.paidSubscription ?? TrialReminder.Subscription.none }
        fake.shouldHold = true
        let third = makeModel()
        let running = Task { await third.purchase() }
        while fake.held == nil { await Task.yield() }
        third.premiumArrived()
        XCTAssertTrue(resolutions.count == 2, "Not closed by the arrival")
        XCTAssertNil(third.confirmation)
        fake.release()
        await running.value
        XCTAssertEqual(third.confirmation?.started, .purchased)
    }

    /// Review 6236089994, finding 2: the cover settles once. Premium arriving under the in-cover Safari (the terms link) resolves converted at once; a settle attempt racing the dismissal — a tap, a Done, another arrival — adds nothing, so the presenter's dismissal completion (`onGone`) runs once, after the paywall is truly gone.
    func testACoverResolvedUnderItsTermsPageStaysSettled() {
        fake.isPremium = true
        fake.subscription = paidSubscription
        let model = makeModel()
        model.premiumArrived()
        XCTAssertEqual(resolutions, [PaywallActions.Resolution(outcome: .converted)])
        // A tap racing the dismissal, "Done", and the arrival again: still the one resolution.
        model.close()
        model.done()
        model.premiumArrived()
        XCTAssertEqual(resolutions.count, 1)
    }

    // MARK: How the cover resolves

    func testCloseAndTheLimitsWayOutResolveOnceEach() {
        let model = makeModel(source: "locking", trigger: "limit", withoutLocking: "Add without locking")
        XCTAssertTrue(model.isLimit)
        model.continueWithoutLocking()
        XCTAssertEqual(resolutions, [PaywallActions.Resolution(outcome: .dismissed, via: .withoutLocking, purchaseInFlight: false, purchasePending: false)])
        XCTAssertEqual(events, ["paywall_dismissed"])
        XCTAssertEqual(sink.events[0].props["via"], .string("without_locking"))
        XCTAssertEqual(sink.events[0].props["trigger"], .string("limit"))
        model.close()
        // A second tap around the dismissal: no event, no resolution (the web layer would otherwise count two).
        model.continueWithoutLocking()
        XCTAssertEqual(resolutions.count, 1)
        XCTAssertEqual(events.count, 1)

        let plain = makeModel(source: "first_unlock", trigger: "proactive")
        XCTAssertFalse(plain.isLimit)
        plain.continueWithoutLocking()
        XCTAssertTrue(resolutions.count == 1, "Only a limit has a way out")
        plain.close()
        XCTAssertEqual(resolutions.last, PaywallActions.Resolution(outcome: .dismissed, via: .close, purchaseInFlight: false, purchasePending: false))
        XCTAssertEqual(events.last, "paywall_dismissed")
        XCTAssertEqual(sink.events.last?.props["via"], .string("close"))
    }

    func testTheRequestIsThePayloadWithoutItsFunction() {
        let payload: [String: Any] = [
            "source": "stats", "trigger": "user", "itemType": "habit", "throttled": 0, "sessionViews": 3,
            "withoutLocking": ["label": "Add “Read” without locking"],
        ]
        XCTAssertEqual(
            PaywallModel.Request(payload: payload),
            PaywallModel.Request(source: "stats", trigger: "user", itemType: "habit", throttled: 0, sessionViews: 3, withoutLockingLabel: "Add “Read” without locking")
        )
        let noSource: [String: Any] = ["trigger": "user"]
        XCTAssertNil(PaywallModel.Request(payload: noSource))
        XCTAssertNil(PaywallModel.Request(payload: nil))
        let least: [String: Any] = ["source": "settings", "trigger": "user"]
        XCTAssertEqual(PaywallModel.Request(payload: least), PaywallModel.Request(source: "settings", trigger: "user"))
    }

    // MARK: The reminder line and the ask

    func testTheReminderLineFollowsThePermission() async throws {
        // Two purchases: one for each permission the line is read under.
        fake.purchaseResults = [.init(outcome: .trial), .init(outcome: .trial)]
        unlock { [weak self] in self?.trialSubscription ?? TrialReminder.Subscription.none }

        // Denied: nothing is promised; the safe deadline is named instead.
        center.status = .denied
        let denied = makeModel()
        await denied.purchase()
        guard case .off(let record) = denied.confirmationReminder else { return XCTFail("expected the off line, got \(denied.confirmationReminder)") }
        XCTAssertEqual(record.remindAt, try XCTUnwrap(denied.confirmation?.timeline?.reminderAt))

        // Not asked yet: the row carries the button; Allow shows the system dialog once and schedules.
        center.status = .prompt
        let prompt = makeModel()
        await prompt.purchase()
        XCTAssertEqual(prompt.reminderPermission, .prompt)
        guard case .askable(let remindAt) = prompt.confirmationReminder else { return XCTFail("expected an askable reminder, got \(prompt.confirmationReminder)") }
        XCTAssertEqual(remindAt, record.remindAt)
        center.answer = .granted
        await prompt.askReminderPermission()
        XCTAssertEqual(center.authorizationRequests, 1)
        XCTAssertEqual(prompt.reminderPermission, .granted)
        XCTAssertEqual(prompt.confirmationReminder, .promised(remindAt))
        // A second tap after the grant: no dialog, and no second event.
        await prompt.askReminderPermission()
        XCTAssertEqual(center.authorizationRequests, 1)
        XCTAssertEqual(sink.events.filter { $0.event == "notification_permission_result" }.count, 1)
        let answer = try XCTUnwrap(sink.events.first { $0.event == "notification_permission_result" }).props
        XCTAssertEqual(answer["result"], .string("granted"))
        XCTAssertEqual(answer["prior"], .string("prompt"))
        XCTAssertEqual(answer["source"], .string("trial_reminder"))
    }

    func testWithoutATrialThereIsNoReminderLine() async {
        fake.purchaseResults = [.init(outcome: .purchased)]
        unlock { [weak self] in self?.paidSubscription ?? TrialReminder.Subscription.none }
        let model = makeModel()
        await model.purchase()
        XCTAssertEqual(model.confirmationReminder, .none)
        await model.askReminderPermission()
        XCTAssertEqual(center.authorizationRequests, 0, "Nothing is asked for outside the reminder rows")
    }

    // MARK: The cover's steps (P3-23)

    func testTheCoverOpensOnTheLeadPageAndGoesOnToThePages() {
        let model = makeModel()
        XCTAssertEqual(model.step, .lead)
        model.showPages()
        XCTAssertEqual(model.step, .pages)
        model.showPages()
        XCTAssertEqual(model.step, .pages)
        XCTAssertEqual(model.headline?.identifier, "$rc_annual", "The card shows the first plan in order")
        XCTAssertEqual(model.otherPackages.map(\.identifier), ["$rc_monthly"])
        XCTAssertTrue(events.isEmpty, "Moving between steps sends nothing")
    }

    func testTheOtherPlansSheetPicksItsPlanAndGivesTheCardsBack() {
        fake.packages = [monthly, annual(), weekly]
        let model = makeModel()
        model.showPages()
        model.otherPlansShown(true)
        XCTAssertEqual(model.selected?.identifier, "$rc_monthly", "The sheet opens on its first plan")
        model.select(weekly)
        model.otherPlansShown(true)
        XCTAssertEqual(model.selected?.identifier, "$rc_weekly", "A plan picked in the sheet stays while it is open")
        model.otherPlansShown(false)
        XCTAssertEqual(model.selected?.identifier, "$rc_annual", "Closed, the pinned pill buys the card's plan again")
    }

    func testStartWithATrialAndAnAskablePermissionStopsAtTheReminderStep() async {
        fake.introEligibility = ["tasklock_premium_annual": .eligible]
        center.status = .prompt
        await reminders.refreshPermission()
        let model = makeModel()
        model.showPages()
        XCTAssertNotNil(model.reminderStepTimeline)
        await model.start()
        XCTAssertEqual(model.step, .reminder)
        XCTAssertTrue(fake.purchases.isEmpty)
        XCTAssertFalse(events.contains("purchase_started"))
    }

    func testContinueAsksThenPurchasesOnce() async {
        fake.introEligibility = ["tasklock_premium_annual": .eligible]
        fake.purchaseResults = [.init(outcome: .cancelled, code: "1")]
        center.status = .prompt
        center.answer = .denied
        await reminders.refreshPermission()
        let model = makeModel()
        model.showPages()
        await model.start()
        await model.continueFromReminder()
        XCTAssertEqual(center.authorizationRequests, 1)
        XCTAssertEqual(fake.purchases, ["$rc_annual"])
        XCTAssertEqual(events.filter { $0 == "purchase_started" }.count, 1)
        XCTAssertEqual(model.step, .pages, "A cancelled App Store sheet leaves the pages, nothing red")
        XCTAssertNil(model.notice)
        // Off the reminder step, Continue does nothing.
        await model.continueFromReminder()
        XCTAssertEqual(fake.purchases.count, 1)
    }

    func testStartWithoutATrialOrWithNotificationsOffPurchasesAtOnce() async {
        // No trial confirmed.
        fake.purchaseResults = [.init(outcome: .cancelled, code: "1"), .init(outcome: .cancelled, code: "1")]
        center.status = .prompt
        await reminders.refreshPermission()
        let plain = makeModel()
        plain.showPages()
        await plain.start()
        XCTAssertEqual(plain.step, .pages)
        XCTAssertEqual(fake.purchases, ["$rc_annual"])
        // A confirmed trial, but notifications are off: no reminder can come.
        fake.introEligibility = ["tasklock_premium_annual": .eligible]
        center.status = .denied
        await reminders.refreshPermission()
        let granted = makeModel()
        granted.showPages()
        XCTAssertNil(granted.reminderStepTimeline)
        await granted.start()
        XCTAssertEqual(fake.purchases, ["$rc_annual", "$rc_annual"])
        XCTAssertEqual(center.authorizationRequests, 0)
    }

    func testTheReminderStepOffersTheLeadAndKeepsItOnContinue() async throws {
        fake.introEligibility = ["tasklock_premium_annual": .eligible]
        fake.purchaseResults = [.init(outcome: .cancelled, code: "1")]
        center.status = .granted
        await reminders.refreshPermission()
        let model = makeModel()
        model.showPages()
        model.pageShown("plan")
        model.pageShown("plan")
        model.pageShown("week")
        await model.start()
        XCTAssertEqual(model.step, .reminder, "Allowed already: the step still comes, for the choice")
        XCTAssertEqual(model.reminderChoices.map(\.daysBefore), [2, 3])
        XCTAssertEqual(model.reminderLead, 3)
        XCTAssertEqual(model.reminderStepTimeline?.reminderDayIndex, 4)
        model.chooseReminderLead(2)
        XCTAssertEqual(model.reminderLead, 2)
        XCTAssertEqual(model.reminderStepTimeline?.reminderDayIndex, 5)
        XCTAssertEqual(reminders.lead, 3, "Not kept before Continue")
        await model.continueFromReminder()
        XCTAssertEqual(reminders.lead, 2)
        XCTAssertEqual(center.authorizationRequests, 0, "No dialog once iOS was asked")
        XCTAssertEqual(fake.purchases, ["$rc_annual"])
        let pages = sink.events.filter { $0.event == "paywall_page_viewed" }
        XCTAssertEqual(pages.map { $0.props["page"] }, [.string("plan"), .string("week"), .string("reminder")])
        XCTAssertEqual(pages.first?.props["source"], .string("settings"))
        XCTAssertEqual(pages.first?.props["trigger"], .string("user"))
    }

    func testACloseOnTheReminderStepIsACloseAndBuysNothing() async {
        fake.introEligibility = ["tasklock_premium_annual": .eligible]
        center.status = .prompt
        await reminders.refreshPermission()
        let model = makeModel()
        model.showPages()
        await model.start()
        model.close()
        XCTAssertEqual(resolutions, [PaywallActions.Resolution(outcome: .dismissed, via: .close, purchaseInFlight: false, purchasePending: false)])
        let dismissed = sink.events.first { $0.event == "paywall_dismissed" }?.props
        XCTAssertEqual(dismissed?["via"], .string("close"))
        await model.continueFromReminder()
        XCTAssertTrue(fake.purchases.isEmpty, "No App Store sheet after the cover is gone")
    }

    // MARK: The header's count and the limits

    func testTheHeaderCountIsTheLastSevenLocalDays() {
        let days = ["2026-12-06": 3, "2026-12-05": 2, "2026-11-30": 5, "2026-11-29": 7, "2025-12-06": 100]
        XCTAssertEqual(PaywallWeekCount.total(days: days, today: "2026-12-06"), 10)
        XCTAssertEqual(PaywallWeekCount.total(days: [:], today: "2026-12-06"), 0)
        XCTAssertEqual(PaywallWeekCount.total(days: nil, today: "2026-12-06"), 0)
        XCTAssertEqual(PaywallWeekCount.total(days: ["2026-12-06": -4, "2026-12-02": 2_000_000, "bad": 9], today: "2026-12-06"), 1_000_000)
        XCTAssertEqual(PaywallLimits.freeLockingTasksPerDay, 1)
        XCTAssertEqual(PaywallLimits.freeLockingDailies, 1)
        XCTAssertEqual(PaywallLimits.premiumFreezes, 3)
        XCTAssertEqual(PaywallLimits.freeFreezes, 1)
    }

    func testOnlyAUsableKeyTurnsPurchasesOn() {
        XCTAssertTrue(PaywallConfiguration.isUsableKey("appl_000000000000000000000000000"))
        XCTAssertFalse(PaywallConfiguration.isUsableKey(""))
        XCTAssertFalse(PaywallConfiguration.isUsableKey("YOUR_API_KEY"))
        XCTAssertFalse(PaywallConfiguration.isUsableKey(nil))
    }
}

/// The store as a record.
@MainActor
private final class FakePaywallStore: PaywallStore {
    var configured = true
    var answered = true
    var isPremium = false
    var plan = "free"
    var packages: [PaywallPackage] = []
    var offeringsFailed = false
    var offeringsError: String?
    var offeringsLoading = false
    var introEligibility: [String: IntroOfferEligibility] = [:]
    var subscription: TrialReminder.Subscription?
    var purchaseResults: [PurchaseRules.PurchaseResult] = []
    var restoreResults: [PurchaseRules.RestoreResult] = []
    var onPurchase: (@MainActor () -> Void)?
    var onRestore: (@MainActor () -> Void)?
    var shouldHold = false
    private(set) var purchases: [String] = []
    private(set) var restores = 0
    private(set) var fetches = 0
    private(set) var eligibilityChecks = 0
    private(set) var held: CheckedContinuation<Void, Never>?

    func unlock(_ subscription: TrialReminder.Subscription) {
        self.subscription = subscription
        isPremium = true
        plan = subscription.trial ? "trial" : "premium"
    }

    func purchase(identifier: String) async -> PurchaseRules.PurchaseResult {
        purchases.append(identifier)
        onPurchase?()
        if shouldHold {
            shouldHold = false
            await withCheckedContinuation { held = $0 }
        }
        return purchaseResults.isEmpty ? PurchaseRules.PurchaseResult(outcome: .failed, code: "x") : purchaseResults.removeFirst()
    }

    func restore() async -> PurchaseRules.RestoreResult {
        restores += 1
        onRestore?()
        return restoreResults.isEmpty ? PurchaseRules.RestoreResult(outcome: .failed, code: "x") : restoreResults.removeFirst()
    }

    func fetchOfferings() async { fetches += 1 }
    func refreshIntroEligibility() async { eligibilityChecks += 1 }

    /// Lets the held purchase return.
    func release() {
        held?.resume()
        held = nil
    }
}

/// The notification center as a record.
@MainActor
private final class RecordingReminderCenter: ReminderCenter {
    var status: TrialReminder.Permission = .prompt
    var answer: TrialReminder.Permission? = .granted
    var authorizationRequests = 0

    func authorizationStatus() async -> TrialReminder.Permission { status }

    func cancelReminder() async {}

    @discardableResult
    func scheduleReminder(_ content: TrialReminderContent, at remindAt: Double) async -> Bool { true }

    func requestAuthorization() async -> TrialReminder.Permission? {
        authorizationRequests += 1
        guard let answer else { return nil }
        status = answer
        return answer
    }
}
