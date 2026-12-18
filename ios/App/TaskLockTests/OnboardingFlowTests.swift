import Foundation
import XCTest
import TaskLockKit

/**
 * The Swift half of the onboarding rules (roadmap P2-04b1): `OnboardingFlow`
 * answers as `src/lib/nativeOnboardingPlan.ts` does. Both suites read
 * `src/lib/__fixtures__/onboarding-flow.json`, frozen from the TypeScript
 * module in P3-08 and kept by hand since (the opening-structure change added
 * its new steps' cases): change a rule and its cases together.
 */
final class OnboardingFlowTests: XCTestCase {
    private var fixture: JSONValue!

    private struct FixtureError: Error, CustomStringConvertible {
        let description: String
    }

    override func setUpWithError() throws {
        let text = String(decoding: try SharedFixture.data(named: "onboarding-flow.json"), as: UTF8.self)
        fixture = try XCTUnwrap(JSONValue.parse(text), "onboarding-flow.json is not JSON")
    }

    // MARK: Reading the fixture

    private func member(_ value: JSONValue, _ name: String) -> JSONValue? {
        if case .object(let members) = value { return members[name] }
        return nil
    }

    private func list(_ value: JSONValue?) -> [JSONValue] {
        if case .array(let values)? = value { return values }
        return []
    }

    private func string(_ value: JSONValue?) -> String? {
        if case .string(let text)? = value { return text }
        return nil
    }

    private func number(_ value: JSONValue?) -> Double? {
        if case .number(let number)? = value { return number }
        return nil
    }

    /// A section of the fixture; a missing or empty one fails, so a renamed member cannot pass with no assertions.
    private func cases(_ name: String, file: StaticString = #filePath, line: UInt = #line) -> [JSONValue] {
        let values = list(member(fixture, name))
        XCTAssertFalse(values.isEmpty, "The fixture has no \(name) cases", file: file, line: line)
        return values
    }

    private func authResult(_ value: JSONValue?) throws -> ScreenTimeAuthResult {
        let value = try XCTUnwrap(value)
        return ScreenTimeAuthResult(
            outcome: try XCTUnwrap(string(member(value, "outcome")).flatMap(ScreenTimeAuthResult.Outcome.init(rawValue:))),
            code: string(member(value, "code")),
            message: string(member(value, "message"))
        )
    }

    private func action(_ value: JSONValue) throws -> OnboardingAction {
        let type = try XCTUnwrap(string(member(value, "type")))
        switch type {
        case "next": return .next
        case "back": return .back
        case "skip": return .skip
        case "setup_later": return .setupLater
        case "notifications_done": return .notificationsDone
        case "auth_result": return .authResult(try authResult(member(value, "result")))
        case "setup_done":
            return .setupDone(
                authorization: try XCTUnwrap(string(member(value, "authorization")).flatMap(ScreenTimeAuthorization.init(rawValue:))),
                selectionCount: Int(try XCTUnwrap(number(member(value, "selectionCount"))))
            )
        case "first_item_done":
            return .firstItemDone(tryNow: try XCTUnwrap(string(member(value, "tryNow")).flatMap(TryNowEligibility.init(rawValue:))))
        case "try_now_done":
            return .tryNowDone(try XCTUnwrap(string(member(value, "outcome")).flatMap(TryNowOutcome.init(rawValue:))))
        default:
            // A new action in the fixture must fail here until Swift knows it, never skip.
            XCTFail("Unknown action \(type) in the fixture")
            throw FixtureError(description: "unknown action \(type)")
        }
    }

    private func run(_ testCase: JSONValue) throws -> OnboardingState {
        let mode = try XCTUnwrap(string(member(testCase, "mode")).flatMap(OnboardingMode.init(rawValue:)))
        return try list(member(testCase, "actions")).map(action).reduce(OnboardingFlow.start(mode), OnboardingFlow.advance)
    }

