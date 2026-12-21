import Foundation
import XCTest
import TaskLockKit

/**
 * The Swift half of the onboarding rules (roadmap P2-04b1; P3-22 for the
 * flow in Opal 3.145's structure): `OnboardingFlow` answers as
 * `src/lib/__fixtures__/onboarding-flow.json` says. The fixture was frozen
 * from the TypeScript module in P3-08 and is kept by hand since (P3-22
 * rebuilt it for the twelve screens): change a rule and its cases together.
 */
final class OnboardingFlowTests: XCTestCase {
    private var fixture: [String: JSONValue]!

    private struct FixtureError: Error, CustomStringConvertible {
        let description: String
    }

    override func setUpWithError() throws {
        fixture = try SharedJSON.fixture(named: "onboarding-flow.json")
    }

    // MARK: Reading the fixture

    private func member(_ value: JSONValue, _ name: String) -> JSONValue? {
        SharedJSON.object(value)[name]
    }

    /// A section of the fixture; a missing or empty one fails, so a renamed member cannot pass with no assertions.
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
        case "auth_result": return .authResult(try authResult(try XCTUnwrap(fields["result"], "auth_result needs a result")))
        case "setup_done":
            return .setupDone(
                authorization: try XCTUnwrap(SharedJSON.string(fields["authorization"]).flatMap(ScreenTimeAuthorization.init(rawValue:))),
                selectionCount: Int(try XCTUnwrap(SharedJSON.number(fields["selectionCount"])))
            )
        case "first_item_done":
            return .firstItemDone(saved: SharedJSON.bool(fields["saved"]) ?? false, lockUp: SharedJSON.bool(fields["lockUp"]) ?? false)
        default:
            // A new action in the fixture must fail here until Swift knows it, never skip.
            XCTFail("Unknown action \(type) in the fixture")
            throw FixtureError(description: "unknown action \(type)")
        }
    }

    private func run(_ testCase: JSONValue) throws -> OnboardingState {
        let mode = try XCTUnwrap(SharedJSON.string(member(testCase, "mode")).flatMap(OnboardingMode.init(rawValue:)))
        return try SharedJSON.array(member(testCase, "actions")).map(action).reduce(OnboardingFlow.start(mode), OnboardingFlow.advance)
    }

    // MARK: Writing a state the way the fixture shapes it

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

    // MARK: Tests

    func testTheStepsKeepTheirAnalyticsPositions() {
        XCTAssertEqual(OnboardingStep.allCases.map(\.rawValue), SharedJSON.array(fixture["steps"]).compactMap(\.text))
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
        XCTAssertEqual(OnboardingStep.allCases.count, 13)
        // The questions, in order; the picker's view is no screen, so twelve screens remain.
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
        XCTAssertEqual(resume.count, 16)
        for testCase in resume {
            let step = try XCTUnwrap(SharedJSON.string(member(testCase, "step")).flatMap(OnboardingStep.init(rawValue:)))
            let progress = OnboardingProgress(mode: .firstRun, skippedPlan: SharedJSON.bool(member(testCase, "skippedPlan")) ?? false, step: step, answers: OnboardingAnswers(goals: [.workout]))
            XCTAssertEqual(json(OnboardingFlow.resume(progress)), member(testCase, "expect"), label(testCase))
        }
    }

    func testTheProjectionMatchesTheReference() {
        for testCase in cases("projection") {
            let estimate = SharedJSON.number(member(testCase, "estimate"))
            let result = OnboardingFlow.projectReclaimedTime(estimate).map { projection -> JSONValue in
                .object(["dailyMinutes": .number(Double(projection.dailyMinutes)), "weeklyMinutes": .number(Double(projection.weeklyMinutes))])
            }
            XCTAssertEqual(result ?? .null, member(testCase, "expect") ?? .null, "estimate \(String(describing: estimate))")
        }
        // Not representable in JSON, so here only.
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
            let expect = member(testCase, "expect")
            if expect == nil || expect == .null {
                XCTAssertNil(result, label(testCase))
                continue
            }
            let won = try XCTUnwrap(result, label(testCase))
            XCTAssertEqual(won.dailyMinutes, Int(try XCTUnwrap(SharedJSON.number(member(expect, "dailyMinutes")))), label(testCase))
            XCTAssertEqual(won.daysAYear, Int(try XCTUnwrap(SharedJSON.number(member(expect, "daysAYear")))), label(testCase))
            XCTAssertEqual(won.hoursAYear, try XCTUnwrap(SharedJSON.number(member(expect, "hoursAYear"))), accuracy: 0.0001, label(testCase))
            let equivalent = member(expect, "equivalent")
            if equivalent == nil || equivalent == .null {
                XCTAssertNil(won.equivalent, label(testCase))
            } else {
                let expected = try XCTUnwrap(won.equivalent, label(testCase))
                XCTAssertEqual(expected.count, Int(try XCTUnwrap(SharedJSON.number(member(equivalent ?? .null, "count")))), label(testCase))
                XCTAssertEqual(expected.goal.rawValue, SharedJSON.string(member(equivalent ?? .null, "goal")), label(testCase))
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
            XCTAssertEqual(ids, SharedJSON.array(member(testCase, "expect")).compactMap(\.text), label(testCase))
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
        // Every answer is accounted for.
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

    /// The data-loss guard of P2-04a2, spelled out: a backup check still running never shows onboarding.
    func testABackupCheckInProgressNeverPresentsOnboarding() {
        XCTAssertEqual(OnboardingFlow.firstRunEntry(onboarded: false, backup: .pending), .wait)
        XCTAssertEqual(OnboardingFlow.firstRunEntry(onboarded: false, backup: .restored), .home)
    }

    /// The one answer that leaves the device: its values are the person property's allowed values, in order.
    func testTheAttributionValuesAreThePersonPropertys() {
        XCTAssertEqual(OnboardingAttribution.allCases.map(\.rawValue), PostHogPersonProperties.allowedValues["acquisition_channel"])
        // The rest of the answers names no telemetry property.
        XCTAssertNil(PostHogPersonProperties.allowedValues["goal"])
        XCTAssertNil(PostHogPersonProperties.allowedValues["occupation"])
    }
}

/// The first item's plan (`planFirstItem` in src/lib/firstSession.ts, ported
/// natively in P3-08), held to the cases the web layer's Vitest suite held
/// (firstSession.test.ts). Try Now left the onboarding in P3-16.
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

/// The saved run (P3-22): `tl_onboarding_progress` is a first run's screen and answers, read leniently, written back with what this build did not know, and forgotten when the run ends.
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
        // Not a boolean: false.
        XCTAssertFalse(progress.skippedPlan)
        // Without answers at all, there are none.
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
