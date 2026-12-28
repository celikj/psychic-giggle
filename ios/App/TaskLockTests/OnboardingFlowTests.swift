import Foundation
import SwiftUI
import XCTest
import TaskLockKit

final class OnboardingFlowTests: XCTestCase {
    private var fixture: [String: JSONValue]!

    private struct FixtureError: Error, CustomStringConvertible {
        let description: String
    }

    override func setUpWithError() throws {
        fixture = try SharedJSON.fixture(named: "onboarding-flow.json")
    }

    private func member(_ value: JSONValue, _ name: String) -> JSONValue? {
        SharedJSON.object(value)[name]
    }

    private func cases(_ name: String, file: StaticString = #filePath, line: UInt = #line) -> [JSONValue] {
        let values = SharedJSON.array(fixture[name])
        XCTAssertFalse(values.isEmpty, "The fixture has no \(name) cases", file: file, line: line)
        return values
    }

    private func label(_ testCase: JSONValue) -> String {
        SharedJSON.string(member(testCase, "name")) ?? "?"
    }

    private func authResult(_ value: JSONValue) throws -> ScreenTimeAuthResult {
        ScreenTimeAuthResult(
            outcome: try XCTUnwrap(SharedJSON.string(member(value, "outcome")).flatMap(ScreenTimeAuthResult.Outcome.init(rawValue:))),
            code: SharedJSON.string(member(value, "code")),
            message: SharedJSON.string(member(value, "message"))
        )
    }

    private func action(_ value: JSONValue) throws -> OnboardingAction {
        let fields = SharedJSON.object(value)
        let type = SharedJSON.string(fields["type"]) ?? ""
        switch type {
        case "next": return .next
        case "back": return .back
        case "skip": return .skip
        case "paywall_done": return .paywallDone
        case "notifications_done": return .notificationsDone
        case "lock_check_done": return .lockCheckDone
        case "sleep_done": return .sleepDone
        case "uninstall_lock_done": return .uninstallLockDone
        case "auth_result": return .authResult(try authResult(try XCTUnwrap(fields["result"], "auth_result needs a result")))
        case "setup_done":
            return .setupDone(
                authorization: try XCTUnwrap(SharedJSON.string(fields["authorization"]).flatMap(ScreenTimeAuthorization.init(rawValue:))),
                selectionCount: Int(try XCTUnwrap(SharedJSON.number(fields["selectionCount"])))
            )
        case "first_item_done":
            return .firstItemDone(saved: SharedJSON.bool(fields["saved"]) ?? false, lockUp: SharedJSON.bool(fields["lockUp"]) ?? false)
        default:
            XCTFail("Unknown action \(type) in the fixture")
            throw FixtureError(description: "unknown action \(type)")
        }
    }

    private func run(_ testCase: JSONValue) throws -> OnboardingState {
        let mode = try XCTUnwrap(SharedJSON.string(member(testCase, "mode")).flatMap(OnboardingMode.init(rawValue:)))
        return try SharedJSON.array(member(testCase, "actions")).map(action).reduce(OnboardingFlow.start(mode), OnboardingFlow.advance)
    }

    private func json(_ result: ScreenTimeAuthResult) -> JSONValue {
        var members: [String: JSONValue] = ["outcome": .string(result.outcome.rawValue)]
        if let code = result.code { members["code"] = .string(code) }
        if let message = result.message { members["message"] = .string(message) }
        return .object(members)
    }

    private func json(_ state: OnboardingState) -> JSONValue {
        var members: [String: JSONValue] = [
            "mode": .string(state.mode.rawValue),
            "skippedPlan": .bool(state.skippedPlan),
        ]
        switch state.phase {
        case .plan(let step):
            members["step"] = .string(step.rawValue)
        case .paywall:
            members["step"] = .string("paywall")
        case .howItWorks:
            members["step"] = .string("how_it_works")
        case .firstItem(let result):
            members["step"] = .string("first_item")
            if let result { members["result"] = json(result) }
        case .firstLockCheck:
            members["step"] = .string("first_lock_check")
        case .sleep:
            members["step"] = .string("sleep")
        case .uninstallLock:
            members["step"] = .string("uninstall_lock")
        case .notifications:
            members["step"] = .string("notifications")
        case .widget:
            members["step"] = .string("widget")
        case .done(let tryNow):
            members["step"] = .string("done")
            members["tryNow"] = .string(tryNow.rawValue)
        }
        return .object(members)
    }

    func testTheStepsKeepTheirAnalyticsPositions() {
        XCTAssertEqual(OnboardingStep.allCases.map(\.rawValue), SharedJSON.array(fixture["steps"]).compactMap(SharedJSON.string))
        XCTAssertEqual(OnboardingStep.welcome.position, 1)
        XCTAssertEqual(OnboardingStep.getDone.position, 2)
        XCTAssertEqual(OnboardingStep.questions.position, 3)
        XCTAssertEqual(OnboardingStep.projection.position, 4)
        XCTAssertEqual(OnboardingStep.attribution.position, 5)
        XCTAssertEqual(OnboardingStep.screenTimePermission.position, 6)
        XCTAssertEqual(OnboardingStep.paywall.position, 7)
        XCTAssertEqual(OnboardingStep.howItWorks.position, 8)
        XCTAssertEqual(OnboardingStep.appSelection.position, 9)
        XCTAssertEqual(OnboardingStep.appSelection.rawValue, "app_selection")
        XCTAssertEqual(OnboardingStep.firstItem.position, 10)
        XCTAssertEqual(OnboardingStep.firstLockCheck.position, 11)
        XCTAssertEqual(OnboardingStep.notifications.position, 12)
        XCTAssertEqual(OnboardingStep.widget.position, 13)
        XCTAssertEqual(OnboardingStep.sleep.position, 14)
        XCTAssertEqual(OnboardingStep.uninstallLock.position, 15)
        XCTAssertEqual(OnboardingStep.allCases.count, 15)
        XCTAssertEqual(Set(OnboardingStep.runOrder), Set(OnboardingStep.allCases))
        XCTAssertEqual(OnboardingStep.plan.map(\.rawValue), ["welcome", "get_done", "questions", "projection", "attribution", "screen_time_permission"])
        XCTAssertEqual(OnboardingStep.resumable.count, OnboardingStep.allCases.count)
    }

    func testEveryTransitionMatchesTheReference() throws {
        let transitions = cases("transitions")
        XCTAssertGreaterThanOrEqual(transitions.count, 80)
        for testCase in transitions {
            XCTAssertEqual(json(try run(testCase)), member(testCase, "expect"), label(testCase))
        }
    }

    func testTheMilestonesMatchTheReference() throws {
        for testCase in cases("milestones") {
            let firstItem = try XCTUnwrap(SharedJSON.string(member(testCase, "firstItem")).flatMap(FirstRunRecord.FirstItem.init(rawValue:)))
            let result = OnboardingFlow.milestones(try run(testCase), firstItem: firstItem).map { milestones -> JSONValue in
                .object([
                    "tl_onboarding": .string(milestones.onboarding.rawValue),
                    "tl_first_item": .string(milestones.firstItem.rawValue),
                    "tl_try_now": .string(milestones.tryNow.rawValue),
                ])
            }
            XCTAssertEqual(result ?? .null, member(testCase, "expect") ?? .null, label(testCase))
        }
    }

