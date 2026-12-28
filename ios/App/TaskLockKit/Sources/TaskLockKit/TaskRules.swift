import Foundation

public enum TaskRules {
    public static let newTaskPriority = Priority.medium

    public static let freeLockingTasksPerDay = 1

    public enum Action: Equatable {
        case add(id: String, title: String, isLocking: Bool, date: String, source: String, userSet: Bool)
        case edit(id: String, title: String, isLocking: Bool)
        case toggle(id: String)
        case complete(id: String)
        case delete(id: String)
        case undoDelete(ToDo)
        case moveToToday(id: String, today: String)
        case moveAllOverdue(today: String)
        case reorder(ids: [String])
    }

    public struct Event: Equatable {
        public let event: TelemetryEvent
        public let props: [String: TelemetryProp]
    }

    public struct FirstLocking: Equatable {
        public let source: String
        public let userSet: Bool
    }

    public struct Result: Equatable {
        public let tasks: [ToDo]
        public let events: [Event]
        public let firstLocking: FirstLocking?
        public let deleted: ToDo?

        init(tasks: [ToDo], events: [Event] = [], firstLocking: FirstLocking? = nil, deleted: ToDo? = nil) {
            self.tasks = tasks
            self.events = events
            self.firstLocking = firstLocking
            self.deleted = deleted
        }
    }

    private static func flag(_ value: Bool) -> TelemetryProp { .string(value ? "true" : "false") }

    private static let trimmedByTrim: CharacterSet = {
        var set = CharacterSet(charactersIn: "\u{09}\u{0A}\u{0B}\u{0C}\u{0D}\u{20}\u{A0}\u{1680}")
        set.insert(charactersIn: "\u{2000}"..."\u{200A}")
        set.insert(charactersIn: "\u{2028}\u{2029}\u{202F}\u{205F}\u{3000}\u{FEFF}")
        return set
    }()

    public static func cleanTitle(_ title: String) -> String {
        trimmed(title)
    }