    // MARK: Writing a state the way the TypeScript module shapes it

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
        case .setup(let result):
            members["step"] = .string("setup")
            if let result { members["result"] = json(result) }
        case .afterSetup(let step, let setup):
            members["step"] = .string(step.rawValue)
            members["setup"] = .string(setup.rawValue)
        case .firstItem(let setup):
            members["step"] = .string("first_item")
            members["setup"] = .string(setup.rawValue)
        case .tryNow(let preset):
            members["step"] = .string("try_now")
            members["preset"] = .string(preset.rawValue)
        case .done(let tryNow):
            members["step"] = .string("done")
            members["tryNow"] = .string(tryNow.rawValue)
        }
        return .object(members)
    }

    // MARK: Tests

    func testTheStepsKeepTheirAnalyticsPositions() {
        XCTAssertEqual(OnboardingStep.allCases.map(\.rawValue), list(member(fixture, "steps")).compactMap(string))
        XCTAssertEqual(OnboardingStep.welcome.position, 1)
        XCTAssertEqual(OnboardingStep.attribution.position, 2)
        XCTAssertEqual(OnboardingStep.distractions.position, 4)
        XCTAssertEqual(OnboardingStep.age.position, 7)
        XCTAssertEqual(OnboardingStep.screenTimeIntro.position, 17)
        XCTAssertEqual(OnboardingStep.setup.position, 18)
        XCTAssertEqual(OnboardingStep.notifications.position, 23)
        XCTAssertEqual(OnboardingStep.tryNow.position, 26)
    }

    func testTheFactsAreTheEstimateOverAWeekAYearAndADecade() throws {
        // Two hours a day: 14 hours a week, about 30.4 days a year, about 10 months a decade.
        let facts = try XCTUnwrap(OnboardingFlow.facts(dailyMinutes: 120))
        XCTAssertEqual(facts.hoursPerWeek, 14, accuracy: 0.0001)
        XCTAssertEqual(facts.daysPerYear, 120.0 * 365 / 1440, accuracy: 0.0001)
        XCTAssertEqual(facts.monthsPerDecade, 120.0 * 365 / 1440 * 10 / 30.44, accuracy: 0.0001)
        XCTAssertNil(OnboardingFlow.facts(dailyMinutes: nil))
        XCTAssertNil(OnboardingFlow.facts(dailyMinutes: -5))
        XCTAssertNil(OnboardingFlow.facts(dailyMinutes: 1500))
    }

    func testTheAnswersKeepTheReasonAndTheCommitment() {
        let answers = OnboardingAnswers(attribution: .friend, installReason: .sleepBetter, commitment: .allIn)
        XCTAssertEqual(answers.attribution, .friend)
        XCTAssertEqual(answers.commitment, .allIn)
        XCTAssertEqual(OnboardingFlow.personalPlan(answers).installReason, .sleepBetter)
        // The channel's values are the person property's allowed values, in order.
        XCTAssertEqual(OnboardingAttribution.allCases.map(\.rawValue), PostHogPersonProperties.allowedValues["acquisition_channel"])
    }

    func testTheIdeasPutThePriorityFirstThenTheSelfDescription() {
        let ids = ["homework", "project", "kitchen", "routine", "wind_down", "call"]
        XCTAssertEqual(OnboardingFlow.orderIdeas(ids, priority: nil, identity: nil), ids)
        XCTAssertEqual(OnboardingFlow.orderIdeas(ids, priority: .sleep, identity: .student), ["wind_down", "homework", "project", "kitchen", "routine", "call"])
        XCTAssertEqual(OnboardingFlow.orderIdeas(ids, priority: nil, identity: .caregiver), ["kitchen", "homework", "project", "routine", "wind_down", "call"])
        // The same idea twice is listed once.
        XCTAssertEqual(OnboardingFlow.orderIdeas(ids, priority: .focus, identity: .working), ["project", "homework", "kitchen", "routine", "wind_down", "call"])
        // `other` has no idea of its own, and an id the list lacks is never added.
        XCTAssertEqual(OnboardingFlow.orderIdeas(["homework", "kitchen"], priority: .presence, identity: .other), ["homework", "kitchen"])
    }

    func testTheYearlyFiguresAreWholeDaysOfAYear() {
        // Three hours a day is about 46 days a year; the capped 30 minutes back about 8.
        XCTAssertEqual(OnboardingFlow.daysPerYear(dailyMinutes: 180), 46)
        XCTAssertEqual(OnboardingFlow.daysPerYear(dailyMinutes: 30), 8)
        XCTAssertEqual(OnboardingFlow.daysPerYear(dailyMinutes: 1440), 365)
        XCTAssertEqual(OnboardingFlow.daysPerYear(dailyMinutes: 0), 0)
        XCTAssertNil(OnboardingFlow.daysPerYear(dailyMinutes: nil))
        XCTAssertNil(OnboardingFlow.daysPerYear(dailyMinutes: -1))
        XCTAssertNil(OnboardingFlow.daysPerYear(dailyMinutes: 1441))
        XCTAssertNil(OnboardingFlow.daysPerYear(dailyMinutes: .nan))
    }

    func testTheYearsOfLifeCountFromTheAgeRangeToEighty() throws {
        // 25 to 34 counts from 30: 50 years left; three hours a day is an eighth of each day.
        XCTAssertEqual(try XCTUnwrap(OnboardingFlow.lifeYears(dailyMinutes: 180, age: .from25To34)), 6.25, accuracy: 0.0001)
        // The capped 30 minutes back for someone under 18 (from 15): 65 years left.
        XCTAssertEqual(try XCTUnwrap(OnboardingFlow.lifeYears(dailyMinutes: 30, age: .under18)), 65.0 * 30 / 1440, accuracy: 0.0001)
        XCTAssertEqual(OnboardingFlow.lifeYears(dailyMinutes: 0, age: .over55), 0)
        XCTAssertNil(OnboardingFlow.lifeYears(dailyMinutes: 180, age: nil))
        XCTAssertNil(OnboardingFlow.lifeYears(dailyMinutes: nil, age: .over55))
        XCTAssertNil(OnboardingFlow.lifeYears(dailyMinutes: 2000, age: .over55))
        XCTAssertEqual(OnboardingAge.allCases.map(\.rawValue), ["under_18", "18_24", "25_34", "35_44", "45_54", "55_plus"])
        XCTAssertEqual(OnboardingFlow.personalPlan(OnboardingAnswers(age: .from35To44)).age, .from35To44)
    }

    func testThePlanKeepsThePriorityAndTheSelfDescription() {
        let plan = OnboardingFlow.personalPlan(OnboardingAnswers(goal: .finishTask, priority: .calm, identity: .creative))
        XCTAssertEqual(plan.priority, .calm)
        XCTAssertEqual(plan.identity, .creative)
        XCTAssertEqual(plan.firstItemKind, .task)
    }

    func testEveryTransitionMatchesTheReference() throws {
        let transitions = cases("transitions")
        XCTAssertGreaterThanOrEqual(transitions.count, 30)
        for testCase in transitions {
            let name = string(member(testCase, "name")) ?? "?"
            XCTAssertEqual(json(try run(testCase)), member(testCase, "expect"), name)
        }
    }

    func testTheMilestonesMatchTheReference() throws {
        for testCase in cases("milestones") {
            let name = string(member(testCase, "name")) ?? "?"
            let firstItem = try XCTUnwrap(string(member(testCase, "firstItem")).flatMap(FirstRunRecord.FirstItem.init(rawValue:)))
            let result = OnboardingFlow.milestones(try run(testCase), firstItem: firstItem).map { milestones -> JSONValue in
                .object([
                    "tl_onboarding": .string(milestones.onboarding.rawValue),
                    "tl_first_item": .string(milestones.firstItem.rawValue),
                    "tl_try_now": .string(milestones.tryNow.rawValue),
                ])
            }
            XCTAssertEqual(result ?? .null, member(testCase, "expect"), name)
        }
    }

    func testTheProjectionMatchesTheReference() {
        for testCase in cases("projection") {
            let estimate = number(member(testCase, "estimate"))
            let result = OnboardingFlow.projectReclaimedTime(estimate).map { projection -> JSONValue in
                .object(["dailyMinutes": .number(Double(projection.dailyMinutes)), "weeklyMinutes": .number(Double(projection.weeklyMinutes))])
            }
            XCTAssertEqual(result ?? .null, member(testCase, "expect"), "estimate \(String(describing: estimate))")
        }
        // Not representable in JSON, so here only.
        for estimate in [Double.nan, .infinity, -.infinity] {
            XCTAssertNil(OnboardingFlow.projectReclaimedTime(estimate))
        }
    }

    func testThePersonalPlanMatchesTheReference() throws {
        for testCase in cases("personalPlan") {
            let answers = try XCTUnwrap(member(testCase, "answers"))
            let plan = OnboardingFlow.personalPlan(OnboardingAnswers(
                distractions: list(member(answers, "distractions")).compactMap { string($0).flatMap(OnboardingDistraction.init(rawValue:)) },
                estimatedDailyMinutes: number(member(answers, "estimatedDailyMinutes")),
                goal: string(member(answers, "goal")).flatMap(OnboardingGoal.init(rawValue:))
            ))
            let expect = try XCTUnwrap(member(testCase, "expect"))
            XCTAssertEqual(plan.pickerHints.map(\.rawValue), list(member(expect, "pickerHints")).compactMap(string))
            XCTAssertEqual(plan.estimatedDailyMinutes, number(member(expect, "estimatedDailyMinutes")))
            XCTAssertEqual(plan.goal?.rawValue, string(member(expect, "goal")))
            XCTAssertEqual(plan.firstItemKind, string(member(expect, "firstItemWhen")) == "daily" ? .daily : .task)
            let projection = member(expect, "projection") ?? .null
            XCTAssertEqual(plan.projection.map { Double($0.dailyMinutes) }, number(member(projection, "dailyMinutes")))
            XCTAssertEqual(plan.projection.map { Double($0.weeklyMinutes) }, number(member(projection, "weeklyMinutes")))
        }
    }

    func testTheTryNowPresetAndTheFirstRunEntryMatchTheReference() throws {
        for testCase in cases("initialTryNow") {
            let state = try XCTUnwrap(string(member(testCase, "state")).flatMap(TryNowEligibility.init(rawValue:)))
            XCTAssertEqual(OnboardingFlow.initialTryNowOutcome(state).rawValue, string(member(testCase, "expect")))
        }
        let entries = cases("firstRunEntry")
        XCTAssertEqual(entries.count, 10)
        for testCase in entries {
            guard case .bool(let onboarded)? = member(testCase, "onboarded") else { return XCTFail("onboarded") }
            let backup = try XCTUnwrap(string(member(testCase, "backup")).flatMap(BackupCheck.init(rawValue:)))
            XCTAssertEqual(OnboardingFlow.firstRunEntry(onboarded: onboarded, backup: backup).rawValue, string(member(testCase, "expect")), "\(onboarded) \(backup)")
        }
    }

    /// The data-loss guard of P2-04a2, spelled out: a backup check still running never shows onboarding.
    func testABackupCheckInProgressNeverPresentsOnboarding() {
        XCTAssertEqual(OnboardingFlow.firstRunEntry(onboarded: false, backup: .pending), .wait)
        XCTAssertEqual(OnboardingFlow.firstRunEntry(onboarded: false, backup: .restored), .home)
    }
}