    func testASavedRunReturnsWhereTheReferenceSays() throws {
        let resume = cases("resume")
        XCTAssertEqual(resume.count, 18)
        for testCase in resume {
            let step = try XCTUnwrap(SharedJSON.string(member(testCase, "step")).flatMap(OnboardingStep.init(rawValue:)))
            let progress = OnboardingProgress(mode: .firstRun, skippedPlan: SharedJSON.bool(member(testCase, "skippedPlan")) ?? false, step: step, answers: OnboardingAnswers(goals: [.workout]))
            XCTAssertEqual(json(OnboardingFlow.resume(progress)), member(testCase, "expect"), label(testCase))
        }
    }

    func testTheLifeProjectionCountsInWakingHours() {
        XCTAssertEqual(OnboardingFlow.lifeProjection(dailyMinutes: 240), LifeProjection(daysThisYear: 91, yearsOfLife: 15, yearsBack: 5))
        XCTAssertEqual(OnboardingFlow.lifeProjection(dailyMinutes: 45), LifeProjection(daysThisYear: 17, yearsOfLife: 3, yearsBack: 1))
        XCTAssertEqual(OnboardingFlow.lifeProjection(dailyMinutes: 1200), LifeProjection(daysThisYear: 365, yearsOfLife: 60, yearsBack: 18))
        XCTAssertNil(OnboardingFlow.lifeProjection(dailyMinutes: nil))
        XCTAssertNil(OnboardingFlow.lifeProjection(dailyMinutes: 0))
        XCTAssertNil(OnboardingFlow.lifeProjection(dailyMinutes: 2000))
        XCTAssertEqual(OnboardingFlow.lifeProjection(dailyMinutes: 240, age: .from18), LifeProjection(daysThisYear: 91, yearsOfLife: 17, yearsBack: 5))
        XCTAssertEqual(OnboardingFlow.lifeProjection(dailyMinutes: 240, age: .from55)?.yearsOfLife, 8)
        XCTAssertEqual(OnboardingFlow.lifeProjection(dailyMinutes: 240, age: .over64)?.yearsOfLife, 5)
        XCTAssertEqual(OnboardingAge.over64.yearsAhead, 20)
    }

    func testTheProjectionMatchesTheReference() {
        for testCase in cases("projection") {
            let estimate = SharedJSON.number(member(testCase, "estimate"))
            let result = OnboardingFlow.projectReclaimedTime(estimate).map { projection -> JSONValue in
                .object(["dailyMinutes": .number(Double(projection.dailyMinutes)), "weeklyMinutes": .number(Double(projection.weeklyMinutes))])
            }
            XCTAssertEqual(result ?? .null, member(testCase, "expect") ?? .null, "estimate \(String(describing: estimate))")
        }
        for estimate in [Double.nan, .infinity, -.infinity] {
            XCTAssertNil(OnboardingFlow.projectReclaimedTime(estimate))
            XCTAssertNil(OnboardingFlow.timeWonBack(dailyMinutes: estimate, goal: .workout))
        }
    }

    func testTheTimeWonBackMatchesTheReference() throws {
        let cases = cases("timeWonBack")
        XCTAssertEqual(cases.count, 21)
        for testCase in cases {
            let estimate = SharedJSON.number(member(testCase, "estimate"))
            let goal = SharedJSON.string(member(testCase, "goal")).flatMap(OnboardingGoal.init(rawValue:))
            let result = OnboardingFlow.timeWonBack(dailyMinutes: estimate, goal: goal)
            let expected = member(testCase, "expect") ?? .null
            if expected == .null {
                XCTAssertNil(result, label(testCase))
                continue
            }
            let won = try XCTUnwrap(result, label(testCase))
            XCTAssertEqual(won.dailyMinutes, Int(try XCTUnwrap(SharedJSON.number(member(expected, "dailyMinutes")))), label(testCase))
            XCTAssertEqual(won.daysAYear, Int(try XCTUnwrap(SharedJSON.number(member(expected, "daysAYear")))), label(testCase))
            XCTAssertEqual(won.hoursAYear, try XCTUnwrap(SharedJSON.number(member(expected, "hoursAYear"))), accuracy: 0.0001, label(testCase))
            if let equivalent = member(expected, "equivalent"), equivalent != .null {
                let counted = try XCTUnwrap(won.equivalent, label(testCase))
                XCTAssertEqual(counted.count, Int(try XCTUnwrap(SharedJSON.number(member(equivalent, "count")))), label(testCase))
                XCTAssertEqual(counted.goal.rawValue, SharedJSON.string(member(equivalent, "goal")), label(testCase))
            } else {
                XCTAssertNil(won.equivalent, label(testCase))
            }
        }
    }

    func testAboutKeepsTheDigitsThatMatter() {
        XCTAssertEqual(OnboardingFlow.about(182.5), 180)
        XCTAssertEqual(OnboardingFlow.about(121.67), 120)
        XCTAssertEqual(OnboardingFlow.about(99.6), 100)
        XCTAssertEqual(OnboardingFlow.about(45.6), 46)
        XCTAssertEqual(OnboardingFlow.about(3.8), 4)
        XCTAssertEqual(OnboardingFlow.about(1.27), 1)
        XCTAssertEqual(OnboardingFlow.about(0.49), 0)
        XCTAssertEqual(OnboardingFlow.about(-3), 0)
    }

    func testTheFirstTasksMatchTheReference() {
        let cases = cases("firstTasks")
        XCTAssertEqual(cases.count, 17)
        for testCase in cases {
            let goal = SharedJSON.string(member(testCase, "goal")).flatMap(OnboardingGoal.init(rawValue:))
            let unfinished = SharedJSON.string(member(testCase, "unfinished")).flatMap(OnboardingUnfinished.init(rawValue:))
            let occupation = SharedJSON.string(member(testCase, "occupation")) ?? ""
            let ids = OnboardingFlow.firstTaskIdeas(goal: goal, unfinished: unfinished, occupation: occupation).map(\.id)
            XCTAssertEqual(ids, SharedJSON.array(member(testCase, "expect")).compactMap(SharedJSON.string), label(testCase))
            XCTAssertLessThanOrEqual(ids.count, 3, label(testCase))
            XCTAssertEqual(Set(ids).count, ids.count, label(testCase))
        }
    }

    func testTheRatingAskLeadsWhereTheReferenceSays() throws {
        let cases = cases("rating")
        XCTAssertEqual(cases.count, 3)
        for testCase in cases {
            let answer = try XCTUnwrap(SharedJSON.string(member(testCase, "answer")).flatMap(OnboardingRatingAnswer.init(rawValue:)))
            let result: JSONValue = OnboardingRatingRules.step(after: answer).map { .string($0.rawValue) } ?? .null
            XCTAssertEqual(result, member(testCase, "expect") ?? .null, answer.rawValue)
        }
        for answer in OnboardingRatingAnswer.allCases {
            XCTAssertNotNil(OnboardingRatingAnswer(rawValue: answer.rawValue))
        }
    }