    static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: trimmedByTrim)
    }

    public static func strictModeRefuses(_ task: ToDo, strictActive: Bool) -> Bool {
        strictActive && task.isLocking && !task.completed
    }

    public static func apply(_ tasks: [ToDo], _ action: Action) -> Result {
        let same = Result(tasks: tasks)
        func find(_ id: String) -> ToDo? { tasks.first { $0.id == id } }

        switch action {
        case let .add(id, title, isLocking, date, source, userSet):
            let clean = cleanTitle(title)
            guard !clean.isEmpty, find(id) == nil else { return same }
            let task = ToDo(id: id, title: clean, completed: false, date: date, priority: newTaskPriority, isLocking: isLocking)
            return Result(
                tasks: tasks + [task],
                events: [Event(event: .addTask, props: ["isLocking": flag(isLocking), "source": .string(source)])],
                firstLocking: isLocking ? FirstLocking(source: source, userSet: userSet) : nil
            )
        case let .edit(id, title, isLocking):
            let clean = cleanTitle(title)
            guard let before = find(id), !clean.isEmpty else { return same }
            return Result(
                tasks: tasks.map { $0.id == id ? with($0) { $0.title = clean; $0.isLocking = isLocking } : $0 },
                events: [Event(event: .itemEdited, props: ["type": .string("task"), "is_locking": .bool(isLocking), "locking_changed": .bool(before.isLocking != isLocking)])]
            )
        case let .toggle(id):
            guard let before = find(id) else { return same }
            let event = before.completed
                ? Event(event: .itemUnchecked, props: ["type": .string("task"), "is_locking": .bool(before.isLocking)])
                : Event(event: .completeTask, props: ["isLocking": flag(before.isLocking)])
            return Result(tasks: tasks.map { $0.id == id ? with($0) { $0.completed.toggle() } : $0 }, events: [event])
        case let .complete(id):
            guard let before = find(id), !before.completed else { return same }
            return Result(
                tasks: tasks.map { $0.id == id ? with($0) { $0.completed = true } : $0 },
                events: [Event(event: .completeTask, props: ["isLocking": flag(before.isLocking)])]
            )
        case let .delete(id):
            guard let before = find(id) else { return same }
            return Result(
                tasks: tasks.filter { $0.id != id },
                events: [Event(event: .itemDeleted, props: ["type": .string("task"), "is_locking": .bool(before.isLocking)])],
                deleted: before
            )
        case let .undoDelete(task):
            guard find(task.id) == nil else { return same }
            return Result(
                tasks: tasks + [task],
                events: [Event(event: .itemDeleteUndone, props: ["type": .string("task"), "is_locking": .bool(task.isLocking)])]
            )
        case let .moveToToday(id, today):
            guard let before = find(id), before.date != today else { return same }
            return Result(tasks: tasks.map { $0.id == id ? with($0) { $0.date = today } : $0 })
        case let .moveAllOverdue(today):
            guard !overdue(tasks, today: today).isEmpty else { return same }
            return Result(tasks: tasks.map { !$0.completed && $0.date < today ? with($0) { $0.date = today } : $0 })
        case let .reorder(ids):
            return Result(tasks: reorder(tasks, ids: ids))
        }
    }

    public static func apply(_ action: Action, to store: PersistedStore) throws -> Result {
        var result = Result(tasks: [])
        try store.updateList(ToDo.self, for: .tasks) { stored in
            result = apply(stored, action)
            stored = result.tasks
        }
        return result
    }

    private static func with(_ task: ToDo, _ change: (inout ToDo) -> Void) -> ToDo {
        var copy = task
        change(&copy)
        return copy
    }

    public static func overdue(_ tasks: [ToDo], today: String) -> [ToDo] {
        tasks.enumerated()
            .filter { !$0.element.completed && $0.element.date < today }
            .sorted { $0.element.date != $1.element.date ? $0.element.date < $1.element.date : $0.offset < $1.offset }
            .map(\.element)
    }

    public static func reorder(_ tasks: [ToDo], ids orderedIds: [String]) -> [ToDo] {
        var seen = Set<String>()
        let ids = orderedIds.filter { seen.insert($0).inserted }
        let named = Set(ids)
        var stored: [String: Int] = [:]
        for task in tasks where named.contains(task.id) { stored[task.id, default: 0] += 1 }
        if stored.values.contains(where: { $0 > 1 }) { return tasks }
        var queue = ids.compactMap { id in tasks.first { $0.id == id } }[...]
        return tasks.map { task in
            guard named.contains(task.id), let next = queue.popFirst() else { return task }
            return next
        }
    }

    public static func orderForList(_ tasks: [ToDo]) -> [ToDo] {
        let open = tasks.filter { !$0.completed }
        return open.filter(\.isLocking) + open.filter { !$0.isLocking } + tasks.filter(\.completed)
    }

    public static func completedDates(_ tasks: [ToDo]) -> Set<String> {
        var totals: [String: (total: Int, done: Int)] = [:]
        for task in tasks {
            let current = totals[task.date] ?? (0, 0)
            totals[task.date] = (current.total + 1, current.done + (task.completed ? 1 : 0))
        }
        return Set(totals.filter { $0.value.total > 0 && $0.value.done == $0.value.total }.keys)
    }

    public static func openLockingTasks(_ tasks: [ToDo], on date: String) -> Int {
        tasks.filter { $0.date == date && $0.isLocking && !$0.completed }.count
    }

    public static func canAddLockingTask(_ tasks: [ToDo], date: String, isPremium: Bool) -> Bool {
        isPremium || openLockingTasks(tasks, on: date) < freeLockingTasksPerDay
    }

    public static func canMakeTaskLocking(_ tasks: [ToDo], taskId: String, date: String, isPremium: Bool) -> Bool {
        if isPremium { return true }
        if let existing = tasks.first(where: { $0.id == taskId }), existing.isLocking, existing.date == date { return true }
        return openLockingTasks(tasks, on: date) < freeLockingTasksPerDay
    }

    public struct LockState: Equatable {
        public let dueDailyIds: [String]
        public let gatingDailyIds: [String]
        public let nextGateId: String?
        public let lockingTaskIdsToday: [String]
        public let lockingLeft: Int
        public let allLockingDone: Bool
        public let hasLockingToday: Bool
    }

    static func minutes(_ time: String) -> Double? {
        let parts = time.split(separator: ":", omittingEmptySubsequences: false)
        func number(_ part: Substring) -> Double? {
            let text = part.trimmingCharacters(in: trimmedByTrim)
            if text.isEmpty { return 0 }
            guard let value = Double(text), value.isFinite else { return nil }
            return value
        }
        guard parts.count >= 2, let h = number(parts[0]), let m = number(parts[1]) else { return nil }
        return h * 60 + m
    }

    public static func lockState(tasks: [ToDo], dailies: [Daily], today: String, weekday: Int, nowMinutes: Int) -> LockState {
        let due = dailies.filter { $0.targetDays.contains(weekday) }
        let open = due.filter { $0.isLocking && !($0.completedDates ?? []).contains(today) }
        let now = Double(nowMinutes)
        let gating = open.filter { daily in
            guard let time = daily.time, !time.isEmpty else { return true }
            guard let start = minutes(time) else { return false }
            return now >= start
        }
        let upcoming = open
            .compactMap { daily -> (Daily, Double)? in
                guard let time = daily.time, !time.isEmpty, let start = minutes(time), now < start else { return nil }
                return (daily, start)
            }
            .enumerated()
            .sorted { $0.element.1 != $1.element.1 ? $0.element.1 < $1.element.1 : $0.offset < $1.offset }
            .map(\.element.0)
        let lockingTasks = tasks.filter { $0.date == today && $0.isLocking }
        let left = lockingTasks.filter { !$0.completed }.count + gating.count
        return LockState(
            dueDailyIds: due.map(\.id),
            gatingDailyIds: gating.map(\.id),
            nextGateId: upcoming.first?.id,
            lockingTaskIdsToday: lockingTasks.map(\.id),
            lockingLeft: left,
            allLockingDone: left == 0,
            hasLockingToday: !lockingTasks.isEmpty || due.contains(where: \.isLocking)
        )
    }

    public struct StrictState: Equatable {
        public let isActive: Bool
        public let canToggleBlocker: Bool
        public let canDeleteLockingItem: Bool
        public let canRemoveLocking: Bool
        public let canUseEmergencyPass: Bool
    }

    public static func strictState(strictEnabled: Bool, lock: LockState, emergencyUsedToday: Bool) -> StrictState {
        let active = strictEnabled && !lock.allLockingDone && lock.hasLockingToday
        return StrictState(
            isActive: active,
            canToggleBlocker: !active,
            canDeleteLockingItem: !active,
            canRemoveLocking: !active,
            canUseEmergencyPass: !emergencyUsedToday
        )
    }
}

