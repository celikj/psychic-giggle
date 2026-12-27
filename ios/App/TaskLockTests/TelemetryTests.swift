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
    private var transport: FakeCaptureTransport!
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
        transport = FakeCaptureTransport()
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
            makeTransport: { transport },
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
        // Both sinks get the same events; PostHog's client adds a screen view after the open.
        XCTAssertEqual(transport.events.map(\.event), ["appLaunched", "app_open", "$screen", "onboarding_started"])
        XCTAssertEqual(transport.events.map(\.event).filter { $0 != "$screen" }, sink.events.map(\.event))

        XCTAssertEqual(try storedText(.installDate), try StoredJSON.encode(today))
        XCTAssertEqual(
            StoredJSON.decode(UsageState.self, try storedText(.usageStats)),
            UsageState(lastOpenAt: 1_796_558_400_000, day: today, opensToday: 1, activeDays: 1)
        )
        XCTAssertEqual(telemetry.installWeek, TelemetryBuckets.isoWeek(today) ?? "")
    }

    func testBothClientsAreToldWhatDeviceThisIs() throws {
        var withAptabase = config
        withAptabase.aptabaseKey = "A-EU-0000000000"
        telemetry.device = .mac
        telemetry.processLaunched(inForeground: true)
        XCTAssertTrue(telemetry.configure(withAptabase))
        let requests = transport.requests
        let aptabase = try XCTUnwrap(requests.first { $0.url.host == "eu.aptabase.com" })
        let postHog = try XCTUnwrap(requests.first { $0.url.host == "eu.i.posthog.com" })
        XCTAssertEqual(aptabase.headers["User-Agent"], TelemetryDevice.mac.userAgent)
        XCTAssertEqual(postHog.headers["User-Agent"], TelemetryDevice.mac.userAgent)
        let own = try XCTUnwrap(postHog.json["properties"] as? [String: Any])
        XCTAssertEqual(own["$os"] as? String, "Mac OS X")
        XCTAssertEqual(own["$device_type"] as? String, "Desktop")
    }

    func testAMacIsAMacWhateverUIKitSaysAndOtherwiseUIKitSays() {
        XCTAssertEqual(TelemetryDevice.resolve(isTablet: true, onMac: true), .mac)
        XCTAssertEqual(TelemetryDevice.resolve(isTablet: false, onMac: true), .mac)
        XCTAssertEqual(TelemetryDevice.resolve(isTablet: true, onMac: false), .tablet)
        XCTAssertEqual(TelemetryDevice.resolve(isTablet: false, onMac: false), .phone)
    }

    func testCurrentUsesThisProcessAndTheTabletFlag() {
        let onMac = ProcessInfo.processInfo.isiOSAppOnMac
        XCTAssertEqual(TelemetryDevice.current(isTablet: true), TelemetryDevice.resolve(isTablet: true, onMac: onMac))
        XCTAssertEqual(TelemetryDevice.current(isTablet: false), TelemetryDevice.resolve(isTablet: false, onMac: onMac))
        XCTAssertEqual(TelemetryDevice.thisProcess, TelemetryDevice.current(isTablet: false))
    }

    func testTheMacStringAndItsPostHogReadingAgree() {
        // The Mac sends a desktop string, and PostHog is told what that string reads as.
        XCTAssertTrue(TelemetryDevice.mac.userAgent.contains("Macintosh"))
        XCTAssertFalse(TelemetryDevice.mac.userAgent.contains("Mobile"))
        XCTAssertEqual(TelemetryDevice.mac.postHogDeviceType, "Desktop")
        XCTAssertEqual(TelemetryDevice.mac.postHogOS, "Mac OS X")
        XCTAssertEqual(TelemetryDevice.phone.postHogDeviceType, "Mobile")
        XCTAssertEqual(TelemetryDevice.tablet.postHogDeviceType, "Tablet")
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
        XCTAssertEqual(transport.requests.count, 3) // appLaunched, app_open and its screen view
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
        XCTAssertEqual(transport.events.map(\.event), ["appLaunched", "app_open", "$screen"])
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
        XCTAssertEqual(transport.events.map(\.event), ["$identify", "appLaunched", "app_open", "$screen"])
        XCTAssertEqual(transport.events.map(\.distinctId), Array(repeating: TelemetryTestIds.revenueCat(1), count: 4))
    }

    func testAfterTheKeysEveryCallIsPassedOnAtOnce() {
        telemetry.processLaunched(inForeground: true)
        telemetry.configure(config)
        telemetry.identify(revenueCatAppUserId: TelemetryTestIds.revenueCat(2))
        telemetry.setPersonProperties(["plan": "premium"], once: false)
        XCTAssertEqual(sink.identifications, [TelemetryTestIds.revenueCat(2)])
        XCTAssertEqual(sink.person.last?.props, ["plan": "premium"])
        XCTAssertEqual(transport.events.map(\.event).dropFirst(3), ["$identify"])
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

    func testAStoredMarkerWinsOverWhatALaterCallClaims() throws {
        try store.setText(#"{"user_set":false}"#, forKey: StoredKey.firstLocking.rawKey, origin: .web)
        telemetry.rememberFirstLocking(userSet: true)
        XCTAssertEqual(try storedText(.firstLocking), #"{"user_set":false}"#)
        XCTAssertEqual(telemetry.firstShieldProps(context: "tasks", tryNow: true)["user_set"], .bool(false))
    }

    func testTheFirstShieldMilestoneIsNamedOnlyWhenItsEventWentOutNow() throws {
        telemetry.processLaunched(inForeground: true)
        telemetry.configure(config)
        // The install's first shield, on this build: the event goes out, and the milestone is named for it once.
        XCTAssertEqual(telemetry.trackFirstShield(context: "tasks", tryNow: true), ["tl_first_shield": "tasks"])
        XCTAssertNil(telemetry.trackFirstShield(context: "focus", tryNow: false))
        XCTAssertEqual(sink.events.map(\.event), ["appLaunched", "app_open", "first_shield_applied"])
        XCTAssertEqual(sink.events.last?.props["context"], "tasks")
        XCTAssertEqual(try storedText(.telemetryOnce), #"["first_shield_applied"]"#)

        // An install that sent the event on an older build: nothing is named, so no wrong, permanent label is written.
        try store.setText(#"["first_shield_applied"]"#, forKey: StoredKey.telemetryOnce.rawKey, origin: .web)
        let laterLaunch = makeTelemetry()
        let laterSink = RecordingTelemetrySink()
        laterLaunch.attach(laterSink)
        laterLaunch.processLaunched(inForeground: true)
        laterLaunch.configure(config)
        XCTAssertNil(laterLaunch.trackFirstShield(context: "schedule", tryNow: false))
        XCTAssertEqual(laterSink.events.map(\.event), ["appLaunched", "app_open"])
        XCTAssertEqual(try storedText(.telemetryOnce), #"["first_shield_applied"]"#)
    }

    // MARK: Before the launch is on record

    func testNothingGoesOutBeforeTheLaunchIsOnRecordAndTheLaunchIsStillFirst() {
        telemetry.track(.addTask)
        XCTAssertTrue(telemetry.configure(config))
        telemetry.track(.addHabit)
        XCTAssertTrue(sink.events.isEmpty, "No keys alone are not enough: the launch has to be on record")
        XCTAssertTrue(transport.requests.isEmpty)

        telemetry.processLaunched(inForeground: true)
        XCTAssertEqual(sink.events.map(\.event), ["appLaunched", "app_open", "addTask", "addHabit"])
        XCTAssertEqual(transport.events.map(\.event), ["appLaunched", "app_open", "$screen", "addTask", "addHabit"])
    }

    func testAMilestoneThatIsInTheSetAlreadyLeavesTheStoredTextAlone() throws {
        try store.setText(#"["first_block_created"]"#, forKey: StoredKey.telemetryOnce.rawKey, origin: .web)
        var changes: [PersistedStore.Change] = []
        let observation = store.observe { changes.append($0) }
        defer { observation.cancel() }

        XCTAssertFalse(telemetry.trackOnce(.firstBlockCreated))
        XCTAssertTrue(changes.isEmpty)
        XCTAssertEqual(try storedText(.telemetryOnce), #"["first_block_created"]"#)
    }

    func testAValidKeyStartsBothClientsAndEachGetsEveryEvent() {
        // `config`'s key names no Aptabase region, so the other tests see PostHog's requests alone.
        var both = config
        both.aptabaseKey = "A-EU-0000000000"
        telemetry.processLaunched(inForeground: true)
        XCTAssertTrue(telemetry.configure(both))
        telemetry.track(.addTask)
        let paths = transport.requests.map { $0.url.path }
        // `URL.path` drops PostHog's trailing slash.
        // PostHog's app_open is followed by its screen view, which Aptabase does not get.
        XCTAssertEqual(paths, ["/api/v0/event", "/i/v0/e", "/api/v0/event", "/i/v0/e", "/i/v0/e", "/api/v0/event", "/i/v0/e"])
        XCTAssertEqual(transport.requests.first?.headers["App-Key"], "A-EU-0000000000")
    }

    func testPostHogIsOffInADebugBuild() {
        // As the web gate refuses dev builds: a live-reload build on a device must not reach
        // production PostHog. Aptabase still gets the events, flagged as debug.
        var dev = config
        dev.isDebug = true
        telemetry.processLaunched(inForeground: true)
        XCTAssertTrue(telemetry.configure(dev))
        telemetry.track(.addTask)
        XCTAssertEqual(sink.events.map(\.event), ["appLaunched", "app_open", "addTask"])
        XCTAssertTrue(transport.requests.isEmpty)
    }

    func testAPresentAptabaseKeyWithNoPostHogKeyStartsNoPostHog() {
        var noPostHog = config
        noPostHog.postHogKey = ""
        telemetry.processLaunched(inForeground: true)
        XCTAssertTrue(telemetry.configure(noPostHog))
        telemetry.track(.addTask)
        XCTAssertEqual(sink.events.map(\.event), ["appLaunched", "app_open", "addTask"])
        XCTAssertTrue(transport.requests.isEmpty)
    }

}

/// The app's version label: three parts everywhere, as the web build's `package.json` spelled it (the final audit's F12).
final class AppVersionTests: XCTestCase {
    func testAVersionWithOneOrTwoPartsGetsItsThird() {
        XCTAssertEqual(AppVersion.threePart("1.1"), "1.1.0")
        XCTAssertEqual(AppVersion.threePart("2"), "2.0.0")
        XCTAssertEqual(AppVersion.threePart("10.20"), "10.20.0")
    }

    func testAVersionWithThreePartsOrMoreIsLeftAsItIs() {
        XCTAssertEqual(AppVersion.threePart("1.1.0"), "1.1.0")
        XCTAssertEqual(AppVersion.threePart("1.2.3.4"), "1.2.3.4")
    }

    func testNothingIsInventedForATextThatIsNotAVersion() {
        XCTAssertEqual(AppVersion.threePart(""), "")
        XCTAssertEqual(AppVersion.threePart("1.1b"), "1.1b")
        XCTAssertEqual(AppVersion.threePart("1."), "1.")
        XCTAssertEqual(AppVersion.threePart(".1"), ".1")
        XCTAssertEqual(AppVersion.threePart("v1.1"), "v1.1")
        XCTAssertEqual(AppVersion.threePart("1..1"), "1..1")
    }

    /// What the three readers get: the stored label of a request made on the web build's `1.1.0` equals the native label of the same store version, so the once-per-version check holds.
    func testTheNativeLabelOfAStoreVersionIsTheWebBuildS() {
        XCTAssertEqual(AppVersion.threePart("1.1"), "1.1.0")
        XCTAssertNotEqual(AppVersion.threePart("1.2"), "1.1.0")
    }
}

/// The lock's health and the crash reports (P3-29): what is reported, and that only fixed words are.
final class LockHealthTests: XCTestCase {
    private func state(shielding: Bool, wanted: Bool, before: Bool? = nil, apps: Bool = true) -> LockHealth.State? {
        LockHealth.state(LockHealth.Reading(
            context: "tasks", shielding: shielding, wanted: wanted, wantedBefore: before ?? wanted, hasSelection: apps
        ))
    }

    func testAShieldThatIsWhatItShouldBeIsNoReport() {
        XCTAssertNil(state(shielding: true, wanted: true))
        XCTAssertNil(state(shielding: false, wanted: false))
    }

    func testALockThatNeverCameOnIsMissingUnlessNoAppsAreChosen() {
        XCTAssertEqual(state(shielding: false, wanted: true), .missing)
        XCTAssertNil(state(shielding: false, wanted: true, apps: false))
    }

    func testALockNothingAsksForIsStuckWithOrWithoutChosenApps() {
        XCTAssertEqual(state(shielding: true, wanted: false), .stuck)
        XCTAssertEqual(state(shielding: true, wanted: false, apps: false), .stuck)
    }

    func testALockThatTurnedWithinTheGraceIsNotJudged() {
        XCTAssertNil(state(shielding: false, wanted: true, before: false))
        XCTAssertNil(state(shielding: true, wanted: false, before: true))
    }

    func testAPassHoldsTheCheckBackUntilTheGraceAfterItsEnd() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func pass(endsIn seconds: Double) -> EmergencyPass {
            EmergencyPass(date: "2027-01-15", expiresAt: (now.timeIntervalSince1970 + seconds) * 1000)
        }
        XCTAssertFalse(LockHealth.passRecent(nil, now: now))
        XCTAssertTrue(LockHealth.passRecent(pass(endsIn: 60), now: now))
        XCTAssertTrue(LockHealth.passRecent(pass(endsIn: -60), now: now))
        XCTAssertFalse(LockHealth.passRecent(pass(endsIn: -LockHealth.grace - 1), now: now))
    }

    func testTheDaysLastMinuteIsNotJudged() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Istanbul"))
        func judged(_ hour: Int, _ minute: Int) throws -> Bool {
            let date = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: hour, minute: minute)))
            return LockHealth.judges(at: date, calendar: calendar)
        }
        XCTAssertTrue(try judged(23, 58))
        XCTAssertFalse(try judged(23, 59))
        XCTAssertTrue(try judged(0, 0))
    }

    func testTheWatchdogIsKnownByItsCodeInEitherForm() {
        XCTAssertEqual(CrashReports.props(signal: 9, termination: "Code 2343432205", build: "29")["kind"], .string("watchdog"))
        XCTAssertEqual(CrashReports.props(signal: 9, termination: "Code 1", build: "29")["kind"], .string("sigkill"))
    }

    func testTheSameProblemIsReportedOnce() {
        var reported = LockHealth.Reported()
        XCTAssertTrue(reported.isNew("step", "tasks", "missing", "2026-12-25"))
        XCTAssertFalse(reported.isNew("step", "tasks", "missing", "2026-12-25"))
        XCTAssertTrue(reported.isNew("step", "tasks", "stuck", "2026-12-25"))
        XCTAssertTrue(reported.isNew("step", "tasks", "missing", "2026-12-26"))
    }

    func testACrashIsSentAsAKindAndABuildOnly() {
        XCTAssertEqual(
            CrashReports.props(signal: 5, termination: "Namespace SIGNAL, Code 5", build: "29"),
            ["kind": .string("sigtrap"), "crashed_build": .string("29")]
        )
        XCTAssertEqual(
            CrashReports.props(signal: 9, termination: "Namespace FRONTBOARD, Code 0x8badf00d", build: "/private/x"),
            ["kind": .string("watchdog"), "crashed_build": .string("unknown")]
        )
        XCTAssertEqual(CrashReports.props(signal: nil, termination: nil, build: "")["kind"], .string("other"))
    }
}