    func testTheFirstRunEntryMatchesTheReference() throws {
        let entries = cases("firstRunEntry")
        XCTAssertEqual(entries.count, 10)
        for testCase in entries {
            guard case .bool(let onboarded)? = member(testCase, "onboarded") else { return XCTFail("onboarded") }
            let backup = try XCTUnwrap(SharedJSON.string(member(testCase, "backup")).flatMap(BackupCheck.init(rawValue:)))
            XCTAssertEqual(OnboardingFlow.firstRunEntry(onboarded: onboarded, backup: backup).rawValue, SharedJSON.string(member(testCase, "expect")), "\(onboarded) \(backup)")
        }
    }

    func testABackupCheckInProgressNeverPresentsOnboarding() {
        XCTAssertEqual(OnboardingFlow.firstRunEntry(onboarded: false, backup: .pending), .wait)
        XCTAssertEqual(OnboardingFlow.firstRunEntry(onboarded: false, backup: .restored), .home)
    }

    func testTheAttributionValuesAreThePersonPropertys() {
        XCTAssertEqual(OnboardingAttribution.allCases.map(\.rawValue), PostHogPersonProperties.allowedValues["acquisition_channel"])
        XCTAssertNil(PostHogPersonProperties.allowedValues["goal"])
        XCTAssertNil(PostHogPersonProperties.allowedValues["occupation"])
    }
}

final class FirstSessionTests: XCTestCase {
    func testCreatesNothingUntilSomethingIsTypedOrChosen() {
        XCTAssertNil(OnboardingFlow.planFirstItem(title: "", daily: false, time: "09:00"))
        XCTAssertNil(OnboardingFlow.planFirstItem(title: "   ", daily: false, time: "09:00"))
    }

    func testTodayIsATaskAndADailyKeepsOrDefaultsItsTime() {
        XCTAssertEqual(OnboardingFlow.planFirstItem(title: " Write the essay ", daily: false, time: "09:00")?.title, "Write the essay")
        XCTAssertEqual(OnboardingFlow.planFirstItem(title: "Read", daily: true, time: "21:00")?.time, "21:00")
        XCTAssertEqual(OnboardingFlow.planFirstItem(title: "Read", daily: true, time: "25:99")?.time, OnboardingFlow.firstItemDefaultTime)
        XCTAssertEqual(OnboardingFlow.firstItemDefaultTime, "09:00")
    }

    func testCapsTheTitleAtEighty() {
        let long = OnboardingFlow.planFirstItem(title: String(repeating: "x", count: 200), daily: false, time: "09:00")
        XCTAssertEqual(long?.title.count, OnboardingFlow.firstItemTitleLimit)
        XCTAssertEqual(OnboardingFlow.firstItemTitleLimit, 80)
    }
}

final class OnboardingProgressTests: XCTestCase {
    private let suite = "test.tasklock.onboarding-progress"
    private var defaults: UserDefaults!
    private var store: PersistedStore!

