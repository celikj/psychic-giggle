import Foundation
import XCTest
import TaskLockKit

final class AccessRulesTests: XCTestCase {
    private let now: Double = 1_798_675_200_000
    private let day = AccessRules.decidesWithinMs
    private let ready = AccessRules.Facts(configured: true, premium: false, confirmed: true, plansReady: true, setUp: true)

    func testTheOriginIsTheBuildOnlyInProduction() {
        XCTAssertEqual(AccessRules.origin(originalVersion: "28", production: true), .build(28))
        XCTAssertEqual(AccessRules.origin(originalVersion: " 46 ", production: true), .build(46))
        XCTAssertEqual(AccessRules.origin(originalVersion: "1.0", production: true), .unknown)
        XCTAssertEqual(AccessRules.origin(originalVersion: "", production: true), .unknown)
        XCTAssertEqual(AccessRules.origin(originalVersion: "0", production: true), .unknown)
        XCTAssertEqual(AccessRules.origin(originalVersion: "1.0", production: false), .sandbox)
        XCTAssertEqual(AccessRules.origin(originalVersion: "28", production: false), .sandbox)
    }

    func testMissingOrUnreadableMetadataMeansTheFreePlan() {
        XCTAssertEqual(AccessRules.setting(current: nil, all: []), .free)
        XCTAssertEqual(AccessRules.setting(current: "", all: [""]), .free)
        XCTAssertEqual(AccessRules.setting(current: "HARD", all: ["HARD"]), .free)
        XCTAssertEqual(AccessRules.setting(current: "free", all: ["free", "hard"]), .free)
        XCTAssertEqual(AccessRules.setting(current: "hard", all: ["hard", nil]), .hard)
    }

    func testOffOnAnyOfferingTurnsTheWallOff() {
        XCTAssertEqual(AccessRules.setting(current: "hard", all: ["off", "hard", nil]), .off)
        XCTAssertEqual(AccessRules.setting(current: "off", all: []), .off)
    }

    func testEveryBuildThatWasLiveBeforeKeepsTheFreePlan() {
        for build in [6, 8, 22, 23, 24, 28, AccessRules.firstBuild - 1] {
            for setting in [nil, AccessRules.Setting.hard, .free, .off] {
                let next = AccessRules.decided(AccessRecord(), origin: .build(build), setting: setting, setUp: false, nowMs: now)
                XCTAssertEqual(next.group, .existing, "build \(build)")
            }
        }
    }

    func testANewUserGetsTheGroupOfTheOffering() {
        let origin = AccessRules.Origin.build(AccessRules.firstBuild)
        XCTAssertEqual(AccessRules.decided(AccessRecord(), origin: origin, setting: .hard, setUp: false, nowMs: now).group, .hard)
        XCTAssertEqual(AccessRules.decided(AccessRecord(), origin: origin, setting: .free, setUp: false, nowMs: now).group, .free)
        XCTAssertEqual(AccessRules.decided(AccessRecord(), origin: origin, setting: .off, setUp: false, nowMs: now).group, .unassigned)
    }

    func testNothingIsDecidedUntilBothAnswersAreIn() {
        XCTAssertNil(AccessRules.decided(AccessRecord(), origin: nil, setting: .hard, setUp: true, nowMs: now).group)
        XCTAssertNil(AccessRules.decided(AccessRecord(), origin: .unknown, setting: .hard, setUp: true, nowMs: now).group)
        XCTAssertNil(AccessRules.decided(AccessRecord(), origin: .build(AccessRules.firstBuild), setting: nil, setUp: true, nowMs: now).group)
    }

    func testAPersonNobodyCouldDecideForInADayStaysOutOfTheTest() {
        let waiting = AccessRules.decided(AccessRecord(), origin: .unknown, setting: nil, setUp: true, nowMs: now)
        XCTAssertEqual(waiting.setUpAt, now)
        let soon = AccessRules.decided(waiting, origin: .build(AccessRules.firstBuild), setting: .hard, setUp: true, nowMs: now + day - 1)
        XCTAssertEqual(soon.group, .hard)
        let late = AccessRules.decided(waiting, origin: .build(AccessRules.firstBuild), setting: .hard, setUp: true, nowMs: now + day + 1)
        XCTAssertEqual(late.group, .unassigned)
        let old = AccessRules.decided(waiting, origin: .build(28), setting: .hard, setUp: true, nowMs: now + day + 1)
        XCTAssertEqual(old.group, .existing)
    }

