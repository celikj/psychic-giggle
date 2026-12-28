import Foundation

public enum StatsRules {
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

    public static func shiftMonth(_ month: String, by offset: Int) -> String? {
        guard monthRange(month) != nil else { return nil }
        let parts = month.split(separator: "-")
        guard let year = Int(parts[0]), let m = Int(parts[1]) else { return nil }
        let index = year * 12 + (m - 1) + offset
        let (y, r) = (index / 12, index % 12)
        return String(format: "%04d-%02d", y, r + 1)
    }

    public static func month(of day: String) -> String { String(day.prefix(7)) }

    public struct DayStat: Equatable {
        public let date: String
        public let completed: Bool
        public let frozen: Bool
        public let rate: Double

        public init(date: String, completed: Bool, frozen: Bool, rate: Double) {
            self.date = date
            self.completed = completed
            self.frozen = frozen
            self.rate = rate
        }
    }

    public struct MonthStats: Equatable {
        public let month: String
        public let days: [DayStat]
        public let completionRate: Double
        public let bestStreak: Int
        public let bestWeekday: Int
        public let totalCompleted: Int
        public let totalDue: Int
    }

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

    public static func percent(completed: Int, due: Int) -> Int {
        guard due > 0, completed >= 0 else { return 0 }
        return (200 * completed + due) / (2 * due)
    }

    public enum CellState: String, Equatable {
        case done, frozen, none
    }

    public struct Heatmap: Equatable {
        public let leading: Int
        public let days: [HeatmapDay]
    }

    public struct HeatmapDay: Equatable, Identifiable {
        public let date: String
        public let state: CellState
        public var id: String { date }
    }

    public static func heatmap(_ stats: MonthStats) -> Heatmap {
        guard let first = stats.days.first, let n = ItemRules.dayNumber(first.date) else { return Heatmap(leading: 0, days: []) }
        return Heatmap(
            leading: ItemRules.weekday(n),
            days: stats.days.map { HeatmapDay(date: $0.date, state: $0.completed ? .done : ($0.frozen ? .frozen : .none)) }
        )
    }

    public struct Navigation: Equatable {
        public var month: String
        public var showUpsell: Bool

        public init(month: String, showUpsell: Bool = false) {
            self.month = month
            self.showUpsell = showUpsell
        }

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
            guard let month = shiftMonth(state.month, by: 1), month <= StatsRules.month(of: today) else { return state }
            next.month = month
        case .dismissUpsell:
            next.showUpsell = false
        }
        return next
    }

    public static func isCurrentMonth(_ month: String, today: String) -> Bool {
        month == StatsRules.month(of: today)
    }

    public enum Dot: String, Equatable {
        case done, tasks, none
    }

    public struct StripCell: Equatable {
        public let isSelected: Bool
        public let isToday: Bool
        public let isFuture: Bool
        public let dot: Dot
    }

    public static func stripCell(date: String, selected: String, today: String, completed: Set<String>, withTasks: Set<String>) -> StripCell {
        StripCell(
            isSelected: date == selected,
            isToday: date == today,
            isFuture: date > today,
            dot: completed.contains(date) ? .done : (withTasks.contains(date) ? .tasks : .none)
        )
    }

    public struct WeekDay: Equatable {
        public let date: String
        public let tasks: Int
        public let dailies: Int
        public let habits: Int
        public let total: Int
    }

    public struct Weekly: Equatable {
        public let days: [WeekDay]
        public let totalCompletions: Int
        public let bestStreak: Int
        public let activeDays: Int
    }

    public static func last7Days(today: String) -> [String] {
        guard let t = ItemRules.dayNumber(today) else { return [] }
        return (0..<7).map { ItemRules.dayKey(t - 6 + $0) }
    }

    static func weekDay(_ date: String, tasks: [ToDo], dailies: [Daily], habits: [Habit]) -> WeekDay {
        let t = tasks.filter { $0.date == date && $0.completed }.count
        let d = dailies.filter { ($0.completedDates ?? []).contains(date) }.count
        let h = habits.filter { ($0.completedDates ?? []).contains(date) }.count
        return WeekDay(date: date, tasks: t, dailies: d, habits: h, total: t + d + h)
    }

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

    public enum Insight: Equatable {
        case moreThanLastWeek(thisWeek: Int, lastWeek: Int)
        case fewerThanLastWeek(thisWeek: Int, lastWeek: Int)
        case bestDay(weekday: Int, total: Int)
        case freshStart
    }

    public static func insight(tasks: [ToDo], dailies: [Daily], habits: [Habit], today: String) -> Insight? {
        guard let t = ItemRules.dayNumber(today) else { return nil }
        let thisWeek = (0..<7).map { weekDay(ItemRules.dayKey(t - 6 + $0), tasks: tasks, dailies: dailies, habits: habits) }
        let thisTotal = thisWeek.reduce(0) { $0 + $1.total }
        let lastTotal = (0..<7).reduce(0) { $0 + weekDay(ItemRules.dayKey(t - 13 + $1), tasks: tasks, dailies: dailies, habits: habits).total }
        if thisTotal == 0 { return .freshStart }
        if lastTotal > 0, thisTotal > lastTotal { return .moreThanLastWeek(thisWeek: thisTotal, lastWeek: lastTotal) }
        if lastTotal > 0, thisTotal < lastTotal { return .fewerThanLastWeek(thisWeek: thisTotal, lastWeek: lastTotal) }
        var best = thisWeek[0]
        for day in thisWeek where day.total >= best.total { best = day }
        guard let number = ItemRules.dayNumber(best.date) else { return nil }
        return .bestDay(weekday: ItemRules.weekday(number), total: best.total)
    }

    public static func barHeightPercent(total: Int, max tallest: Int) -> Double? {
        guard total > 0 else { return nil }
        return Swift.max(8, Double(total) / Double(Swift.max(1, tallest)) * 100)
    }
}