/// The first item's plan and the Try Now eligibility (`planFirstItem` and
/// `tryNowState` in src/lib/firstSession.ts, ported natively in P3-08), held
/// to the cases the web layer's Vitest suite held (firstSession.test.ts).
final class FirstSessionTests: XCTestCase {
    private func tryNow(authorization: String = "approved", selectionCount: Int = 3, enabled: Bool = true, focusActive: Bool = false, lockingNow: Bool = false) -> TryNowEligibility {
        OnboardingFlow.tryNowState(authorization: authorization, selectionCount: selectionCount, enabled: enabled, focusActive: focusActive, lockingNow: lockingNow)
    }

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

    func testOffersTheLockWhenBlockingIsSetUpAndNothingIsLocked() {
        XCTAssertEqual(tryNow(), .offer)
    }

    func testNeverWithoutApprovedAccessAppsOrTheDevice() {
        XCTAssertEqual(tryNow(authorization: "notDetermined"), .none)
        XCTAssertEqual(tryNow(authorization: "denied"), .none)
        XCTAssertEqual(tryNow(authorization: "unavailable"), .none)
        XCTAssertEqual(tryNow(selectionCount: 0), .none)
        // Even a running session doesn't count without access.
        XCTAssertEqual(tryNow(authorization: "notDetermined", focusActive: true), .none)
    }

    func testSaysTheAppsAreLockedWhenTheFirstItemAlreadyLocksThem() {
        XCTAssertEqual(tryNow(lockingNow: true), .locked)
        // The switch off: the item doesn't lock, so the lock is offered.
        XCTAssertEqual(tryNow(enabled: false, lockingNow: true), .offer)
    }

    func testShowsARunningLockFirst() {
        XCTAssertEqual(tryNow(focusActive: true, lockingNow: true), .running)
    }
}