    func testTheGroupStaysOnceItIsDecided() {
        for group in PaywallGroup.allCases {
            for setting in [nil, AccessRules.Setting.free, .hard, .off] {
                let next = AccessRules.decided(AccessRecord(group: group), origin: .build(AccessRules.firstBuild), setting: setting, setUp: true, nowMs: now)
                XCTAssertEqual(next.group, group)
                XCTAssertEqual(next.off, setting == .off)
            }
        }
    }

    func testTheOffSwitchIsRememberedUntilAnOfferingSaysOtherwise() {
        let off = AccessRules.decided(AccessRecord(group: .hard), origin: nil, setting: .off, setUp: true, nowMs: now)
        XCTAssertTrue(off.off)
        XCTAssertFalse(AccessRules.isClosed(off, ready, nowMs: now))
        XCTAssertTrue(AccessRules.decided(off, origin: nil, setting: nil, setUp: true, nowMs: now).off)
        XCTAssertFalse(AccessRules.decided(off, origin: nil, setting: .free, setUp: true, nowMs: now).off)
    }

    func testAGroupPickedInTestFlightIsDecidedAgainInTheAppStoreVersion() {
        let tested = AccessRecord(group: .hard, sandbox: true, closed: true, openUntil: now)
        XCTAssertEqual(AccessRules.decided(tested, origin: .sandbox, setting: .free, setUp: true, nowMs: now).group, .hard)
        let old = AccessRules.decided(tested, origin: .build(28), setting: .hard, setUp: true, nowMs: now)
        XCTAssertEqual(old.group, .existing)
        XCTAssertFalse(old.sandbox)
        XCTAssertFalse(old.closed)
        XCTAssertNil(old.openUntil)
        XCTAssertEqual(AccessRules.decided(tested, origin: .build(AccessRules.firstBuild), setting: .free, setUp: true, nowMs: now).group, .free)
    }

