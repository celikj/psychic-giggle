import Foundation
import XCTest
import TaskLockKit

/// `StatsRules` answers as src/lib/monthlyStats.ts, src/lib/statsView.ts and
/// the weekly stats of src/lib/storeLogic.ts do (roadmap P3-03). The cases come
/// from `src/lib/__fixtures__/stats.json`, generated from the TypeScript in
/// America/New_York; src/lib/stats.fixture.test.ts holds the TypeScript to it.
@MainActor
private final class StatsPaywallRecorder: ItemsPaywall {
    var itemTypes: [String] = []
    private var completion: (@MainActor (TasksModel.PaywallOutcome?) -> Void)?

    func presentLimitPaywall(source: TasksPaywallThrottle.Source, trigger: TasksPaywallThrottle.Trigger, throttled: Int, sessionViews: Int, withoutLockingLabel: String?, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void) {
        XCTFail("the stats sheet never asks for a limit paywall")
    }

    func presentStatsPaywall(itemType: String, throttled: Int, sessionViews: Int, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void) {
        itemTypes.append(itemType)
        self.completion = completion
    }

    func finish(_ outcome: TasksModel.PaywallOutcome?) {
        completion?(outcome)
        completion = nil
    }
}

final class StatsRulesTests: XCTestCase {
    /// A month day as the fixture spells it: `[date, completed, frozen, rate]`.
    struct DayJSON: Decodable {
        let stat: StatsRules.DayStat

        init(from decoder: Decoder) throws {
            var c = try decoder.unkeyedContainer()
            stat = StatsRules.DayStat(date: try c.decode(String.self), completed: try c.decode(Bool.self), frozen: try c.decode(Bool.self), rate: try c.decode(Double.self))
        }
    }

    struct MonthJSON: Decodable {
        let month: String
        let days: [DayJSON]
        let completionRate: Double
        let bestStreak: Int
        let bestWeekday: Int
        let totalCompleted: Int
        let totalDue: Int
    }

    struct HeatmapJSON: Decodable {
        let leading: Int
        let states: [String]
    }

    /// The item a case is about, decoded by the stored models themselves.
    enum ItemJSON {
        case daily(Daily)
        case habit(Habit)
    }

    struct MonthCase: Decodable {
        let name: String
        let item: ItemJSON
        let month: String
        let expect: MonthJSON
        let percent: String
        let heatmap: HeatmapJSON

        enum CodingKeys: String, CodingKey { case name, kind, item, month, expect, percent, heatmap }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            name = try c.decode(String.self, forKey: .name)
            item = try c.decode(String.self, forKey: .kind) == "habit"
                ? .habit(try c.decode(Habit.self, forKey: .item))
                : .daily(try c.decode(Daily.self, forKey: .item))
            month = try c.decode(String.self, forKey: .month)
            expect = try c.decode(MonthJSON.self, forKey: .expect)
            percent = try c.decode(String.self, forKey: .percent)
            heatmap = try c.decode(HeatmapJSON.self, forKey: .heatmap)
        }
    }

    /// `[done, due, en-US text]`.
    struct PercentJSON: Decodable {
        let done: Int
        let due: Int
        let text: String

        init(from decoder: Decoder) throws {
            var c = try decoder.unkeyedContainer()
            done = try c.decode(Int.self)
            due = try c.decode(Int.self)
            text = try c.decode(String.self)
        }
    }

    struct NavigationJSON: Decodable, Equatable {
        let month: String
        let showUpsell: Bool
    }

    struct ActionJSON: Decodable {
        let type: String
        let isPremium: Bool?
        let today: String?

        var action: StatsRules.NavigationAction {
            switch type {
            case "previous": return .previous(isPremium: isPremium ?? false)
            case "next": return .next(today: today ?? "")
            default: return .dismissUpsell
            }
        }
    }

    struct NavigationCase: Decodable {
        let name: String
        let today: String
        let opening: NavigationJSON
        let actions: [ActionJSON]
        let steps: [NavigationJSON]
    }

    struct StripCellJSON: Decodable {
        let isSelected: Bool
        let isToday: Bool
        let isFuture: Bool
        let dot: String
    }

    struct StripJSON: Decodable {
        struct Case: Decodable {
            let date: String
            let selected: String
            let expect: StripCellJSON
        }
        let today: String
        let completed: [String]
        let withTasks: [String]
        let cases: [Case]
    }

    struct WeekDayJSON: Decodable {
        let date: String
        let tasks: Int
        let dailies: Int
        let habits: Int
        let total: Int
    }

    struct WeeklyJSON: Decodable {
        let days: [WeekDayJSON]
        let totalCompletions: Int
        let bestStreak: Int
        let activeDays: Int
    }

    struct WeeklyCase: Decodable {
        let name: String
        let today: String
        let tasks: [ToDo]?
        let dailies: [Daily]?
        let habits: [Habit]?
        let expect: WeeklyJSON
        let last7: [String]
    }

    struct WeeklyFixture: Decodable {
        let tasks: [ToDo]
        let dailies: [Daily]
        let habits: [Habit]
        let cases: [WeeklyCase]
    }

    struct BarJSON: Decodable {
        let total: Int
        let max: Int
        let expect: Double?
    }

    struct Fixture: Decodable {
        let months: [MonthCase]
        let percents: [PercentJSON]
        let navigation: [NavigationCase]
        let strip: StripJSON
        let weekly: WeeklyFixture
        let bars: [BarJSON]
    }

    private lazy var fixture: Fixture = {
        try! JSONDecoder().decode(Fixture.self, from: try! SharedFixture.data(named: "stats.json"))
    }()

    /// The digits of an en-US percentage: "1,200%" is 1200.
    private func percentNumber(_ text: String) -> Int? {
        Int(text.filter(\.isNumber))
    }

    func testEveryItemMonthMatches() {
        XCTAssertGreaterThan(fixture.months.count, 60)
        for c in fixture.months {
            let stats: StatsRules.MonthStats
            switch c.item {
            case .daily(let daily): stats = StatsRules.itemMonth(daily, month: c.month)
            case .habit(let habit): stats = StatsRules.itemMonth(habit, month: c.month)
            }
            XCTAssertEqual(stats.month, c.expect.month, c.name)
            XCTAssertEqual(stats.days, c.expect.days.map(\.stat), c.name)
            XCTAssertEqual(stats.completionRate, c.expect.completionRate, accuracy: 1e-12, c.name)
            XCTAssertEqual(stats.bestStreak, c.expect.bestStreak, c.name)
            XCTAssertEqual(stats.bestWeekday, c.expect.bestWeekday, c.name)
            XCTAssertEqual(stats.totalCompleted, c.expect.totalCompleted, c.name)
            XCTAssertEqual(stats.totalDue, c.expect.totalDue, c.name)
            XCTAssertEqual(StatsRules.percent(completed: stats.totalCompleted, due: stats.totalDue), percentNumber(c.percent), c.name)
            let heatmap = StatsRules.heatmap(stats)
            XCTAssertEqual(heatmap.leading, c.heatmap.leading, c.name)
            XCTAssertEqual(heatmap.days.map(\.state.rawValue), c.heatmap.states, c.name)
        }
    }

    func testEveryMonthIsCountedOnTheCalendarInAnyZone() {
        let lengths = Dictionary(fixture.months.map { ($0.month, $0.expect.days.count) }, uniquingKeysWith: { a, _ in a })
        XCTAssertEqual(lengths["2026-03"], 31)
        XCTAssertEqual(lengths["2026-11"], 30)
        XCTAssertEqual(lengths["2028-02"], 29)
        XCTAssertEqual(lengths["2026-13"], 0)
        XCTAssertEqual(lengths["garbage"], 0)
        XCTAssertEqual(StatsRules.shiftMonth("2027-01", by: -1), "2026-12")
        XCTAssertEqual(StatsRules.shiftMonth("2026-12", by: 1), "2027-01")
        XCTAssertNil(StatsRules.shiftMonth("2026-13", by: 1))
    }

    func testThePercentageRoundsAsFormatPercent() {
        XCTAssertGreaterThan(fixture.percents.count, 500)
        for p in fixture.percents {
            XCTAssertEqual(StatsRules.percent(completed: p.done, due: p.due), percentNumber(p.text), "\(p.done)/\(p.due)")
        }
        // NumberFormatter rounds half to even by default and would say 12.
        XCTAssertEqual(StatsRules.percent(completed: 1, due: 8), 13)
        XCTAssertEqual(StatsRules.percent(completed: 3, due: 0), 0)
    }

    func testEveryMonthNavigationMatches() {
        for c in fixture.navigation {
            var state = StatsRules.Navigation.opening(today: c.today)
            XCTAssertEqual(NavigationJSON(month: state.month, showUpsell: state.showUpsell), c.opening, c.name)
            for (i, action) in c.actions.enumerated() {
                state = StatsRules.navigate(state, action.action)
                XCTAssertEqual(NavigationJSON(month: state.month, showUpsell: state.showUpsell), c.steps[i], "\(c.name) step \(i)")
            }
        }
    }

    func testEveryCalendarStripCellMatches() {
        let strip = fixture.strip
        for c in strip.cases {
            let cell = StatsRules.stripCell(date: c.date, selected: c.selected, today: strip.today, completed: Set(strip.completed), withTasks: Set(strip.withTasks))
            XCTAssertEqual(cell.isSelected, c.expect.isSelected, "\(c.date) \(c.selected)")
            XCTAssertEqual(cell.isToday, c.expect.isToday, "\(c.date) \(c.selected)")
            XCTAssertEqual(cell.isFuture, c.expect.isFuture, "\(c.date) \(c.selected)")
            XCTAssertEqual(cell.dot.rawValue, c.expect.dot, "\(c.date) \(c.selected)")
        }
    }

    func testEveryWeeklyCardAndBarMatches() throws {
        for c in fixture.weekly.cases {
            let weekly = StatsRules.weekly(tasks: c.tasks ?? fixture.weekly.tasks, dailies: c.dailies ?? fixture.weekly.dailies, habits: c.habits ?? fixture.weekly.habits, today: c.today)
            XCTAssertEqual(weekly.days.map(\.date), c.expect.days.map(\.date), c.name)
            XCTAssertEqual(weekly.days.map(\.tasks), c.expect.days.map(\.tasks), c.name)
            XCTAssertEqual(weekly.days.map(\.dailies), c.expect.days.map(\.dailies), c.name)
            XCTAssertEqual(weekly.days.map(\.habits), c.expect.days.map(\.habits), c.name)
            XCTAssertEqual(weekly.days.map(\.total), c.expect.days.map(\.total), c.name)
            XCTAssertEqual(weekly.totalCompletions, c.expect.totalCompletions, c.name)
            XCTAssertEqual(weekly.bestStreak, c.expect.bestStreak, c.name)
            XCTAssertEqual(weekly.activeDays, c.expect.activeDays, c.name)
            XCTAssertEqual(StatsRules.last7Days(today: c.today), c.last7, c.name)
        }
        for b in fixture.bars {
            let height = StatsRules.barHeightPercent(total: b.total, max: b.max)
            if let expected = b.expect {
                XCTAssertEqual(try XCTUnwrap(height), expected, accuracy: 1e-9, "\(b.total)/\(b.max)")
            } else {
                XCTAssertNil(height, "\(b.total)/\(b.max)")
            }
        }
    }

    @MainActor
    func testTheItemStatsModelFollowsTheRulesAndAsksForThePaywallWithItsKind() {
        let paywall = StatsPaywallRecorder()
        var premium = false
        let walk = Daily(id: "w", title: "Walk", emoji: "", targetDays: [0, 1, 2, 3, 4, 5, 6], isLocking: false, completedDates: ["2026-12-01"])
        let model = ItemStatsModel(daily: walk, today: "2026-12-07", isPremium: false, paywall: paywall, premiumNow: { premium })
        XCTAssertEqual(model.icon, "🎯")
        XCTAssertEqual(model.month, "2026-12")
        XCTAssertFalse(model.canGoNext)
        XCTAssertEqual(model.stats.totalCompleted, 1)

        // Free: previous stays on the month and shows the note; See Premium asks with the item's kind.
        model.previous()
        XCTAssertEqual(model.month, "2026-12")
        XCTAssertTrue(model.showsUpsell)
        model.seePremium()
        XCTAssertEqual(paywall.itemTypes, ["daily"])

        // Bought: Premium is read again when the paywall closes; the note is gone and past months open.
        premium = true
        paywall.finish(.converted)
        XCTAssertTrue(model.isPremium)
        XCTAssertFalse(model.showsUpsell)
        model.previous()
        XCTAssertEqual(model.month, "2026-11")
        XCTAssertTrue(model.canGoNext)
        model.next()
        model.next()
        XCTAssertEqual(model.month, "2026-12")

        // A sheet left open over midnight into a new month can reach it.
        model.today = "2027-01-01"
        XCTAssertTrue(model.canGoNext)
        model.next()
        XCTAssertEqual(model.month, "2027-01")

        let daily = Daily(id: "d", title: "Read", emoji: "📖", targetDays: [1], isLocking: false)
        XCTAssertEqual(ItemStatsModel(daily: daily, today: "2026-12-07", isPremium: false).icon, "📖")
    }
}

