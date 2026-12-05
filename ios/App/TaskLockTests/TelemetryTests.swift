import Foundation
import XCTest
import TaskLockKit

/**
 * `Telemetry` against a UserDefaults suite of its own and sinks that only
 * record: what a launch, an open and a close send; that nothing is sent
 * before the keys are known or without them, while the counters still run;
 * that the once-set, the install date and the first locking item's marker are
 * what the web layer stored, in its format; and that an event carries the
 * cohort, the plan and the context whatever it passed.
 */
final class TelemetryTests: XCTestCase {
    private let storeSuite = "test.tasklock.telemetry.store"
    private let identitySuite = "test.tasklock.telemetry.identity"
    private var defaults: UserDefaults!
    private var identityDefaults: UserDefaults!
    private var store: PersistedStore!
    private var clock: ManualClock!
    private var transport: FakePostHogTransport!
    private var sink: RecordingTelemetrySink!
    private var telemetry: Telemetry!

    private var config: Telemetry.Config {
        Telemetry.Config(
            aptabaseKey: "A-0000000000",
            isDebug: false,
            appVersion: "1.1.0",
            postHogKey: "phc_test_0001",
            context: TelemetryContext(build: "42", iosMajor: "26", distribution: .appStore)
        )
    }

    private var today: String { TelemetryBuckets.localDay(clock.now) }

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: storeSuite)
        identityDefaults = UserDefaults(suiteName: identitySuite)
        clearSuites()
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        clock = ManualClock()
        transport = FakePostHogTransport()
        sink = RecordingTelemetrySink()
        telemetry = makeTelemetry()
        telemetry.attach(sink)
    }

    override func tearDown() {
        clearSuites()
        super.tearDown()
    }

    private func clearSuites() {
        defaults.removePersistentDomain(forName: storeSuite)
        identityDefaults.removePersistentDomain(forName: identitySuite)
    }

    private func makeTelemetry() -> Telemetry {
        let clock = self.clock!
        let transport = self.transport!
        return Telemetry(
            store: store,
            identityDefaults: identityDefaults,
            makePostHogTransport: { transport },
            now: { clock.now }
        )
    }

    private func storedText(_ key: StoredKey) throws -> String? {
        try store.text(forKey: key.rawKey)
    }

    /// The cohort and context properties every event of these tests carries.
    private var common: [String: TelemetryProp] {
        [
            "install_week": .string(TelemetryBuckets.isoWeek(today) ?? ""),
            "days_since_install": "0",
            "plan": "unknown",
            "build": "42",
            "ios_major": "26",
            "distribution": "appstore",
        ]
    }

    // MARK: The launch

    func testAForegroundLaunchSendsAppLaunchedThenTheColdStartOpenOnceTheKeysAreKnown() throws {
        telemetry.processLaunched(inForeground: true)
        telemetry.track(.onboardingStarted, ["step": "intro"])
        XCTAssertTrue(sink.events.isEmpty, "Nothing goes out before the keys are known")

        XCTAssertTrue(telemetry.configure(config))
        XCTAssertEqual(sink.events.map(\.event), ["appLaunched", "app_open", "onboarding_started"])
        XCTAssertEqual(
            sink.events[0].props,
            common.merging(["session_index": "1", "active_days_total": "1"]) { _, theirs in theirs }
        )
        XCTAssertEqual(
            sink.events[1].props,
            common.merging(["trigger": "cold_start", "since_last_open": "first", "session_index": "1"]) { _, theirs in theirs }
        )
        XCTAssertEqual(sink.events[2].props, common.merging(["step": "intro"]) { _, theirs in theirs })
        // Both sinks get the same events.
        XCTAssertEqual(transport.events.map(\.event), sink.events.map(\.event))

        XCTAssertEqual(try storedText(.installDate), try StoredJSON.encode(today))
        XCTAssertEqual(
            StoredJSON.decode(UsageState.self, try storedText(.usageStats)),
            UsageState(lastOpenAt: 1_796_558_400_000, day: today, opensToday: 1, activeDays: 1)
        )
        XCTAssertEqual(telemetry.installWeek, TelemetryBuckets.isoWeek(today) ?? "")
    }

    func testABackgroundLaunchCountsNoOpenAndTheNextForegroundingIsAResume() {
        telemetry.processLaunched(inForeground: false)
        XCTAssertTrue(telemetry.configure(config))
        XCTAssertEqual(sink.events.map(\.event), ["appLaunched"])
        XCTAssertNil(sink.events[0].props["session_index"])
        XCTAssertEqual(sink.events[0].props["active_days_total"], "unknown")

        clock.advance(minutes: 20)
        telemetry.processEnteredForeground()
        XCTAssertEqual(sink.events.map(\.event), ["appLaunched", "app_open"])
        XCTAssertEqual(sink.events[1].props["trigger"], "resume")
        XCTAssertEqual(sink.events[1].props["since_last_open"], "first")
        XCTAssertEqual(sink.events[1].props["session_index"], "1")
    }

    func testLeavingAndComingBackReportTheTimeInFrontAndTheTimeAway() {
        telemetry.processLaunched(inForeground: true)
        telemetry.configure(config)
        clock.advance(minutes: 4)
        telemetry.processEnteredBackground()
        clock.advance(minutes: 10)
        telemetry.processEnteredBackground() // Already in the background.
        telemetry.processEnteredForeground()
        clock.advance(minutes: 1)
        telemetry.processEnteredForeground() // Already in front.

        XCTAssertEqual(sink.events.map(\.event), ["appLaunched", "app_open", "app_background", "app_open"])
        XCTAssertEqual(sink.events[2].props["foreground"], "2-5m")
        XCTAssertEqual(sink.events[3].props["trigger"], "resume")
        XCTAssertEqual(sink.events[3].props["since_last_open"], "5-30m")
        XCTAssertEqual(sink.events[3].props["session_index"], "2")
        XCTAssertEqual(sink.events[3].props["days_since_install"], "0")
    }

    func testTheProcessLaunchesOnce() {
        telemetry.processLaunched(inForeground: true)
        clock.advance(minutes: 5)
        telemetry.processLaunched(inForeground: true)
        telemetry.configure(config)
        XCTAssertEqual(sink.events.map(\.event), ["appLaunched", "app_open"])
        XCTAssertEqual(sink.events[0].props["session_index"], "1")
    }

    func testASecondConfigureStartsNoSinkAgain() {
        telemetry.processLaunched(inForeground: true)
        telemetry.configure(config)
        telemetry.configure(config) // The web view loaded again (P1-13).
        XCTAssertEqual(sink.starts.count, 1)
        XCTAssertEqual(sink.events.count, 2)
        XCTAssertEqual(transport.requests.count, 2)
    }

    func testABuildWithoutAKeySendsNothingAndStillRecordsTheCounters() throws {
        telemetry.processLaunched(inForeground: true)
        telemetry.track(.addTask)
        telemetry.trackOnce(.firstBlockCreated)
        sink.canStart = false // What the Aptabase sink answers without a key.
        var noKey = config
        noKey.aptabaseKey = ""
        noKey.postHogKey = ""
        XCTAssertFalse(telemetry.configure(noKey))
        telemetry.track(.addHabit)

        XCTAssertTrue(sink.events.isEmpty)
        XCTAssertTrue(transport.requests.isEmpty)
        XCTAssertEqual(try storedText(.installDate), try StoredJSON.encode(today))
        XCTAssertEqual(StoredJSON.decode(UsageState.self, try storedText(.usageStats))?.opensToday, 1)
        XCTAssertEqual(try storedText(.telemetryOnce), #"["first_block_created"]"#)
    }

    func testAtMostFiftyEventsWaitForTheKeys() {
        telemetry.processLaunched(inForeground: true)
        for index in 0..<(Telemetry.maxQueued + 10) {
            telemetry.track(.addTask, ["index": .number(Double(index))])
        }
        telemetry.configure(config)
        // The launch's own two events are in the same queue.
        XCTAssertEqual(sink.events.count, Telemetry.maxQueued)
        XCTAssertEqual(sink.events.prefix(2).map(\.event), ["appLaunched", "app_open"])
        XCTAssertEqual(sink.events.last?.props["index"], .number(Double(Telemetry.maxQueued - 3)))
    }

    func testPostHogIsOffInABuildWithoutTheAptabaseKey() {
        // As `postHogGate` on the web side: one off switch for both providers.
        var keyless = config
        keyless.aptabaseKey = "YOUR_APTABASE_APP_KEY"
        telemetry.processLaunched(inForeground: true)
        XCTAssertTrue(telemetry.configure(keyless))
        telemetry.track(.addTask)
        XCTAssertEqual(sink.events.map(\.event), ["appLaunched", "app_open", "addTask"])
        XCTAssertTrue(transport.requests.isEmpty)
    }

    func testASinkThatCannotRunGetsNothing() {
        sink.canStart = false
        telemetry.processLaunched(inForeground: true)
        telemetry.configure(config)
        XCTAssertTrue(sink.events.isEmpty)
        XCTAssertEqual(transport.events.map(\.event), ["appLaunched", "app_open"])
    }

    // MARK: Properties of every event

    func testEveryEventCarriesTheCohortThePlanAndTheContextAndNoEventOverridesThem() {
        telemetry.processLaunched(inForeground: true)
        telemetry.configure(config)
        telemetry.track(
            .paywallViewed,
            ["plan": "free", "build": "1", "install_week": "x", "ios_major": "17", "distribution": "sandbox", "days": 2.5, "unset": nil]
        )
        XCTAssertEqual(
            sink.events.last?.props,
            common.merging(["days": 2.5]) { _, theirs in theirs }
        )

        telemetry.setPlan(.trial)
        telemetry.track(.addTask)
        XCTAssertEqual(sink.events.last?.props["plan"], "trial")
        XCTAssertEqual(sink.person.last?.props, ["plan": "trial"])
        XCTAssertEqual(sink.person.last?.once, false)
    }

    // MARK: The once-set

    func testAOnceEventIsSentOncePerInstallInASetTheWebLayerWroteToo() throws {
        telemetry.processLaunched(inForeground: true)
        telemetry.configure(config)
        XCTAssertTrue(telemetry.trackOnce(.firstBlockCreated, ["user_set": true]))
        XCTAssertFalse(telemetry.trackOnce(.firstBlockCreated))
        XCTAssertEqual(sink.events.map(\.event), ["appLaunched", "app_open", "first_block_created"])
        XCTAssertEqual(try storedText(.telemetryOnce), #"["first_block_created"]"#)
    }

    func testAOnceEventTheWebLayerAlreadySentIsNotSentAgain() throws {
        try store.setText(#"["onboarding_completed","starter_setup_skipped"]"#, forKey: StoredKey.telemetryOnce.rawKey, origin: .web)
        let laterLaunch = makeTelemetry()
        let laterSink = RecordingTelemetrySink()
        laterLaunch.attach(laterSink)
        laterLaunch.processLaunched(inForeground: true)
        laterLaunch.configure(config)

        XCTAssertFalse(laterLaunch.trackOnce(.onboardingCompleted))
        XCTAssertTrue(laterLaunch.trackOnce(.firstBlockCreated))
        XCTAssertEqual(try storedText(.telemetryOnce), #"["onboarding_completed","starter_setup_skipped","first_block_created"]"#)
        XCTAssertEqual(laterSink.events.map(\.event), ["appLaunched", "app_open", "first_block_created"])
    }

    func testAnUnreadableOnceSetStartsOverAndOtherElementsAreLeftAsTheyAre() throws {
        try store.setText("{not a list", forKey: StoredKey.telemetryOnce.rawKey, origin: .web)
        XCTAssertTrue(telemetry.trackOnce(.firstBlockCreated))
        XCTAssertEqual(try storedText(.telemetryOnce), #"["first_block_created"]"#)

        try store.setText(#"[1,"onboarding_completed",{"kept":true}]"#, forKey: StoredKey.telemetryOnce.rawKey, origin: .web)
        XCTAssertFalse(telemetry.trackOnce(.onboardingCompleted))
        XCTAssertTrue(telemetry.trackOnce(.starterSetupCompleted))
        XCTAssertEqual(try storedText(.telemetryOnce), #"[1,"onboarding_completed",{"kept":true},"starter_setup_completed"]"#)
    }

    // MARK: The install date

    func testTheInstallDateIsDecidedAtTheFirstLaunchAndKept() throws {
        let firstDay = today
        telemetry.processLaunched(inForeground: true)
        telemetry.configure(config)
        XCTAssertEqual(try storedText(.installDate), try StoredJSON.encode(firstDay))

        clock.advance(days: 3)
        let laterSink = RecordingTelemetrySink()
        let laterLaunch = makeTelemetry()
        laterLaunch.attach(laterSink)
        laterLaunch.processLaunched(inForeground: true)
        laterLaunch.configure(config)
        XCTAssertEqual(try storedText(.installDate), try StoredJSON.encode(firstDay))
        XCTAssertEqual(laterSink.events.first?.props["days_since_install"], "3-6")
        XCTAssertEqual(laterSink.events.first?.props["install_week"], .string(TelemetryBuckets.isoWeek(firstDay) ?? ""))
        XCTAssertEqual(laterSink.events.first?.props["session_index"], "1")
        XCTAssertEqual(laterSink.events.first?.props["active_days_total"], "2")
    }

    func testAnInstallThatAlreadyHadDataDatesFromBeforeTheRecord() throws {
        try store.setText("[]", forKey: StoredKey.tasks.rawKey, origin: .web)
        try store.setText("true", forKey: StoredKey.onboarded.rawKey, origin: .web)
        telemetry.processLaunched(inForeground: true)
        telemetry.configure(config)

        XCTAssertEqual(try storedText(.installDate), "\"pre\"")
        XCTAssertEqual(sink.events.first?.props["install_week"], "pre")
        XCTAssertEqual(sink.events.first?.props["days_since_install"], "pre")
        XCTAssertEqual(telemetry.installWeek, "pre")
    }

    func testAStoredInstallDateTheWebLayerDecidedIsKeptAsItIs() throws {
        try store.setText(#""2026-11-22""#, forKey: StoredKey.installDate.rawKey, origin: .web)
        telemetry.processLaunched(inForeground: true)
        telemetry.configure(config)
        XCTAssertEqual(try storedText(.installDate), #""2026-11-22""#)
        XCTAssertEqual(sink.events.first?.props["days_since_install"], "14-29")
    }

    // MARK: PostHog's person

    func testTheIdentityAndPersonPropertiesSetBeforeTheKeysReachTheSinksAfterThem() {
        telemetry.processLaunched(inForeground: true)
        telemetry.setPersonProperties(["onboarding": "completed"], once: true)
        telemetry.setPersonProperties(["device_id": "nope"], once: false)
        telemetry.identify(revenueCatAppUserId: TelemetryTestIds.revenueCat(1))
        telemetry.identify(revenueCatAppUserId: "someone@example.com")
        XCTAssertTrue(sink.identifications.isEmpty)
        XCTAssertTrue(sink.person.isEmpty)

        telemetry.configure(config)
        XCTAssertEqual(sink.identifications, [TelemetryTestIds.revenueCat(1)])
        XCTAssertEqual(sink.person.map(\.props), [["install_week": TelemetryBuckets.isoWeek(today) ?? ""], ["onboarding": "completed"]])
        XCTAssertEqual(sink.person.map(\.once), [false, true])
        // The identify is PostHog's first request, before any event.
        XCTAssertEqual(transport.events.map(\.event), ["$identify", "appLaunched", "app_open"])
        XCTAssertEqual(transport.events.map(\.distinctId), Array(repeating: TelemetryTestIds.revenueCat(1), count: 3))
    }

    func testAfterTheKeysEveryCallIsPassedOnAtOnce() {
        telemetry.processLaunched(inForeground: true)
        telemetry.configure(config)
        telemetry.identify(revenueCatAppUserId: TelemetryTestIds.revenueCat(2))
        telemetry.setPersonProperties(["plan": "premium"], once: false)
        XCTAssertEqual(sink.identifications, [TelemetryTestIds.revenueCat(2)])
        XCTAssertEqual(sink.person.last?.props, ["plan": "premium"])
        XCTAssertEqual(transport.events.map(\.event).dropFirst(2), ["$identify"])
    }

    // MARK: The first locking item

    func testTheFirstLockingItemIsRememberedOnceAndReadBack() throws {
        XCTAssertEqual(telemetry.firstShieldProps(context: "tasks", tryNow: true), ["context": "tasks", "try_now": true])

        telemetry.rememberFirstLocking(userSet: false)
        XCTAssertEqual(try storedText(.firstLocking), #"{"user_set":false}"#)
        telemetry.rememberFirstLocking(userSet: true)
        XCTAssertEqual(try storedText(.firstLocking), #"{"user_set":false}"#)
        XCTAssertEqual(
            telemetry.firstShieldProps(context: "focus", tryNow: false),
            ["context": "focus", "try_now": false, "user_set": false]
        )

        let laterLaunch = makeTelemetry()
        XCTAssertEqual(laterLaunch.firstShieldProps(context: "schedule", tryNow: false)["user_set"], .bool(false))
        laterLaunch.rememberFirstLocking(userSet: true)
        XCTAssertEqual(try storedText(.firstLocking), #"{"user_set":false}"#)
    }
}
