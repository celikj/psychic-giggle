import Foundation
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
    var hangs = false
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
        if hangs { try? await Task.sleep(for: .seconds(3600)) }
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
        model.next()
        XCTAssertNil(model.state.step)
        XCTAssertEqual(model.shownPhase, .widget, "The last screen stays while the run closes")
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
    }
}

final class AccessWaitTests: XCTestCase {
    func testTheNoteFollowsTheWait() {
        XCTAssertEqual(AccessWait.stage(after: 0, returned: false), .opening)
        XCTAssertEqual(AccessWait.stage(after: 2.9, returned: false), .opening)
        XCTAssertEqual(AccessWait.stage(after: AccessWait.preparingAfter, returned: false), .preparing)
        XCTAssertEqual(AccessWait.stage(after: AccessWait.longAfter, returned: false), .long)
    }

    func testAnAnswerIsWaitedForOnceTheAppIsBack() {
        XCTAssertEqual(AccessWait.stage(after: 1, returned: true), .answered)
        XCTAssertEqual(AccessWait.stage(after: 60, returned: true), .answered)
    }

    func testTheDrawingStartsAtRest() {
        for part in 0...4 {
            XCTAssertEqual(AccessWait.glow(at: 0, part: part), 0)
            XCTAssertEqual(AccessWait.glow(at: 0.001, part: part), 0, accuracy: 0.001)
        }
        XCTAssertEqual(AccessWait.turn(at: 0), 0)
    }

    func testTheGlowStaysInRangeAndMovesDownTheLines() {
        for step in 0..<200 {
            let glow = AccessWait.glow(at: Double(step) * 0.05, part: step % 5)
            XCTAssertTrue((0...1).contains(glow))
        }
        XCTAssertGreaterThan(AccessWait.glow(at: 0.6, part: 0), AccessWait.glow(at: 0.6, part: 3))
        XCTAssertGreaterThan(AccessWait.glow(at: 1.4, part: 3), AccessWait.glow(at: 1.4, part: 0))
    }

    func testTheHourglassMakesHalfATurnEachRound() {
        XCTAssertEqual(AccessWait.turn(at: 1), 0)
        XCTAssertEqual(AccessWait.turn(at: 1.5), 90, accuracy: 0.001)
        XCTAssertEqual(AccessWait.turn(at: 2.2), 180, accuracy: 0.001)
        XCTAssertEqual(AccessWait.turn(at: 2.5), 0, accuracy: 0.001)
    }

    func testThePrivacyPointsTakeTurns() {
        XCTAssertEqual([0, 3.9, 4, 8.1, 12].map { AccessWait.point(at: $0, of: 3) }, [0, 0, 1, 2, 0])
        XCTAssertEqual(AccessWait.point(at: 5, of: 0), 0)
    }

    func testTheSketchPulsesAndThenRests() {
        XCTAssertEqual(SketchPulse.strength(at: 0), 1)
        XCTAssertEqual(SketchPulse.strength(at: SketchPulse.round / 2), 0.5, accuracy: 0.001)
        XCTAssertEqual(SketchPulse.strength(at: SketchPulse.length - 0.001), 1, accuracy: 0.001)
        XCTAssertEqual(SketchPulse.strength(at: SketchPulse.length + 1), 1)
    }
}

import SwiftUI
import Charts

struct FakeToken { let id: Int }
extension Label where Title == Text, Icon == Image {
    init(_ token: FakeToken) { self.init("", systemImage: "app") }
}
struct UsageSummary {
    struct App: Identifiable { let id: String; var token: FakeToken? = nil; let name: String; var duration: TimeInterval; var pickups = 12; var isLocked = false }
    struct Bucket: Identifiable { var id: Date { start }; let start: Date; var duration: TimeInterval }
    var total: TimeInterval = 0
    var pickups = 771
    var notifications = 1086
    var buckets: [Bucket] = []
    var apps: [App] = []
    var appsToday: [App] = []
    var knowsLocks = true
    var dailyAverage: TimeInterval { total / Double(max(1, buckets.count)) }
}
enum ReportColor {
    static let page = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0x12 / 255, green: 0x10 / 255, blue: 0x0F / 255, alpha: 1)
            : UIColor(red: 0xE8 / 255, green: 0xE5 / 255, blue: 0xE3 / 255, alpha: 1)
    })
    static let card = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0x21 / 255, green: 0x1D / 255, blue: 0x1C / 255, alpha: 1)
            : .white
    })
    static let accent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0xFF / 255, green: 0x6B / 255, blue: 0x7D / 255, alpha: 1)
            : UIColor(red: 0xD4 / 255, green: 0x21 / 255, blue: 0x3D / 255, alpha: 1)
    })
    static let calm = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0x8F / 255, green: 0x85 / 255, blue: 0x7F / 255, alpha: 1)
            : UIColor(red: 0x8A / 255, green: 0x7F / 255, blue: 0x7B / 255, alpha: 1)
    })
    static let mark = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0x3A / 255, green: 0x33 / 255, blue: 0x32 / 255, alpha: 1)
            : UIColor(red: 0xCA / 255, green: 0xC4 / 255, blue: 0xC1 / 255, alpha: 1)
    })
    static let secondary = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0xBD / 255, green: 0xB0 / 255, blue: 0xAB / 255, alpha: 1)
            : UIColor(red: 0x5E / 255, green: 0x53 / 255, blue: 0x55 / 255, alpha: 1)
    })
}
enum ReportText {
    static func L(_ key: String, _ english: String) -> String {
        Bundle.main.localizedString(forKey: key, value: english, table: nil)
    }