/// `TaskRules` answers as src/lib/taskActions.ts, src/lib/storeLogic.ts and
/// src/lib/monetization.ts do (roadmap P3-01b1). The cases come from
/// `src/lib/__fixtures__/task-actions.json`, generated from the TypeScript.
final class StatsInsightTests: XCTestCase {
    private func task(_ date: String, done: Bool = true) -> ToDo {
        ToDo(id: UUID().uuidString, title: "t", completed: done, date: date, priority: .medium, isLocking: false)
    }

    func testNothingThisWeekIsAFreshStart() {
        XCTAssertEqual(StatsRules.insight(tasks: [task("2026-12-01")], dailies: [], habits: [], today: "2026-12-14"), .freshStart)
        XCTAssertEqual(StatsRules.insight(tasks: [task("2026-12-14", done: false)], dailies: [], habits: [], today: "2026-12-14"), .freshStart)
    }

    func testThisWeekIsComparedWithTheSevenDaysBefore() {
        // The last seven days are 12-08...12-14; the seven before are 12-01...12-07.
        let up = [task("2026-12-14"), task("2026-12-08"), task("2026-12-07")]
        XCTAssertEqual(StatsRules.insight(tasks: up, dailies: [], habits: [], today: "2026-12-14"), .moreThanLastWeek(thisWeek: 2, lastWeek: 1))
        let down = [task("2026-12-14"), task("2026-12-07"), task("2026-12-01")]
        XCTAssertEqual(StatsRules.insight(tasks: down, dailies: [], habits: [], today: "2026-12-14"), .fewerThanLastWeek(thisWeek: 1, lastWeek: 2))
    }

    func testWithNothingToCompareTheBestDayIsNamedTheLatestOfATie() {
        // 2026-12-10 is a Thursday (4), 2026-12-12 a Saturday (6).
        let tasks = [task("2026-12-10"), task("2026-12-10"), task("2026-12-12"), task("2026-12-12"), task("2026-12-13")]
        XCTAssertEqual(StatsRules.insight(tasks: tasks, dailies: [], habits: [], today: "2026-12-14"), .bestDay(weekday: 6, total: 2))
        XCTAssertNil(StatsRules.insight(tasks: tasks, dailies: [], habits: [], today: "not a day"))
    }
}

final class TaskRulesTests: XCTestCase {
    enum Prop: Decodable, Equatable {
        case string(String)
        case bool(Bool)

        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let b = try? c.decode(Bool.self) { self = .bool(b) } else { self = .string(try c.decode(String.self)) }
        }

        var telemetry: TelemetryProp {
            switch self {
            case .string(let s): return .string(s)
            case .bool(let b): return .bool(b)
            }
        }
    }

    struct EventJSON: Decodable {
        let name: String
        let props: [String: Prop]
    }

    struct FirstLockingJSON: Decodable {
        let source: String
        let user_set: Bool
    }

    struct ExpectJSON: Decodable {
        let tasks: [ToDo]
        let events: [EventJSON]
        let firstLocking: FirstLockingJSON?
        let deleted: ToDo?
    }

    struct ActionCase: Decodable {
        let name: String
        /// Decoded by `TaskRules.Action` itself: the fixture's `action` members are the web layer's `TaskAction` values, so this is the `Tasks` plugin's own path.
        let action: TaskRules.Action
        /// The list the case starts from; nil for the fixture's shared list.
        let tasks: [ToDo]?
        let expect: ExpectJSON
    }

    private struct LockJSON: Decodable, Equatable {
        let dueDailyIds: [String]
        let gatingDailyIds: [String]
        let nextGateId: String?
        let lockingTaskIdsToday: [String]
        let lockingLeft: Int
        let allLockingDone: Bool
        let hasLockingToday: Bool
    }

    private struct StrictJSON: Decodable {
        let strictEnabled: Bool
        let emergencyUsedToday: Bool
        let expect: StrictExpect
    }

    private struct StrictExpect: Decodable {
        let isActive: Bool
        let canToggleBlocker: Bool
        let canDeleteLockingItem: Bool
        let canRemoveLocking: Bool
        let canUseEmergencyPass: Bool
    }

    private struct LockCase: Decodable {
        let name: String
        let tasks: [ToDo]
        let dailies: [Daily]
        let today: String
        let weekday: Int
        let nowMinutes: Int
        let expect: LockJSON
        let strict: [StrictJSON]
    }

    private struct LimitCase: Decodable {
        let isPremium: Bool
        let date: String
        let canAdd: Bool
        let canMake: [String: Bool]
    }

    private struct Helpers: Decodable {
        let overdue: [String]
        let orderForList: [String]
        let completedDates: [String]
        let limits: [LimitCase]
    }

    private struct RefusalCase: Decodable {
        let id: String
        let task: ToDo
        let strictActive: Bool
        let refuse: Bool
    }

    private struct Fixture: Decodable {
        let freeLockingTasksPerDay: Int
        let tasks: [ToDo]
        let actions: [ActionCase]
        let locks: [LockCase]
        let helpers: Helpers
        let refusals: [RefusalCase]
    }

    private var fixture: Fixture!

    override func setUpWithError() throws {
        fixture = try JSONDecoder().decode(Fixture.self, from: try SharedFixture.data(named: "task-actions.json"))
    }

    func testTheLimitMatches() {
        XCTAssertEqual(TaskRules.freeLockingTasksPerDay, fixture.freeLockingTasksPerDay)
    }

    func testEveryActionMatchesTheReference() throws {
        XCTAssertGreaterThan(fixture.actions.count, 30)
        for c in fixture.actions {
            let result = TaskRules.apply(c.tasks ?? fixture.tasks, c.action)
            XCTAssertEqual(result.tasks, c.expect.tasks, "\(c.name): tasks")
            XCTAssertEqual(result.events.map(\.event.name), c.expect.events.map(\.name), "\(c.name): events")
            for (got, want) in zip(result.events, c.expect.events) {
                XCTAssertEqual(got.props, want.props.mapValues(\.telemetry), "\(c.name): props of \(want.name)")
            }
            XCTAssertEqual(result.firstLocking.map { [$0.source, String($0.userSet)] }, c.expect.firstLocking.map { [$0.source, String($0.user_set)] }, "\(c.name): firstLocking")
            XCTAssertEqual(result.deleted, c.expect.deleted, "\(c.name): deleted")
        }
    }

    func testEveryLockStateAndStrictStateMatches() {
        XCTAssertGreaterThan(fixture.locks.count, 10)
        for c in fixture.locks {
            let lock = TaskRules.lockState(tasks: c.tasks, dailies: c.dailies, today: c.today, weekday: c.weekday, nowMinutes: c.nowMinutes)
            let got = LockJSON(
                dueDailyIds: lock.dueDailyIds, gatingDailyIds: lock.gatingDailyIds, nextGateId: lock.nextGateId,
                lockingTaskIdsToday: lock.lockingTaskIdsToday, lockingLeft: lock.lockingLeft,
                allLockingDone: lock.allLockingDone, hasLockingToday: lock.hasLockingToday
            )
            XCTAssertEqual(got, c.expect, c.name)
            for s in c.strict {
                let strict = TaskRules.strictState(strictEnabled: s.strictEnabled, lock: lock, emergencyUsedToday: s.emergencyUsedToday)
                let label = "\(c.name), strict \(s.strictEnabled), pass used \(s.emergencyUsedToday)"
                XCTAssertEqual(strict.isActive, s.expect.isActive, label)
                XCTAssertEqual(strict.canToggleBlocker, s.expect.canToggleBlocker, label)
                XCTAssertEqual(strict.canDeleteLockingItem, s.expect.canDeleteLockingItem, label)
                XCTAssertEqual(strict.canRemoveLocking, s.expect.canRemoveLocking, label)
                XCTAssertEqual(strict.canUseEmergencyPass, s.expect.canUseEmergencyPass, label)
            }
        }
    }

    /// The web layer would throw on a routine without `completedDates`; the port reads it as never done.
    func testARoutineWithoutCompletedDatesStillGates() {
        let routine = Daily(id: "r", title: "Routine", emoji: "x", targetDays: [0], isLocking: true)
        let lock = TaskRules.lockState(tasks: [], dailies: [routine], today: "2026-12-06", weekday: 0, nowMinutes: 600)
        XCTAssertEqual(lock.gatingDailyIds, ["r"])
        XCTAssertEqual(lock.lockingLeft, 1)
    }

    func testTheListHelpersAndLimitsMatch() {
        let tasks = fixture.tasks
        XCTAssertEqual(TaskRules.overdue(tasks, today: "2026-12-06").map(\.id), fixture.helpers.overdue)
        XCTAssertEqual(TaskRules.orderForList(tasks.filter { $0.date == "2026-12-06" }).map(\.id), fixture.helpers.orderForList)
        let extra = ToDo(id: "h", title: "Task h", completed: true, date: "2026-12-02", priority: .high, isLocking: false)
        XCTAssertEqual(TaskRules.completedDates(tasks + [extra]).sorted(), fixture.helpers.completedDates)
        for limit in fixture.helpers.limits {
            XCTAssertEqual(TaskRules.canAddLockingTask(tasks, date: limit.date, isPremium: limit.isPremium), limit.canAdd, "\(limit.date) premium \(limit.isPremium)")
            for (id, expected) in limit.canMake {
                XCTAssertEqual(TaskRules.canMakeTaskLocking(tasks, taskId: id, date: limit.date, isPremium: limit.isPremium), expected, "\(id) \(limit.date) premium \(limit.isPremium)")
            }
        }
    }

    func testEveryStrictModeRefusalMatches() {
        XCTAssertGreaterThan(fixture.refusals.count, 5)
        for c in fixture.refusals {
            XCTAssertEqual(TaskRules.strictModeRefuses(c.task, strictActive: c.strictActive), c.refuse, "\(c.id), strict \(c.strictActive)")
        }
    }
}

/// `ItemRules` and `WidgetCompletionRules` answer as src/lib/itemActions.ts,
/// src/lib/storeLogic.ts, src/lib/streakInsurance.ts, src/lib/widgetCompletion.ts
/// and src/lib/starterPlan.ts do (roadmap P3-02). The cases come from
/// `src/lib/__fixtures__/item-rules.json`, a frozen snapshot of what the web
/// build answered, which the XCTest suite alone reads. In this file rather
/// than one of its own: a new test file needs the project file, which P3-02's
/// phase B leaves alone.
final class ItemRulesTests: XCTestCase {
    typealias Prop = TaskRulesTests.Prop

    struct ItemEventJSON: Decodable {
        let name: String
        let props: [String: Prop]?
    }

    struct FirstLockingJSON: Decodable {
        let type: String
        let source: String
        let user_set: Bool
    }

    struct DailyExpect: Decodable {
        let items: [Daily]
        let events: [ItemEventJSON]
        let firstLocking: FirstLockingJSON?
        let deleted: Daily?
    }

