import Foundation
import XCTest
import TaskLockKit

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
    private var views: PaywallSessionViews!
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
        sink.events = []
        center = RecordingReminderCenter()
        center.status = .granted
        let storeForScheduler = self.store!
        let telemetryForScheduler = self.telemetry!
        let centerForScheduler = self.center!
        reminders = TrialReminderScheduler(store: storeForScheduler, center: centerForScheduler, telemetry: telemetryForScheduler, now: { clock.now }) { _, timeline in
            TrialReminderContent.make(timeline: timeline, premiumName: "App Premium", product: nil)
        }
        views = PaywallSessionViews()
        XCTAssertEqual(views.appeared(), 0)
        fake = FakePaywallStore()
        fake.packages = [monthly, annual()]
        resolutions = []
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private var transport: FakeCaptureTransport!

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

    private func makeModel(source: String = "settings", trigger: String = "user", withoutLocking: String? = nil, itemType: String? = nil, required: Bool = false, patience: TimeInterval = 10) -> PaywallModel {
        let fake = self.fake!
        let reminders = self.reminders!
        let telemetry = self.telemetry!
        let clock = self.clock!
        let model = PaywallModel(
            request: PaywallModel.Request(source: source, trigger: trigger, itemType: itemType, throttled: 2, withoutLockingLabel: withoutLocking, required: required),
            store: fake, reminders: reminders, telemetry: telemetry, views: views, patience: patience, now: { clock.now }
        )
        model.onClose = { [weak self] resolution in
            self?.resolutions.append(resolution)
        }
        return model
    }

    private var events: [String] { sink.events.map(\.event) }

    func testPullingThePaywallDownIsItsCross() {
        let model = makeModel()
        model.appear()
        sink.events = []
        model.pulledDown()
        model.pulledDown()
        XCTAssertEqual(events, ["paywall_dismissed"])
        XCTAssertEqual(resolutions, [PaywallActions.Resolution(outcome: .dismissed, via: .close, purchaseInFlight: false, purchasePending: false)])
    }

    func testPullingTheConfirmationDownIsItsDoneButton() async {
        unlock { self.paidSubscription }
        fake.purchaseResults = [PurchaseRules.PurchaseResult(outcome: .purchased)]
        let model = makeModel()
        model.appear()
        await model.purchase()
        XCTAssertNotNil(model.confirmation)
        sink.events = []
        model.pulledDown()
        XCTAssertEqual(events, [])
        XCTAssertEqual(resolutions, [PaywallActions.Resolution(outcome: .converted)])
    }

    func testOnlyTheFirstRunsPaywallAndTheRequiredOneKeepTheWholeScreen() {
        XCTAssertFalse(makeModel(source: "onboarding", trigger: "proactive").pullsDown)
        XCTAssertFalse(requiredModel().pullsDown)
        for source in ["settings", "header", "locking", "daily", "stats", "first_unlock", "weekly_report"] {
            XCTAssertTrue(makeModel(source: source).pullsDown, source)
        }
    }

    private func requiredModel(patience: TimeInterval = 10) -> PaywallModel {
        makeModel(source: PaywallStructure.requiredSource, trigger: PaywallStructure.afterSetup, required: true, patience: patience)
    }

    func testARequiredPaywallCannotBeClosed() {
        let model = requiredModel()
        model.appear()
        XCTAssertFalse(model.mayContinue)
        model.close()
        model.continueForNow()
        XCTAssertTrue(resolutions.isEmpty)
        XCTAssertFalse(events.contains("paywall_dismissed"))
    }

    func testAnOrdinaryPaywallNeverOffersToContinue() {
        fake.packages = []
        fake.offeringsFailed = true
        XCTAssertFalse(makeModel().mayContinue)
    }

    func testPlansThatDoNotLoadLetARequiredPaywallGo() {
        fake.packages = []
        fake.offeringsFailed = true
        let model = requiredModel()
        XCTAssertTrue(model.mayContinue)
        model.continueForNow()
        XCTAssertEqual(resolutions.map(\.outcome), [.dismissed])
        XCTAssertEqual(resolutions.first?.via, .continueForNow)
        XCTAssertEqual(sink.events.last?.event, "paywall_dismissed")
        XCTAssertEqual(sink.events.last?.props["via"], "continue")
    }

    func testSlowPlansLetARequiredPaywallGo() async {
        fake.packages = []
        fake.offeringsLoading = true
        let model = requiredModel(patience: 0.01)
        model.appear()
        XCTAssertFalse(model.mayContinue)
        for _ in 0..<100 where !model.mayContinue { try? await Task.sleep(for: .milliseconds(20)) }
        XCTAssertTrue(model.mayContinue)
    }

    func testAPendingOrFailedPurchaseLetsARequiredPaywallGo() async {
        for outcome in [PurchaseRules.PurchaseOutcome.pending, .failed] {
            fake.purchaseResults = [PurchaseRules.PurchaseResult(outcome: outcome, code: "x", message: PaywallMessage("the.app.store.ran.into.a.problem"))]
            let model = requiredModel()
            model.appear()
            XCTAssertFalse(model.mayContinue)
            await model.purchase()
            XCTAssertTrue(model.mayContinue)
        }
    }

    func testARequiredPaywallGoesBackOneStep() {
        let model = requiredModel()
        model.appear()
        XCTAssertEqual(model.step, .lead)
        model.showPages()
        XCTAssertEqual(model.step, .pages)
        model.stepBack()
        XCTAssertEqual(model.step, .lead)
        let ordinary = makeModel()
        ordinary.showPages()
        ordinary.stepBack()
        XCTAssertEqual(ordinary.step, .pages)
    }

    func testARequiredPaywallLeavesWhenItIsNoLongerNeeded() {
        let model = requiredModel()
        model.noLongerRequired()
        XCTAssertEqual(resolutions.map(\.outcome), [.dismissed])
        XCTAssertNil(resolutions.first?.via)
        makeModel().noLongerRequired()
        XCTAssertEqual(resolutions.count, 1)
    }

    func testARequiredPaywallSaysWhatHappensAndNamesTheTrialOnlyWhenThereIsOne() {
        XCTAssertEqual(PaywallStructure.requiredBody(trigger: PaywallStructure.afterSetup, trialDays: nil).key, "paywall.required.setup")
        XCTAssertEqual(PaywallStructure.requiredBody(trigger: PaywallStructure.onOpen, trialDays: nil).key, "paywall.required.open")
        XCTAssertTrue(PaywallStructure.requiredBody(trigger: PaywallStructure.afterSetup, trialDays: 7).key.hasPrefix("paywall.required.setup.trial"))
        XCTAssertTrue(PaywallStructure.requiredBody(trigger: PaywallStructure.onOpen, trialDays: 7).key.hasPrefix("paywall.required.open.trial"))
    }

    func testLoadingUnavailableAndReady() {
        fake.packages = []
        let model = makeModel()
        fake.answered = false
        XCTAssertEqual(model.plans, .loading)
        fake.answered = true
        fake.offeringsLoading = true
        XCTAssertEqual(model.plans, .loading)
        fake.offeringsLoading = false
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
        fake.packages = [monthly]
        XCTAssertEqual(model.selected?.identifier, "$rc_monthly")
        fake.packages = [weekly, monthly, annual()]
        model.select(weekly)
        XCTAssertEqual(model.selected?.identifier, "$rc_weekly")
        model.select(PaywallPackage(identifier: "gone", packageType: nil, product: weekly.product))
        XCTAssertEqual(model.selected?.identifier, "$rc_weekly")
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

    func testAppearReadsThePlansOnceMoreWhenOnlyTheLifetimePlanLoaded() async {
        fake.missesCurrentPlans = true
        let model = makeModel()
        XCTAssertEqual(model.plans, .ready, "The plan that loaded stays for sale")
        model.appear()
        model.appear()
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(fake.fetches, 1)
    }

    func testSessionViewsCountsTheCoversThatAppearedWhateverTheirSource() {
        for source in ["onboarding", "weekly_report", "locking", "first_unlock"] {
            let model = makeModel(source: source)
            model.appear()
            model.appear()
            _ = makeModel(source: "daily")
        }
        XCTAssertEqual(events, Array(repeating: "paywall_viewed", count: 4))
        XCTAssertEqual(sink.events.map { $0.props["session_views"] }, [.number(1), .number(2), .number(3), .number(4)])
        XCTAssertEqual(views.count, 5)
    }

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
        await model.purchase()
        await model.restore()
        model.select(monthly)
        XCTAssertEqual(fake.purchases.count, 1)
        XCTAssertEqual(fake.restores, 0)
        XCTAssertEqual(model.selected?.identifier, "$rc_annual")
        model.close()
        XCTAssertEqual(resolutions, [PaywallActions.Resolution(outcome: .dismissed, via: .close, purchaseInFlight: true, purchasePending: false)])
        fake.release()
        await first.value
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

    private var common: [String: TelemetryProp] {
        [
            "install_week": .string(TelemetryBuckets.isoWeek(TelemetryBuckets.localDay(clock.now)) ?? ""),
            "days_since_install": "0",
            "plan": "unknown",
            "paywall_group": "undecided",
            "build": "42",
            "ios_major": "26",
            "distribution": "appstore",
        ]
    }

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
        XCTAssertEqual(sink.events[1].props, common.merging(["package": "MONTHLY"]) { _, theirs in theirs })
        XCTAssertEqual(sink.events[2].props, common)
        XCTAssertEqual(sink.events[3].props, common.merging(["source": "daily", "trigger": "limit", "via": "close"]) { _, theirs in theirs })
    }

    func testTheDismissEventNamesTheWayOutAndLeavesOutAnUnknownItemType() {
        let model = makeModel(source: "locking", trigger: "limit", withoutLocking: "Add without locking")
        model.continueWithoutLocking()
        XCTAssertEqual(events, ["paywall_dismissed"])
        XCTAssertEqual(sink.events[0].props, common.merging(["source": "locking", "trigger": "limit", "via": "without_locking"]) { _, theirs in theirs })
        XCTAssertNil(sink.events[0].props["item_type"])
    }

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

    func testPremiumArrivingWhileOpen() async {
        fake.packages = [annual(), monthly]
        fake.purchaseResults = [.init(outcome: .trial)]
        unlock { [weak self] in self?.trialSubscription ?? TrialReminder.Subscription.none }
        let model = makeModel()
        model.premiumArrived()
        XCTAssertTrue(resolutions.isEmpty)
        fake.isPremium = true
        fake.subscription = paidSubscription
        model.premiumArrived()
        XCTAssertEqual(resolutions, [PaywallActions.Resolution(outcome: .converted)])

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

    func testACoverResolvedUnderItsTermsPageStaysSettled() {
        fake.isPremium = true
        fake.subscription = paidSubscription
        let model = makeModel()
        model.premiumArrived()
        XCTAssertEqual(resolutions, [PaywallActions.Resolution(outcome: .converted)])
        model.close()
        model.done()
        model.premiumArrived()
        XCTAssertEqual(resolutions.count, 1)
    }

    func testCloseAndTheLimitsWayOutResolveOnceEach() {
        let model = makeModel(source: "locking", trigger: "limit", withoutLocking: "Add without locking")
        XCTAssertTrue(model.isLimit)
        model.continueWithoutLocking()
        XCTAssertEqual(resolutions, [PaywallActions.Resolution(outcome: .dismissed, via: .withoutLocking, purchaseInFlight: false, purchasePending: false)])
        XCTAssertEqual(events, ["paywall_dismissed"])
        XCTAssertEqual(sink.events[0].props["via"], .string("without_locking"))
        XCTAssertEqual(sink.events[0].props["trigger"], .string("limit"))
        model.close()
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
            "source": "stats", "trigger": "user", "itemType": "habit", "throttled": 1,
            "withoutLocking": ["label": "Add “Read” without locking"],
        ]
        XCTAssertEqual(
            PaywallModel.Request(payload: payload),
            PaywallModel.Request(source: "stats", trigger: "user", itemType: "habit", throttled: 1, withoutLockingLabel: "Add “Read” without locking")
        )
        let noSource: [String: Any] = ["trigger": "user"]
        XCTAssertNil(PaywallModel.Request(payload: noSource))
        XCTAssertNil(PaywallModel.Request(payload: nil))
        let least: [String: Any] = ["source": "settings", "trigger": "user"]
        XCTAssertEqual(PaywallModel.Request(payload: least), PaywallModel.Request(source: "settings", trigger: "user"))
    }

    func testTheReminderLineFollowsThePermission() async throws {
        fake.purchaseResults = [.init(outcome: .trial), .init(outcome: .trial)]
        unlock { [weak self] in self?.trialSubscription ?? TrialReminder.Subscription.none }

        center.status = .denied
        let denied = makeModel()
        await denied.purchase()
        guard case .off(let record) = denied.confirmationReminder else { return XCTFail("expected the off line, got \(denied.confirmationReminder)") }
        XCTAssertEqual(record.remindAt, try XCTUnwrap(denied.confirmation?.timeline?.reminderAt))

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

    func testTheLeadStartsTheTrialByItself() async {
        fake.introEligibility = ["tasklock_premium_annual": .eligible]
        fake.purchaseResults = [.init(outcome: .cancelled, code: "1")]
        center.status = .prompt
        await reminders.refreshPermission()
        let asking = makeModel()
        await asking.start()
        XCTAssertEqual(asking.step, .reminder)
        XCTAssertTrue(fake.purchases.isEmpty)
        center.status = .denied
        await reminders.refreshPermission()
        let silent = makeModel()
        await silent.start()
        XCTAssertEqual(silent.step, .lead, "A cancelled App Store sheet leaves the first screen as it was")
        XCTAssertEqual(fake.purchases, ["$rc_annual"])
        XCTAssertNil(silent.notice)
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
        await model.continueFromReminder()
        XCTAssertEqual(fake.purchases.count, 1)
    }

    func testStartWithoutATrialOrWithNotificationsOffPurchasesAtOnce() async {
        fake.purchaseResults = [.init(outcome: .cancelled, code: "1"), .init(outcome: .cancelled, code: "1")]
        center.status = .prompt
        await reminders.refreshPermission()
        let plain = makeModel()
        plain.showPages()
        await plain.start()
        XCTAssertEqual(plain.step, .pages)
        XCTAssertEqual(fake.purchases, ["$rc_annual"])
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

    func testTheHeaderCountIsTheLastSevenLocalDays() {
        let days = ["2026-12-06": 3, "2026-12-05": 2, "2026-11-30": 5, "2026-11-29": 7, "2025-12-06": 100]
        XCTAssertEqual(PaywallWeekCount.total(days: days, today: "2026-12-06"), 10)
        XCTAssertEqual(PaywallWeekCount.total(days: [:], today: "2026-12-06"), 0)
        XCTAssertEqual(PaywallWeekCount.total(days: nil, today: "2026-12-06"), 0)
        XCTAssertEqual(PaywallWeekCount.total(days: ["2026-12-06": -4, "2026-12-02": 2_000_000, "bad": 9], today: "2026-12-06"), 1_000_000)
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

@MainActor
private final class FakePaywallStore: PaywallStore {
    var configured = true
    var answered = true
    var isPremium = false
    var plan = "free"
    var packages: [PaywallPackage] = []
    var missesCurrentPlans = false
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

    func release() {
        held?.resume()
        held = nil
    }
}

@MainActor
private final class RecordingReminderCenter: ReminderCenter {
    var status: TrialReminder.Permission = .prompt
    var answer: TrialReminder.Permission? = .granted
    var authorizationRequests = 0

    func authorizationStatus() async -> TrialReminder.Permission { status }

    private var pending = false

    func hasPendingReminder() async -> Bool { pending }

    func cancelReminder() async { pending = false }

    @discardableResult
    func scheduleReminder(_ content: TrialReminderContent, at remindAt: Double) async -> Bool {
        pending = true
        return true
    }

    func requestAuthorization() async -> TrialReminder.Permission? {
        authorizationRequests += 1
        guard let answer else { return nil }
        status = answer
        return answer
    }
}
