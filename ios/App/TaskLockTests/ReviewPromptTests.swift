import XCTest
import TaskLockKit

@MainActor
final class ReviewPromptTests: XCTestCase {
    private let nowMs: Double = 1_796_558_400_000
    private let dayMs: Double = 24 * 60 * 60 * 1000
    private let quietMs: Double = 10 * 60 * 1000

    private let storeSuite = "test.tasklock.review-prompt"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var clock: ManualClock!
    private var sink: RecordingTelemetrySink!
    private var telemetry: Telemetry!
    private var works: [() -> Void] = []

    private var engaged: ReviewPromptState {
        ReviewPromptState(unlockDays: ReviewPromptRules.minUnlockDays, lastUnlockDay: "2026-12-05")
    }

    private func moment(_ o: (inout ReviewPromptRules.Moment) -> Void = { _ in }) -> ReviewPromptRules.Moment {
        var m = ReviewPromptRules.Moment(
            trigger: .unlockDay,
            state: engaged,
            version: "1.2.0",
            nowMs: nowMs,
            paywallOpen: false,
            paywallClosedAtMs: nil,
            onboardingVisible: false,
            onboardingClosedAtMs: nil,
            errorAtMs: nil,
            shieldOn: false
        )
        o(&m)
        return m
    }

    private var liveValue = ReviewPromptWatch.Live.empty

    private func makeWatch(ask: @escaping @MainActor () -> Bool = { true }) -> ReviewPromptWatch {
        works = []
        let clock = self.clock!
        let telemetry = self.telemetry!
        return ReviewPromptWatch(
            store: store,
            telemetry: telemetry,
            now: { clock.now },
            version: { "1.2.0" },
            errorAt: { telemetry.lastErrorAtMs },
            readLive: { [self] in liveValue },
            ask: ask,
            after: { _, work in self.works.append(work) }
        )
    }

