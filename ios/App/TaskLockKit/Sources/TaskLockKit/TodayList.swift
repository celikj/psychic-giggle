import Foundation

public enum TodayItem: Identifiable, Equatable {
    case task(ToDo)
    case daily(Daily)

    public var id: String {
        switch self {
        case .task(let task): return "task-\(task.id)"
        case .daily(let daily): return "daily-\(daily.id)"
        }
    }

    public var isLocking: Bool {
        switch self {
        case .task(let task): return task.isLocking
        case .daily(let daily): return daily.isLocking
        }
    }
}

public enum TodaySectionKind: String, CaseIterable {
    case unlocks
    case others
    case done
    case notScheduled
}

public struct TodayList: Equatable {
    public struct Section: Equatable, Identifiable {
        public let kind: TodaySectionKind
        public let items: [TodayItem]

        public var id: String { kind.rawValue }
    }

    public let sections: [Section]
    public let done: Int
    public let total: Int
    public let lockingDone: Int
    public let lockingTotal: Int

    public var isEmpty: Bool { sections.isEmpty }

    public var unlockFraction: Double {
        if lockingTotal > 0 { return Double(lockingDone) / Double(lockingTotal) }
        return total > 0 ? Double(done) / Double(total) : 0
    }

    public static func make(tasks: [ToDo], dailies: [Daily], day: String, today: String, weekday: Int, lock: TaskRules.LockState) -> TodayList {
        let isToday = day == today
        let dayTasks = TaskRules.orderForList(tasks.filter { $0.date == day })
        let due = isToday ? ItemsFormat.orderDailiesForList(dailies.filter { $0.targetDays.contains(weekday) }) : []
        let gating = Set(lock.gatingDailyIds)
        func isDone(_ daily: Daily) -> Bool { (daily.completedDates ?? []).contains(today) }

        let openTasks = dayTasks.filter { !$0.completed }
        let doneTasks = dayTasks.filter(\.completed)
        let openDailies = due.filter { !isDone($0) }
        let doneDailies = due.filter(isDone)

        let unlocks = openTasks.filter(\.isLocking).map(TodayItem.task) + openDailies.filter { gating.contains($0.id) }.map(TodayItem.daily)
        let others = openTasks.filter { !$0.isLocking }.map(TodayItem.task) + openDailies.filter { !gating.contains($0.id) }.map(TodayItem.daily)
        let finished = doneTasks.map(TodayItem.task) + doneDailies.map(TodayItem.daily)
        let notScheduled = isToday ? dailies.filter { !$0.targetDays.contains(weekday) }.map(TodayItem.daily) : []

        let all: [(TodaySectionKind, [TodayItem])] = [(.unlocks, unlocks), (.others, others), (.done, finished), (.notScheduled, notScheduled)]
        let lockingDone = finished.filter(\.isLocking).count
        return TodayList(
            sections: all.filter { !$0.1.isEmpty }.map { Section(kind: $0.0, items: $0.1) },
            done: finished.count,
            total: unlocks.count + others.count + finished.count,
            lockingDone: lockingDone,
            lockingTotal: lockingDone + unlocks.count
        )
    }
}

public struct TodayLine: Identifiable, Equatable {
    public enum Content: Equatable {
        case header(TodaySectionKind)
        case row(TodayItem, scheduled: Bool, first: Bool, last: Bool)
        case editor(TodayItem)
    }

    public let id: String
    public let content: Content

    public static func lines(_ list: TodayList, editing: Set<String>) -> [TodayLine] {
        list.sections.flatMap { section -> [TodayLine] in
            let header = TodayLine(id: "header-\(section.id)", content: .header(section.kind))
            let rows = section.items.enumerated().map { index, item -> TodayLine in
                if editing.contains(item.id) { return TodayLine(id: item.id, content: .editor(item)) }
                let first = index == 0 || editing.contains(section.items[index - 1].id)
                let last = index == section.items.count - 1 || editing.contains(section.items[index + 1].id)
                return TodayLine(id: item.id, content: .row(item, scheduled: section.kind != .notScheduled, first: first, last: last))
            }
            return [header] + rows
        }
    }
}

public enum FirstCheckTip {
    public static let rounds = 3
    public static let travel: CGFloat = 52

    public static func itemId(_ list: TodayList, tasks: [ToDo], dailies: [Daily]) -> String? {
        guard !tasks.contains(where: \.completed), !dailies.contains(where: { !($0.completedDates ?? []).isEmpty }) else { return nil }
        return list.sections.first { $0.kind == .unlocks }?.items.first { !needsScan($0) }?.id
    }

    private static func needsScan(_ item: TodayItem) -> Bool {
        guard case .daily(let daily) = item else { return false }
        return daily.barcode?.isEmpty == false
    }
}