    static var today: String { L("report.today", "Screen time today") }
    static var todayShort: String { L("report.today_short", "Today") }
    static var week: String { L("report.week", "Screen time, last 7 days") }
    static var dailyAverage: String { L("report.daily_average", "Daily average") }
    static var pickups: String { L("report.pickups", "Pickups") }
    static var notifications: String { L("report.notifications", "Notifications") }
    static var mostUsed: String { L("report.most_used", "Most used") }
    static var empty: String { L("report.empty", "No screen time recorded yet for this period.") }
    static var locked: String { L("report.locked", "Locked") }
    static var other: String { L("report.other_app", "App") }
    static var chart: String { L("report.chart", "Screen time by period") }
    static func opens(_ count: Int) -> String {
        String.localizedStringWithFormat(L("report.opens", "%lld pickups"), count)
    }
}
enum ReportFormat {
    static func duration(_ seconds: TimeInterval, short: Bool = false) -> String {
        let minutes = Int(seconds / 60)
        let width: Duration.UnitsFormatStyle.UnitWidth = short ? .narrow : .abbreviated
        if minutes < 1 { return Duration.seconds(0).formatted(.units(allowed: [.minutes], width: width)) }
        return Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: width))
    }
}
enum UsageAxis {
    private static let steps: [Double] = [15, 30, 60, 120, 180, 240, 360, 480, 720]
    private static let most: Double = 4

    static func minutes(for buckets: [UsageSummary.Bucket]) -> [Double] {
        let longest = (buckets.map(\.duration).max() ?? 0) / 60
        let step = steps.first { longest <= $0 * most } ?? 1440
        let count = max(1, Int((longest / step).rounded(.up)))
        return (0...count).map { Double($0) * step }
    }
}
struct UsageReportView: View {
    let summary: UsageSummary
    let hourly: Bool

    private let accent = ReportColor.accent

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                chart
                stats
                apps
            }
            .padding(16)
        }
        .background(ReportColor.page.ignoresSafeArea())
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(hourly ? ReportText.today : ReportText.week)
                .font(.subheadline)
                .foregroundStyle(ReportColor.secondary)
            Text(ReportFormat.duration(summary.total))
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .monospacedDigit()
            if !hourly {
                Text(verbatim: "\(ReportText.dailyAverage): \(ReportFormat.duration(summary.dailyAverage))")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(ReportColor.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var chart: some View {
        let ticks = UsageAxis.minutes(for: summary.buckets)
        return Chart(summary.buckets) { bucket in
            BarMark(
                x: .value("Time", bucket.start, unit: hourly ? .hour : .day),
                y: .value("Minutes", bucket.duration / 60)
            )
            .foregroundStyle(accent.gradient)
            .cornerRadius(3)
        }
        .chartXAxis {
            AxisMarks(values: hourly ? .stride(by: .hour, count: 6) : .stride(by: .day)) { _ in
                AxisValueLabel(format: hourly ? .dateTime.hour() : .dateTime.weekday(.abbreviated), centered: !hourly)
                    .foregroundStyle(ReportColor.secondary)
            }
        }
        .chartYAxis {
            AxisMarks(values: ticks) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let minutes = value.as(Double.self) { Text(minutes == 0 ? "0" : ReportFormat.duration(minutes * 60)) }
                }
                .foregroundStyle(ReportColor.secondary)
            }
        }
        .chartYScale(domain: 0...(ticks.last ?? 60))
        .frame(height: 170)
        .accessibilityLabel(ReportText.chart)
    }

    private var stats: some View {
        HStack(spacing: 12) {
            tile(ReportText.pickups, value: summary.pickups, systemImage: "iphone.gen3")
            tile(ReportText.notifications, value: summary.notifications, systemImage: "bell.badge")
        }
    }

    private func tile(_ title: String, value: Int, systemImage: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: systemImage)
                .font(.footnote)
                .foregroundStyle(ReportColor.secondary)
            Text(value, format: .number)
                .font(.title2.weight(.bold))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var apps: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ReportText.mostUsed).font(.headline)
            if summary.apps.isEmpty {
                Text(ReportText.empty)
                    .font(.subheadline)
                    .foregroundStyle(ReportColor.secondary)
            } else {
                let longest = summary.apps.first?.duration ?? 1
                ForEach(summary.apps.prefix(15)) { app in
                    row(app, longest: longest)
                }
            }
        }
    }

    private func row(_ app: UsageSummary.App, longest: TimeInterval) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Group {
                    if let token = app.token {
                        Label(token)
                            .labelStyle(.iconOnly)
                    } else {
                        Image(systemName: "app.fill").foregroundStyle(ReportColor.secondary)
                    }
                }
                .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Group {
                        if let token = app.token, app.name.isEmpty {
                            Label(token).labelStyle(.titleOnly)
                        } else {
                            Text(app.name.isEmpty ? ReportText.other : app.name)
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    Text(ReportText.opens(app.pickups))
                        .font(.caption)
                        .foregroundStyle(ReportColor.secondary)
                }
                Spacer(minLength: 8)
                Text(ReportFormat.duration(app.duration))
                    .font(.subheadline)
                    .monospacedDigit()
            }
            GeometryReader { proxy in
                Capsule()
                    .fill(accent.opacity(0.85))
                    .frame(width: max(4, proxy.size.width * app.duration / max(longest, 1)))
            }
            .frame(height: 4)
        }
        .accessibilityElement(children: .combine)
    }
}