    func testOnlyAFreshInstallIsUndecided() throws {
        XCTAssertNil(AccessRules.starting(stored: nil, otherKeys: []).group)
        XCTAssertEqual(AccessRules.starting(stored: nil, otherKeys: ["tl_tasks"]).group, .existing)
        XCTAssertEqual(AccessRules.starting(stored: "not json", otherKeys: []).group, .existing)
        XCTAssertEqual(AccessRules.starting(stored: #"{"v":2,"group":"hard"}"#, otherKeys: []).group, .existing)
        XCTAssertEqual(AccessRules.starting(stored: #"{"v":1,"group":"later"}"#, otherKeys: []).group, .existing)
        XCTAssertNil(AccessRules.starting(stored: #"{"v":1}"#, otherKeys: ["tl_tasks"]).group)
        let record = AccessRecord(group: .hard, sandbox: true, off: true, closed: true, openUntil: now, setUpAt: now)
        XCTAssertEqual(AccessRules.starting(stored: try StoredJSON.encode(record), otherKeys: ["tl_tasks"]), record)
    }

    func testOnlyAHardUserWhoseAccessIsKnownToHaveEndedIsClosed() {
        XCTAssertTrue(AccessRules.isClosed(AccessRecord(group: .hard), ready, nowMs: now))
        for group in [nil, PaywallGroup.existing, .free, .unassigned] {
            XCTAssertFalse(AccessRules.isClosed(AccessRecord(group: group, closed: true), ready, nowMs: now))
        }
        let holds: [WritableKeyPath<AccessRules.Facts, Bool>] = [\.configured, \.confirmed, \.plansReady, \.setUp]
        for hold in holds {
            var facts = ready
            facts[keyPath: hold] = false
            XCTAssertFalse(AccessRules.isClosed(AccessRecord(group: .hard), facts, nowMs: now))
        }
        var premium = ready
        premium.premium = true
        XCTAssertFalse(AccessRules.isClosed(AccessRecord(group: .hard, closed: true), premium, nowMs: now))
    }

    func testAClosedAppStaysClosedOffline() {
        var offline = ready
        offline.confirmed = false
        offline.plansReady = false
        XCTAssertTrue(AccessRules.isClosed(AccessRecord(group: .hard, closed: true), offline, nowMs: now))
    }

    func testBeforeTheStoreIsAskedOnlyAClosedAppIsClosed() {
        let launching = AccessRules.Facts(configured: false, premium: false, confirmed: false, plansReady: false, setUp: true, storeAsked: false)
        XCTAssertTrue(AccessRules.isClosed(AccessRecord(group: .hard, closed: true), launching, nowMs: now))
        XCTAssertFalse(AccessRules.isClosed(AccessRecord(group: .hard), launching, nowMs: now))
        XCTAssertFalse(AccessRules.isClosed(AccessRecord(group: .hard, off: true, closed: true), launching, nowMs: now))
        XCTAssertFalse(AccessRules.isClosed(AccessRecord(group: .hard, closed: true, openUntil: now + 1), launching, nowMs: now))
        for group in [nil, PaywallGroup.existing, .free, .unassigned] {
            XCTAssertFalse(AccessRules.isClosed(AccessRecord(group: group, closed: true), launching, nowMs: now))
        }
    }

    func testContinuingLastsADayAndNoLongerWhenTheClockIsMoved() {
        let record = AccessRecord(group: .hard, openUntil: now + AccessRules.continuesForMs)
        XCTAssertFalse(AccessRules.isClosed(record, ready, nowMs: now))
        XCTAssertFalse(AccessRules.isClosed(record, ready, nowMs: now + AccessRules.continuesForMs - 1))
        XCTAssertTrue(AccessRules.isClosed(record, ready, nowMs: now + AccessRules.continuesForMs))
        XCTAssertTrue(AccessRules.isClosed(record, ready, nowMs: now - 60_000))
    }

    func testOnlyACancelledHardUserHasAnEndForTheLocks() {
        let end = Date(timeIntervalSince1970: now / 1000)
        XCTAssertEqual(AccessRules.locksEnd(AccessRecord(group: .hard), premium: true, cancelledEnd: end), end)
        XCTAssertNil(AccessRules.locksEnd(AccessRecord(group: .hard), premium: true, cancelledEnd: nil))
        XCTAssertNil(AccessRules.locksEnd(AccessRecord(group: .hard), premium: false, cancelledEnd: end))
        XCTAssertNil(AccessRules.locksEnd(AccessRecord(group: .hard, off: true), premium: true, cancelledEnd: end))
        for group in [PaywallGroup.existing, .free, .unassigned] {
            XCTAssertNil(AccessRules.locksEnd(AccessRecord(group: group), premium: true, cancelledEnd: end))
        }
    }
}

@MainActor
final class AccessGateTests: XCTestCase {
    private final class World: @unchecked Sendable {
        var facts = AccessRules.Facts(configured: true, premium: false, confirmed: false, plansReady: false, setUp: false)
        var origin = AccessRules.Origin.build(AccessRules.firstBuild)
        var asked = 0
    }

    private let suite = "test.tasklock.access-gate"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var clock: ManualClock!
    private var sink: RecordingTelemetrySink!
    private var telemetry: Telemetry!
    private var world: World!
    private var changes = 0
    private var groups: [PaywallGroup] = []

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        clock = ManualClock()
        sink = RecordingTelemetrySink()
        world = World()
        changes = 0
        groups = []
        makeTelemetry()
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func makeTelemetry() {
        let clock = self.clock!
        let quiet = PersistedStore(preferences: PreferencesStore(defaults: UserDefaults(suiteName: suite + ".telemetry")!))
        quiet.reset(origin: .native)
        telemetry = Telemetry(store: quiet, makeTransport: { FakeCaptureTransport() }, now: { clock.now })
        telemetry.attach(sink)
        XCTAssertTrue(telemetry.configure(Telemetry.Config(
            aptabaseKey: "A-0000000000", isDebug: false, appVersion: "1.3.0", postHogKey: "",
            context: TelemetryContext(build: "46", iosMajor: "26", distribution: .appStore)
        )))
        telemetry.processLaunched(inForeground: true)
    }

    private func makeGate() -> AccessGate {
        let world = self.world!
        let clock = self.clock!
        let gate = AccessGate(store: store, telemetry: telemetry, facts: { world.facts }, origin: {
            world.asked += 1
            return world.origin
        }, now: { clock.now })
        gate.onChange = { [weak self] in self?.changes += 1 }
        gate.onGroup = { [weak self] in self?.groups.append($0) }
        return gate
    }

    private func settle(_ gate: AccessGate, asked: Int = 1) async {
        for _ in 0..<200 where world.asked < asked { await Task.yield() }
        for _ in 0..<20 { await Task.yield() }
    }

    private func loadPreferencesFrom12() throws {
        let dump = try XCTUnwrap(JSONSerialization.jsonObject(with: try SharedFixture.data(named: "preferences-1.2.json")) as? [String: String])
        for (key, text) in dump { try store.setText(text, forKey: key, origin: .native) }
    }

    private func hardUser() async -> AccessGate {
        let gate = makeGate()
        gate.start()
        await settle(gate)
        gate.offeringsArrived(current: "hard", all: ["hard", nil])
        XCTAssertEqual(gate.group, .hard)
        return gate
    }

    private func finishSetup() {
        world.facts.setUp = true
        world.facts.confirmed = true
        world.facts.plansReady = true
    }

    func testANewUserMeetsTheWallOnlyOnceSetupIsDone() async {
        let gate = await hardUser()
        world.facts.confirmed = true
        world.facts.plansReady = true
        gate.refresh()
        XCTAssertFalse(gate.closed)
        world.facts.setUp = true
        gate.refresh()
        XCTAssertTrue(gate.closed)
        XCTAssertEqual(changes, 1)
        XCTAssertEqual(groups, [.hard])
    }

    func testTheFreeGroupNeverMeetsTheWall() async {
        let gate = makeGate()
        gate.start()
        await settle(gate)
        gate.offeringsArrived(current: nil, all: [nil, nil])
        finishSetup()
        gate.refresh()
        XCTAssertEqual(gate.group, .free)
        gate.offeringsArrived(current: "hard", all: ["hard"])
        XCTAssertEqual(gate.group, .free)
        XCTAssertFalse(gate.closed)
        XCTAssertEqual(changes, 0)
    }

    func testAReinstallByAnEarlierUserKeepsTheFreePlan() async {
        world.origin = .build(28)
        let gate = makeGate()
        gate.start()
        await settle(gate)
        gate.offeringsArrived(current: "hard", all: ["hard"])
        finishSetup()
        gate.refresh()
        XCTAssertEqual(gate.group, .existing)
        XCTAssertFalse(gate.closed)
    }

    func testAnUpgradeFrom12KeepsWhatEachPersonHad() async throws {
        let people: [(name: String, premium: Bool)] = [("active free user", false), ("trial user", true), ("subscriber", true), ("lifetime owner", true)]
        for person in people {
            store.reset(origin: .native)
            try loadPreferencesFrom12()
            let before = try store.text(forKey: StoredKey.tasks.rawKey)
            world.origin = .build(AccessRules.firstBuild)
            finishSetup()
            world.facts.premium = person.premium
            let gate = makeGate()
            gate.start()
            gate.offeringsArrived(current: "hard", all: ["hard"])
            for _ in 0..<20 { await Task.yield() }
            XCTAssertEqual(gate.group, .existing, person.name)
            XCTAssertFalse(gate.closed, person.name)
            world.facts.premium = false
            clock.advance(days: 30)
            gate.appBecameActive()
            XCTAssertFalse(gate.closed, person.name)
            XCTAssertNil(AccessRules.locksEnd(gate.record, premium: person.premium, cancelledEnd: clock.now), person.name)
            XCTAssertEqual(try store.text(forKey: StoredKey.tasks.rawKey), before, person.name)
        }
        XCTAssertEqual(world.asked, 0)
    }

    func testTheGroupOutlivesTheExperimentAndWorksOffline() async {
        _ = await hardUser()
        finishSetup()
        let next = makeGate()
        XCTAssertEqual(next.group, .hard)
        next.start()
        next.offeringsArrived(current: nil, all: [nil])
        XCTAssertEqual(next.group, .hard)
        XCTAssertTrue(next.closed)
        world.facts.confirmed = false
        world.facts.plansReady = false
        let offline = makeGate()
        XCTAssertTrue(offline.closed)
        offline.start()
        XCTAssertTrue(offline.closed)
    }

    func testAClosedAppIsStillClosedWhenItIsLaunchedAgain() async {
        let gate = await hardUser()
        finishSetup()
        gate.refresh()
        XCTAssertTrue(gate.closed)
        changes = 0
        world.facts = AccessRules.Facts(configured: false, premium: false, confirmed: false, plansReady: false, setUp: true, storeAsked: false)
        let next = makeGate()
        next.start()
        next.appBecameActive()
        XCTAssertTrue(next.closed)
        XCTAssertTrue(makeGate().closed)
        world.facts.configured = true
        world.facts.storeAsked = true
        next.refresh()
        XCTAssertTrue(next.closed)
        XCTAssertEqual(changes, 0)
        world.facts.premium = true
        next.refresh()
        XCTAssertFalse(next.closed)
        XCTAssertEqual(changes, 1)
    }

    func testABuildWithoutAStoreKeyOpensAClosedApp() async {
        let gate = await hardUser()
        finishSetup()
        gate.refresh()
        world.facts = AccessRules.Facts(configured: false, premium: false, confirmed: false, plansReady: false, setUp: true)
        let next = makeGate()
        next.start()
        XCTAssertFalse(next.closed)
    }

    func testTheOffSwitchOpensAClosedAppAtOnce() async {
        let gate = await hardUser()
        finishSetup()
        gate.refresh()
        XCTAssertTrue(gate.closed)
        gate.offeringsArrived(current: "hard", all: ["hard", "off"])
        XCTAssertFalse(gate.closed)
        XCTAssertFalse(gate.isHard)
        XCTAssertEqual(changes, 2)
        XCTAssertFalse(makeGate().closed)
        gate.offeringsArrived(current: "hard", all: ["hard", nil])
        XCTAssertTrue(gate.closed)
    }

    func testPremiumOpensTheAppAndItsEndClosesIt() async {
        let gate = await hardUser()
        finishSetup()
        gate.refresh()
        world.facts.premium = true
        gate.refresh()
        XCTAssertFalse(gate.closed)
        world.facts.premium = false
        world.facts.confirmed = false
        gate.refresh()
        XCTAssertFalse(gate.closed)
        world.facts.confirmed = true
        gate.refresh()
        XCTAssertTrue(gate.closed)
        XCTAssertEqual(changes, 3)
    }

    func testContinueForNowOpensTheAppForADay() async {
        let gate = await hardUser()
        gate.continueForNow()
        XCTAssertNil(gate.record.openUntil)
        finishSetup()
        gate.refresh()
        gate.continueForNow()
        XCTAssertFalse(gate.closed)
        XCTAssertFalse(makeGate().closed)
        clock.advance(minutes: 23 * 60)
        gate.refresh()
        XCTAssertFalse(gate.closed)
        clock.advance(minutes: 61)
        gate.refresh()
        XCTAssertTrue(gate.closed)
    }

    func testAStoreThatDoesNotAnswerIsAskedAgain() async {
        world.origin = .unknown
        finishSetup()
        let gate = makeGate()
        gate.start()
        await settle(gate)
        gate.offeringsArrived(current: "hard", all: ["hard"])
        XCTAssertNil(gate.group)
        XCTAssertFalse(gate.closed)
        world.origin = .build(AccessRules.firstBuild)
        gate.appBecameActive()
        await settle(gate, asked: 2)
        XCTAssertEqual(gate.group, .hard)
    }

    func testResettingTheAppDataKeepsTheGroupAndStartsSetupAgain() async {
        let gate = await hardUser()
        finishSetup()
        gate.refresh()
        XCTAssertTrue(gate.closed)
        world.facts.setUp = false
        store.reset(origin: .native)
        XCTAssertFalse(gate.closed)
        XCTAssertEqual(gate.group, .hard)
        XCTAssertEqual(makeGate().group, .hard)
    }

    func testTheGroupCanBeChosenOnlyInTheSandbox() async {
        let live = makeGate()
        let liveOffers = await live.offersTesting()
        XCTAssertFalse(liveOffers)
        live.chooseForTesting(.hard)
        XCTAssertNil(live.group)

        store.reset(origin: .native)
        world.origin = .sandbox
        finishSetup()
        let tested = makeGate()
        let offers = await tested.offersTesting()
        XCTAssertTrue(offers)
        tested.chooseForTesting(.hard)
        XCTAssertTrue(tested.closed)
        XCTAssertTrue(tested.record.sandbox)
        tested.chooseForTesting(.existing)
        XCTAssertFalse(tested.closed)
        XCTAssertEqual(groups, [.hard, .existing])
    }

    func testEveryEventSaysWhichGroupThePersonIsIn() async {
        telemetry.track(.addTask)
        XCTAssertEqual(sink.events.last?.props["paywall_group"], "undecided")
        _ = await hardUser()
        telemetry.track(.addTask)
        XCTAssertEqual(sink.events.last?.props["paywall_group"], "hard")
        XCTAssertEqual(sink.person.last?.props, ["paywall_group": "hard"])
    }
}

final class AccessEndTests: AppGroupTestCase {
    func testTheLocksEndOnlyAtTheSavedTime() throws {
        let defaults = try XCTUnwrap(TaskLockShared.defaults)
        let end = Date(timeIntervalSince1970: 1_798_675_200)
        XCTAssertFalse(TaskLockShared.accessEnded(at: end, store: defaults))
        TaskLockShared.saveAccessEnd(end, store: defaults)
        XCTAssertFalse(TaskLockShared.accessEnded(at: end.addingTimeInterval(-1), store: defaults))
        XCTAssertTrue(TaskLockShared.accessEnded(at: end, store: defaults))
        TaskLockShared.saveAccessEnd(nil, store: defaults)
        XCTAssertFalse(TaskLockShared.accessEnded(at: end.addingTimeInterval(60), store: defaults))
    }
}