extension TaskRules.Action: Decodable {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        guard let type = try c.optional("type", as: String.self) else {
            throw DecodingError.dataCorruptedError(forKey: AnyKey("type"), in: c, debugDescription: "a task action needs a type")
        }
        switch type {
        case "add":
            self = .add(
                id: try c.required("id"), title: try c.required("title"), isLocking: try c.required("isLocking"),
                date: try c.required("date"), source: try c.required("source"), userSet: try c.required("userSet")
            )
        case "edit":
            self = .edit(id: try c.required("id"), title: try c.required("title"), isLocking: try c.required("isLocking"))
        case "toggle":
            self = .toggle(id: try c.required("id"))
        case "complete":
            self = .complete(id: try c.required("id"))
        case "delete":
            self = .delete(id: try c.required("id"))
        case "undo_delete":
            self = .undoDelete(try c.required("task", as: ToDo.self))
        case "move_to_today":
            self = .moveToToday(id: try c.required("id"), today: try c.required("today"))
        case "move_all_overdue":
            self = .moveAllOverdue(today: try c.required("today"))
        case "reorder":
            self = .reorder(ids: try c.required("ids", as: [String].self))
        default:
            throw DecodingError.dataCorruptedError(forKey: AnyKey("type"), in: c, debugDescription: "not a task action this build knows")
        }
    }
}

extension Telemetry {
    public func track(_ result: TaskRules.Result) {
        for event in result.events { track(event.event, event.props.mapValues { Optional($0) }) }
        if let first = result.firstLocking,
           trackOnce(.firstBlockCreated, ["type": .string("task"), "source": .string(first.source), "user_set": .bool(first.userSet)]) {
            rememberFirstLocking(userSet: first.userSet)
        }
    }
}