@MainActor
final class WaitShots: XCTestCase {
    private func window<V: View>(_ view: V) -> UIWindow {
        let host = UIHostingController(rootView: view)
        let style: UIUserInterfaceStyle = ProcessInfo.processInfo.environment["SCREENSHOT_STYLE"] == "light" ? .light : .dark
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.overrideUserInterfaceStyle = style
        window.rootViewController = host
        window.isHidden = false
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        return window
    }
    private func save(_ window: UIWindow, _ name: String) throws {
        let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["SCREENSHOT_DIR"]!)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let image = UIGraphicsImageRenderer(size: window.bounds.size).image { context in
            if !window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) { window.layer.render(in: context.cgContext) }
        }
        try image.pngData()?.write(to: folder.appendingPathComponent(name + ".png"))
    }
    private func pause(_ seconds: Double) async throws { try await Task.sleep(for: .seconds(seconds)) }

    func testAccess() async throws {
        let services = FakeOnboardingServices()
        services.hangs = true
        let defaults = UserDefaults(suiteName: "wait-shots")!
        defaults.removePersistentDomain(forName: "wait-shots")
        let store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        let model = OnboardingModel(mode: .firstRun, services: services, store: store, telemetry: SharedJSON.telemetry(store: store, clock: ManualClock(), transport: FakeCaptureTransport(), sink: RecordingTelemetrySink()))
        model.appear()
        model.skip()
        let shown = window(OnboardingScreen(model: model))
        try await pause(1.5)
        try save(shown, "a0-rest")
        let asking = Task { await model.requestAccess() }
        try await pause(1)
        try save(shown, "a1-1s")
        try await pause(3.2)
        try save(shown, "a2-4s")
        try await pause(0.4)
        try save(shown, "a3-5s")
        try await pause(8.5)
        try save(shown, "a4-13s")
        NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        try await pause(0.8)
        try save(shown, "a5-back")
        asking.cancel()
    }

    func testPage() async throws {
        let hours = [2.9, 7.9, 4.8, 7.4, 5.5, 14.3, 2.9]
        let start = Calendar.current.startOfDay(for: Date())
        let buckets = hours.enumerated().map { UsageSummary.Bucket(start: Calendar.current.date(byAdding: .day, value: $0.offset - 6, to: start)!, duration: $0.element * 3600) }
        let apps = [("Instagram", 31740.0), ("WhatsApp", 29700.0), ("TikTok", 20820.0)].map { UsageSummary.App(id: $0.0, name: $0.0, duration: $0.1) }
        let week = UsageSummary(total: hours.reduce(0, +) * 3600, buckets: buckets, apps: apps)
        let day = UsageSummary(total: 9000, buckets: (0..<16).map { UsageSummary.Bucket(start: start.addingTimeInterval(Double($0) * 3600), duration: Double([0, 0, 0, 0, 0, 0, 0, 5, 22, 48, 13, 7, 31, 9, 12, 3][$0]) * 60) }, apps: apps)
        func page(_ loaded: Bool, _ summary: UsageSummary, hourly: Bool) -> some View {
            NavigationStack { ScreenTimePage() }
                .environment(\.screenTimeReport, ScreenTimeReportBuilder(isAuthorized: { true }, report: { _, _ in loaded ? AnyView(UsageReportView(summary: summary, hourly: hourly)) : AnyView(Color.clear) }, card: { _ in AnyView(EmptyView()) }))
        }
        for (name, view) in [("p0-loading", page(false, day, hourly: true)), ("p1-day", page(true, day, hourly: true)), ("p2-week", page(true, week, hourly: false))] {
            let shown = window(view)
            try await pause(0.5)
            try save(shown, name + "-half")
            for step in 1...4 {
                try await pause(0.35)
                try save(shown, name + "-t\(step)")
            }
            shown.isHidden = true
        }
    }
}