    struct HabitExpect: Decodable {
        let items: [Habit]
        let events: [ItemEventJSON]
        let deleted: Habit?
    }

    struct DailyCase: Decodable {
        let name: String
        /// Decoded by `ItemRules.DailyAction` itself, the `Items` bridge's own path.
        let action: ItemRules.DailyAction
        let expect: DailyExpect
    }

    struct HabitCase: Decodable {
        let name: String
        let action: ItemRules.HabitAction
        let expect: HabitExpect
    }

    private struct StreakCase: Decodable {
        let kind: String
        let item: JSONValue
        let today: String
        let expect: Int
    }

    private struct PlannedJSON: Decodable, Equatable {
        let type: String
        let id: String
        let date: String
    }

    private struct FreezeCase: Decodable {
        let today: String
        let inventory: Int
        let expect: [PlannedJSON]
    }

    private struct Freezes: Decodable {
        let habits: [Habit]
        let dailies: [Daily]
        let cases: [FreezeCase]
    }

    private struct InventoryCase: Decodable {
        let isPremium: Bool
        let used: Int
        let remaining: Int
    }

    private struct PassJSON: Decodable, Equatable {
        let date: String
        let expiresAt: Double
    }

    private struct PassInput: Decodable {
        let pass: PassJSON?
        let today: String
        let now: Double
        let minutes: Int
        let strictEnabled: Bool
    }

    private struct PassExpect: Decodable {
        let pass: PassJSON?
        let events: [ItemEventJSON]
    }

    private struct PassCase: Decodable {
        let input: PassInput
        let expect: PassExpect
    }

    private struct WidgetPlanJSON: Decodable {
        let action: String
        let itemId: String?
        let reason: String?
        let itemType: String?
    }

    private struct WidgetCase: Decodable {
        let itemId: String
        let at: Double
        let now: Double
        let expect: WidgetPlanJSON
        let props: [String: String]
    }

    private struct TapJSON: Decodable {
        let itemId: String
        let at: Double
    }

    private struct Newest: Decodable {
        let input: [TapJSON]
        let expect: [TapJSON]
    }

    private struct Widget: Decodable {
        let timeZone: String
        let tasks: [ToDo]
        let dailies: [Daily]
        let today: String
        let cases: [WidgetCase]
        let newest: Newest
    }

    private struct QuestionJSON: Decodable {
        let emoji: String
        let title: String
        let targetDays: [Int]
        let time: String
        let isLocking: Bool
    }

    private struct StarterDailyJSON: Decodable {
        let index: Int
        let title: String
        let emoji: String
        let targetDays: [Int]
        let time: String
        let isLocking: Bool
        let lockingCapped: Bool
    }

    private struct StarterCase: Decodable {
        let isPremium: Bool
        let existing: [Daily]
        let selected: [Int]
        let times: [String?]
        let expect: [StarterDailyJSON]
    }

    private struct Starter: Decodable {
        let questions: [QuestionJSON]
        let freeLockingDailies: Int
        let cases: [StarterCase]
    }

    private struct Fixture: Decodable {
        let dailies: [Daily]
        let habits: [Habit]
        let dailyActions: [DailyCase]
        let habitActions: [HabitCase]
        let streaks: [StreakCase]
        let freezes: Freezes
        let inventories: [InventoryCase]
        let passes: [PassCase]
        let widget: Widget
        let starter: Starter
    }

    private var fixture: Fixture!

    override func setUpWithError() throws {
        fixture = try JSONDecoder().decode(Fixture.self, from: try SharedFixture.data(named: "item-rules.json"))
    }

    private func assertEvents(_ got: [ItemRules.Event], _ want: [ItemEventJSON], _ label: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(got.map(\.event.name), want.map(\.name), "\(label): events", file: file, line: line)
        for (g, w) in zip(got, want) {
            XCTAssertEqual(g.props, (w.props ?? [:]).mapValues(\.telemetry), "\(label): props of \(w.name)", file: file, line: line)
        }
    }

    func testEveryDailyActionMatchesTheReference() {
        XCTAssertGreaterThan(fixture.dailyActions.count, 12)
        for c in fixture.dailyActions {
            let result = ItemRules.apply(fixture.dailies, c.action)
            XCTAssertEqual(result.items, c.expect.items, "\(c.name): items")
            assertEvents(result.events, c.expect.events, c.name)
            XCTAssertEqual(result.firstLocking.map { [$0.source, String($0.userSet)] }, c.expect.firstLocking.map { [$0.source, String($0.user_set)] }, "\(c.name): firstLocking")
            if let first = c.expect.firstLocking { XCTAssertEqual(first.type, "daily", c.name) }
            XCTAssertEqual(result.deleted, c.expect.deleted, "\(c.name): deleted")
        }
    }

    func testEveryHabitActionMatchesTheReference() {
        XCTAssertGreaterThan(fixture.habitActions.count, 6)
        for c in fixture.habitActions {
            let result = ItemRules.apply(fixture.habits, c.action)
            XCTAssertEqual(result.items, c.expect.items, "\(c.name): items")
            assertEvents(result.events, c.expect.events, c.name)
            XCTAssertNil(result.firstLocking, c.name)
            XCTAssertEqual(result.deleted, c.expect.deleted, "\(c.name): deleted")
        }
    }

    func testEveryStreakMatches() throws {
        XCTAssertGreaterThan(fixture.streaks.count, 20)
        for c in fixture.streaks {
            let data = Data(try StoredJSON.encode(c.item).utf8)
            let got: Int
            if c.kind == "daily" {
                got = ItemRules.dailyStreak(try JSONDecoder().decode(Daily.self, from: data), today: c.today)
            } else {
                got = ItemRules.habitStreak(try JSONDecoder().decode(Habit.self, from: data), today: c.today)
            }
            XCTAssertEqual(got, c.expect, "\(c.kind) streak on \(c.today)")
        }
    }

    func testEveryFreezePlanAndInventoryMatches() {
        XCTAssertGreaterThan(fixture.freezes.cases.count, 5)
        for c in fixture.freezes.cases {
            let plan = ItemRules.planAutoFreezes(habits: fixture.freezes.habits, dailies: fixture.freezes.dailies, today: c.today, inventory: c.inventory)
            let got = plan.map { PlannedJSON(type: $0.isHabit ? "habit" : "daily", id: $0.id, date: $0.date) }
            XCTAssertEqual(got, c.expect, "\(c.today), inventory \(c.inventory)")
        }
        for c in fixture.inventories {
            XCTAssertEqual(ItemRules.freezesRemaining(isPremium: c.isPremium, usedThisMonth: c.used), c.remaining, "premium \(c.isPremium), used \(c.used)")
        }
    }

    func testEveryEmergencyPassMatches() {
        XCTAssertEqual(fixture.passes.count, 3)
        for c in fixture.passes {
            let i = c.input
            let result = ItemRules.startEmergencyPass(i.pass.map { ItemRules.EmergencyPass(date: $0.date, expiresAt: $0.expiresAt) }, today: i.today, now: i.now, minutes: i.minutes, strictEnabled: i.strictEnabled)
            XCTAssertEqual(result.pass.map { PassJSON(date: $0.date, expiresAt: $0.expiresAt) }, c.expect.pass, "\(i.today) at \(i.now)")
            assertEvents(result.events, c.expect.events, "\(i.today) at \(i.now)")
        }
    }

    func testEveryWidgetTapMatches() throws {
        let w = fixture.widget
        let zone = try XCTUnwrap(TimeZone(identifier: w.timeZone))
        XCTAssertGreaterThan(w.cases.count, 10)
        for c in w.cases {
            let plan = WidgetCompletionRules.plan(WidgetCompletionRules.Tap(itemId: c.itemId, at: c.at), tasks: w.tasks, dailies: w.dailies, today: w.today, now: c.now, timeZone: zone)
            let label = "\(c.itemId) at \(c.at)"
            switch (c.expect.action, plan) {
            case ("complete_task", .completeTask(let id)), ("complete_daily", .completeDaily(let id)), ("scan_daily", .scanDaily(let id)):
                XCTAssertEqual(id, c.expect.itemId, label)
            case ("ignore", .ignore(let reason, let itemType)):
                XCTAssertEqual(reason, c.expect.reason, label)
                XCTAssertEqual(itemType, c.expect.itemType, label)
            default:
                XCTFail("\(label): expected \(c.expect.action), got \(plan)")
            }
            XCTAssertEqual(WidgetCompletionRules.eventProps(plan), c.props.mapValues { .string($0) }, label)
        }
        let newest = WidgetCompletionRules.newestPerItem(w.newest.input.map { WidgetCompletionRules.Tap(itemId: $0.itemId, at: $0.at) })
        XCTAssertEqual(newest, w.newest.expect.map { WidgetCompletionRules.Tap(itemId: $0.itemId, at: $0.at) })
    }

    func testEveryStarterPlanMatches() {
        let s = fixture.starter
        XCTAssertEqual(ItemRules.freeLockingDailies, s.freeLockingDailies)
        let questions = s.questions.map { ItemRules.StarterQuestion(title: $0.title, emoji: $0.emoji, targetDays: $0.targetDays, time: $0.time, isLocking: $0.isLocking) }
        XCTAssertGreaterThan(s.cases.count, 10)
        for c in s.cases {
            let plan = ItemRules.planStarterDailies(questions, selected: Set(c.selected), times: c.times, existing: c.existing, isPremium: c.isPremium)
            let label = "premium \(c.isPremium), existing \(c.existing.map(\.id)), selected \(c.selected)"
            XCTAssertEqual(plan.map(\.index), c.expect.map(\.index), label)
            for (got, want) in zip(plan, c.expect) {
                XCTAssertEqual(got.title, want.title, label)
                XCTAssertEqual(got.emoji, want.emoji, label)
                XCTAssertEqual(got.targetDays, want.targetDays, label)
                XCTAssertEqual(got.time, want.time, label)
                XCTAssertEqual(got.isLocking, want.isLocking, label)
                XCTAssertEqual(got.lockingCapped, want.lockingCapped, label)
            }
        }
    }

    /// The bridge refuses what is not one of the web layer's item actions, so nothing is stored for it.
    func testRefusesWhatIsNotAnItemAction() {
        func daily(_ members: [String: JSONValue]) throws -> ItemRules.DailyAction {
            try JSONDecoder().decode(ItemRules.DailyAction.self, from: Data(StoredJSON.encode(members).utf8))
        }
        func habit(_ members: [String: JSONValue]) throws -> ItemRules.HabitAction {
            try JSONDecoder().decode(ItemRules.HabitAction.self, from: Data(StoredJSON.encode(members).utf8))
        }
        let fields: JSONValue = .object(["title": .string("Read"), "emoji": .string("x"), "targetDays": .array([.number(1)]), "isLocking": .bool(false)])
        XCTAssertNoThrow(try daily(["type": .string("add"), "id": .string("n"), "daily": fields, "source": .string("form"), "userSet": .bool(true)]))
        XCTAssertNoThrow(try daily(["type": .string("toggle"), "id": .string("a"), "today": .string("2026-12-07"), "from": .string("a newer web layer")]))
        XCTAssertThrowsError(try daily([:]))
        XCTAssertThrowsError(try daily(["type": .string("rename"), "id": .string("a")]))
        XCTAssertThrowsError(try daily(["type": .string("toggle"), "id": .string("a")]), "no today")
        XCTAssertThrowsError(try daily(["type": .string("add"), "id": .string("n"), "daily": fields, "source": .string("form")]), "no userSet")
        XCTAssertThrowsError(try daily(["type": .string("undo_delete"), "daily": .object(["id": .string("u")])]))
        XCTAssertThrowsError(try habit(["type": .string("toggle"), "id": .string("a")]), "no date")
        XCTAssertThrowsError(try habit(["type": .string("add"), "id": .string("n"), "habit": fields]), "no color")
    }

