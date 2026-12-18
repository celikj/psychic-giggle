import Foundation

/// The stats' pure rules (roadmap P3-03, docs/research/native-stats-plan.md):
/// ports of `computeItemMonthlyStats` (src/lib/monthlyStats.ts), the month
/// navigation of `ItemStatsModal.tsx`, the grid of `MonthlyCalendarHeatmap.tsx`,
/// the cells of `CalendarStrip.tsx` and `computeWeeklyStats` with
/// `computeLast7Days` (src/lib/storeLogic.ts). Held to
/// `src/lib/__fixtures__/stats.json`, generated from the TypeScript.
///
/// Days are local `YYYY-MM-DD` keys and months `YYYY-MM`; the arithmetic is on
/// `ItemRules`' calendar day numbers, so no time zone or daylight saving change
/// can drop or repeat a day.
public enum StatsRules {
    // MARK: Months

    /// The month's first day number and its length, or nil for a month the web layer cannot read.
    static func monthRange(_ month: String) -> (first: Int, count: Int)? {
        let parts = month.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0].count == 4, (1...2).contains(parts[1].count),
              parts.allSatisfy({ $0.allSatisfy { $0.isASCII && $0.isNumber } }),
              let year = Int(parts[0]), let m = Int(parts[1]), (1...12).contains(m),
              let first = ItemRules.dayNumber(String(format: "%04d-%02d-01", year, m)),
              let next = ItemRules.dayNumber(m == 12 ? String(format: "%04d-01-01", year + 1) : String(format: "%04d-%02d-01", year, m + 1))
        else { return nil }
        return (first, next - first)
    }

    /// The month `by` months after `month` (before, when negative), as `YYYY-MM`; nil for a month that cannot be read.
    public static func shiftMonth(_ month: String, by offset: Int) -> String? {
        guard monthRange(month) != nil else { return nil }
        let parts = month.split(separator: "-")
        guard let year = Int(parts[0]), let m = Int(parts[1]) else { return nil }
        let index = year * 12 + (m - 1) + offset
        let (y, r) = (index / 12, index % 12)
        return String(format: "%04d-%02d", y, r + 1)
    }

    /// The month of a day: its first seven characters, as `today.substring(0, 7)`.
    public static func month(of day: String) -> String { String(day.prefix(7)) }

    // MARK: An item's month (monthlyStats.ts)

    public struct DayStat: Equatable {
        /// `YYYY-MM-DD`.
        public let date: String
        public let completed: Bool
        public let frozen: Bool
        /// 1 done, 0.5 frozen, 0 otherwise.
        public let rate: Double

        public init(date: String, completed: Bool, frozen: Bool, rate: Double) {
            self.date = date
            self.completed = completed
            self.frozen = frozen
            self.rate = rate
        }
    }

    public struct MonthStats: Equatable {
        /// `YYYY-MM`.
        public let month: String
        public let days: [DayStat]
        public let completionRate: Double
        public let bestStreak: Int
        /// 0 for Sunday.
        public let bestWeekday: Int
        public let totalCompleted: Int
        public let totalDue: Int
    }

    /// `computeItemMonthlyStats`. Dailies and habits both carry `targetDays`, so both are due on those weekdays.
    public static func itemMonth(targetDays: [Int], completed: [String]?, frozen: [String]?, month: String) -> MonthStats {
        let done = Set(completed ?? []), kept = Set(frozen ?? []), due = Set(targetDays)
        var totalDue = 0, totalCompleted = 0, run = 0, bestStreak = 0
        var counts = [Int](repeating: 0, count: 7), completions = [Int](repeating: 0, count: 7)
        var days: [DayStat] = []
        if let range = monthRange(month) {
            for n in range.first..<(range.first + range.count) {
                let key = ItemRules.dayKey(n), weekday = ItemRules.weekday(n)
                let isDone = done.contains(key), isFrozen = kept.contains(key)
                if due.contains(weekday) {
                    totalDue += 1
                    counts[weekday] += 1
                    if isDone {
                        totalCompleted += 1
                        completions[weekday] += 1
                        run += 1
                        bestStreak = max(bestStreak, run)
                    } else if !isFrozen {
                        run = 0
                    }
                } else if isDone {
                    // Done on a day it is not due: counted as done, not as due.
                    totalCompleted += 1
                    counts[weekday] += 1
                    completions[weekday] += 1
                    run += 1
                    bestStreak = max(bestStreak, run)
                }
                days.append(DayStat(date: key, completed: isDone, frozen: isFrozen, rate: isDone ? 1 : (isFrozen ? 0.5 : 0)))
            }
        }
        var bestWeekday = 0, bestRate = -1.0
        for i in 0..<7 {
            let rate = counts[i] == 0 ? 0 : Double(completions[i]) / Double(counts[i])
            if rate > bestRate {
                bestRate = rate
                bestWeekday = i
            }
        }
        return MonthStats(
            month: month,
            days: days,
            completionRate: totalDue == 0 ? 0 : Double(totalCompleted) / Double(totalDue),
            bestStreak: bestStreak,
            bestWeekday: bestWeekday,
            totalCompleted: totalCompleted,
            totalDue: totalDue
        )
    }

    public static func itemMonth(_ daily: Daily, month: String) -> MonthStats {
        itemMonth(targetDays: daily.targetDays, completed: daily.completedDates, frozen: daily.frozenDates, month: month)
    }

    public static func itemMonth(_ habit: Habit, month: String) -> MonthStats {
        itemMonth(targetDays: habit.targetDays, completed: habit.completedDates, frozen: habit.frozenDates, month: month)
    }

    /// The whole percentage `formatPercent(completionRate * 100)` shows: done / due rounded half away from zero, in integers. 0 with nothing due.
    public static func percent(completed: Int, due: Int) -> Int {
        guard due > 0, completed >= 0 else { return 0 }
        return (200 * completed + due) / (2 * due)
    }

    // MARK: The heatmap (MonthlyCalendarHeatmap.tsx)

    public enum CellState: String, Equatable {
        case done, frozen, none
    }

    public struct Heatmap: Equatable {
        /// Blank cells before the 1st: its weekday, 0 for Sunday. 0 when the month has no days.
        public let leading: Int
        public let days: [HeatmapDay]
    }

    public struct HeatmapDay: Equatable, Identifiable {
        public let date: String
        public let state: CellState
        public var id: String { date }
    }

    /// Done wins over frozen; a day not due looks like a missed one.
    public static func heatmap(_ stats: MonthStats) -> Heatmap {
        guard let first = stats.days.first, let n = ItemRules.dayNumber(first.date) else { return Heatmap(leading: 0, days: []) }
        return Heatmap(
            leading: ItemRules.weekday(n),
            days: stats.days.map { HeatmapDay(date: $0.date, state: $0.completed ? .done : ($0.frozen ? .frozen : .none)) }
        )
    }

    // MARK: Month navigation (ItemStatsModal.tsx)

    public struct Navigation: Equatable {
        /// The month shown, `YYYY-MM`.
        public var month: String
        /// The past-months note, after a free user asked for one.
        public var showUpsell: Bool

        public init(month: String, showUpsell: Bool = false) {
            self.month = month
            self.showUpsell = showUpsell
        }

        /// It opens on today's month.
        public static func opening(today: String) -> Navigation {
            Navigation(month: StatsRules.month(of: today))
        }
    }

    public enum NavigationAction: Equatable {
        case previous(isPremium: Bool)
        case next(today: String)
        case dismissUpsell
    }

    public static func navigate(_ state: Navigation, _ action: NavigationAction) -> Navigation {
        var next = state
        switch action {
        case let .previous(isPremium):
            guard isPremium else {
                next.showUpsell = true
                return next
            }
            if let month = shiftMonth(state.month, by: -1) { next.month = month }
        case let .next(today):
            // Never past today's month.
            guard let month = shiftMonth(state.month, by: 1), month <= StatsRules.month(of: today) else { return state }
            next.month = month
        case .dismissUpsell:
            next.showUpsell = false
        }
        return next
    }

    /// Next is disabled on today's month.
    public static func isCurrentMonth(_ month: String, today: String) -> Bool {
        month == StatsRules.month(of: today)
    }

    // MARK: The calendar strip (CalendarStrip.tsx)

    public enum Dot: String, Equatable {
        case done, tasks, none
    }

    public struct StripCell: Equatable {
        public let isSelected: Bool
        public let isToday: Bool
        public let isFuture: Bool
        public let dot: Dot
    }

    /// Done wins over has to-dos.
    public static func stripCell(date: String, selected: String, today: String, completed: Set<String>, withTasks: Set<String>) -> StripCell {
        StripCell(
            isSelected: date == selected,
            isToday: date == today,
            isFuture: date > today,
            dot: completed.contains(date) ? .done : (withTasks.contains(date) ? .tasks : .none)
        )
    }

    // MARK: The weekly card (storeLogic.ts)

    public struct WeekDay: Equatable {
        public let date: String
        public let tasks: Int
        public let dailies: Int
        public let habits: Int
        public let total: Int
    }

    public struct Weekly: Equatable {
        /// Oldest first, ending today.
        public let days: [WeekDay]
        public let totalCompletions: Int
        /// The highest current streak over every daily and habit.
        public let bestStreak: Int
        /// Days with at least one completion.
        public let activeDays: Int
    }

    /// `computeLast7Days`: the seven days ending `today`, oldest first. Empty when `today` cannot be read.
    public static func last7Days(today: String) -> [String] {
        guard let t = ItemRules.dayNumber(today) else { return [] }
        return (0..<7).map { ItemRules.dayKey(t - 6 + $0) }
    }

    /// One day's completions: to-dos dated that day and done, dailies and habits checked that day.
    static func weekDay(_ date: String, tasks: [ToDo], dailies: [Daily], habits: [Habit]) -> WeekDay {
        let t = tasks.filter { $0.date == date && $0.completed }.count
        let d = dailies.filter { ($0.completedDates ?? []).contains(date) }.count
        let h = habits.filter { ($0.completedDates ?? []).contains(date) }.count
        return WeekDay(date: date, tasks: t, dailies: d, habits: h, total: t + d + h)
    }

    /// `computeWeeklyStats`.
    public static func weekly(tasks: [ToDo], dailies: [Daily], habits: [Habit], today: String) -> Weekly {
        let days = last7Days(today: today).map { weekDay($0, tasks: tasks, dailies: dailies, habits: habits) }
        let streaks = dailies.map { ItemRules.dailyStreak($0, today: today) } + habits.map { ItemRules.habitStreak($0, today: today) }
        return Weekly(
            days: days,
            totalCompletions: days.reduce(0) { $0 + $1.total },
            bestStreak: max(0, streaks.max() ?? 0),
            activeDays: days.filter { $0.total > 0 }.count
        )
    }

    // MARK: The weekly insight (native only; the web layer had none)

    /// The one sentence under the weekly card: how this week compares with the one before, else its best day, else a nudge to start.
    public enum Insight: Equatable {
        /// More done in the last seven days than in the seven before them (the week before had at least one).
        case moreThanLastWeek(thisWeek: Int, lastWeek: Int)
        /// Fewer done than the week before.
        case fewerThanLastWeek(thisWeek: Int, lastWeek: Int)
        /// No week before to compare with, or the same count: the day of this week with the most done (0 = Sunday), the latest of a tie.
        case bestDay(weekday: Int, total: Int)
        /// Nothing done in the last seven days.
        case freshStart
    }

    /// The insight for the seven days ending `today`, against the seven before them. Nil when `today` cannot be read.
    public static func insight(tasks: [ToDo], dailies: [Daily], habits: [Habit], today: String) -> Insight? {
        guard let t = ItemRules.dayNumber(today) else { return nil }
        let thisWeek = (0..<7).map { weekDay(ItemRules.dayKey(t - 6 + $0), tasks: tasks, dailies: dailies, habits: habits) }
        let thisTotal = thisWeek.reduce(0) { $0 + $1.total }
        let lastTotal = (0..<7).reduce(0) { $0 + weekDay(ItemRules.dayKey(t - 13 + $1), tasks: tasks, dailies: dailies, habits: habits).total }
        if thisTotal == 0 { return .freshStart }
        if lastTotal > 0, thisTotal > lastTotal { return .moreThanLastWeek(thisWeek: thisTotal, lastWeek: lastTotal) }
        if lastTotal > 0, thisTotal < lastTotal { return .fewerThanLastWeek(thisWeek: thisTotal, lastWeek: lastTotal) }
        // Oldest first, so the last maximum is the latest day of a tie.
        var best = thisWeek[0]
        for day in thisWeek where day.total >= best.total { best = day }
        guard let number = ItemRules.dayNumber(best.date) else { return nil }
        return .bestDay(weekday: ItemRules.weekday(number), total: best.total)
    }

    /// `barHeightPercent`: a bar's height in percent of the chart's; nil for a day with nothing (the card draws a stub), else at least 8. `tallest` is the highest total, at least 1.
    public static func barHeightPercent(total: Int, max tallest: Int) -> Double? {
        guard total > 0 else { return nil }
        return Swift.max(8, Double(total) / Double(Swift.max(1, tallest)) * 100)
    }
}
