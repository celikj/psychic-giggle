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
        let habit = Habit(id: "h", title: "Walk", emoji: "", completedDates: ["2026-12-01"], color: "#fff", targetDays: [0, 1, 2, 3, 4, 5, 6])
        let model = ItemStatsModel(habit: habit, today: "2026-12-07", isPremium: false, paywall: paywall, premiumNow: { premium })
        XCTAssertEqual(model.icon, "🎯")
        XCTAssertEqual(model.month, "2026-12")
        XCTAssertFalse(model.canGoNext)
        XCTAssertEqual(model.stats.totalCompleted, 1)

        // Free: previous stays on the month and shows the note; See Premium asks with the item's kind.
        model.previous()
        XCTAssertEqual(model.month, "2026-12")
        XCTAssertTrue(model.showsUpsell)
        model.seePremium()
        XCTAssertEqual(paywall.itemTypes, ["habit"])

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
/// `src/lib/__fixtures__/item-rules.json`, generated from the TypeScript by
/// scripts/gen-fixtures.mjs. In this file rather than one of its own: a new
/// test file needs the project file, which P3-02's phase B leaves alone.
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