    /// An edit that leaves `time` and `barcode` out clears them, as the web spread of `undefined` does; one that leaves `frozenDates` out keeps the stored days.
    func testAnEditClearsWhatTheFormLeftOutButKeepsTheFrozenDays() throws {
        let stored = Daily(id: "a", title: "Read", emoji: "x", targetDays: [1], time: "08:00", isLocking: true, barcode: "42", completedDates: [], frozenDates: ["2026-12-01"])
        let action = try JSONDecoder().decode(ItemRules.DailyAction.self, from: Data(#"{"type":"edit","id":"a","daily":{"title":"Run","emoji":"y","targetDays":[2],"isLocking":true}}"#.utf8))
        let edited = try XCTUnwrap(ItemRules.apply([stored], action).items.first)
        XCTAssertNil(edited.time)
        XCTAssertNil(edited.barcode)
        XCTAssertEqual(edited.frozenDates, ["2026-12-01"])
        XCTAssertEqual(edited.title, "Run")
    }
}

// MARK: - The Blocker rules (P3-04b)

/// `ShieldSync` answers as src/lib/shieldSync.ts does (roadmap P3-04b; docs/research/native-blocker-plan.md, section 4). The cases come from `src/lib/__fixtures__/blocker-rules.json`, generated from the TypeScript; src/lib/blockerRules.fixture.test.ts holds the TypeScript to it.
final class ShieldSyncTests: XCTestCase {
    struct TargetsJSON: Decodable, Equatable {
        let tasks: Bool
        let schedule: Bool
        let focus: Bool

        var targets: ShieldSync.Targets { ShieldSync.Targets(tasks: tasks, schedule: schedule, focus: focus) }
    }

    struct InputsJSON: Decodable {
        let enabled: Bool
        let tasksPending: Bool
        let scheduleActive: Bool
        let focusActive: Bool
        let emergencyActive: Bool

        var inputs: ShieldSync.Inputs { ShieldSync.Inputs(enabled: enabled, tasksPending: tasksPending, scheduleActive: scheduleActive, focusActive: focusActive, emergencyActive: emergencyActive) }
    }

    struct StatusJSON: Decodable {
        let authorization: String
        let selectionCount: Int
        let tasksBlocking: Bool
        let scheduleBlocking: Bool
        let focusBlocking: Bool

        var status: ShieldSync.Status {
            ShieldSync.Status(
                authorization: ScreenTimeAuthorization(rawValue: authorization) ?? .unavailable, selectionCount: selectionCount,
                tasksBlocking: tasksBlocking, scheduleBlocking: scheduleBlocking, focusBlocking: focusBlocking
            )
        }
    }

    struct DesiredCase: Decodable {
        let inputs: InputsJSON
        let expect: TargetsJSON
    }

    struct PlanCase: Decodable {
        let name: String
        let want: TargetsJSON
        let status: StatusJSON
        let plan: TargetsJSON?
        let appliesMainShield: Bool?
        let firstShield: String?
    }

    struct GateInputJSON: Decodable {
        let storeReady: Bool
        let enabledReady: Bool
        let enabled: Bool
        let authorization: String
    }

    struct GateCase: Decodable {
        let input: GateInputJSON
        let expect: Bool
    }

    private struct ShieldsJSON: Decodable {
        let desired: [DesiredCase]
        let plans: [PlanCase]
    }

    private struct Fixture: Decodable {
        let shields: ShieldsJSON
        let scheduleGate: [GateCase]
    }

    private var fixture: Fixture!

    override func setUpWithError() throws {
        fixture = try JSONDecoder().decode(Fixture.self, from: try SharedFixture.data(named: "blocker-rules.json"))
    }

    func testEveryDesiredShieldMatchesTheReference() {
        XCTAssertEqual(fixture.shields.desired.count, 32)
        for c in fixture.shields.desired {
            XCTAssertEqual(ShieldSync.desiredShields(c.inputs.inputs), c.expect.targets, "\(c.inputs.inputs)")
        }
    }

    func testEveryPlanMatchesTheReference() {
        XCTAssertEqual(fixture.shields.plans.count, 320)
        for c in fixture.shields.plans {
            let plan = ShieldSync.plan(c.want.targets, status: c.status.status)
            XCTAssertEqual(plan, c.plan?.targets, c.name)
            XCTAssertEqual(plan.map { ShieldSync.appliesMainShield($0, status: c.status.status) }, c.appliesMainShield, c.name)
            XCTAssertEqual(plan.flatMap { BlockerRules.mainShieldContext($0, status: c.status.status) }, c.firstShield, c.name)
        }
    }

    /// P3-30: the first shield is reported whoever raised it, and never without a shield.
    func testTheFirstShieldIsReportedWhoeverRaisedIt() {
        func status(_ authorization: ScreenTimeAuthorization = .approved, tasks: Bool = false, schedule: Bool = false) -> ShieldSync.Status {
            ShieldSync.Status(authorization: authorization, selectionCount: 1, tasksBlocking: tasks, scheduleBlocking: schedule, focusBlocking: false)
        }
        func context(tasks: Bool, schedule: Bool = false, _ status: ShieldSync.Status) -> String? {
            let want = ShieldSync.Targets(tasks: tasks, schedule: schedule, focus: false)
            return BlockerRules.shieldContextAfterSync(plan: ShieldSync.plan(want, status: status), status: status)
        }
        // The app raises it.
        XCTAssertEqual(context(tasks: true, status()), "tasks")
        // The monitor was first: nothing to change, and it still counts.
        XCTAssertNil(ShieldSync.plan(ShieldSync.Targets(tasks: true, schedule: false, focus: false), status: status(tasks: true)))
        XCTAssertEqual(context(tasks: true, status(tasks: true)), "tasks")
        XCTAssertEqual(context(tasks: false, schedule: true, status(schedule: true)), "schedule")
        // Lifted, never up, or not known to be allowed: nothing.
        XCTAssertNil(context(tasks: false, status(tasks: true)))
        XCTAssertNil(context(tasks: false, status()))
        XCTAssertNil(context(tasks: true, status(.notDetermined, tasks: true)))
    }

    /// Whatever the plan alone reported before P3-30 is still reported, with the same context.
    func testTheFirstShieldKeepsEveryContextOfTheReference() {
        for c in fixture.shields.plans {
            guard let expected = c.firstShield else { continue }
            let plan = ShieldSync.plan(c.want.targets, status: c.status.status)
            XCTAssertEqual(BlockerRules.shieldContextAfterSync(plan: plan, status: c.status.status), expected, c.name)
        }
    }

    func testEveryScheduleGateMatchesTheReference() {
        XCTAssertEqual(fixture.scheduleGate.count, 32)
        for c in fixture.scheduleGate {
            let authorization = ScreenTimeAuthorization(rawValue: c.input.authorization) ?? .unavailable
            let got = ShieldSync.shouldSyncNativeSchedules(storeReady: c.input.storeReady, enabledReady: c.input.enabledReady, enabled: c.input.enabled, authorization: authorization)
            XCTAssertEqual(got, c.expect, "\(c.input)")
        }
    }

    func testTheStatusBeforeTheFirstReadHasNothingShielded() {
        XCTAssertEqual(ShieldSync.Status.unavailable.authorization, .unavailable)
        XCTAssertFalse(ShieldSync.Status.unavailable.tasksBlocking)
        XCTAssertFalse(ShieldSync.Status.unavailable.scheduleBlocking)
        XCTAssertFalse(ShieldSync.Status.unavailable.focusBlocking)
        // Nothing is planned on it: an "unavailable" reading must never lift a shield.
        XCTAssertNil(ShieldSync.plan(ShieldSync.Targets(tasks: true, schedule: true, focus: true), status: .unavailable))
    }
}

/// `BlockerRules` answers as src/lib/blockerActions.ts, src/lib/focusSessions.ts and the pending-date helpers of src/lib/storeLogic.ts do (roadmap P3-04b). The cases come from `src/lib/__fixtures__/blocker-rules.json`; src/lib/blockerRules.fixture.test.ts holds the TypeScript to it.
final class BlockerRulesTests: XCTestCase {
    /// A property as the fixture spells it: text, a boolean, or a number (the picker's `count`).
    enum Prop: Decodable, Equatable {
        case string(String)
        case bool(Bool)
        case number(Double)

        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let b = try? c.decode(Bool.self) { self = .bool(b) }
            else if let n = try? c.decode(Double.self) { self = .number(n) }
            else { self = .string(try c.decode(String.self)) }
        }

        var telemetry: TelemetryProp {
            switch self {
            case .string(let s): return .string(s)
            case .bool(let b): return .bool(b)
            case .number(let n): return .number(n)
            }
        }
    }

    struct EventJSON: Decodable {
        let name: String
        let props: [String: Prop]

        var event: BlockerRules.Event { BlockerRules.Event(event: TelemetryEvent(rawValue: name)!, props: props.mapValues(\.telemetry)) }
    }

    /// Epoch milliseconds as a `Date`.
    private func date(_ ms: Double) -> Date { Date(timeIntervalSince1970: ms / 1000) }

    /// `Date.parse` of an ISO string, as epoch milliseconds.
    private func ms(_ iso: String) throws -> Double {
        let parsed = try XCTUnwrap(BlockerRules.date(fromISO: iso))
        return (parsed.timeIntervalSince1970 * 1000).rounded()
    }

    private var zone: TimeZone { TimeZone(identifier: fixture.timeZone)! }

    // MARK: The windows and the pending dates

    struct ActiveCase: Decodable {
        let name: String
        let blocks: [ScheduledBlock]
        let now: Double
        let expect: [String]
    }

    struct PendingJSON: Decodable, Equatable {
        let dates: [String]
        let timedDates: [String: [String]]
    }

    struct PendingCase: Decodable {
        let name: String
        let today: String
        let now: Double
        let expect: PendingJSON
    }

    struct PendingDatesJSON: Decodable {
        let tasks: [ToDo]
        let dailies: [Daily]
        let cases: [PendingCase]
    }

    // MARK: The schedule actions

    struct ScheduleExpectJSON: Decodable {
        let blocks: [ScheduledBlock]
        let event: EventJSON?
    }

    struct ScheduleActionCase: Decodable {
        let name: String
        /// Decoded by `BlockerRules.ScheduleAction` itself, the bridge's own path.
        let action: BlockerRules.ScheduleAction
        let expect: ScheduleExpectJSON
    }

    struct ScheduleActionsJSON: Decodable {
        let blocks: [ScheduledBlock]
        let cases: [ScheduleActionCase]
    }

    // MARK: Focus sessions

    struct StartedCase: Decodable {
        let source: String?
        let expect: EventJSON
    }

    struct EarlyCase: Decodable {
        let reason: String
        let offset: Double
        let expect: EventJSON
    }

    struct ReportCase: Decodable {
        let name: String
        let marker: FocusTelemetryMarker?
        let session: FocusSession?
        let expect: Bool
    }

    struct FocusEventsJSON: Decodable {
        let started: [StartedCase]
        let early: [EarlyCase]
        let earlyOver: EventJSON?
        let completed: EventJSON
        let report: [ReportCase]
    }

    struct FocusJSON: Decodable {
        let session: FocusSession
        let events: FocusEventsJSON
    }

    // MARK: The driver inputs

    struct InputJSON: Decodable {
        let tasks: [ToDo]
        let dailies: [Daily]
        let scheduledBlocks: [ScheduledBlock]
        let focusSession: FocusSession?
        let emergencyPass: EmergencyPass?
        let enabled: Bool
        let today: String
        let now: String

        func input(zone: TimeZone) throws -> BlockerRules.Input {
            BlockerRules.Input(
                tasks: tasks, dailies: dailies, scheduledBlocks: scheduledBlocks, focusSession: focusSession, emergencyPass: emergencyPass,
                enabled: enabled, today: today, now: try XCTUnwrap(BlockerRules.date(fromISO: now)), timeZone: zone
            )
        }
    }

    struct InputCase: Decodable {
        let name: String
        let input: InputJSON
        let expect: ShieldSyncTests.InputsJSON
        let shields: ShieldSyncTests.TargetsJSON
    }

    // MARK: The events

    struct FirstSelectionInputJSON: Decodable {
        let count: Int
        let hadSelection: Bool
        let enabled: Bool
        let type: String
    }

    struct FirstSelectionCase: Decodable {
        let input: FirstSelectionInputJSON
        let expect: Bool
    }

    struct SwitchCase: Decodable {
        let name: String
        let value: Bool
        let source: String?
        let expect: EventJSON?
    }

    struct StrictCase: Decodable {
        let before: Bool
        let value: Bool
        let expect: EventJSON?
    }

    struct PickerCase: Decodable {
        let source: String
        let type: String
        let count: Int
        let expect: EventJSON
    }

    struct MarkerCase: Decodable {
        let id: String
        let ended: Bool
        let expect: FocusTelemetryMarker
    }

    struct EventsJSON: Decodable {
        let firstSelection: [FirstSelectionCase]
        /// The fixture's key is `switch`, a keyword here: backticked.
        let `switch`: [SwitchCase]
        let strict: [StrictCase]
        let picker: [PickerCase]
        let marker: [MarkerCase]
    }

    private struct Fixture: Decodable {
        let timeZone: String
        let activeSchedules: [ActiveCase]
        let pendingDates: PendingDatesJSON
        let scheduleActions: ScheduleActionsJSON
        let focus: FocusJSON
        let inputs: [InputCase]
        let events: EventsJSON
    }

    private var fixture: Fixture!

    override func setUpWithError() throws {
        fixture = try JSONDecoder().decode(Fixture.self, from: try SharedFixture.data(named: "blocker-rules.json"))
    }

    func testEveryBlockWindowMatchesTheReference() {
        XCTAssertEqual(fixture.activeSchedules.count, 45)
        for c in fixture.activeSchedules {
            let now = date(c.now)
            XCTAssertEqual(BlockerRules.computeActiveSchedules(c.blocks, now: now, timeZone: zone).map(\.id), c.expect, c.name)
            XCTAssertEqual(BlockerRules.activeScheduleIds(c.blocks, now: now, timeZone: zone), c.expect, c.name)
        }
    }

    func testEveryPendingDateSetMatchesTheReference() throws {
        XCTAssertEqual(fixture.pendingDates.cases.count, 3)
        for c in fixture.pendingDates.cases {
            let got = BlockerRules.pendingLockSchedules(tasks: fixture.pendingDates.tasks, dailies: fixture.pendingDates.dailies, today: c.today, now: date(c.now), timeZone: zone)
            XCTAssertEqual(got.dates, c.expect.dates, c.name)
            XCTAssertEqual(got.timedDates, c.expect.timedDates, c.name)
        }
    }

    func testEveryScheduleActionMatchesTheReference() {
        XCTAssertEqual(fixture.scheduleActions.cases.count, 9)
        for c in fixture.scheduleActions.cases {
            let result = BlockerRules.apply(fixture.scheduleActions.blocks, c.action)
            XCTAssertEqual(result.blocks, c.expect.blocks, "\(c.name): blocks")
            XCTAssertEqual(result.event, c.expect.event?.event, "\(c.name): event")
        }
    }

    func testEveryFocusEventAndReportDecisionMatchesTheReference() throws {
        let s = fixture.focus.session
        let events = fixture.focus.events
        for c in events.started {
            XCTAssertEqual(BlockerRules.focusStartedEvent(durationMinutes: 30, source: c.source), c.expect.event, "\(String(describing: c.source))")
        }
        let startedAt = try ms(s.startedAt)
        for c in events.early {
            let reason = BlockerRules.FocusEndReason(rawValue: c.reason)!
            XCTAssertEqual(BlockerRules.focusEndedEarlyEvent(s, reason: reason, nowMs: startedAt + c.offset), c.expect.event, "\(c.reason) \(c.offset)")
        }
        var over = s
        over.completed = true
        XCTAssertNil(BlockerRules.focusEndedEarlyEvent(over, reason: .cancelled, nowMs: startedAt), "earlyOver")
        XCTAssertEqual(BlockerRules.focusEndedCompletedEvent(s), events.completed.event)
        for c in events.report {
            XCTAssertEqual(BlockerRules.shouldReportFocusEnd(marker: c.marker, session: c.session), c.expect, c.name)
        }
        // `focusMarker`: the marker a start and a reported end write (`events.marker`).
        for c in fixture.events.marker {
            XCTAssertEqual(FocusTelemetryMarker(id: c.id, ended: c.ended), c.expect)
        }
    }

    func testEveryDriverInputMatchesTheReference() throws {
        XCTAssertEqual(fixture.inputs.count, 10)
        for c in fixture.inputs {
            let inputs = BlockerRules.blockerInputs(try c.input.input(zone: zone))
            XCTAssertEqual(inputs, c.expect.inputs, c.name)
            XCTAssertEqual(ShieldSync.desiredShields(inputs), c.shields.targets, c.name)
        }
    }

    func testTheFirstSelectionRuleAndTheSwitchStrictModeAndPickerEventsMatchTheReference() {
        let e = fixture.events
        XCTAssertEqual(e.firstSelection.count, 24)
        for c in e.firstSelection {
            let got = BlockerRules.firstSelectionEnablesBlocking(count: c.input.count, hadSelection: c.input.hadSelection, enabled: c.input.enabled, type: BlockerRules.PickerType(rawValue: c.input.type)!)
            XCTAssertEqual(got, c.expect, "\(c.input)")
        }
        for c in e.`switch` {
            XCTAssertEqual(BlockerRules.blockingSwitchEvent(c.value, source: c.source), c.expect?.event, c.name)
        }
        for c in e.strict {
            XCTAssertEqual(BlockerRules.strictModeEvent(before: c.before, value: c.value), c.expect?.event, "\(c.before) -> \(c.value)")
        }
        for c in e.picker {
            XCTAssertEqual(BlockerRules.appsPickerEvent(count: c.count, source: c.source, type: BlockerRules.PickerType(rawValue: c.type)!), c.expect.event, "\(c.source) \(c.type) \(c.count)")
        }
    }

    // MARK: Sessions, as focusSessions.test.ts pins them

    func testASessionIsWrittenWithIsoTimestampsAndRunsUntilItsEnd() throws {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let start = utc.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 10, minute: 0, second: 0))!
        let session = BlockerRules.createFocusSession(durationMinutes: 25, now: start, id: "f")
        XCTAssertEqual(session.startedAt, "2026-12-07T10:00:00.000Z")
        XCTAssertEqual(session.endsAt, "2026-12-07T10:25:00.000Z")
        XCTAssertEqual(session.id, "f")
        XCTAssertEqual(session.duration, 25)
        XCTAssertFalse(session.completed)