struct UsageCardView: View {
    let summary: UsageSummary

    private static let barHeight: CGFloat = 92
    private static let shown = 3
    private static let valueWidth: CGFloat = 84

    private struct Day: Identifiable {
        var id: Date { date }
        let date: Date
        let duration: TimeInterval
        let isToday: Bool
    }

    private var days: [Day] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        return (0..<7).reversed().compactMap { ago in
            guard let date = calendar.date(byAdding: .day, value: -ago, to: today) else { return nil }
            let spent = summary.buckets.filter { calendar.isDate($0.start, inSameDayAs: date) }.reduce(0) { $0 + $1.duration }
            return Day(date: date, duration: spent, isToday: ago == 0)
        }
    }

    var body: some View {
        let days = days
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                Text(ReportFormat.duration(days.last?.duration ?? 0, short: true))
                    .font(.system(size: 40, weight: .bold))
                    .tracking(-0.8)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(ReportText.todayShort)
                    .font(.subheadline)
                    .foregroundStyle(ReportColor.secondary)
            }
            .accessibilityElement(children: .combine)
            week(days)
            Divider()
            apps
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            ReportColor.card
                .overlay(LinearGradient(colors: [.white.opacity(0.0316), .white.opacity(0.0016)], startPoint: .top, endPoint: .bottom))
                .ignoresSafeArea()
        }
    }

    private func week(_ days: [Day]) -> some View {
        let longest = max(days.map(\.duration).max() ?? 0, 1)
        return HStack(alignment: .bottom, spacing: 8) {
            ForEach(days) { day in
                VStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(day.isToday ? ReportColor.accent : ReportColor.mark)
                        .frame(maxWidth: 32)
                        .frame(height: max(6, Self.barHeight * day.duration / longest))
                    Text(day.date, format: .dateTime.weekday(.narrow))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(day.isToday ? ReportColor.accent : ReportColor.secondary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(day.date, format: .dateTime.weekday(.wide)))
                .accessibilityValue(ReportFormat.duration(day.duration))
            }
        }
        .frame(height: Self.barHeight + 22, alignment: .bottom)
    }

    @ViewBuilder
    private var apps: some View {
        if summary.appsToday.isEmpty {
            Text(ReportText.empty)
                .font(.subheadline)
                .foregroundStyle(ReportColor.secondary)
        } else {
            let longest = summary.appsToday.first?.duration ?? 1
            VStack(spacing: 13) {
                ForEach(summary.appsToday.prefix(Self.shown)) { app in
                    row(app, share: app.duration / max(longest, 1))
                }
            }
        }
    }

    private func row(_ app: UsageSummary.App, share: Double) -> some View {
        let stands = app.isLocked || !summary.knowsLocks
        return HStack(spacing: 14) {
            Group {
                if let token = app.token {
                    Label(token)
                        .labelStyle(.iconOnly)
                        .scaleEffect(1.5)
                } else {
                    Image(systemName: "app.fill").foregroundStyle(ReportColor.secondary)
                }
            }
            .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    if let token = app.token, app.name.isEmpty {
                        Label(token).labelStyle(.titleOnly)
                    } else {
                        Text(app.name.isEmpty ? ReportText.other : app.name)
                    }
                    if app.isLocked {
                        Image(systemName: "lock.fill")
                            .font(.caption2)
                            .foregroundStyle(ReportColor.accent)
                            .accessibilityLabel(ReportText.locked)
                    }
                }
                .font(.callout)
                .lineLimit(1)
                GeometryReader { proxy in
                    HStack(spacing: 10) {
                        Capsule()
                            .fill(stands ? ReportColor.accent : ReportColor.calm)
                            .frame(width: max(6, (proxy.size.width - Self.valueWidth) * share), height: 6)
                        Text(ReportFormat.duration(app.duration, short: true))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(stands ? ReportColor.accent : ReportColor.secondary)
                            .fixedSize()
                    }
                    .frame(height: proxy.size.height)
                }
                .frame(height: 16)
            }
        }
        .frame(height: 40)
        .accessibilityElement(children: .combine)
    }
}