    private func live(paywallOpen: Bool = false, allLockingDone: Bool = true, today: String = "2026-12-05") -> ReviewPromptWatch.Live {
        ReviewPromptWatch.Live(paywallOpen: paywallOpen, onboardingVisible: false, shieldOn: false, allLockingDone: allLockingDone, today: today)
    }

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: storeSuite)
        defaults.removePersistentDomain(forName: storeSuite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        clock = ManualClock()
        sink = RecordingTelemetrySink()
        let clock = self.clock!
        telemetry = Telemetry(store: store, identityDefaults: defaults, makeTransport: { FakeCaptureTransport() }, now: { clock.now })
        telemetry.attach(sink)
        _ = telemetry.configure(Telemetry.Config(
            aptabaseKey: "A-0000000000",
            isDebug: false,
            appVersion: "1.2.0",
            postHogKey: "",
            context: TelemetryContext(build: "42", iosMajor: "26", distribution: .appStore)
        ))
        telemetry.processLaunched(inForeground: true)
        sink.events.removeAll()
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: storeSuite)
        super.tearDown()
    }

    private func storedRaw() throws -> String? {
        try store.text(forKey: StoredKey.reviewPrompt.rawValue)
    }

    func testAllowsARequestAtAPositiveMomentForAnEngagedInstall() {
        XCTAssertNil(ReviewPromptRules.blockedBy(moment()))
    }

    func testNeedsEnoughDaysWithAnUnlockFirst() {
        let few = ReviewPromptState(unlockDays: ReviewPromptRules.minUnlockDays - 1, lastUnlockDay: "2026-12-05")
        XCTAssertEqual(ReviewPromptRules.blockedBy(moment { $0.state = few }), .tooFewDays)
    }

    func testAsksAtMostOncePerAppVersion() {
        let asked = ReviewPromptRules.recordRequest(engaged, atMs: nowMs - 400 * dayMs, version: "1.2.0")
        XCTAssertEqual(ReviewPromptRules.blockedBy(moment { $0.state = asked }), .sameVersion)
        XCTAssertNil(ReviewPromptRules.blockedBy(moment { $0.state = asked; $0.version = "1.3.0" }))
    }

    func testKeepsTheMinimumGapBetweenRequestsAlsoAcrossVersions() {
        let recent = ReviewPromptRules.recordRequest(engaged, atMs: nowMs - Double(ReviewPromptRules.minGapDays - 1) * dayMs, version: "1.1.0")
        XCTAssertEqual(ReviewPromptRules.blockedBy(moment { $0.state = recent }), .tooSoon)
        let longAgo = ReviewPromptRules.recordRequest(engaged, atMs: nowMs - Double(ReviewPromptRules.minGapDays) * dayMs, version: "1.1.0")
        XCTAssertNil(ReviewPromptRules.blockedBy(moment { $0.state = longAgo }))
        let future = ReviewPromptRules.recordRequest(engaged, atMs: nowMs + dayMs, version: "1.1.0")
        XCTAssertEqual(ReviewPromptRules.blockedBy(moment { $0.state = future }), .tooSoon)
    }

    func testNeverRightAfterThePaywallOrTheDismissQuestion() {
        XCTAssertEqual(ReviewPromptRules.blockedBy(moment { $0.paywallOpen = true }), .paywall)
        XCTAssertEqual(ReviewPromptRules.blockedBy(moment { $0.paywallClosedAtMs = nowMs - 60_000 }), .paywall)
        XCTAssertNil(ReviewPromptRules.blockedBy(moment { $0.paywallClosedAtMs = nowMs - quietMs }))
    }

    func testNeverDuringOrRightAfterOnboarding() {
        XCTAssertEqual(ReviewPromptRules.blockedBy(moment { $0.onboardingVisible = true }), .onboarding)
        XCTAssertEqual(ReviewPromptRules.blockedBy(moment { $0.onboardingClosedAtMs = nowMs - 5_000 }), .onboarding)
        XCTAssertNil(ReviewPromptRules.blockedBy(moment { $0.onboardingClosedAtMs = nowMs - quietMs - 1 }))
    }

    func testNeverRightAfterAnError() {
        XCTAssertEqual(ReviewPromptRules.blockedBy(moment { $0.errorAtMs = nowMs - 1_000 }), .error)
        XCTAssertNil(ReviewPromptRules.blockedBy(moment { $0.errorAtMs = nowMs - quietMs }))
    }

    func testNeverWhileAShieldIsUp() {
        XCTAssertEqual(ReviewPromptRules.blockedBy(moment { $0.shieldOn = true }), .shield)
    }

    func testAsksAndRecordsTheRequestOnlyWhenNativeReportsItMade() {
        var asks = 0
        let made = ReviewPromptRules.requestIfAllowed(moment()) { asks += 1; return true }
        XCTAssertEqual(asks, 1)
        XCTAssertNil(made.blocked)
        XCTAssertTrue(made.requested)
        XCTAssertEqual(made.state.lastRequestedAt, nowMs)
        XCTAssertEqual(made.state.lastRequestedVersion, "1.2.0")
    }

    func testUsesUpNothingWhenNativeCouldNotMakeTheRequest() {
        let notMade = ReviewPromptRules.requestIfAllowed(moment()) { false }
        XCTAssertNil(notMade.blocked)
        XCTAssertFalse(notMade.requested)
        XCTAssertEqual(notMade.state, engaged)
    }

    func testDoesNotAskAtAllWhenTheRulesSayNo() {
        var asks = 0
        let out = ReviewPromptRules.requestIfAllowed(moment { $0.shieldOn = true }) { asks += 1; return true }
        XCTAssertEqual(asks, 0)
        XCTAssertEqual(out.blocked, .shield)
        XCTAssertFalse(out.requested)
        XCTAssertEqual(out.state, engaged)
    }

    func testCountsEachLocalDayOnce() {
        var s = ReviewPromptState.empty
        s = ReviewPromptRules.recordUnlockDay(s, today: "2026-12-01")
        s = ReviewPromptRules.recordUnlockDay(s, today: "2026-12-01")
        XCTAssertEqual(s.unlockDays, 1)
        XCTAssertEqual(s.lastUnlockDay, "2026-12-01")
        s = ReviewPromptRules.recordUnlockDay(s, today: "2026-12-03")
        s = ReviewPromptRules.recordUnlockDay(s, today: "2027-01-01")
        XCTAssertEqual(s.unlockDays, 3)
    }

    func testRoundTripsAndStartsOverOnAnythingUnreadable() {
        let s = ReviewPromptRules.recordRequest(ReviewPromptRules.recordUnlockDay(ReviewPromptState.empty, today: "2026-12-05"), atMs: nowMs, version: "1.2.0")
        XCTAssertEqual(ReviewPromptState.reading(ReviewPromptRules.storedText(s)), s)
        XCTAssertEqual(ReviewPromptState.reading("{oops"), .empty)
        XCTAssertEqual(ReviewPromptState.reading("{\"v\":2}"), .empty)
        XCTAssertEqual(ReviewPromptState.reading("{\"v\":1,\"unlockDays\":-3,\"lastUnlockDay\":\"x\"}"), .empty)
    }

    func testTheKeysAreAbsentInTheEarlierReleasesData() throws {
        for name in ["preferences-1.0.json", "preferences-1.1.json"] {
            let raw = String(decoding: try SharedFixture.data(named: name), as: UTF8.self)
            XCTAssertNil(StoredKey.reviewPrompt.rawValue.readingValue(in: raw), name)
            XCTAssertNil(StoredKey.paywallReasonAsked.rawValue.readingValue(in: raw), name)
        }
        XCTAssertEqual(ReviewPromptState.reading(nil), .empty)
        XCTAssertFalse(DismissReasonRules.isAsked(nil))
    }

    func testNoteUnlockCountsTheDayOnceAndWritesTheState() throws {
        liveValue = live()
        let watch = makeWatch()
        watch.noteUnlock()
        XCTAssertEqual(watch.state.unlockDays, 1)
        XCTAssertEqual(watch.state.lastUnlockDay, "2026-12-05")
        watch.noteUnlock()
        XCTAssertEqual(watch.state.unlockDays, 1, "the same local day counts once")
        XCTAssertEqual(try storedRaw().map { ReviewPromptState.reading($0) }, watch.state)
    }

    func testNoteUnlockSchedulesARequestAndTheRulesDecide() throws {
        try store.setText(try TaskLockFixture.text("tl_review_prompt"), forKey: StoredKey.reviewPrompt.rawValue, origin: .web)
        liveValue = live()
        let watch = makeWatch()
        watch.noteUnlock()
        XCTAssertEqual(watch.state.unlockDays, 5, "the fixture's four days plus today")
        XCTAssertTrue(watch.waiting)
        XCTAssertEqual(works.count, 1)
        works[0]()
        XCTAssertFalse(watch.waiting)
        XCTAssertEqual(try storedRaw()?.contains("\"lastRequestedVersion\":\"1.2.0\""), true)
        XCTAssertEqual(sink.events.map(\.event), ["review_prompt_requested"])
        XCTAssertEqual(sink.events.first?.props["trigger"], .string("unlock_day"))
    }

    func testAnUndoneUnlockIsNotConsidered() throws {
        var asks = 0
        liveValue = live(allLockingDone: false)
        let watch = makeWatch(ask: { asks += 1; return true })
        watch.noteUnlock()
        works[0]()
        XCTAssertEqual(asks, 0, "un-checked meanwhile: no request, nothing used up")
        XCTAssertEqual(try storedRaw()?.contains("\"lastRequestedVersion\":\"1.2.0\""), false)
    }

    func testTheWaitIsKeptAndConsidersWithTheReadingsOfItsMoment() throws {
        try store.setText(try TaskLockFixture.text("tl_review_prompt"), forKey: StoredKey.reviewPrompt.rawValue, origin: .web)
        var asks = 0
        liveValue = live()
        let watch = makeWatch(ask: { asks += 1; return true })
        watch.noteUnlock()
        XCTAssertTrue(watch.waiting)
        liveValue = live(paywallOpen: true)
        works[0]()
        XCTAssertEqual(asks, 0, "the readings of the moment rule")
        XCTAssertFalse(watch.waiting)
        XCTAssertEqual(try storedRaw()?.contains("\"lastRequestedVersion\":\"1.2.0\""), false)
        liveValue = live()
        watch.noteUnlock()
        works[1]()
        XCTAssertEqual(asks, 1)
        XCTAssertEqual(try storedRaw()?.contains("\"lastRequestedVersion\":\"1.2.0\""), true)
    }

    func testASecondUnlockBeforeTheWaitFiresReplacesTheFirstWait() throws {
        try store.setText(try TaskLockFixture.text("tl_review_prompt"), forKey: StoredKey.reviewPrompt.rawValue, origin: .web)
        var asks = 0
        liveValue = live()
        let watch = makeWatch(ask: { asks += 1; return true })
        watch.noteUnlock()
        watch.noteUnlock()
        XCTAssertEqual(works.count, 2)
        works[0]()
        XCTAssertTrue(watch.waiting, "the first wait is stale; the second stands")
        XCTAssertEqual(asks, 0)
        works[1]()
        XCTAssertFalse(watch.waiting)
        XCTAssertEqual(asks, 1)
    }

    func testACoverClosedAWhileAgoKeepsTheRequestQuiet() throws {
        try store.setText(ReviewPromptRules.storedText(engaged), forKey: StoredKey.reviewPrompt.rawValue, origin: .web)
        var asks = 0
        liveValue = live(paywallOpen: true)
        let watch = makeWatch(ask: { asks += 1; return true })
        clock.advance(minutes: 1)
        watch.notePaywallClosed()
        liveValue = live(paywallOpen: false)
        clock.advance(minutes: 2)
        watch.consider(.unlockDay)
        XCTAssertEqual(asks, 0, "a paywall closed 2 minutes ago keeps the request quiet")
        clock.advance(minutes: 9)
        watch.consider(.unlockDay)
        XCTAssertEqual(asks, 1, "twelve minutes after the close the quiet window is over")
    }

    func testTheOnboardingRequestIsMadeOncePerVersion() throws {
        try store.setText(ReviewPromptRules.storedText(ReviewPromptRules.recordRequest(.empty, atMs: nowMs, version: "1.2.0")), forKey: StoredKey.reviewPrompt.rawValue, origin: .native)
        let before = try storedRaw()
        var asks = 0
        let watch = makeWatch(ask: { asks += 1; return true })
        XCTAssertFalse(watch.requestFromOnboarding())
        XCTAssertEqual(asks, 0)
        XCTAssertEqual(try storedRaw(), before)
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testAnOnboardingRequestIosDidNotTakeWritesAndSendsNothing() throws {
        var asks = 0
        let watch = makeWatch(ask: { asks += 1; return false })
        XCTAssertFalse(watch.requestFromOnboarding())
        XCTAssertEqual(asks, 1)
        XCTAssertEqual(watch.state, .empty)
        XCTAssertNil(try storedRaw())
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testAnOnboardingRequestIsStoredAndSentOnce() throws {
        var asks = 0
        let watch = makeWatch(ask: { asks += 1; return true })
        XCTAssertTrue(watch.requestFromOnboarding())
        XCTAssertFalse(watch.requestFromOnboarding())
        XCTAssertEqual(asks, 1)
        XCTAssertEqual(watch.state.lastRequestedVersion, "1.2.0")
        XCTAssertEqual(ReviewPromptState.reading(try storedRaw()), watch.state)
        XCTAssertEqual(sink.events.map(\.event), ["review_prompt_requested"])
        XCTAssertEqual(sink.events.first?.props["trigger"], .string("first_lock"))
    }

    func testAResetForgetsTheStateAndTheWaitLikeAFreshInstall() throws {
        try store.setText(ReviewPromptRules.storedText(engaged), forKey: StoredKey.reviewPrompt.rawValue, origin: .native)
        var asks = 0
        liveValue = live(today: "2026-12-06")
        let watch = makeWatch(ask: { asks += 1; return true })
        watch.notePaywallClosed()
        watch.noteOnboardingClosed()
        clock.advance(minutes: 11)
        watch.noteUnlock()
        XCTAssertEqual(watch.state.unlockDays, ReviewPromptRules.minUnlockDays + 1)
        let pending = works[0]

        store.reset(origin: .native)
        watch.appDataReset()
        XCTAssertFalse(watch.waiting)
        XCTAssertNil(watch.paywallClosedAtMs)
        XCTAssertNil(watch.onboardingClosedAtMs)
        pending()
        XCTAssertEqual(asks, 0, "the wait from before the reset asks nothing")
        XCTAssertNil(try storedRaw(), "the old history is not written back")

        watch.noteUnlock()
        let afterReset = ReviewPromptState.reading(try storedRaw())
        store.reset(origin: .native)
        let fresh = makeWatch()
        fresh.noteUnlock()
        XCTAssertEqual(watch.state, fresh.state)
        XCTAssertEqual(afterReset, ReviewPromptState.reading(try storedRaw()))
        XCTAssertEqual(afterReset.unlockDays, 1)
    }

    func testAnErrorIsReportedOncePerKindAndNameAndStamped() {
        telemetry.trackError(kind: "boundary", name: "RangeError")
        XCTAssertNotNil(telemetry.lastErrorAtMs)
        XCTAssertEqual(sink.events.filter { $0.event == "app_error" }.count, 1)
        telemetry.trackError(kind: "boundary", name: "RangeError")
        XCTAssertEqual(sink.events.filter { $0.event == "app_error" }.count, 1, "the same kind and name once per session")
        telemetry.trackError(kind: "boundary", name: "TypeError")
        XCTAssertEqual(sink.events.filter { $0.event == "app_error" }.count, 2)
    }

    private func inputs(_ o: (inout DismissReasonRules.AskInputs) -> Void = { _ in }) -> DismissReasonRules.AskInputs {
        var i = DismissReasonRules.AskInputs(
            via: .close, source: "locking", trigger: "limit", converted: false, asked: false,
            isPremium: false, purchaseInFlight: false, purchasePending: false
        )
        o(&i)
        return i
    }

    func testAsksAfterTheCloseButtonOnAPaywallTheUserHitOrOpened() {
        for source in ["locking", "daily", "settings", "stats"] {
            XCTAssertTrue(DismissReasonRules.shouldAsk(inputs { $0.source = source }), source)
        }
        XCTAssertTrue(DismissReasonRules.shouldAsk(inputs { $0.source = "settings"; $0.trigger = "user" }))
    }

    func testNeverAfterAProactivePaywallWhateverItsSource() {
        for source in ["locking", "daily", "settings", "stats", "first_unlock", "weekly_report"] {
            XCTAssertFalse(DismissReasonRules.shouldAsk(inputs { $0.source = source; $0.trigger = "proactive" }), source)
        }
        XCTAssertTrue(DismissReasonRules.shouldAsk(inputs { $0.trigger = "limit" }))
    }

    func testNeverAfterAddWithoutLockingAPurchaseOrForPremium() {
        XCTAssertFalse(DismissReasonRules.shouldAsk(inputs { $0.via = .withoutLocking }))
        XCTAssertFalse(DismissReasonRules.shouldAsk(inputs { $0.converted = true }))
        XCTAssertFalse(DismissReasonRules.shouldAsk(inputs { $0.isPremium = true }))
    }

    func testNeverWhileAPurchaseRunsOrAfterOneEndedPending() {
        XCTAssertFalse(DismissReasonRules.shouldAsk(inputs { $0.purchaseInFlight = true }))
        XCTAssertFalse(DismissReasonRules.shouldAsk(inputs { $0.purchasePending = true }))
    }

    func testAtMostOncePerInstall() {
        XCTAssertFalse(DismissReasonRules.shouldAsk(inputs { $0.asked = true }))
    }

    func testAnyStoredValueCountsAsAskedAnUnreadableOneIncluded() throws {
        XCTAssertTrue(DismissReasonRules.isAsked("{\"v\":1}"))
        XCTAssertTrue(DismissReasonRules.isAsked("{broken"))
        try store.setText(DismissReasonRules.askedValue, forKey: StoredKey.paywallReasonAsked.rawValue, origin: .native)
        XCTAssertTrue(DismissReasonRules.isAsked(in: store))
        let freshSuite = storeSuite + ".fresh"
        let freshDefaults = UserDefaults(suiteName: freshSuite)!
        freshDefaults.removePersistentDomain(forName: freshSuite)
        let fresh = PersistedStore(preferences: PreferencesStore(defaults: freshDefaults))
        XCTAssertFalse(DismissReasonRules.isAsked(in: fresh), "absent: not asked yet")
        freshDefaults.removePersistentDomain(forName: freshSuite)
    }

    func testTheAskedValueIsTheWebLayers() throws {
        XCTAssertEqual(DismissReasonRules.askedValue, "{\"v\":1}")
        XCTAssertEqual(try StoredJSON.encode(DismissReasonAsked.asked), DismissReasonRules.askedValue)
        XCTAssertEqual(StoredKey.paywallReasonAsked.rawValue, "tl_paywall_reason_asked")
        XCTAssertEqual(try TaskLockFixture.text("tl_paywall_reason_asked"), "{\"v\":1}")
    }

    func testReportsTheAnswerWithThePaywallContext() {
        let asking = DismissReasonRules.AskingItem(source: "locking", trigger: "limit")
        XCTAssertEqual(
            DismissReasonRules.answerToSend(asking, .maybeLater, isPremium: false),
            DismissReasonRules.AnswerProps(reason: .maybeLater, source: "locking", trigger: "limit", itemType: nil)
        )
        XCTAssertEqual(
            DismissReasonRules.answerToSend(DismissReasonRules.AskingItem(source: "stats", trigger: "user", itemType: "habit"), .skipped, isPremium: false),
            DismissReasonRules.AnswerProps(reason: .skipped, source: "stats", trigger: "user", itemType: "habit")
        )
    }

    func testSendsNothingOncePremiumOrWithNoQuestionOpen() {
        let asking = DismissReasonRules.AskingItem(source: "locking", trigger: "limit")
        XCTAssertNil(DismissReasonRules.answerToSend(asking, .tooExpensive, isPremium: true))
        XCTAssertNil(DismissReasonRules.answerToSend(nil, .tooExpensive, isPremium: false))
    }

    func testOpeningIsOneMomentAndOneAnswerSendsOnce() {
        var opened = 0
        var answers: [DismissReasonRules.Answer] = []
        let model = DismissReasonModel(
            appName: AppBrand.displayName,
            asking: DismissReasonRules.AskingItem(source: "locking", trigger: "limit"),
            onOpen: { opened += 1 },
            onAnswer: { answers.append($0) }
        )
        XCTAssertEqual(opened, 1, "the question opens once: the moment the asked flag is stored")
        model.answer(.tooExpensive)
        model.answer(.other)
        XCTAssertEqual(answers, [.tooExpensive], "a double tap sends one answer")
    }

    func testSkipIsAnAnswerOfTheSameWeight() {
        var answers: [DismissReasonRules.Answer] = []
        let model = DismissReasonModel(
            appName: AppBrand.displayName,
            asking: DismissReasonRules.AskingItem(source: "settings", trigger: "user"),
            onAnswer: { answers.append($0) }
        )
        model.answer(.skipped)
        XCTAssertEqual(answers, [.skipped])
    }

    func testPremiumArrivingClosesItWithNothingSent() {
        var answers: [DismissReasonRules.Answer] = []
        let model = DismissReasonModel(
            appName: AppBrand.displayName,
            asking: DismissReasonRules.AskingItem(source: "locking", trigger: "limit"),
            onAnswer: { answers.append($0) }
        )
        model.dismissSilently()
        XCTAssertFalse(model.isAsking)
        model.answer(.tooExpensive)
        XCTAssertEqual(answers, [], "an approval that landed while the question was up sends nothing")
    }
}

private extension String {
    func readingValue(in raw: String) -> String? {
        guard let data = raw.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let value = object[self] else { return nil }
        if let text = value as? String { return text }
        return String(describing: value)
    }
}

extension ReviewPromptTests {
    private func sheetWatch(presented: Bool = true, ask: @escaping @MainActor () -> Bool = { true }, shown: @escaping @MainActor () -> Void = {}) -> ReviewPromptWatch {
        let clock = self.clock!
        let telemetry = self.telemetry!
        return ReviewPromptWatch(
            store: store,
            telemetry: telemetry,
            now: { clock.now },
            version: { "1.2.0" },
            errorAt: { nil },
            readLive: { [self] in liveValue },
            ask: ask,
            presentSheet: { shown(); return presented },
            after: { _, work in work() }
        )
    }

    private func sheetModel(writeReview: URL? = nil, ask: @escaping @MainActor () -> Bool = { true }, opened: @escaping @MainActor (URL) -> Void = { _ in }, closed: @escaping @MainActor () -> Void = {}) -> PreRatingModel {
        PreRatingModel(appName: "TheApp", version: "1.2.0", telemetry: telemetry, writeReviewURL: writeReview, supportEmail: "support@example.com", requestReview: ask, openURL: opened, close: closed, after: { _, work in self.works.append(work) })
    }

    func testARatingOfFourOrFiveLeadsToTheAppStoreAndOneToThreeToFeedback() {
        for stars in 1...5 {
            XCTAssertEqual(PreRatingRules.step(after: stars), stars >= 4 ? .thanksRating : .feedback, "\(stars)")
        }
    }

    func testTheStarsRestBeforeTheyCountAndASecondTapCorrectsThem() {
        works = []
        let model = sheetModel()
        XCTAssertEqual(model.lit, 0)
        model.tap(1)
        model.tap(5)
        XCTAssertEqual(model.lit, 5)
        XCTAssertEqual(model.step, .rating)
        XCTAssertTrue(sink.events.isEmpty)
        works[0]()
        XCTAssertEqual(model.step, .rating, "the first tap's wait was replaced")
        works[1]()
        XCTAssertEqual(model.step, .thanksRating)
        XCTAssertEqual(sink.events.map(\.event), ["prerating_answered"])
        XCTAssertEqual(sink.events.first?.props["rating"], .number(5))
    }

    func testClosingWhileTheStarsRestStillCountsThemAndNotNowDoesNot() {
        works = []
        let closed = sheetModel()
        closed.tap(2)
        closed.sheetClosed()
        works[0]()
        XCTAssertEqual(sink.events.map(\.event), ["prerating_answered", "prerating_dismissed"])
        XCTAssertEqual(sink.events.last?.props["step"], .string("feedback"))

        sink.events.removeAll()
        works = []
        let skipped = sheetModel()
        skipped.tap(4)
        skipped.skip()
        works[0]()
        skipped.sheetClosed()
        XCTAssertEqual(sink.events.map(\.event), ["prerating_dismissed"])
        XCTAssertEqual(sink.events.first?.props["step"], .string("rating"))
    }

    func testPeekFollowsTheStars() {
        XCTAssertEqual((0...5).map { PreRatingRules.mood(for: $0) }, [.started, .strict, .locked, .started, .almost, .open])
    }

    func testTheMomentOpensTheSheetAndUsesUpTheVersionWithoutCountingARequest() throws {
        try store.setText(try TaskLockFixture.text("tl_review_prompt"), forKey: StoredKey.reviewPrompt.rawValue, origin: .web)
        liveValue = live()
        var asks = 0
        var shown = 0
        let watch = sheetWatch(ask: { asks += 1; return true }, shown: { shown += 1 })
        watch.noteUnlock()
        XCTAssertEqual(shown, 1)
        XCTAssertEqual(asks, 0, "iOS is asked only from the sheet")
        XCTAssertEqual(watch.state.lastSheetVersion, "1.2.0")
        XCTAssertEqual(watch.state.lastRequestedVersion, "1.1.0", "the request's fields stay as they were")
        XCTAssertTrue(sink.events.isEmpty)
        watch.noteUnlock()
        XCTAssertEqual(shown, 1)
        XCTAssertTrue(watch.requestFromSheet())
        XCTAssertEqual(asks, 1)
        XCTAssertEqual(watch.state.lastRequestedVersion, "1.2.0")
        XCTAssertEqual(sink.events.map(\.event), ["review_prompt_requested"])
        XCTAssertEqual(sink.events.first?.props["trigger"], .string("unlock_day"))
    }

    func testASheetThatCouldNotBePresentedUsesUpNothing() throws {
        try store.setText(try TaskLockFixture.text("tl_review_prompt"), forKey: StoredKey.reviewPrompt.rawValue, origin: .web)
        liveValue = live()
        let watch = sheetWatch(presented: false)
        watch.noteUnlock()
        XCTAssertNil(watch.state.lastSheetVersion)
    }

    func testTheSheetIsPacedAsTheRequestIs() {
        var state = engaged
        state = ReviewPromptRules.recordSheet(state, atMs: nowMs - dayMs, version: "1.1.0")
        XCTAssertEqual(ReviewPromptRules.blockedBy(moment { $0.state = state }), .tooSoon)
        XCTAssertEqual(ReviewPromptRules.blockedBy(moment { $0.state = state; $0.nowMs = self.nowMs + 121 * self.dayMs }), nil)
        XCTAssertEqual(ReviewPromptRules.blockedBy(moment { $0.state = state; $0.version = "1.1.0" }), .sameVersion)
    }

    func testAStateWithoutTheSheetFieldsReadsAndWritesBackUnchanged() throws {
        let text = try TaskLockFixture.text("tl_review_prompt")
        let state = ReviewPromptState.reading(text)
        XCTAssertNil(state.lastSheetAt)
        XCTAssertNil(state.lastSheetVersion)
        XCTAssertFalse(ReviewPromptRules.storedText(state).contains("lastSheet"))
        let shown = ReviewPromptRules.recordSheet(state, atMs: 1_796_558_400_000, version: "1.2.0")
        XCTAssertEqual(ReviewPromptState.reading(ReviewPromptRules.storedText(shown)), shown)
        XCTAssertNil(ReviewPromptState.reading(#"{"v":1,"unlockDays":3,"lastSheetAt":"x","lastSheetVersion":12}"#).lastSheetAt)
    }

    func testHappyRatingRequestsTheReviewAndEndsWithoutAWrittenReviewLink() {
        var asks = 0
        var closes = 0
        let model = sheetModel(ask: { asks += 1; return true }, closed: { closes += 1 })
        model.choose(5)
        XCTAssertEqual(model.step, .thanksRating)
        XCTAssertEqual(sink.events.map(\.event), ["prerating_answered"])
        XCTAssertEqual(sink.events.first?.props["rating"], .number(5))
        model.rateOnAppStore()
        XCTAssertEqual(asks, 1)
        XCTAssertTrue(model.finished)
        XCTAssertEqual(closes, 1)
        model.sheetClosed()
        XCTAssertFalse(sink.events.map(\.event).contains("prerating_dismissed"), "a finished sheet is not dismissed")
    }

    func testHappyRatingOffersTheWrittenReviewWhenTheIdIsKnown() throws {
        let url = try XCTUnwrap(PreRatingRules.writeReviewURL(appStoreId: "1234567890"))
        XCTAssertEqual(url.absoluteString, "https://apps.apple.com/app/id1234567890?action=write-review")
        XCTAssertNil(PreRatingRules.writeReviewURL(appStoreId: nil))
        XCTAssertNil(PreRatingRules.writeReviewURL(appStoreId: "abc"))
        var opened: [URL] = []
        let model = sheetModel(writeReview: url, opened: { opened.append($0) })
        model.choose(4)
        model.rateOnAppStore()
        XCTAssertEqual(model.step, .thanksComment)
        model.writeReview()
        XCTAssertEqual(opened, [url])
        XCTAssertTrue(model.finished)
    }

    func testLowRatingAsksForFeedbackAndMailsItToSupport() throws {
        var opened: [URL] = []
        var asks = 0
        let model = sheetModel(ask: { asks += 1; return true }, opened: { opened.append($0) })
        model.choose(2)
        XCTAssertEqual(model.step, .feedback)
        XCTAssertFalse(model.canSend)
        model.sendFeedback()
        XCTAssertTrue(opened.isEmpty, "nothing written, nothing sent")
        model.feedback = "Too many taps & = signs"
        model.sendFeedback()
        let url = try XCTUnwrap(opened.first)
        XCTAssertTrue(url.absoluteString.hasPrefix("mailto:support@example.com?subject="))
        XCTAssertTrue(url.absoluteString.contains("Too%20many%20taps%20%26%20%3D%20signs"))
        XCTAssertTrue(model.feedbackSent)
        XCTAssertEqual(asks, 0, "a low rating never reaches the App Store request")
        model.sheetClosed()
        XCTAssertEqual(sink.events.map(\.event), ["prerating_answered"], "closing after sending is the sheet's end")
    }

    func testClosingBeforeTheEndIsReportedOnceWithItsStep() {
        let model = sheetModel()
        model.skip()
        model.sheetClosed()
        XCTAssertEqual(sink.events.map(\.event), ["prerating_dismissed"])
        XCTAssertEqual(sink.events.first?.props["step"], .string("rating"))
        XCTAssertNil(sink.events.first?.props["rating"])

        sink.events.removeAll()
        let later = sheetModel()
        later.choose(3)
        later.sheetClosed()
        XCTAssertEqual(sink.events.map(\.event), ["prerating_answered", "prerating_dismissed"])
        XCTAssertEqual(sink.events.last?.props["step"], .string("feedback"))
        XCTAssertEqual(sink.events.last?.props["rating"], .number(3))
    }
}
