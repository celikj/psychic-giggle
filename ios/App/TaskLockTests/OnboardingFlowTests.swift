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
        case "calendar_done": return .calendarDone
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
        case .calendar:
            members["step"] = .string("calendar")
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
        XCTAssertEqual(OnboardingStep.calendar.position, 16)
        XCTAssertEqual(OnboardingStep.allCases.count, 16)
        XCTAssertEqual(Set(OnboardingStep.runOrder), Set(OnboardingStep.allCases))
        XCTAssertEqual(OnboardingStep.plan.map(\.rawValue), ["welcome", "get_done", "questions", "projection", "attribution", "how_it_works", "screen_time_permission"])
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
        XCTAssertEqual(resume.count, 19)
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
        XCTAssertEqual(OnboardingAttribution.allCases.map(\.rawValue), RevenueAttributesState.allowedValues["tl_acquisition_channel"])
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
final class FakeOnboardingServices: OnboardingServices {
    let appName = "App"
    var version = "1.2.0"
    var isMac = false
    var authorization: ScreenTimeAuthorization = .notDetermined
    var selectionCount = 0
    var taskShieldUp = false
    var paywallApplies = true
    var isSubscriber = false
    var canAskForReminders = true
    var canOfferCalendarLock = true
    var calendarEvents: [CalendarLockEvent] = []
    var calendarAnswer = true
    var calendarAsks = 0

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
    var trackingAsks: [OnboardingStep?] = []
    var shownStep: () -> OnboardingStep? = { nil }
    var opened: [URL] = []

    var holdsAccess = false
    var pickerDelay: TimeInterval = 0
    private var heldAccess: [CheckedContinuation<ScreenTimeAuthResult, Never>] = []

    func answerAccess(at index: Int, _ answer: ScreenTimeAuthResult) {
        heldAccess.remove(at: index).resume(returning: answer)
    }

    private struct WriteFailed: Error {}

    func requestAccess() async -> ScreenTimeAuthResult {
        accessRequests += 1
        if holdsAccess {
            let answer = await withCheckedContinuation { heldAccess.append($0) }
            if answer.outcome == .granted { authorization = .approved }
            return answer
        }
        if accessAnswer.outcome == .granted { authorization = .approved }
        return accessAnswer
    }