        XCTAssertTrue(BlockerRules.isFocusActive(session, now: start))
        XCTAssertTrue(BlockerRules.isFocusActive(session, now: start.addingTimeInterval(25 * 60 - 1)))
        XCTAssertFalse(BlockerRules.isFocusActive(session, now: start.addingTimeInterval(25 * 60)), "at its end")
        XCTAssertFalse(BlockerRules.isFocusActive(session, now: start.addingTimeInterval(25 * 60 + 1)))
        XCTAssertFalse(BlockerRules.isFocusActive(nil, now: start))
        XCTAssertEqual(BlockerRules.focusTimeRemaining(session, now: start.addingTimeInterval(24 * 60)), 60)
        XCTAssertEqual(BlockerRules.focusTimeRemaining(session, now: start.addingTimeInterval(24 * 60 + 0.2)), 60, "rounded up to the second")
        XCTAssertEqual(BlockerRules.focusTimeRemaining(session, now: start.addingTimeInterval(25 * 60)), 0)
        XCTAssertEqual(BlockerRules.focusTimeRemaining(nil, now: start), 0)
        var over = session
        over.completed = true
        XCTAssertFalse(BlockerRules.isFocusActive(over, now: start))
        XCTAssertEqual(BlockerRules.focusTimeRemaining(over, now: start), 0)
        XCTAssertEqual(BlockerRules.isoString(start), "2026-12-07T10:00:00.000Z")
    }

    func testPassesLeftFollowThePlanAndTheDay() {
        XCTAssertEqual(ItemRules.emergencyPassesPerDay(isPremium: false), 1)
        XCTAssertEqual(ItemRules.emergencyPassesPerDay(isPremium: true), 3)
        let one = ItemRules.EmergencyPass(date: "2026-12-07", expiresAt: 0)
        let two = ItemRules.EmergencyPass(date: "2026-12-07", expiresAt: 0, uses: 2)
        XCTAssertEqual(ItemRules.emergencyPassesLeft(nil, today: "2026-12-07", perDay: 3), 3)
        XCTAssertEqual(ItemRules.emergencyPassesLeft(one, today: "2026-12-07", perDay: 3), 2)
        XCTAssertEqual(ItemRules.emergencyPassesLeft(two, today: "2026-12-07", perDay: 3), 1)
        XCTAssertEqual(ItemRules.emergencyPassesLeft(two, today: "2026-12-07", perDay: 1), 0)
        XCTAssertEqual(ItemRules.emergencyPassesLeft(two, today: "2026-12-08", perDay: 1), 1)
    }

    /// Yesterday's pass running past midnight does not hold today's first back, as before.
    func testYesterdaysRunningPassDoesNotHoldTodaysFirstBack() {
        let late = ItemRules.EmergencyPass(date: "2026-12-07", expiresAt: 10_000)
        let result = ItemRules.startEmergencyPass(late, today: "2026-12-08", now: 5_000, minutes: 15, strictEnabled: false, perDay: 3)
        XCTAssertEqual(result.pass, ItemRules.EmergencyPass(date: "2026-12-08", expiresAt: 905_000))
        XCTAssertEqual(result.events.count, 1)
    }

    /// The pass is active until `expiresAt` exactly (`emergencyActive`: `expiresAt > now`).
    func testThePassEndsAtItsExpiryExactly() {
        let pass = EmergencyPass(date: "2026-12-07", expiresAt: 1_000)
        XCTAssertTrue(BlockerRules.emergencyActive(pass, nowMs: 999))
        XCTAssertFalse(BlockerRules.emergencyActive(pass, nowMs: 1_000))
        XCTAssertFalse(BlockerRules.emergencyActive(nil, nowMs: 0))
    }

    func testTheScheduleActionDecodesTheWebsShapesAndRefusesTheRest() throws {
        func decode(_ json: String) throws -> BlockerRules.ScheduleAction {
            try JSONDecoder().decode(BlockerRules.ScheduleAction.self, from: Data(json.utf8))
        }
        let block = ScheduledBlock(id: "n", label: nil, startTime: "09:00", endTime: "17:00", days: [], enabled: true)
        XCTAssertEqual(try decode(#"{"type":"add","block":{"id":"n","startTime":"09:00","endTime":"17:00","days":[],"enabled":true}}"#), .add(block: block))
        XCTAssertEqual(try decode(#"{"type":"edit","id":"a","updates":{"label":"Work","enabled":false}}"#), .edit(id: "a", updates: BlockerRules.ScheduleUpdates(label: "Work", startTime: nil, endTime: nil, days: nil, enabled: false)))
        XCTAssertEqual(try decode(#"{"type":"edit","id":"a"}"#), .edit(id: "a", updates: BlockerRules.ScheduleUpdates()))
        XCTAssertEqual(try decode(#"{"type":"delete","id":"a"}"#), .delete(id: "a"))
        XCTAssertEqual(try decode(#"{"type":"toggle","id":"a","from":"a newer web layer"}"#), .toggle(id: "a"))
        for (what, json) in [
            ("no type", #"{"id":"a"}"#),
            ("a type this build does not know", #"{"type":"rename","id":"a"}"#),
            ("an add without a block", #"{"type":"add"}"#),
            ("a block that does not read as one", #"{"type":"add","block":{"id":"n"}}"#),
            ("an edit without an id", #"{"type":"edit","updates":{}}"#),
            ("an id that is not text", #"{"type":"delete","id":3}"#),
            ("days that are not integers", #"{"type":"edit","id":"a","updates":{"days":[1,2.5]}}"#),
        ] {
            XCTAssertThrowsError(try decode(json), what)
        }
    }

    // MARK: The schedules, as the coordinator registers them (P3-04b, step 4)

    /// What the schedule sync arms (the coordinator's `updateSchedule` body): a switch-off arms nothing, whatever the approval, the selection and the pending dates say, so its sync stops the midnight and the timed re-locks; with the switch on, each family arms for what is pending, and no more.
    func testASwitchOffArmsNeitherReLockFamilyAndTheRestArmForWhatIsPending() {
        let pending = BlockerRules.PendingSchedules(dates: ["2026-12-08"], timedDates: ["21:00": ["2026-12-08"], "07:30": []])
        let nothing = BlockerRules.ScheduleArming(midnight: false, times: [])
        XCTAssertEqual(BlockerRules.scheduleArming(enabled: false, approved: true, hasSelection: true, dates: pending.dates, timedDates: pending.timedDates), nothing)
        XCTAssertEqual(BlockerRules.scheduleArming(enabled: true, approved: false, hasSelection: true, dates: pending.dates, timedDates: pending.timedDates), nothing)
        XCTAssertEqual(BlockerRules.scheduleArming(enabled: true, approved: true, hasSelection: false, dates: pending.dates, timedDates: pending.timedDates), nothing)
        XCTAssertEqual(
            BlockerRules.scheduleArming(enabled: true, approved: true, hasSelection: true, dates: pending.dates, timedDates: pending.timedDates),
            BlockerRules.ScheduleArming(midnight: true, times: ["21:00"])
        )
        // A start time whose days are all done is not armed; nothing pending arms neither family.
        XCTAssertEqual(
            BlockerRules.scheduleArming(enabled: true, approved: true, hasSelection: true, dates: [], timedDates: pending.timedDates),
            BlockerRules.ScheduleArming(midnight: false, times: ["21:00"])
        )
        XCTAssertEqual(BlockerRules.scheduleArming(enabled: true, approved: true, hasSelection: true, dates: [], timedDates: [:]), nothing)
    }

    // MARK: The coordinator's next deadline (the fix round of #98)

    /// Two dates are the same instant to the millisecond (a session's end comes back from its ISO string).
    private func sameInstant(_ got: Date?, _ expected: Date?, file: StaticString = #filePath, line: UInt = #line) {
        switch (got, expected) {
        case (nil, nil):
            return
        case let (instant?, wanted?):
            XCTAssertEqual(instant.timeIntervalSince1970, wanted.timeIntervalSince1970, accuracy: 0.0005, file: file, line: line)
        default:
            XCTFail("\(String(describing: got)) against \(String(describing: expected))", file: file, line: line)
        }
    }

    /// What the coordinator's one-shot timer waits for: the earlier end of a running session and a running pass, and nothing else. The web layer acted at these instants itself (`setTimeout(report, left)` when a session started; its one-second tick for the focus shield and the pass's re-lock).
    func testTheNextDeadlineIsTheEarlierEndOfARunningSessionAndARunningPassAndNothingElse() {
        let start = Date(timeIntervalSince1970: 1_797_600_000)
        let session = BlockerRules.createFocusSession(durationMinutes: 25, now: start, id: "f1")
        let sessionEnd = start.addingTimeInterval(25 * 60)
        let pass = EmergencyPass(date: "2026-12-21", expiresAt: (start.timeIntervalSince1970 + 15 * 60) * 1000)
        let passEnd = start.addingTimeInterval(15 * 60)

        // Nothing stored: nothing to wait for.
        sameInstant(BlockerRules.nextDeadline(session: nil, emergencyPass: nil, now: start), nil)

        // A running session: its end, from its stored `endsAt`, whenever it is asked before then: the same instant from ten minutes in, and from the second before.
        sameInstant(BlockerRules.nextDeadline(session: session, emergencyPass: nil, now: start), sessionEnd)
        sameInstant(BlockerRules.nextDeadline(session: session, emergencyPass: nil, now: start.addingTimeInterval(10 * 60)), sessionEnd)
        sameInstant(BlockerRules.nextDeadline(session: session, emergencyPass: nil, now: sessionEnd.addingTimeInterval(-1)), sessionEnd)

        // A session that already ran out: nothing to wait for. It is settled wherever the timer is armed (start, foreground, every tick) and reported before another is written, so the timer never chases a past instant.
        sameInstant(BlockerRules.nextDeadline(session: session, emergencyPass: nil, now: sessionEnd), nil)
        sameInstant(BlockerRules.nextDeadline(session: session, emergencyPass: nil, now: sessionEnd.addingTimeInterval(1)), nil)

        // A cancelled session (stored completed) and one whose end does not read: nothing.
        var cancelled = session
        cancelled.completed = true
        sameInstant(BlockerRules.nextDeadline(session: cancelled, emergencyPass: nil, now: start), nil)
        var unreadable = session
        unreadable.endsAt = "not a date"
        sameInstant(BlockerRules.nextDeadline(session: unreadable, emergencyPass: nil, now: start), nil)

        // A running pass without a session: its end, from its stored `expiresAt`.
        sameInstant(BlockerRules.nextDeadline(session: nil, emergencyPass: pass, now: start), passEnd)
        // A pass that ran out: nothing (its record stays as the day's; nothing is written at its end).
        sameInstant(BlockerRules.nextDeadline(session: nil, emergencyPass: pass, now: passEnd), nil)

        // Both running: the earlier. Once the pass is over, the session's end.
        sameInstant(BlockerRules.nextDeadline(session: session, emergencyPass: pass, now: start), passEnd)
        sameInstant(BlockerRules.nextDeadline(session: session, emergencyPass: pass, now: passEnd), sessionEnd)
        // A pass that outlasts the session: the session's end.
        let longPass = EmergencyPass(date: "2026-12-21", expiresAt: (start.timeIntervalSince1970 + 90 * 60) * 1000)
        sameInstant(BlockerRules.nextDeadline(session: session, emergencyPass: longPass, now: start), sessionEnd)

        // An end more than a day away is not waited for (the coordinator's tick and foreground cover it); one under a day is.
        let beyondADay = BlockerRules.createFocusSession(durationMinutes: 25 + 24 * 60, now: start, id: "f9")
        sameInstant(BlockerRules.nextDeadline(session: beyondADay, emergencyPass: nil, now: start), nil)
        let underADay = BlockerRules.createFocusSession(durationMinutes: 23 * 60, now: start, id: "f8")
        sameInstant(BlockerRules.nextDeadline(session: underADay, emergencyPass: nil, now: start), start.addingTimeInterval(23 * 3600))
        let farPass = EmergencyPass(date: "2026-12-21", expiresAt: (start.timeIntervalSince1970 + 25 * 3600) * 1000)
        sameInstant(BlockerRules.nextDeadline(session: nil, emergencyPass: farPass, now: start), nil)
    }
}

/// The schedule sync's native pieces (P3-04b, step 4): the names the
/// coordinator registers under, the weekday a block's window ends on, and the
/// three App Group keys it leaves the monitor, each against what the Screen
/// Time plugin wrote before the sync moved into the coordinator.
final class ScheduleSyncTests: AppGroupTestCase {
    private let suiteName = "test.tasklock.schedule-sync"
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    /// The names the monitor reads (`tasklock.daily`, `tasklock.time.*`, `tasklock.sched.*`), as the coordinator builds them.
    func testTheActivityNamesAreTheOnesTheMonitorReads() {
        XCTAssertEqual(TaskLockShared.midnightActivityName, "tasklock.daily")
        XCTAssertEqual(TaskLockShared.timedActivityName(for: "21:00"), "tasklock.time.2100")
        XCTAssertEqual(TaskLockShared.timedActivityName(for: "07:05"), "tasklock.time.0705")
        XCTAssertEqual(TaskLockShared.time(fromActivityName: "tasklock.time.2100"), "21:00")
        XCTAssertNil(TaskLockShared.time(fromActivityName: TaskLockShared.midnightActivityName))
        XCTAssertNil(TaskLockShared.time(fromActivityName: "tasklock.time.210"), "four digits, or not a time")
        XCTAssertEqual(TaskLockShared.schedActivityName(for: "abc", day: 3), "tasklock.sched.abc.3")
        XCTAssertEqual(TaskLockShared.hourMinute(from: "21:00")?.hour, 21)
        XCTAssertEqual(TaskLockShared.hourMinute(from: "21:00")?.minute, 0)
        XCTAssertNil(TaskLockShared.hourMinute(from: "9pm"))
    }

    /// DeviceActivity counts weekdays with 1 for Sunday. A block that ends at or before its start crosses midnight, so its window ends on the next weekday; the day after Saturday is Sunday again.
    func testABlockThatCrossesMidnightEndsOnTheNextWeekday() {
        // 09:00-17:00 on a Tuesday (the web layer's day 2): the same day.
        XCTAssertEqual(TaskLockShared.blockEndWeekday(day: 2, startMinutes: 9 * 60, endMinutes: 17 * 60), 3)
        // 22:00-06:00 on a Saturday (day 6): Sunday.
        XCTAssertEqual(TaskLockShared.blockEndWeekday(day: 6, startMinutes: 22 * 60, endMinutes: 6 * 60), 1)
        // 22:00-06:00 on a Tuesday: Wednesday.
        XCTAssertEqual(TaskLockShared.blockEndWeekday(day: 2, startMinutes: 22 * 60, endMinutes: 6 * 60), 4)
        // A block whose end is its start runs a whole day.
        XCTAssertEqual(TaskLockShared.blockEndWeekday(day: 1, startMinutes: 8 * 60, endMinutes: 8 * 60), 3)
    }

    /// The three App Group keys the sync writes are what the plugin wrote, each compared value for value: the dates as a `[String]`, the timed dates as the JSON object `savePendingTimedDates` writes (decoded: a JSON object's key order is not part of its value), and the switch as a boolean. A switch-off reaches the monitor's key as false.
    func testTheAppGroupKeysAreTheBytesThePluginWrote() throws {
        let pluginSuite = "test.tasklock.schedule-sync.plugin"
        let plugin = try XCTUnwrap(UserDefaults(suiteName: pluginSuite))
        plugin.removePersistentDomain(forName: pluginSuite)
        defer { plugin.removePersistentDomain(forName: pluginSuite) }
        let dates = ["2026-12-08", "2026-12-09"]
        let timedDates = ["21:00": ["2026-12-08"], "07:30": ["2026-12-08", "2026-12-10"]]

        // Before: the plugin's three statements, as they were (the middle one into the App Group store).
        plugin.set(dates, forKey: TaskLockShared.pendingDatesKey)
        TaskLockShared.savePendingTimedDates(timedDates)
        plugin.set(false, forKey: TaskLockShared.enabledKey)
        let pluginTimedDates = TaskLockShared.defaults?.data(forKey: TaskLockShared.pendingTimedDatesKey)

        // After: the coordinator's one call, with the switch off.
        TaskLockShared.saveScheduleInputs(dates: dates, timedDates: timedDates, enabled: false, store: defaults)

        XCTAssertEqual(defaults.stringArray(forKey: TaskLockShared.pendingDatesKey), plugin.stringArray(forKey: TaskLockShared.pendingDatesKey))
        XCTAssertEqual(defaults.stringArray(forKey: TaskLockShared.pendingDatesKey), dates)
        // The timed dates are a JSON object, and its key order is not part of the value: two encodes of one dictionary can come out in different orders (CI's simulator did), so each side is compared decoded.
        XCTAssertEqual(try JSONDecoder().decode([String: [String]].self, from: XCTUnwrap(pluginTimedDates)), timedDates)
        let decoded = try JSONDecoder().decode([String: [String]].self, from: XCTUnwrap(defaults.data(forKey: TaskLockShared.pendingTimedDatesKey)))
        XCTAssertEqual(decoded, timedDates)
        // The monitor's own reader sees the same through the plugin's write.
        XCTAssertEqual(TaskLockShared.loadPendingTimedDates(), timedDates)
        XCTAssertEqual(defaults.bool(forKey: TaskLockShared.enabledKey), plugin.bool(forKey: TaskLockShared.enabledKey))
        XCTAssertEqual(defaults.object(forKey: TaskLockShared.enabledKey) as? Bool, false)
        XCTAssertFalse(defaults.bool(forKey: TaskLockShared.enabledKey), "a switch-off reaches the monitor")

        // The switch on writes true, and a later sync replaces every value.
        TaskLockShared.saveScheduleInputs(dates: [], timedDates: [:], enabled: true, store: defaults)
        XCTAssertEqual(defaults.stringArray(forKey: TaskLockShared.pendingDatesKey), [])
        XCTAssertEqual(defaults.data(forKey: TaskLockShared.pendingTimedDatesKey), try JSONEncoder().encode([String: [String]]()))
        XCTAssertTrue(defaults.bool(forKey: TaskLockShared.enabledKey))
    }
}

/// `BarcodeRules` (P3-05): how a daily's barcode is written and compared, so that a code the web scanner registered (a UPC-A as 12 digits) verifies with Apple's scanner, which reads the same bars as a 13-digit EAN-13, and nothing stored changes.
final class BarcodeRulesTests: XCTestCase {
    func testAUPCAIsStoredAsTwelveDigitsWhicheverWayItIsRead() {
        XCTAssertEqual(BarcodeRules.normalize("012345678905"), "012345678905")
        XCTAssertEqual(BarcodeRules.normalize("0012345678905"), "012345678905")
        // Both ways round: stored before this change with 12 digits and read with 13; and stored with 13.
        XCTAssertTrue(BarcodeRules.matches("0012345678905", "012345678905"))
        XCTAssertTrue(BarcodeRules.matches("012345678905", "0012345678905"))
        XCTAssertTrue(BarcodeRules.matches("012345678905", "012345678905"))
        XCTAssertTrue(BarcodeRules.matches("0012345678905", "0012345678905"))
    }

    func testAnEAN13ThatDoesNotBeginWithZeroStaysThirteenDigits() {
        XCTAssertEqual(BarcodeRules.normalize("4006381333931"), "4006381333931")
        XCTAssertTrue(BarcodeRules.matches("4006381333931", "4006381333931"))
        XCTAssertFalse(BarcodeRules.matches("4006381333931", "0012345678905"))
        // The same digits behind a leading zero are another code, of 14 digits.
        XCTAssertFalse(BarcodeRules.matches("04006381333931", "4006381333931"))
    }

    func testAnEAN8StaysAsItIs() {
        XCTAssertEqual(BarcodeRules.normalize("96385074"), "96385074")
        XCTAssertTrue(BarcodeRules.matches("96385074", "96385074"))
        XCTAssertFalse(BarcodeRules.matches("96385075", "96385074"))
    }

    func testACode128TextKeepsItsInnerSpaces() {
        XCTAssertEqual(BarcodeRules.normalize("ABC 123"), "ABC 123")
        XCTAssertTrue(BarcodeRules.matches("ABC 123", "ABC 123"))
        XCTAssertFalse(BarcodeRules.matches("ABC  123", "ABC 123"))
        // Thirteen characters that are not all digits: left alone.
        XCTAssertEqual(BarcodeRules.normalize("01234567890 X"), "01234567890 X")
        XCTAssertEqual(BarcodeRules.normalize("ABC 123"), BarcodeRules.normalize(" ABC 123 "))
    }

    func testSurroundingWhitespaceIsTrimmedAsJavaScriptTrims() {
        XCTAssertEqual(BarcodeRules.normalize("  4006381333931\n"), "4006381333931")
        XCTAssertEqual(BarcodeRules.normalize("\u{00A0}0012345678905\t"), "012345678905")
        XCTAssertTrue(BarcodeRules.matches(" 96385074 ", "96385074"))
    }

    func testAnEmptyCodeMatchesNothing() {
        XCTAssertEqual(BarcodeRules.normalize(""), "")
        XCTAssertEqual(BarcodeRules.normalize("  \n"), "")
        XCTAssertFalse(BarcodeRules.matches("", ""))
        XCTAssertFalse(BarcodeRules.matches("", "012345678905"))
        XCTAssertFalse(BarcodeRules.matches("012345678905", ""))
        XCTAssertFalse(BarcodeRules.matches("012345678905", "  "))
        XCTAssertFalse(BarcodeRules.matches("   ", "012345678905"))
    }

    func testATwelveDigitCodeThatMerelyBeginsWithZeroIsUnchanged() {
        XCTAssertEqual(BarcodeRules.normalize("012345678901"), "012345678901")
        XCTAssertTrue(BarcodeRules.matches("012345678901", "012345678901"))
        // The same code read as a 13-digit EAN-13, with one more zero in front, still verifies.
        XCTAssertTrue(BarcodeRules.matches("0012345678901", "012345678901"))
        // Another code does not.
        XCTAssertFalse(BarcodeRules.matches("0012345678902", "012345678901"))
    }

    func testAWrongCodeIsNotTheExpectedOne() {
        XCTAssertFalse(BarcodeRules.matches("0012345678906", "012345678905"))
        XCTAssertFalse(BarcodeRules.matches("012345678905", "0012345678906"))
        XCTAssertFalse(BarcodeRules.matches("96385074", "9638507"))
    }
}

/// `ShieldTickMemory` (the final audit's F3): the coordinator's clock tick reads the shields again when the lock turned since the last reading, with no key having changed, as the web layer's sync effect re-ran when `allLockingDone` changed.
final class ShieldTickMemoryTests: XCTestCase {
    func testATurnedLockHasTheShieldsReadOnceAndIsRemembered() {
        var memory = ShieldTickMemory()
        // A first reading that nothing preceded turns nothing.
        XCTAssertFalse(memory.readsShields(allLockingDone: true, blockStored: false, sessionStored: false, passStored: false))
        // A timed locking routine reaches its start time with the app open: the lock turns, and the shields are read.
        XCTAssertTrue(memory.readsShields(allLockingDone: false, blockStored: false, sessionStored: false, passStored: false))
        // The same reading again: nothing to read.
        XCTAssertFalse(memory.readsShields(allLockingDone: false, blockStored: false, sessionStored: false, passStored: false))
        // Done again: read once more, then still.
        XCTAssertTrue(memory.readsShields(allLockingDone: true, blockStored: false, sessionStored: false, passStored: false))
        XCTAssertFalse(memory.readsShields(allLockingDone: true, blockStored: false, sessionStored: false, passStored: false))
        XCTAssertEqual(memory.allLockingDone, true)
    }

    func testABlockASessionOrAPassIsReadAtEveryTick() {
        var memory = ShieldTickMemory()
        XCTAssertTrue(memory.readsShields(allLockingDone: true, blockStored: true, sessionStored: false, passStored: false))
        XCTAssertTrue(memory.readsShields(allLockingDone: true, blockStored: false, sessionStored: true, passStored: false))
        XCTAssertTrue(memory.readsShields(allLockingDone: true, blockStored: false, sessionStored: false, passStored: true))
    }

    func testWhatTheStartRemembersIsWhatTheNextTickComparesWith() {
        var memory = ShieldTickMemory()
        memory.remember(allLockingDone: false)
        XCTAssertFalse(memory.readsShields(allLockingDone: false, blockStored: false, sessionStored: false, passStored: false), "an unchanged lock reads nothing")
        XCTAssertTrue(memory.readsShields(allLockingDone: true, blockStored: false, sessionStored: false, passStored: false), "a turn within the first tick is seen")
    }

    func testTheMemoryIsAValue() {
        var memory = ShieldTickMemory()
        XCTAssertEqual(memory, ShieldTickMemory())
        memory.remember(allLockingDone: true)
        XCTAssertNotEqual(memory, ShieldTickMemory())
    }
}

// MARK: - A schedule's break (P3-20)

/// A block on a break: how it reads and writes (old data unchanged), when it
/// is in its window, what the DeviceActivity sync registers and what the
/// monitor reads.
final class ScheduleSnoozeTests: AppGroupTestCase {
    private let utc = TimeZone(identifier: "UTC")!
    /// Monday 2026-12-07 10:00 UTC.
    private let monday10 = Date(timeIntervalSince1970: 1_796_637_600)

    private func block(_ id: String = "b1", snoozedUntil: String? = nil, enabled: Bool = true) -> ScheduledBlock {
        ScheduledBlock(id: id, label: "Work", startTime: "09:00", endTime: "17:00", days: [1, 2, 3, 4, 5], enabled: enabled, snoozedUntil: snoozedUntil)
    }

    func testABlockFromBeforeTheBreakReadsAndWritesBackUnchanged() throws {
        let text = try TaskLockFixture.text("tl_schedules")
        let list = try XCTUnwrap(StoredJSON.decode(StoredList<ScheduledBlock>.self, text))
        XCTAssertTrue(list.items.allSatisfy { $0.snoozedUntil == nil && $0.snooze == nil })
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(try StoredJSON.encode(list), text))
    }

    func testABreakReadsAndWritesBackAndAWrongTypeIsKeptAsStored() throws {
        let dated = #"{"id":"a","startTime":"09:00","endTime":"17:00","days":[1],"enabled":true,"snoozedUntil":"2026-12-10T10:00:00.000Z"}"#
        let read = try XCTUnwrap(StoredJSON.decode(ScheduledBlock.self, dated))
        XCTAssertEqual(read.snooze, .until(Date(timeIntervalSince1970: 1_796_896_800)))
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(try StoredJSON.encode(read), dated))

        let forever = try XCTUnwrap(StoredJSON.decode(ScheduledBlock.self, #"{"id":"a","startTime":"09:00","endTime":"17:00","days":[1],"enabled":true,"snoozedUntil":"forever"}"#))
        XCTAssertEqual(forever.snooze, .forever)

        let odd = #"{"id":"a","startTime":"09:00","endTime":"17:00","days":[1],"enabled":true,"snoozedUntil":42}"#
        let kept = try XCTUnwrap(StoredJSON.decode(ScheduledBlock.self, odd), "a break of the wrong type does not make the block unreadable")
        XCTAssertNil(kept.snooze)
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(try StoredJSON.encode(kept), odd))
        // The user's choice replaces it.
        let snoozed = ScheduleSnoozeRules.snoozed(kept, .forever)
        XCTAssertEqual(snoozed.unknownFields["snoozedUntil"], nil)
        XCTAssertTrue(try StoredJSON.encode(snoozed).contains(#""snoozedUntil":"forever""#))

        let garbage = try XCTUnwrap(StoredJSON.decode(ScheduledBlock.self, #"{"id":"a","startTime":"09:00","endTime":"17:00","days":[1],"enabled":true,"snoozedUntil":"soon"}"#))
        XCTAssertNil(garbage.snooze, "text that is no break is no break")
    }

    func testABlockOnABreakIsNotInItsWindowUntilTheBreakEnds() {
        let end = monday10.addingTimeInterval(3600)
        let paused = block(snoozedUntil: ScheduleSnooze.until(end).storedText)
        XCTAssertEqual(BlockerRules.activeScheduleIds([block()], now: monday10, timeZone: utc), ["b1"])
        XCTAssertEqual(BlockerRules.activeScheduleIds([paused], now: monday10, timeZone: utc), [])
        XCTAssertEqual(BlockerRules.activeScheduleIds([paused], now: end, timeZone: utc), ["b1"], "the break is over at its end")
        XCTAssertEqual(BlockerRules.activeScheduleIds([block(snoozedUntil: "forever")], now: monday10.addingTimeInterval(400 * 86400), timeZone: utc), [])
    }

    func testTheDurationsStartFromNow() {
        XCTAssertEqual(SnoozeDuration.forever.snooze(from: monday10), .forever)
        XCTAssertEqual(SnoozeDuration.days(3).snooze(from: monday10.addingTimeInterval(42)), .until(monday10.addingTimeInterval(3 * 86400)), "to the minute")
        XCTAssertEqual(SnoozeDuration.days(99).snooze(from: monday10), .until(monday10.addingTimeInterval(14 * 86400)), "at most fourteen days")
        XCTAssertEqual(SnoozeDuration.dayChoices, Array(1...14))
    }

    func testTheActionSetsAndEndsABreakAndReportsIt() {
        let start = BlockerRules.apply([block(), block("b2")], .snooze(id: "b1", snooze: .forever))
        XCTAssertEqual(start.blocks[0].snooze, .forever)
        XCTAssertNil(start.blocks[1].snooze)
        XCTAssertEqual(start.event?.props["action"], .string("snoozed"))
        let end = BlockerRules.apply(start.blocks, .snooze(id: "b1", snooze: nil))
        XCTAssertNil(end.blocks[0].snoozedUntil)
        XCTAssertEqual(end.event?.props["action"], .string("unsnoozed"))
        XCTAssertNil(BlockerRules.apply(start.blocks, .snooze(id: "nope", snooze: nil)).event)
    }

    func testABreakThatEndsInsideItsBlocksWindowGetsTheRestOfIt() throws {
        let utc = try XCTUnwrap(TimeZone(identifier: "UTC"))
        func at(_ text: String) throws -> Date { try XCTUnwrap(BlockerRules.date(fromISO: text)) }
        func made(_ start: String, _ end: String, until: String, enabled: Bool = true) throws -> ScheduledBlock {
            var made = block("r", snoozedUntil: ScheduleSnooze.until(try at(until)).storedText, enabled: enabled)
            made.startTime = start
            made.endTime = end
            // Thursday only.
            made.days = [4]
            return made
        }
        // 2026-12-21 is a Monday, 2026-12-24 a Thursday.
        let now = try at("2026-12-21T11:23:00.000Z")
        func rest(_ block: ScheduledBlock) -> [String] {
            ScheduleSnoozeRules.resumeWindows([block], now: now, timeZone: utc).flatMap { [$0.start, $0.end] }
        }
        XCTAssertEqual(rest(try made("09:00", "17:00", until: "2026-12-24T11:23:00.000Z")), ["2026-12-24T11:23:00.000Z", "2026-12-24T17:00:00.000Z"])
        XCTAssertEqual(rest(try made("22:00", "06:00", until: "2026-12-25T01:00:00.000Z")), ["2026-12-25T01:00:00.000Z", "2026-12-25T06:00:00.000Z"], "past midnight: the night before's window")
        XCTAssertEqual(rest(try made("22:00", "06:00", until: "2026-12-24T23:00:00.000Z")), ["2026-12-24T23:00:00.000Z", "2026-12-25T06:00:00.000Z"])
        XCTAssertEqual(rest(try made("09:00", "17:00", until: "2026-12-24T08:00:00.000Z")), [], "before the window, whose own start shields")
        XCTAssertEqual(rest(try made("09:00", "17:00", until: "2026-12-23T11:23:00.000Z")), [], "a day the block is not on")
        XCTAssertEqual(rest(try made("09:00", "17:00", until: "2026-12-24T16:50:00.000Z")), [], "too short for iOS")
        XCTAssertEqual(rest(try made("09:00", "17:00", until: "2026-12-24T11:23:00.000Z", enabled: false)), [])
        XCTAssertEqual(ScheduleSnoozeRules.resumeWindows([block("f", snoozedUntil: "forever")], now: now, timeZone: utc), [])
    }

    func testAWindowWorkedOutAMomentAgoIsStillRegistered() {
        let from = Date(timeIntervalSince1970: 1_800_000_000)
        let minimum = CalendarRules.minimumMinutes * 60
        XCTAssertEqual(CalendarRules.registeredEnd(from: from, end: from.addingTimeInterval(minimum + 600)), from.addingTimeInterval(minimum + 600))
        XCTAssertEqual(CalendarRules.registeredEnd(from: from, end: from.addingTimeInterval(minimum - 0.2)), from.addingTimeInterval(minimum))
        XCTAssertNil(CalendarRules.registeredEnd(from: from, end: from.addingTimeInterval(minimum - 120)))
    }

    func testARunningCalendarWindowKeepsTheScheduleShield() {
        func inputs(_ calendarActive: Bool) -> ShieldSync.Inputs {
            BlockerRules.blockerInputs(BlockerRules.Input(
                tasks: [], dailies: [], scheduledBlocks: [], focusSession: nil, emergencyPass: nil,
                enabled: true, today: "2026-12-21", now: monday10, calendarActive: calendarActive
            ))
        }
        XCTAssertTrue(ShieldSync.desiredShields(inputs(true)).schedule)
        XCTAssertFalse(ShieldSync.desiredShields(inputs(false)).schedule)
    }

    func testWhatIsRegisteredAndWhatTheMonitorReads() {
        let end = monday10.addingTimeInterval(86400)
        let blocks = [block("a"), block("b", snoozedUntil: ScheduleSnooze.until(end).storedText), block("c", snoozedUntil: "forever"), block("d", enabled: false)]
        XCTAssertEqual(blocks.map(ScheduleSnoozeRules.registers), [true, true, false, false])
        XCTAssertEqual(ScheduleSnoozeRules.monitorSnoozes(blocks, now: monday10), ["b": end.timeIntervalSince1970])
        XCTAssertEqual(ScheduleSnoozeRules.monitorSnoozes(blocks, now: end), [:], "a break that is over is left out")

        TaskLockShared.saveSnoozedBlocks(["b": end.timeIntervalSince1970])
        XCTAssertEqual(TaskLockShared.blockId(fromActivityName: TaskLockShared.schedActivityName(for: "b", day: 2)), "b")
        XCTAssertNil(TaskLockShared.blockId(fromActivityName: "tasklock.daily"))
        XCTAssertTrue(TaskLockShared.blockSnoozed(activityName: TaskLockShared.schedActivityName(for: "b", day: 2), at: monday10))
        XCTAssertFalse(TaskLockShared.blockSnoozed(activityName: TaskLockShared.schedActivityName(for: "b", day: 2), at: end))
        XCTAssertFalse(TaskLockShared.blockSnoozed(activityName: TaskLockShared.schedActivityName(for: "a", day: 2), at: monday10))
        TaskLockShared.saveSnoozedBlocks([:])
        XCTAssertEqual(TaskLockShared.loadSnoozedBlocks(), [:])
    }

    func testABlockOnABreakHasNoReminders() {
        func planned(_ blocks: [ScheduledBlock]) -> Int {
            ReminderRules.plan(ReminderRules.Input(dailies: [], hasOpenLockTonight: false, emergencyPassExpiresAt: nil, now: monday10, preferences: .allOn, schedules: blocks)).count
        }
        XCTAssertEqual(planned([block(snoozedUntil: "forever")]), planned([]))
        XCTAssertGreaterThan(planned([block()]), planned([]))
    }

    @MainActor
    func testTheDeleteOffersABreakFirst() {
        var applied: [BlockerRules.ScheduleAction] = []
        let now = monday10
        let flow = ScheduleSnoozeFlow(now: { now })
        flow.apply = { applied.append($0) }
        flow.askDelete("b1")
        XCTAssertEqual(flow.deletionOffer, "b1")
        XCTAssertTrue(applied.isEmpty, "nothing deleted before the answer")
        flow.chooseSnooze()
        XCTAssertEqual(flow.picking, "b1")
        flow.duration = .days(2)
        flow.confirm()
        XCTAssertEqual(applied, [.snooze(id: "b1", snooze: .until(now.addingTimeInterval(2 * 86400)))])
        XCTAssertEqual(flow.confirmed, .until(now.addingTimeInterval(2 * 86400)))
        flow.askDelete("b2")
        flow.deleteAnyway()
        XCTAssertEqual(applied.last, .delete(id: "b2"))
        flow.unsnooze("b1")
        XCTAssertEqual(applied.last, .snooze(id: "b1", snooze: nil))
    }
}

// MARK: - Prevent uninstall while blocking (P3-20)

final class UninstallLockTests: AppGroupTestCase {
    private let suite = "test.tasklock.uninstall-lock"
    private var defaults: UserDefaults!
    private var store: PersistedStore!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        TaskLockShared.saveUninstallLock(false)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        TaskLockShared.saveUninstallLock(false)
        super.tearDown()
    }

    func testOffUnlessStoredTrue() throws {
        XCTAssertFalse(UninstallLock.read(in: store), "absent: every install before P3-20")
        for raw in ["false", "null", "\"yes\"", "1"] {
            try store.setText(raw, forKey: StoredKey.uninstallLock.rawKey, origin: .native)
            XCTAssertFalse(UninstallLock.read(in: store), raw)
        }
        try store.setText(try TaskLockFixture.text("tl_uninstall_lock"), forKey: StoredKey.uninstallLock.rawKey, origin: .native)
        XCTAssertTrue(UninstallLock.read(in: store))
    }

    func testSwitchingOffIsRefusedWhileAShieldIsUp() {
        XCTAssertTrue(UninstallLock.canChange(from: false, to: true, shieldUp: true), "on is always allowed")
        XCTAssertFalse(UninstallLock.canChange(from: true, to: false, shieldUp: true))
        XCTAssertTrue(UninstallLock.canChange(from: true, to: false, shieldUp: false))
    }

    @MainActor
    func testTheSwitchStoresReportsAndRefuses() throws {
        XCTAssertEqual(try UninstallLock.set(true, in: store)?.props["enabled"], .bool(true))
        XCTAssertNil(try UninstallLock.set(true, in: store), "no change, no event")

        var shieldUp = true
        let telemetry = Telemetry(store: store, identityDefaults: defaults, makeTransport: { FakeCaptureTransport() })
        let model = UninstallLockModel(store: store, telemetry: telemetry, premium: { true }, showPaywall: { XCTFail("a subscriber sees no paywall") }, shieldUp: { shieldUp })
        XCTAssertTrue(model.isOn)
        XCTAssertTrue(model.locked)
        model.set(false)
        XCTAssertTrue(model.refused)
        XCTAssertTrue(UninstallLock.read(in: store), "refused: still on")
        shieldUp = false
        model.set(false)
        XCTAssertFalse(UninstallLock.read(in: store))
        XCTAssertFalse(model.isOn)
    }

    @MainActor
    func testWithoutPremiumTheSwitchOpensThePaywallAndTheLockLetsGo() throws {
        var premium: Bool? = false
        var paywalls = 0
        let telemetry = Telemetry(store: store, identityDefaults: defaults, makeTransport: { FakeCaptureTransport() })
        let model = UninstallLockModel(store: store, telemetry: telemetry, premium: { premium }, showPaywall: { paywalls += 1 }, shieldUp: { true })
        XCTAssertFalse(model.allowed)
        model.set(true)
        XCTAssertEqual(paywalls, 1)
        XCTAssertFalse(model.isOn)
        XCTAssertFalse(UninstallLock.read(in: store), "nothing stored")

        premium = true
        model.set(true)
        XCTAssertTrue(model.isOn)
        XCTAssertEqual(paywalls, 1)
        // Premium lapsed: off on screen and not holding, the setting kept.
        premium = false
        model.refresh()
        XCTAssertFalse(model.isOn)
        XCTAssertFalse(model.locked)
        XCTAssertTrue(UninstallLock.read(in: store))
        // Not answered yet, at launch: as stored.
        premium = nil
        model.refresh()
        XCTAssertTrue(model.isOn)
    }

    func testTheLockHoldsOnlyWithPremium() {
        XCTAssertTrue(UninstallLock.holds(stored: true, premium: true, before: false))
        XCTAssertFalse(UninstallLock.holds(stored: true, premium: false, before: true))
        XCTAssertFalse(UninstallLock.holds(stored: false, premium: true, before: true))
        XCTAssertTrue(UninstallLock.holds(stored: true, premium: nil, before: true), "not answered: what held last")
        XCTAssertFalse(UninstallLock.holds(stored: true, premium: nil, before: false))
    }

    func testTheMonitorsCopyFollowsTheSetting() {
        XCTAssertFalse(TaskLockShared.uninstallLockWanted())
        TaskLockShared.saveUninstallLock(true)
        XCTAssertTrue(TaskLockShared.uninstallLockWanted())
        // Off removes the copy: a reset or a switch-off leaves nothing for the monitor to apply.
        TaskLockShared.saveUninstallLock(false)
        XCTAssertNil(TaskLockShared.defaults?.object(forKey: TaskLockShared.uninstallLockKey))
    }
}