    override func setUpWithError() throws {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private var key: String { StoredKey.onboardingProgress.rawKey }

    private func put(_ text: String) throws {
        try store.setText(text, forKey: key, origin: .web)
    }

    func testTheFixtureIsTheTextNativeWrites() throws {
        XCTAssertEqual(key, "tl_onboarding_progress")
        let text = try TaskLockFixture.text(key)
        let progress = try XCTUnwrap(StoredJSON.decode(OnboardingProgress.self, text))
        XCTAssertEqual(
            progress,
            OnboardingProgress(
                mode: .firstRun, skippedPlan: false, step: .questions,
                answers: OnboardingAnswers(goals: [.workout, .reading], unfinished: .twoToFive, estimatedDailyMinutes: 210, occupation: "Designer", attribution: .friend)
            )
        )
        XCTAssertEqual(try StoredJSON.encode(progress), text)
        XCTAssertEqual(OnboardingProgress.version, 1)
        XCTAssertNil(progress.answers.age)
    }

    func testTheAgeIsSavedAndReadBack() throws {
        try put(#"{"v":1,"mode":"first_run","skippedPlan":false,"step":"questions","answers":{"goals":[],"age":"25_34"}}"#)
        XCTAssertEqual(OnboardingProgress.read(in: store)?.answers.age, .from25)
        try put(#"{"v":1,"mode":"first_run","skippedPlan":false,"step":"questions","answers":{"goals":[],"age":"ninety"}}"#)
        XCTAssertNil(OnboardingProgress.read(in: store)?.answers.age)
        let answers = OnboardingAnswers(age: .over64)
        XCTAssertEqual(try StoredJSON.decode(OnboardingAnswers.self, StoredJSON.encode(answers))?.age, .over64)
    }

    func testAMemberThisBuildDoesNotKnowIsKept() throws {
        let text = try TaskLockFixture.text("tl_onboarding_progress.extra")
        let progress = try XCTUnwrap(StoredJSON.decode(OnboardingProgress.self, text))
        XCTAssertEqual(progress.unknownFields["future"], .bool(true))
        XCTAssertEqual(progress.step, .paywall)
        XCTAssertTrue(progress.skippedPlan)
        XCTAssertEqual(try StoredJSON.encode(progress), text)
    }

    func testNothingSavedIsNoRun() {
        XCTAssertNil(OnboardingProgress.read(in: store))
        try? put("null")
        XCTAssertNil(OnboardingProgress.read(in: store))
    }

    func testOnlyASavedFirstRunWithAScreenItCanReturnToIsRead() throws {
        try put(#"{"v":1,"mode":"first_run","skippedPlan":true,"step":"questions","answers":{"goals":["workout"]}}"#)
        XCTAssertEqual(OnboardingProgress.read(in: store)?.step, .questions)
        for bad in [
            "", "not json", "{}",
            #"{"v":2,"mode":"first_run","step":"welcome"}"#,
            #"{"v":1,"mode":"replay","step":"welcome"}"#,
            #"{"mode":"first_run","step":"welcome"}"#,
            #"{"v":1,"step":"welcome"}"#,
            #"{"v":1,"mode":"first_run"}"#,
            #"{"v":1,"mode":"first_run","step":"done"}"#,
            #"{"v":1,"mode":"first_run","step":3}"#,
            #"{"v":1,"mode":"student","step":"welcome"}"#,
        ] {
            try put(bad)
            XCTAssertNil(OnboardingProgress.read(in: store), bad)
        }
    }

    func testTheAnswersAreReadLeniently() throws {
        try put(#"{"v":1,"mode":"first_run","skippedPlan":"yes","step":"questions","answers":{"goals":["workout","tomato","workout",7],"estimatedDailyMinutes":5000,"occupation":null,"unfinished":"someday","attribution":"friend"}}"#)
        let progress = try XCTUnwrap(OnboardingProgress.read(in: store))
        XCTAssertEqual(progress.answers.goals, [.workout])
        XCTAssertNil(progress.answers.estimatedDailyMinutes)
        XCTAssertEqual(progress.answers.occupation, "")
        XCTAssertNil(progress.answers.unfinished)
        XCTAssertEqual(progress.answers.attribution, .friend)
        XCTAssertFalse(progress.skippedPlan)
        try put(#"{"v":1,"mode":"first_run","step":"widget"}"#)
        XCTAssertEqual(OnboardingProgress.read(in: store)?.answers, OnboardingAnswers())
    }

    func testTheOccupationIsCappedWhenRead() throws {
        try put(#"{"v":1,"mode":"first_run","step":"questions","answers":{"occupation":"x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x x"}}"#)
        let occupation = try XCTUnwrap(OnboardingProgress.read(in: store)).answers.occupation
        XCTAssertEqual(occupation.count, OnboardingFlow.occupationLimit)
    }

    func testItIsWrittenReadAndForgottenThroughTheStore() throws {
        let progress = OnboardingProgress(mode: .firstRun, skippedPlan: false, step: .firstItem, answers: OnboardingAnswers(goals: [.sleep]))
        OnboardingProgress.write(progress, in: store)
        XCTAssertEqual(OnboardingProgress.read(in: store), progress)
        XCTAssertNotNil(try store.text(forKey: key))
        OnboardingProgress.clear(in: store)
        XCTAssertNil(try store.text(forKey: key))
        XCTAssertNil(OnboardingProgress.read(in: store))
    }

    func testResetRemovesItWithEveryOtherKey() throws {
        OnboardingProgress.write(OnboardingProgress(mode: .firstRun, skippedPlan: false, step: .welcome, answers: OnboardingAnswers()), in: store)
        let removed = store.reset(origin: .native)
        XCTAssertEqual(removed, [key])
        XCTAssertNil(try store.text(forKey: key))
    }

    func testItIsAbsentInTheDataOfBothEarlierReleases() throws {
        for name in ["preferences-1.0.json", "preferences-1.1.json"] {
            let dump = try XCTUnwrap(JSONSerialization.jsonObject(with: try SharedFixture.data(named: name)) as? [String: String])
            XCTAssertNil(dump[key], name)
        }
    }
}

@MainActor
private final class FakeOnboardingServices: OnboardingServices {
    let appName = "App"
    var version = "1.2.0"
    var isMac = false
    var authorization: ScreenTimeAuthorization = .notDetermined
    var selectionCount = 0
    var taskShieldUp = false
    var paywallApplies = true
    var isSubscriber = false
    var canAskForReminders = true

    var accessAnswer = ScreenTimeAuthResult(outcome: .granted)
    var accessRequests = 0
    var pickerOpens = 0
    var paywallShows = 0
    var reminderAsks = 0
    var saveFails = false
    var saved: [(title: String, daily: Bool, time: String, suggestion: Bool)] = []
    var milestones: [[String: String]] = []
    var finishes: [FirstRunCompletion.Result] = []
    var closes = 0
    var reviewRequests = 0
    var opened: [URL] = []

    private struct WriteFailed: Error {}

    func requestAccess() async -> ScreenTimeAuthResult {
        accessRequests += 1
        if accessAnswer.outcome == .granted { authorization = .approved }
        return accessAnswer
    }

    func chooseApps() async -> Int {
        pickerOpens += 1
        selectionCount = 3
        return selectionCount
    }

    func showPaywall() async {
        paywallShows += 1
    }

    func restorePurchases() async -> PurchaseRules.RestoreResult {
        PurchaseRules.RestoreResult(outcome: .nothingToRestore)
    }

    func turnOnReminders() async {
        reminderAsks += 1
    }

    func saveFirstItem(title: String, daily: Bool, time: String, fromSuggestion: Bool) async throws {
        if saveFails { throw WriteFailed() }
        saved.append((title, daily, time, fromSuggestion))
    }

    func setMilestones(_ attributes: [String: String]) {
        milestones.append(attributes)
    }

    func finish(_ result: FirstRunCompletion.Result) {
        finishes.append(result)
    }

    func close() {
        closes += 1
    }

    @discardableResult
    func requestReview() -> Bool {
        reviewRequests += 1
        return true
    }

    func open(_ url: URL) {
        opened.append(url)
    }
}

@MainActor
final class OnboardingModelTests: XCTestCase {
    private let suite = "test.tasklock.onboarding-model"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var services: FakeOnboardingServices!
    private var sink: RecordingTelemetrySink!
    private var telemetry: Telemetry!

    override func setUpWithError() throws {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        services = FakeOnboardingServices()
        sink = RecordingTelemetrySink()
        telemetry = SharedJSON.telemetry(store: store, clock: ManualClock(), transport: FakeCaptureTransport(), sink: sink)
        OnboardingModel.lockCheckWaits = [0]
    }

    private func make(_ mode: OnboardingMode = .firstRun) -> OnboardingModel {
        OnboardingModel(mode: mode, services: services, store: store, telemetry: telemetry)
    }

    private func events(_ name: String) -> [(event: String, props: [String: TelemetryProp])] {
        sink.events.filter { $0.event == name }
    }

    private func stepViews() -> [String] {
        events("onboarding_step_viewed").compactMap { if case .string(let name)? = $0.props["name"] { return name }; return nil }
    }

    private func skipToTheFirstTask(_ model: OnboardingModel) async {
        model.skip()
        XCTAssertEqual(model.state.step, .screenTimePermission)
        await model.requestAccess()
        XCTAssertEqual(model.state.step, .paywall)
        await model.showPaywallIfNeeded()
        model.next()
    }

    private func reachTheLockCheck(_ model: OnboardingModel) async throws {
        model.appear()
        await skipToTheFirstTask(model)
        XCTAssertEqual(model.state.step, .firstItem)
        services.authorization = .approved
        services.taskShieldUp = true
        await model.chooseApps()
        model.itemTitle = "Write the report"
        model.saveItem()
        try await Task.sleep(for: .milliseconds(60))
        XCTAssertEqual(model.state.step, .firstLockCheck)
        await model.verifyLock()
    }

    func testFilm() async throws {
        guard let path = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] else { return }
        let folder = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let ghost = UIHostingController(rootView: VStack(spacing: 20) {
            ForEach([1.0, 0.6, 0.35], id: \.self) { shade in
                HStack(spacing: 16) { ForEach(LockMood.allCases, id: \.self) { HouseLock(size: 80, mood: $0) } }.opacity(shade)
            }
        }.padding(20).background(Color(red: 0.2, green: 0.13, blue: 0.08)))
        let ghostWindow = UIWindow(frame: CGRect(x: 0, y: 0, width: 760, height: 480))
        ghostWindow.rootViewController = ghost
        ghostWindow.isHidden = false
        ghost.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(600))
        let picture = UIGraphicsImageRenderer(size: ghostWindow.bounds.size).image { _ in ghostWindow.drawHierarchy(in: ghostWindow.bounds, afterScreenUpdates: true) }
        try picture.pngData()?.write(to: folder.appendingPathComponent("00-ghost.png"))
        ghostWindow.isHidden = true
        let size = CGSize(width: 390, height: 844)
        let model = make()
        let host = UIHostingController(rootView: OnboardingScreen(model: model))
        host.overrideUserInterfaceStyle = .dark
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = host
        window.isHidden = false
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(3500))
        var number = 0
        func film(_ name: String, seconds: Double = 0.6, _ action: () async -> Void) async throws {
            number += 1
            let cell = CGSize(width: 150, height: 325)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            var frames: [(Double, UIImage)] = []
            func shot(_ at: Double) {
                frames.append((at, UIGraphicsImageRenderer(size: cell, format: format).image { context in
                    context.cgContext.scaleBy(x: cell.width / size.width, y: cell.height / size.height)
                    if number == 99 { window.drawHierarchy(in: window.bounds, afterScreenUpdates: false) } else { (window.layer.presentation() ?? window.layer).render(in: context.cgContext) }
                }))
            }
            shot(-0.01)
            let start = Date()
            await action()
            while -start.timeIntervalSinceNow < seconds {
                shot(-start.timeIntervalSinceNow)
                try await Task.sleep(for: .milliseconds(16))
            }
            try await Task.sleep(for: .milliseconds(2600))
            shot(9)
            let step = max(1, Int((Double(frames.count) / 19).rounded(.up)))
            let kept = frames.enumerated().filter { $0.offset % step == 0 || $0.offset == frames.count - 1 }.map(\.element)
            let sheet = UIGraphicsImageRenderer(size: CGSize(width: cell.width * 10, height: (cell.height + 14) * CGFloat((kept.count + 9) / 10)), format: format).image { _ in
                for (index, frame) in kept.enumerated() {
                    let origin = CGPoint(x: CGFloat(index % 10) * cell.width, y: CGFloat(index / 10) * (cell.height + 14))
                    frame.1.draw(at: CGPoint(x: origin.x, y: origin.y + 14))
                    (String(format: "%.0f ms", frame.0 * 1000) as NSString).draw(at: origin, withAttributes: [.font: UIFont.systemFont(ofSize: 11), .foregroundColor: UIColor.yellow])
                }
            }
            try sheet.pngData()?.write(to: folder.appendingPathComponent(String(format: "%02d-%@.png", number, name)))
        }
        try await film("welcome-goal") { model.next() }
        model.toggleGoal(.workout)
        try await film("goal-questions") { model.next() }
        try await film("answer1") { model.chooseUnfinished(.twoToFive) }
        try await film("q1-q2") { model.nextQuestion() }
        model.chooseScreenTime(OnboardingScreenTime.allCases[2])
        try await film("q2-q3") { model.nextQuestion() }
        model.chooseAge(OnboardingAge.allCases[1])
        try await film("q3-q2-back") { model.back() }
        model.nextQuestion()
        try await Task.sleep(for: .milliseconds(600))
        try await film("q3-q4") { model.nextQuestion() }
        model.chooseOccupation(OnboardingOccupation.allCases[1])
        try await film("q4-projection", seconds: 2.6) { model.nextQuestion() }
        try await film("projection-attribution") { model.next() }
        try await film("attribution-access") { model.next() }
        try await film("access-paywall", seconds: 1) { await model.requestAccess() }
        try await film("paywall-how", seconds: 0.8) { await model.showPaywallIfNeeded() }
        try await film("how-item") { model.next() }
        model.use(.workout)
        await model.chooseApps()
        services.taskShieldUp = true
        try await film("item-lock", seconds: 1) { model.saveItem() }
        await model.verifyLock()
        try await Task.sleep(for: .milliseconds(800))
        try await film("lock-verified") { model.finishTry() }
        try await film("rating-sleep", seconds: 0.8) { model.rating?.skip() }
        try await film("sleep-notifications") { model.sleepLater() }
        try await film("notifications-widget") { model.remindersLater() }
        try await film("widget-done", seconds: 0.8) { model.next() }
        window.isHidden = true
    }

    func testAFirstRunWalksItsScreensAndReportsEach() async throws {
        let model = make()
        model.appear()
        XCTAssertEqual(model.state.step, .welcome)
        model.toggleGoal(.workout)
        model.next()
        XCTAssertEqual(model.state.step, .getDone)
        model.next()
        XCTAssertEqual(model.state.step, .questions)
        XCTAssertFalse(model.questionsAnswered)
        model.unfinished = .twoToFive
        model.next()
        XCTAssertEqual(model.state.step, .projection)
        XCTAssertEqual(model.timeWonBack?.dailyMinutes, 15)
        XCTAssertEqual(model.timeWonBack?.equivalent?.count, 91)
        model.next()
        XCTAssertEqual(model.state.step, .attribution)
        model.attribution = .friend
        model.next()
        XCTAssertEqual(model.state.step, .screenTimePermission)
        await model.requestAccess()
        XCTAssertEqual(services.accessRequests, 1)
        XCTAssertEqual(model.state.step, .paywall)
        await model.showPaywallIfNeeded()
        XCTAssertEqual(services.paywallShows, 1)
        XCTAssertEqual(model.state.step, .howItWorks)
        model.next()
        XCTAssertEqual(model.state.step, .firstItem)
        XCTAssertEqual(model.firstTaskIdeas.map(\.id), ["putting_off", "workout", "routine"])
        model.use(.workout)
        XCTAssertTrue(model.itemFromSuggestion)
        XCTAssertFalse(model.itemDaily)
        await model.chooseApps()
        XCTAssertEqual(model.selectionCount, 3)
        XCTAssertTrue(model.canLock)
        model.saveItem()
        try await Task.sleep(for: .milliseconds(60))
        XCTAssertEqual(services.saved.count, 1)
        XCTAssertTrue(services.saved[0].suggestion)
        XCTAssertEqual(model.state.step, .firstLockCheck)
        services.taskShieldUp = true
        await model.verifyLock()
        XCTAssertTrue(model.lockVerified)
        model.finishTry()
        let rating = try XCTUnwrap(model.rating)
        rating.answer(.yes)
        XCTAssertEqual(rating.step, .appStore)
        rating.rate()
        XCTAssertEqual(services.reviewRequests, 1)
        XCTAssertNil(model.rating)
        XCTAssertEqual(model.state.step, .sleep)
        model.sleepLater()
        XCTAssertEqual(model.state.step, .notifications, "the uninstall lock is Premium's: passed over")
        await model.turnOnReminders()
        XCTAssertEqual(services.reminderAsks, 1)
        XCTAssertEqual(model.state.step, .widget)
        model.next()
        XCTAssertNil(model.state.step)
        XCTAssertEqual(services.finishes, [FirstRunCompletion.Result(firstItem: "suggestion", firstItemKind: "task", tryNow: "unavailable")])
        XCTAssertEqual(services.milestones, [["tl_onboarding": "completed", "tl_first_item": "suggestion", "tl_try_now": "unavailable"]])
        XCTAssertEqual(services.closes, 0)
        XCTAssertNil(OnboardingProgress.read(in: store))

        XCTAssertEqual(sink.events.first?.event, "onboarding_started")
        XCTAssertEqual(stepViews(), ["welcome", "get_done", "questions", "projection", "attribution", "screen_time_permission", "paywall", "how_it_works", "first_item", "app_selection", "first_lock_check", "sleep", "notifications", "widget"])
        XCTAssertTrue(events("onboarding_step_viewed").allSatisfy { $0.props["resumed"] == nil })
        XCTAssertEqual(events("onboarding_rating_answered").count, 1)
        XCTAssertEqual(events("review_prompt_requested").count, 0)
        XCTAssertEqual(sink.person.filter { $0.props["acquisition_channel"] == "friend" }.count, 1)
        XCTAssertEqual(events("onboarding_skipped").count, 0)
    }

    func testPremiumIsPassedOverForASubscriber() async throws {
        services.paywallApplies = false
        services.authorization = .approved
        let model = make()
        model.appear()
        for _ in 0..<6 { model.next() }
        XCTAssertEqual(model.state.step, .howItWorks)
        XCTAssertEqual(services.paywallShows, 0)
        XCTAssertEqual(stepViews().contains("paywall"), false)
    }

    func testAStepKnowsWhichWayItMoves() {
        let model = make()
        model.appear()
        model.next()
        model.next()
        model.nextQuestion()
        XCTAssertFalse(model.movesBack)
        model.back()
        XCTAssertTrue(model.movesBack)
        model.nextQuestion()
        XCTAssertFalse(model.movesBack)
        model.back()
        model.back()
        XCTAssertEqual(model.state.step, .getDone)
        XCTAssertTrue(model.movesBack)
    }

    func testTheQuestionsAreThreePagesThatTurnOnEachAnswer() {
        let model = make()
        model.appear()
        model.next()
        model.next()
        XCTAssertEqual(model.state.step, .questions)
        XCTAssertEqual(model.questionPage, .unfinished)
        XCTAssertFalse(model.questionPageAnswered)
        model.chooseUnfinished(.sixToTen)
        XCTAssertTrue(model.questionPageAnswered)
        model.nextQuestion()
        XCTAssertEqual(model.questionPage, .screenTime)
        XCTAssertEqual(model.state.step, .questions)
        XCTAssertNil(model.screenTimeRange)
        model.chooseScreenTime(.fiveToSeven)
        XCTAssertEqual(model.screenTimeRange, .fiveToSeven)
        XCTAssertEqual(model.estimatedDailyMinutes, 360)
        model.nextQuestion()
        XCTAssertEqual(model.questionPage, .age)
        XCTAssertFalse(model.questionPageAnswered)
        XCTAssertTrue(model.canGoBack)
        model.back()
        XCTAssertEqual(model.questionPage, .screenTime)
        XCTAssertEqual(model.state.step, .questions)
        model.nextQuestion()
        model.chooseAge(.from18)
        XCTAssertEqual(model.lifeProjection?.yearsOfLife, 26)
        model.nextQuestion()
        XCTAssertEqual(model.questionPage, .occupation)
        model.chooseOccupation(.student)
        XCTAssertEqual(model.occupation, "student")
        XCTAssertEqual(model.occupationAnswer, .student)
        model.nextQuestion()
        XCTAssertEqual(model.state.step, .projection)
        model.back()
        XCTAssertEqual(model.state.step, .questions)
        XCTAssertEqual(model.questionPage, .occupation)
        let saved = OnboardingProgress.read(in: store)?.answers
        XCTAssertEqual(saved?.estimatedDailyMinutes, 360)
        XCTAssertEqual(saved?.occupation, "student")
        XCTAssertEqual(saved?.unfinished, .sixToTen)
        XCTAssertEqual(saved?.age, .from18)
        XCTAssertEqual(stepViews().filter { $0 == "questions" }.count, 2)
    }

    func testNotSureLeavesNoEstimateAndTheProjectionIsPassedOver() {
        let model = make()
        model.appear()
        model.next()
        model.next()
        model.chooseUnfinished(.noneOrOne)
        model.nextQuestion()
        model.chooseScreenTime(nil)
        XCTAssertNil(model.estimatedDailyMinutes)
        XCTAssertNil(model.screenTimeRange)
        XCTAssertTrue(model.questionPageAnswered)
        model.nextQuestion()
        model.chooseAge(.from35)
        model.nextQuestion()
        model.chooseOccupation(.unsaid)
        model.nextQuestion()
        XCTAssertEqual(model.state.step, .attribution)
    }

    func testTheScreenTimeRangesAndWhatTheyAreSavedAs() {
        XCTAssertEqual(OnboardingScreenTime.allCases.map(\.minutes), [45, 120, 210, 270, 360, 480])
        for range in OnboardingScreenTime.allCases {
            XCTAssertEqual(OnboardingScreenTime.range(of: range.minutes), range)
        }
        XCTAssertEqual(OnboardingScreenTime.range(of: 60), .oneToThree)
        XCTAssertEqual(OnboardingScreenTime.range(of: 300), .fiveToSeven)
        XCTAssertEqual(OnboardingScreenTime.range(of: 600), .overSeven)
        XCTAssertNil(OnboardingScreenTime.range(of: nil))
        XCTAssertNil(OnboardingScreenTime.range(of: -5))
    }

    func testAPickedOccupationHintsTheFirstTask() {
        XCTAssertEqual(OnboardingFlow.goalHinted(by: "student"), .study)
        XCTAssertEqual(OnboardingFlow.goalHinted(by: "tech"), .work)
        XCTAssertEqual(OnboardingFlow.goalHinted(by: "business"), .work)
        XCTAssertNil(OnboardingFlow.goalHinted(by: "creative"))
        XCTAssertNil(OnboardingFlow.goalHinted(by: "unsaid"))
        XCTAssertEqual(OnboardingFlow.goalHinted(by: "Software engineer"), .work)
    }

    func testWithoutAnEstimateThereIsNoFigureAndNoScreen() {
        let model = make()
        model.appear()
        model.next()
        model.next()
        XCTAssertEqual(model.state.step, .questions)
        model.dontKnowEstimate()
        XCTAssertEqual(model.state.step, .attribution)
        XCTAssertNil(model.timeWonBack)
        XCTAssertEqual(stepViews().contains("projection"), false)
        model.back()
        XCTAssertEqual(model.state.step, .questions)
    }

    func testAnInterruptedFirstRunReturnsToItsScreenWithItsAnswers() {
        let first = make()
        first.appear()
        XCTAssertNil(OnboardingProgress.read(in: store))
        first.toggleGoal(.workout)
        first.next()
        first.unfinished = .sixToTen
        first.answerChanged()
        first.next()
        first.next()
        first.next()
        XCTAssertEqual(first.state.step, .attribution)
        XCTAssertEqual(OnboardingProgress.read(in: store)?.step, .attribution)

        let again = make()
        again.appear()
        XCTAssertEqual(again.state.step, .attribution)
        XCTAssertEqual(again.goals, [.workout])
        XCTAssertEqual(again.unfinished, .sixToTen)
        let views = events("onboarding_step_viewed")
        XCTAssertEqual(views.count, 6)
        XCTAssertTrue(views.dropLast().allSatisfy { $0.props["resumed"] == nil })
        XCTAssertEqual(views.last?.props["resumed"], .bool(true))
        XCTAssertEqual(events("onboarding_started").count, 2)
    }

    func testARunSavedAtThePaywallOrTheLockCheckNeverGoesBackThere() {
        let expectations: [(OnboardingStep, OnboardingStep)] = [(.paywall, .howItWorks), (.firstLockCheck, .notifications)]
        for (saved, expected) in expectations {
            OnboardingProgress.write(OnboardingProgress(mode: .firstRun, skippedPlan: true, step: saved, answers: OnboardingAnswers()), in: store)
            let model = make()
            model.appear()
            XCTAssertEqual(model.state.step, expected)
            XCTAssertTrue(model.state.skippedPlan)
        }
        XCTAssertEqual(services.paywallShows, 0)
    }

    func testSkipLeavesTheQuestionsAndSaysSo() async throws {
        let model = make()
        model.appear()
        model.skip()
        XCTAssertEqual(model.state.step, .screenTimePermission, "Skip passes the questions, not the access the locks need")
        XCTAssertTrue(model.state.skippedPlan)
        XCTAssertFalse(model.canSkip)
        XCTAssertFalse(model.canGoBack)
        XCTAssertEqual(services.milestones, [["tl_onboarding": "skipped"]])
        XCTAssertEqual(events("onboarding_skipped").first?.props["from"], .string("welcome"))
        model.skip()
        model.next()
        XCTAssertEqual(model.state.step, .screenTimePermission)
        XCTAssertEqual(events("onboarding_skipped").count, 1)
        await model.requestAccess()
        XCTAssertEqual(model.state.step, .paywall)
        await model.showPaywallIfNeeded()
        model.next()
        XCTAssertEqual(model.state.step, .firstItem)
        await model.chooseApps()
        model.itemTitle = "Write the report"
        model.saveItem()
        try await Task.sleep(for: .milliseconds(60))
        XCTAssertEqual(model.state.step, .firstLockCheck)
        await model.verifyLock()
        model.sleepLater()
        XCTAssertEqual(model.state.step, .notifications)
        await model.turnOnReminders()
        model.next()
        XCTAssertNil(model.state.step)
        XCTAssertEqual(services.finishes.first?.firstItem, "typed")
        XCTAssertEqual(services.milestones.last?["tl_onboarding"], "skipped")
        XCTAssertNil(OnboardingProgress.read(in: store))
    }

    func testALockThatIsNotUpPassesTheCheckAndItsRatingAsk() async throws {
        let model = make()
        model.appear()
        await skipToTheFirstTask(model)
        await model.chooseApps()
        model.itemTitle = "Write the report"
        model.saveItem()
        try await Task.sleep(for: .milliseconds(60))
        XCTAssertEqual(model.state.step, .firstLockCheck)
        services.taskShieldUp = false
        await model.verifyLock()
        XCTAssertFalse(model.lockVerified)
        XCTAssertEqual(model.state.step, .sleep)
        XCTAssertNil(model.rating)
        XCTAssertEqual(services.reviewRequests, 0)
    }

    func testNotReallyLeadsToANoteToTheDeveloper() async throws {
        let model = make()
        try await reachTheLockCheck(model)
        model.finishTry()
        let rating = try XCTUnwrap(model.rating)
        rating.answer(.notReally)
        XCTAssertEqual(rating.step, .feedback)
        XCTAssertFalse(rating.canSend)
        rating.feedback = "The slider jumped."
        rating.sendFeedback()
        XCTAssertEqual(services.opened.count, 1)
        XCTAssertTrue(services.opened[0].absoluteString.hasPrefix("mailto:"))
        XCTAssertTrue(services.opened[0].absoluteString.contains("The%20slider%20jumped"))
        XCTAssertEqual(model.state.step, .sleep)
        XCTAssertEqual(services.reviewRequests, 0)
        XCTAssertEqual(events("onboarding_rating_answered").first?.props["answer"], .string("not_really"))
    }

    func testTheRemindersArePassedOverWhenThereIsNothingToAsk() async throws {
        services.canAskForReminders = false
        let model = make()
        try await reachTheLockCheck(model)
        model.finishTry()
        model.rating?.skip()
        model.sleepLater()
        XCTAssertEqual(model.state.step, .widget)
        XCTAssertEqual(model.closing, .locked(title: "Write the report"), "The run ends on what is locked and what opens it")
        model.lightTheRoom(true)
        model.next()
        XCTAssertNil(model.state.step)
        XCTAssertEqual(model.shownPhase, .widget, "The last screen stays while the run closes")
        XCTAssertFalse(model.roomLit)
        XCTAssertEqual(services.reminderAsks, 0)
        XCTAssertEqual(stepViews().contains("notifications"), false)
    }

    func testAFirstRunCannotPassScreenTimeBeforeAsking() async throws {
        let model = make()
        model.appear()
        for _ in 0..<5 { model.next() }
        XCTAssertEqual(model.state.step, .screenTimePermission)
        XCTAssertTrue(model.accessRequired)
        model.next()
        XCTAssertEqual(model.state.step, .screenTimePermission)
        services.accessAnswer = ScreenTimeAuthResult(outcome: .granted)
        await model.requestAccess()
        XCTAssertEqual(model.state.step, .paywall)
    }

    func testARefusalStaysToExplainAndThenLetsTheRunGoOn() async throws {
        services.accessAnswer = ScreenTimeAuthResult(outcome: .denied, code: "canceled")
        let model = make()
        model.appear()
        for _ in 0..<5 { model.next() }
        await model.requestAccess()
        XCTAssertEqual(model.state.step, .screenTimePermission)
        XCTAssertTrue(model.accessDeclined)
        XCTAssertFalse(model.accessRequired)
        XCTAssertTrue(model.explainsPrivacy)
        model.next()
        XCTAssertEqual(model.state.step, .paywall)
    }

    func testARefusalOnTheFirstTaskLetsItBeSkipped() async throws {
        services.accessAnswer = ScreenTimeAuthResult(outcome: .denied, code: "canceled")
        let model = make()
        model.appear()
        model.skip()
        await model.requestAccess()
        XCTAssertEqual(model.state.step, .screenTimePermission)
        XCTAssertFalse(model.accessRequired)
        model.next()
        await model.showPaywallIfNeeded()
        model.next()
        XCTAssertEqual(model.state.step, .firstItem)
        model.skipItem()
        XCTAssertNotEqual(model.state.step, .firstItem)
    }

    func testSkipPassesTheAccessScreenWhenThereIsNothingToAsk() {
        services.authorization = .approved
        let approved = make()
        approved.appear()
        approved.skip()
        XCTAssertEqual(approved.state.step, .paywall)
        XCTAssertEqual(services.accessRequests, 0)
    }

    func testTheFirstTaskNeedsAppsBeforeItSaves() async throws {
        services.authorization = .approved
        let model = make()
        model.appear()
        model.skip()
        await model.showPaywallIfNeeded()
        model.next()
        XCTAssertEqual(model.state.step, .firstItem)
        model.itemTitle = "Write the report"
        XCTAssertFalse(model.setupComplete)
        model.saveItem()
        try await Task.sleep(for: .milliseconds(60))
        XCTAssertTrue(services.saved.isEmpty)
        XCTAssertEqual(model.state.step, .firstItem)
        await model.chooseApps()
        XCTAssertTrue(model.setupComplete)
        model.saveItem()
        try await Task.sleep(for: .milliseconds(60))
        XCTAssertEqual(services.saved.count, 1)
    }

    func testAccessOutOfReachLetsTheRunGoOn() async throws {
        services.accessAnswer = ScreenTimeAuthResult(outcome: .failed, code: "restricted")
        let model = make()
        model.appear()
        for _ in 0..<5 { model.next() }
        await model.requestAccess()
        XCTAssertTrue(model.accessOutOfReach)
        XCTAssertFalse(model.accessRequired)
        model.next()
        XCTAssertEqual(model.state.step, .paywall)
    }

    func testAMacIsNeverHeldForAccess() async throws {
        services.isMac = true
        let model = make()
        model.appear()
        for _ in 0..<6 { model.next() }
        XCTAssertFalse(model.accessRequired)
        XCTAssertEqual(model.state.step, .paywall)
        await model.showPaywallIfNeeded()
        model.next()
        model.skipItem()
        XCTAssertEqual(model.state.step, .notifications)
    }

    func testTheSleepLockAndTheUninstallLockAreTurnedOnFromTheRun() async throws {
        let model = make()
        try await reachTheLockCheck(model)
        services.paywallApplies = false
        services.isSubscriber = true
        model.finishTry()
        model.rating?.skip()
        XCTAssertEqual(model.state.step, .sleep)
        model.sleepBedtime = "22:30"
        model.sleepWake = "06:30"
        model.turnOnSleepLock(label: "Sleep")
        let sleep = try XCTUnwrap(store.value(SleepSettings.self, for: .sleep))
        XCTAssertTrue(sleep.enabled)
        XCTAssertEqual(sleep.bedtime, "22:30")
        XCTAssertEqual(sleep.wake, "06:30")
        let block = try XCTUnwrap(store.list(ScheduledBlock.self, for: .schedules)?.items.first { $0.id == sleep.blockId })
        XCTAssertEqual(block.startTime, "22:30")
        XCTAssertEqual(block.days.count, 7)
        XCTAssertEqual(events("sleep_lock_changed").first?.props["source"], .string("onboarding"))
        XCTAssertEqual(model.state.step, .uninstallLock)
        model.turnOnUninstallLock()
        XCTAssertTrue(UninstallLock.read(in: store))
        XCTAssertEqual(events("uninstall_lock_changed").first?.props["enabled"], .bool(true))
        XCTAssertEqual(model.state.step, .notifications)
    }

    func testTheUninstallLockIsNotOfferedBeforeTheStoreAnswered() async throws {
        let model = make()
        try await reachTheLockCheck(model)
        services.paywallApplies = false
        model.finishTry()
        model.rating?.skip()
        XCTAssertEqual(model.state.step, .sleep)
        model.sleepLater()
        XCTAssertEqual(model.state.step, .notifications)
    }

    func testASleepLockWithNoNightIsNotSaved() async throws {
        let model = make()
        try await reachTheLockCheck(model)
        model.finishTry()
        model.rating?.skip()
        model.sleepBedtime = "07:00"
        model.sleepWake = "07:00"
        XCTAssertFalse(model.sleepNightValid)
        model.turnOnSleepLock(label: "Sleep")
        XCTAssertNil(store.value(SleepSettings.self, for: .sleep))
        XCTAssertEqual(model.state.step, .sleep)
    }

    func testAMacSavesTheTaskWithNothingToLock() async throws {
        services.isMac = true
        let model = make()
        model.appear()
        model.skip()
        await model.showPaywallIfNeeded()
        model.next()
        XCTAssertFalse(model.canLock)
        model.itemTitle = "Write the report"
        model.saveItem()
        try await Task.sleep(for: .milliseconds(60))
        XCTAssertEqual(services.saved.count, 1)
        XCTAssertEqual(model.state.step, .notifications)
    }

    func testAWriteTheStoreRefusesIsShownAndKeepsTheScreen() async throws {
        let model = make()
        model.appear()
        await skipToTheFirstTask(model)
        await model.chooseApps()
        services.saveFails = true
        model.itemTitle = "Write the report"
        model.saveItem()
        try await Task.sleep(for: .milliseconds(60))
        XCTAssertTrue(model.saveFailed)
        XCTAssertEqual(model.state.step, .firstItem)
        XCTAssertTrue(services.saved.isEmpty)
    }

    func testAReplayHasNoPaywallAndEndsAfterTheApps() async throws {
        let model = make(.replay)
        model.appear()
        for _ in 0..<6 { model.next() }
        XCTAssertEqual(model.state.step, .howItWorks)
        model.next()
        XCTAssertEqual(model.state.step, .firstItem)
        services.authorization = .approved
        await model.chooseApps()
        XCTAssertEqual(services.pickerOpens, 1)
        model.finishSetup()
        XCTAssertNil(model.state.step)
        XCTAssertEqual(services.closes, 1)
        XCTAssertTrue(services.finishes.isEmpty)
        XCTAssertTrue(services.milestones.isEmpty)
        XCTAssertNil(OnboardingProgress.read(in: store))
        XCTAssertEqual(services.paywallShows, 0)
        XCTAssertTrue(events("onboarding_step_viewed").allSatisfy { $0.props["replay"] == .bool(true) })
        XCTAssertEqual(events("onboarding_started").count, 0)
    }

    func testTheLockTakesLightFromEachAnswer() {
        services.authorization = .approved
        let model = make()
        model.appear()
        XCTAssertEqual(model.light, 0)
        model.toggleGoal(.workout)
        XCTAssertEqual(model.light, 0.2 / 5, accuracy: 0.0001)
        model.occupation = "Designer"
        XCTAssertEqual(model.light, 0.4 / 5, accuracy: 0.0001)
        model.toggleGoal(.workout)
        XCTAssertEqual(model.light, 0.2 / 5, accuracy: 0.0001)
        XCTAssertEqual(OnboardingStep.runOrder.count - 1, 14)
        XCTAssertEqual(OnboardingStep.runOrder.last, .widget)
        model.toggleGoal(.sleep)
        model.next()
        XCTAssertEqual(model.state.step, .getDone)
        model.unfinished = .twoToFive
        model.setEstimate(240)
        XCTAssertEqual(model.light, 0.8 / 14 + 0.8 / 5, accuracy: 0.0001)
        model.next()
        XCTAssertEqual(model.state.step, .questions)
        model.next()
        XCTAssertEqual(model.state.step, .projection)
        XCTAssertEqual(model.light, 0.8 * 3 / 14 + 0.8 / 5, accuracy: 0.0001)
        model.attribution = .friend
        model.next()
        XCTAssertEqual(model.state.step, .attribution)
        model.next()
        XCTAssertEqual(model.state.step, .screenTimePermission)
        model.next()
        XCTAssertEqual(model.state.step, .paywall)
        XCTAssertEqual(model.light, 0.8 * 6 / 14 + 0.2, accuracy: 0.0001)
        model.lightTheRoom(true)
        XCTAssertTrue(model.roomLit)
    }
}