    func chooseApps() async -> Int {
        pickerOpens += 1
        if pickerDelay > 0 { try? await Task.sleep(for: .seconds(pickerDelay)) }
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

    func turnOnCalendarLock() async -> Bool {
        calendarAsks += 1
        return calendarAnswer
    }

    func saveFirstItem(title: String, daily: Bool, time: String, fromSuggestion: Bool) async throws {
        if saveFails { throw WriteFailed() }
        saved.append((title, daily, time, fromSuggestion))
    }

    func setMilestones(_ attributes: [String: String]) {
        milestones.append(attributes)
    }

    func askToTrack() {
        trackingAsks.append(shownStep())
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
        model.unfinished = .twoToFive
        model.next()
        XCTAssertEqual(model.state.step, .projection)
        model.next()
        XCTAssertEqual(model.state.step, .attribution)
        model.attribution = .friend
        model.next()
        XCTAssertEqual(model.state.step, .howItWorks, "The lock is tried by hand before access is asked for")
        XCTAssertFalse(model.canSkip)
        XCTAssertTrue(model.canGoBack)
        model.next()
        XCTAssertEqual(model.state.step, .screenTimePermission)
        await model.requestAccess()
        XCTAssertEqual(services.accessRequests, 1)
        XCTAssertEqual(model.state.step, .paywall)
        await model.showPaywallIfNeeded()
        XCTAssertEqual(services.paywallShows, 1)
        XCTAssertEqual(model.state.step, .firstItem)
        XCTAssertFalse(model.canGoBack)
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
        rating.disappeared()
        XCTAssertEqual(services.reviewRequests, 1)
        XCTAssertEqual(events("onboarding_rating_outcome").map { $0.props["outcome"] }, [.string("rated")])
        XCTAssertNil(model.rating)
        XCTAssertEqual(model.state.step, .sleep)
        model.sleepLater()
        XCTAssertEqual(model.state.step, .notifications, "the uninstall lock is Premium's: passed over")
        await model.turnOnReminders()
        XCTAssertEqual(services.reminderAsks, 1)
        XCTAssertNil(store.value(Bool.self, for: .reminderOfferClosed))
        XCTAssertEqual(model.state.step, .widget)
        model.next()
        XCTAssertNil(model.state.step)
        XCTAssertEqual(services.finishes, [FirstRunCompletion.Result(firstItem: "suggestion", firstItemKind: "task", tryNow: "unavailable")])
        XCTAssertEqual(services.milestones, [["tl_acquisition_channel": "friend"], ["tl_onboarding": "completed", "tl_first_item": "suggestion", "tl_try_now": "unavailable"]])
        XCTAssertEqual(services.closes, 0)
        XCTAssertNil(OnboardingProgress.read(in: store))

        XCTAssertEqual(sink.events.first?.event, "onboarding_started")
        XCTAssertEqual(stepViews(), ["welcome", "get_done", "questions", "projection", "attribution", "how_it_works", "screen_time_permission", "paywall", "first_item", "app_selection", "first_lock_check", "sleep", "notifications", "widget"])
        XCTAssertTrue(events("onboarding_step_viewed").allSatisfy { $0.props["resumed"] == nil })
        XCTAssertEqual(events("onboarding_rating_answered").count, 1)
        XCTAssertEqual(events("review_prompt_requested").count, 0)
        XCTAssertEqual(sink.person.filter { $0.props["acquisition_channel"] == "friend" }.count, 1)
        XCTAssertEqual(events("onboarding_skipped").count, 0)
    }

    private func reachTheAttribution(_ model: OnboardingModel) {
        services.shownStep = { [weak model] in model?.state.step }
        model.appear()
        for _ in 0..<10 where model.state.step != .attribution { model.next() }
        XCTAssertEqual(model.state.step, .attribution)
        XCTAssertTrue(services.trackingAsks.isEmpty)
    }

    func testTrackingIsAskedForRightAfterTheQuestionAboutWhereTheyHeardOfTheApp() {
        let model = make()
        reachTheAttribution(model)
        model.attribution = .social
        model.next()
        XCTAssertEqual(services.trackingAsks, [.howItWorks], "the next screen is there before the prompt, whatever comes of it")
        model.next()
        XCTAssertEqual(model.state.step, .screenTimePermission)
        XCTAssertEqual(services.trackingAsks.count, 1)
    }

    func testTrackingIsAskedForWithoutAnAnswerToo() {
        let model = make()
        reachTheAttribution(model)
        model.next()
        XCTAssertEqual(services.trackingAsks, [.howItWorks])
    }

    func testTrackingIsNotAskedForWhenTheQuestionIsSkippedOrLeftBackwards() {
        let model = make()
        reachTheAttribution(model)
        model.attribution = .social
        model.back()
        XCTAssertTrue(services.trackingAsks.isEmpty)
        for _ in 0..<10 where model.state.step != .attribution { model.next() }
        model.skip()
        XCTAssertEqual(model.state.step, .screenTimePermission)
        XCTAssertTrue(services.trackingAsks.isEmpty)
    }

    func testTheReplayNeverAsksForTracking() {
        let model = make(.replay)
        reachTheAttribution(model)
        model.attribution = .social
        model.next()
        XCTAssertEqual(model.state.step, .howItWorks)
        XCTAssertTrue(services.trackingAsks.isEmpty)
    }

    func testPremiumIsPassedOverForASubscriber() async throws {
        services.paywallApplies = false
        services.authorization = .approved
        let model = make()
        model.appear()
        for _ in 0..<7 { model.next() }
        XCTAssertEqual(model.state.step, .firstItem)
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
        model.chooseUnfinished(.sixToTen)
        model.nextQuestion()
        XCTAssertEqual(model.questionPage, .screenTime)
        XCTAssertEqual(model.state.step, .questions)
        XCTAssertNil(model.screenTimeRange)
        model.chooseScreenTime(.fiveToSeven)
        XCTAssertEqual(model.screenTimeRange, .fiveToSeven)
        XCTAssertEqual(model.estimatedDailyMinutes, 360)
        model.nextQuestion()
        XCTAssertEqual(model.questionPage, .age)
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
        model.chooseScreenTime(nil)
        model.next()
        XCTAssertEqual(model.state.step, .attribution)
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
        let expectations: [(OnboardingStep, Bool, OnboardingStep)] = [(.paywall, true, .howItWorks), (.paywall, false, .firstItem), (.firstLockCheck, true, .sleep)]
        for (saved, skipped, expected) in expectations {
            OnboardingProgress.write(OnboardingProgress(mode: .firstRun, skippedPlan: skipped, step: saved, answers: OnboardingAnswers()), in: store)
            services.authorization = .approved
            services.selectionCount = 2
            let model = make()
            model.appear()
            XCTAssertEqual(model.state.step, expected)
            XCTAssertEqual(model.state.skippedPlan, skipped)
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
        model.remindersLater()
        XCTAssertEqual(services.reminderAsks, 0)
        XCTAssertEqual(store.value(Bool.self, for: .reminderOfferClosed), true, "Today does not ask again")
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

    func testARunKilledAtTheLockCheckKeepsItsItemAndGoesOnFromSleep() async throws {
        let first = make()
        try await reachTheLockCheck(first)
        XCTAssertEqual(
            OnboardingProgress.read(in: store)?.item,
            OnboardingProgress.Item(source: "typed", kind: "task", title: "Write the report", locked: true)
        )

        let again = make()
        again.appear()
        XCTAssertEqual(again.state.step, .sleep)
        again.sleepLater()
        again.remindersLater()
        XCTAssertEqual(again.state.step, .widget)
        XCTAssertEqual(again.closing, .locked(title: "Write the report"))
        again.next()
        XCTAssertEqual(services.finishes, [FirstRunCompletion.Result(firstItem: "typed", firstItemKind: "task", tryNow: "unavailable")])
    }

    func testAnOldRecordWithoutItsItemStillResumes() throws {
        services.authorization = .approved
        services.selectionCount = 1
        for text in [
            #"{"v":1,"mode":"first_run","skippedPlan":false,"step":"first_lock_check","answers":{"goals":[]}}"#,
            #"{"v":1,"mode":"first_run","skippedPlan":false,"step":"first_lock_check","answers":{"goals":[]},"item":7}"#,
        ] {
            try store.setText(text, forKey: StoredKey.onboardingProgress.rawKey, origin: .web)
            let model = make()
            model.appear()
            XCTAssertEqual(model.state.step, .sleep, text)
            XCTAssertEqual(model.closing, .noItem, text)
        }
    }

    func testTheEndSaysWhatSetupIsMissing() async throws {
        services.accessAnswer = ScreenTimeAuthResult(outcome: .denied, code: "canceled")
        let model = make()
        model.appear()
        await model.requestAccess()
        XCTAssertEqual(model.closing, .needsSetup(chooseApps: false))
        services.authorization = .approved
        XCTAssertEqual(model.closing, .needsSetup(chooseApps: true))
        services.selectionCount = 1
        XCTAssertEqual(model.closing, .noItem)
        services.isMac = true
        services.authorization = .notDetermined
        XCTAssertEqual(model.closing, .noItem, "a Mac locks nothing and is told so elsewhere")
    }

    func testAnAccessRequestNobodyAnswersEndsAndALateAnswerStillCounts() async throws {
        OnboardingModel.accessAnswerLimit = 0.02
        defer { OnboardingModel.accessAnswerLimit = 45 }
        services.holdsAccess = true
        let model = make()
        model.appear()
        for _ in 0..<6 { model.next() }
        let first = Task { await model.requestAccess() }
        try await Task.sleep(for: .milliseconds(120))
        XCTAssertFalse(model.requesting)
        XCTAssertTrue(model.accessUnanswered)
        XCTAssertFalse(model.accessRequired, "the run can go on without blocking")

        let second = Task { await model.requestAccess() }
        try await Task.sleep(for: .milliseconds(5))
        XCTAssertEqual(services.accessRequests, 2)
        services.answerAccess(at: 0, ScreenTimeAuthResult(outcome: .denied, code: "canceled"))
        await first.value
        XCTAssertNil(model.refusedResult, "a refusal of the older request says nothing about the newer one")

        services.answerAccess(at: 0, ScreenTimeAuthResult(outcome: .granted))
        await second.value
        XCTAssertFalse(model.requesting)
        XCTAssertFalse(model.accessUnanswered)
        XCTAssertEqual(model.state.step, .paywall)
    }

    func testAnAnswerThatComesAfterTheStepWasLeftMovesNothing() async throws {
        services.holdsAccess = true
        let model = make()
        model.appear()
        for _ in 0..<6 { model.next() }
        let request = Task { await model.requestAccess() }
        try await Task.sleep(for: .milliseconds(20))
        model.back()
        XCTAssertEqual(model.state.step, .howItWorks)
        services.answerAccess(at: 0, ScreenTimeAuthResult(outcome: .granted))
        await request.value
        XCTAssertEqual(model.state.step, .howItWorks)
        XCTAssertEqual(model.authorization, .approved)
    }

    func testAccessGivenInSettingsClearsTheRefusal() async throws {
        services.accessAnswer = ScreenTimeAuthResult(outcome: .denied, code: "canceled")
        let model = make()
        model.appear()
        for _ in 0..<6 { model.next() }
        await model.requestAccess()
        XCTAssertNotNil(model.refusedResult)
        model.becameActive()
        XCTAssertNotNil(model.refusedResult)
        services.authorization = .approved
        model.becameActive()
        XCTAssertNil(model.refusedResult)
        XCTAssertEqual(model.authorization, .approved)
        model.next()
        XCTAssertEqual(model.state.step, .paywall)
    }

    func testTwoTapsOpenOnePicker() async throws {
        services.pickerDelay = 0.05
        let model = make()
        model.appear()
        async let one: Void = model.chooseApps()
        async let two: Void = model.chooseApps()
        _ = await (one, two)
        XCTAssertEqual(services.pickerOpens, 1)
        XCTAssertEqual(stepViews().filter { $0 == "app_selection" }.count, 1)
        await model.chooseApps()
        XCTAssertEqual(services.pickerOpens, 2)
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

    func testTheSecondRatingStepSendsHowItEndedOnce() {
        let endings: [(String, Bool, @MainActor (OnboardingRatingModel) -> Void)] = [
            ("rated", true, { $0.rate() }),
            ("request_failed", false, { $0.rate() }),
            ("not_now", true, { $0.skip() }),
            ("closed", true, { $0.disappeared() }),
        ]
        for (outcome, takes, end) in endings {
            sink.events = []
            var requests = 0
            let rating = OnboardingRatingModel(
                appName: "TheApp", version: "1.2.0", telemetry: telemetry,
                requestReview: { requests += 1; return takes }, openURL: { _ in }, close: {}
            )
            rating.answer(.yes)
            XCTAssertTrue(events("onboarding_rating_outcome").isEmpty)
            end(rating)
            rating.rate()
            rating.skip()
            rating.disappeared()
            XCTAssertEqual(events("onboarding_rating_answered").map { $0.props["answer"] }, [.string("yes")])
            XCTAssertEqual(events("onboarding_rating_outcome").map { $0.props["outcome"] }, [.string(outcome)])
            XCTAssertEqual(requests, outcome == "rated" || outcome == "request_failed" ? 1 : 0, outcome)
        }
    }

    func testClosingTheFirstRatingQuestionIsNotNowWithNoOutcome() {
        let endings: [@MainActor (OnboardingRatingModel) -> Void] = [
            { $0.disappeared() },
            { model in
                model.answer(.notReally)
                model.disappeared()
            },
        ]
        for leave in endings {
            sink.events = []
            let rating = OnboardingRatingModel(appName: "TheApp", version: "1.2.0", telemetry: telemetry, requestReview: { true }, openURL: { _ in }, close: {})
            leave(rating)
            XCTAssertEqual(events("onboarding_rating_answered").count, 1)
            XCTAssertTrue(events("onboarding_rating_outcome").isEmpty)
        }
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
        for _ in 0..<6 { model.next() }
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
        for _ in 0..<6 { model.next() }
        await model.requestAccess()
        XCTAssertEqual(model.state.step, .screenTimePermission)
        XCTAssertTrue(model.accessDeclined)
        XCTAssertFalse(model.accessRequired)
        XCTAssertTrue(model.explainsPrivacy)
        model.next()
        XCTAssertEqual(model.state.step, .firstItem, "no offer right after a refusal")
        XCTAssertFalse(stepViews().contains("paywall"))
        await model.showPaywallIfNeeded()
        XCTAssertEqual(services.paywallShows, 0)
    }

    func testAccessGivenAfterARefusalBringsTheOfferBack() async throws {
        services.accessAnswer = ScreenTimeAuthResult(outcome: .denied, code: "canceled")
        let model = make()
        model.appear()
        for _ in 0..<6 { model.next() }
        await model.requestAccess()
        services.authorization = .approved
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
        XCTAssertEqual(model.state.step, .howItWorks)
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
        for _ in 0..<6 { model.next() }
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
        for _ in 0..<7 { model.next() }
        XCTAssertFalse(model.accessRequired)
        XCTAssertEqual(model.state.step, .paywall)
        await model.showPaywallIfNeeded()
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

    private func reachTheSleepStep(_ model: OnboardingModel) async throws {
        try await reachTheLockCheck(model)
        model.finishTry()
        model.rating?.skip()
        XCTAssertEqual(model.state.step, .sleep)
    }

    func testTheCalendarIsConnectedFromTheRun() async throws {
        let model = make()
        model.toggleGoal(.study)
        try await reachTheSleepStep(model)
        model.sleepLater()
        XCTAssertEqual(model.state.step, .calendar)
        XCTAssertEqual(model.calendarGoal, .study)
        XCTAssertFalse(model.canGoBack)
        XCTAssertFalse(model.calendarConnected)
        await model.connectCalendar()
        XCTAssertEqual(services.calendarAsks, 1)
        XCTAssertTrue(model.calendarConnected)
        XCTAssertEqual(model.state.step, .calendar, "the next locks are shown before the run goes on")
        await model.connectCalendar()
        XCTAssertEqual(services.calendarAsks, 1)
        model.calendarStepDone()
        XCTAssertEqual(model.state.step, .notifications)
        XCTAssertEqual(events("onboarding_step_viewed").first { $0.props["name"] == .string("calendar") }?.props["step"], .number(16))
    }

    func testARefusedCalendarGoesOnWithTheRun() async throws {
        services.calendarAnswer = false
        let model = make()
        model.toggleGoal(.work)
        try await reachTheSleepStep(model)
        model.sleepLater()
        XCTAssertEqual(model.state.step, .calendar)
        await model.connectCalendar()
        XCTAssertFalse(model.calendarConnected)
        XCTAssertEqual(model.state.step, .notifications)
    }

    func testTheCalendarStepIsOnlyForClassesAndJobs() async throws {
        XCTAssertEqual(OnboardingFlow.calendarGoal(goals: [.sleep, .work, .study], occupation: ""), .work)
        XCTAssertEqual(OnboardingFlow.calendarGoal(goals: [.sleep], occupation: "student"), .study)
        XCTAssertEqual(OnboardingFlow.calendarGoal(goals: [], occupation: "remote"), .work)
        XCTAssertNil(OnboardingFlow.calendarGoal(goals: [.reading], occupation: "retired"))

        let reader = make()
        reader.toggleGoal(.reading)
        try await reachTheSleepStep(reader)
        reader.sleepLater()
        XCTAssertEqual(reader.state.step, .notifications)
        XCTAssertFalse(stepViews().contains("calendar"))
    }

    func testACalendarAlreadyAnsweredIsNotOfferedAgain() async throws {
        services.canOfferCalendarLock = false
        let model = make()
        model.toggleGoal(.study)
        try await reachTheSleepStep(model)
        model.sleepLater()
        XCTAssertEqual(model.state.step, .notifications)
        XCTAssertEqual(services.calendarAsks, 0)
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

    func testAReplayCanBeLeftAtAnyStepAndTheFirstRunCannot() {
        let replay = make(.replay)
        replay.appear()
        replay.next()
        XCTAssertTrue(replay.canLeave)
        replay.leaveReplay()
        replay.leaveReplay()
        XCTAssertEqual(services.closes, 1)
        XCTAssertEqual(events("onboarding_skipped").map { $0.props["from"] }, [.string("get_done")])
        XCTAssertTrue(services.finishes.isEmpty)

        let first = make(.firstRun)
        first.appear()
        first.leaveReplay()
        XCTAssertEqual(services.closes, 1)
        XCTAssertEqual(first.state.step, .welcome)
    }

    func testAReplayHasNoPaywallAndEndsAfterTheApps() async throws {
        let model = make(.replay)
        model.appear()
        for _ in 0..<7 { model.next() }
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
        XCTAssertEqual(OnboardingStep.runOrder.count - 1, 15)
        XCTAssertEqual(Set(OnboardingStep.runOrder).count, OnboardingStep.runOrder.count)
        XCTAssertEqual(OnboardingStep.runOrder.last, .widget)
        model.toggleGoal(.sleep)
        model.next()
        XCTAssertEqual(model.state.step, .getDone)
        model.unfinished = .twoToFive
        model.setEstimate(240)
        XCTAssertEqual(model.light, 0.8 / 15 + 0.8 / 5, accuracy: 0.0001)
        model.next()
        XCTAssertEqual(model.state.step, .questions)
        model.next()
        XCTAssertEqual(model.state.step, .projection)
        XCTAssertEqual(model.light, 0.8 * 3 / 15 + 0.8 / 5, accuracy: 0.0001)
        model.attribution = .friend
        model.next()
        XCTAssertEqual(model.state.step, .attribution)
        model.next()
        XCTAssertEqual(model.state.step, .howItWorks)
        model.next()
        XCTAssertEqual(model.state.step, .screenTimePermission)
        model.next()
        XCTAssertEqual(model.state.step, .paywall)
        XCTAssertEqual(model.light, 0.8 * 7 / 15 + 0.2, accuracy: 0.0001)
    }
}

final class LockPracticeTests: XCTestCase {
    @MainActor
    func testItFitsASmallPhoneAtEveryTextSize() {
        for size in [DynamicTypeSize.large, .xxxLarge, .accessibility5] {
            for done in [false, true] {
                let view = LockPractice(
                    task: "Finish one task I've been putting off", hint: "Swipe the task right, or tap it.",
                    finished: "That's how your apps open.", locked: "Locked", unlocked: "Open", done: done
                ).environment(\.dynamicTypeSize, size)
                let fit = UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: 256, height: CGFloat.greatestFiniteMagnitude))
                XCTAssertLessThanOrEqual(fit.width, 256.5, "\(size)")
                XCTAssertGreaterThan(fit.height, 176 + 60, "\(size)")
            }
        }
    }

    func testTheRingFollowsTheFingerAndStopsAtFull() {
        XCTAssertEqual(LockPracticeRules.ring(-40), 0)
        XCTAssertEqual(LockPracticeRules.ring(0), 0)
        XCTAssertEqual(LockPracticeRules.ring(RowSwipe.threshold / 2), 0.5, accuracy: 0.0001)
        XCTAssertEqual(LockPracticeRules.ring(RowSwipe.threshold), 1)
        XCTAssertEqual(LockPracticeRules.ring(500), 1)
    }

    func testTheRowMovesOneWayAndLetsGoLikeTodays() {
        XCTAssertEqual(LockPracticeRules.offset(-200), 0)
        XCTAssertEqual(LockPracticeRules.offset(80), RowSwipe.offset(80, canCheck: true))
        XCTAssertTrue(LockPracticeRules.toggles(110, predicted: 120))
        XCTAssertTrue(LockPracticeRules.toggles(45, predicted: 260), "a short flick counts")
        XCTAssertFalse(LockPracticeRules.toggles(40, predicted: 50), "a short drag springs back")
        XCTAssertFalse(LockPracticeRules.toggles(110, predicted: 10), "a flick back takes it back")
        XCTAssertFalse(LockPracticeRules.toggles(-150, predicted: -300))
    }

    func testTheCoachNeverReachesThePointWhereLettingGoActs() {
        XCTAssertLessThan(LockPracticeRules.coachTravel, RowSwipe.threshold)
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
