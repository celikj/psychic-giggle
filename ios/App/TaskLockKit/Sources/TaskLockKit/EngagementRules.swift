import Foundation

public enum MilestoneKind: String, CaseIterable, Sendable {
    case dayOne = "day_one"
    case streak3 = "streak_3"
    case streak7 = "streak_7"
    case streak14 = "streak_14"
    case streak30 = "streak_30"
    case streak60 = "streak_60"
    case streak100 = "streak_100"
    case tasks1 = "tasks_1"
    case tasks10 = "tasks_10"
    case tasks50 = "tasks_50"
    case tasks100 = "tasks_100"
    case tasks500 = "tasks_500"
    case routines10 = "routines_10"
    case routines100 = "routines_100"
    case routines500 = "routines_500"
    case firstSchedule = "first_schedule"
    case sleepLock = "sleep_lock"
    case calendarLock = "calendar_lock"
    case januaryHat = "january_hat"

    public enum Family: Hashable, Sendable { case start, streak, tasks, routines, setup, season }

    public var family: Family {
        switch self {
        case .dayOne: return .start
        case .streak3, .streak7, .streak14, .streak30, .streak60, .streak100: return .streak
        case .tasks1, .tasks10, .tasks50, .tasks100, .tasks500: return .tasks
        case .routines10, .routines100, .routines500: return .routines
        case .firstSchedule, .sleepLock, .calendarLock: return .setup
        case .januaryHat: return .season
        }
    }

    public var target: Int {
        switch self {
        case .dayOne, .tasks1, .firstSchedule, .sleepLock, .calendarLock, .januaryHat: return 1
        case .streak3: return 3
        case .streak7: return 7
        case .streak14: return 14
        case .streak30: return 30
        case .streak60: return 60
        case .streak100: return 100
        case .tasks10, .routines10: return 10
        case .tasks50: return 50
        case .tasks100, .routines100: return 100
        case .tasks500, .routines500: return 500
        }
    }
}

public struct MilestoneInput: Equatable, Sendable {
    public var streak: Int
    public var tasksDone: Int
    public var routineDays: Int
    public var hasSchedule: Bool
    public var sleepOn: Bool
    public var calendarOn: Bool
    public var januaryVisit: Bool

    public init(streak: Int = 0, tasksDone: Int = 0, routineDays: Int = 0, hasSchedule: Bool = false, sleepOn: Bool = false, calendarOn: Bool = false, januaryVisit: Bool = false) {
        self.streak = streak
        self.tasksDone = tasksDone
        self.routineDays = routineDays
        self.hasSchedule = hasSchedule
        self.sleepOn = sleepOn
        self.calendarOn = calendarOn
        self.januaryVisit = januaryVisit
    }
}

public struct MilestoneProgress: Equatable, Identifiable, Sendable {
    public var kind: MilestoneKind
    public var earnedOn: String?
    public var progress: Int
    public var id: String { kind.rawValue }
    public var earned: Bool { earnedOn != nil }
}

public enum MilestoneRules {
    public static func count(_ kind: MilestoneKind, _ input: MilestoneInput) -> Int {
        switch kind.family {
        case .start: return 1
        case .streak: return input.streak
        case .tasks: return input.tasksDone
        case .routines: return input.routineDays
        case .setup:
            switch kind {
            case .firstSchedule: return input.hasSchedule ? 1 : 0
            case .sleepLock: return input.sleepOn ? 1 : 0
            default: return input.calendarOn ? 1 : 0
            }
        case .season: return input.januaryVisit ? 1 : 0
        }
    }

    public static func newlyEarned(_ input: MilestoneInput, record: [String: String]) -> [MilestoneKind] {
        MilestoneKind.allCases.filter { record[$0.rawValue] == nil && count($0, input) >= $0.target }
    }

    public static func recording(_ kinds: [MilestoneKind], today: String, in record: [String: String]) -> [String: String] {
        var next = record
        for kind in kinds where next[kind.rawValue] == nil { next[kind.rawValue] = today }
        return next
    }

    public static func progress(_ input: MilestoneInput, record: [String: String]) -> [MilestoneProgress] {
        MilestoneKind.allCases.filter { $0.family != .season || record[$0.rawValue] != nil }.map { kind in
            let earnedOn = record[kind.rawValue]
            return MilestoneProgress(kind: kind, earnedOn: earnedOn, progress: earnedOn != nil ? kind.target : min(kind.target, count(kind, input)))
        }
    }

    public static func input(tasks: [ToDo], dailies: [Daily], habits: [Habit], schedules: [ScheduledBlock], sleep: SleepSettings?, calendar: CalendarSettings?, today: String, openedOn: String? = nil) -> MilestoneInput {
        var streak = 0
        for daily in dailies { streak = max(streak, ItemRules.dailyStreak(daily, today: today)) }
        for habit in habits { streak = max(streak, ItemRules.habitStreak(habit, today: today)) }
        let routineDays = dailies.reduce(0) { $0 + ($1.completedDates?.count ?? 0) } + habits.reduce(0) { $0 + ($1.completedDates?.count ?? 0) }
        return MilestoneInput(
            streak: streak,
            tasksDone: tasks.filter(\.completed).count,
            routineDays: routineDays,
            hasSchedule: schedules.contains { $0.id != sleep?.blockId },
            sleepOn: sleep?.enabled ?? false,
            calendarOn: calendar?.enabled ?? false,
            januaryVisit: openedOn.map(PeekHat.isJanuary) ?? false || dailies.contains { ($0.completedDates ?? []).contains(where: PeekHat.isJanuary) }
        )
    }

    public static func read(in store: PersistedStore) -> [String: String] {
        store.value([String: String].self, for: .milestones) ?? [:]
    }
}

public struct HatSettings: Codable, Equatable, Hashable, Sendable {
    public enum Choice: String, Sendable {
        case hat
        case streak
    }

    public static let fieldNames = ["choice", "celebrated"]

    public var choice: Choice?
    public var celebrated: Bool
    public var unknownFields: [String: JSONValue]

    public init(choice: Choice? = nil, celebrated: Bool = false, unknownFields: [String: JSONValue] = [:]) {
        self.choice = choice
        self.celebrated = celebrated
        self.unknownFields = unknownFields
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        choice = try c.optional("choice", as: String.self).flatMap(Choice.init(rawValue:))
        celebrated = try c.optional("celebrated", as: Bool.self) ?? false
        unknownFields = try c.unknownMembers(excluding: Self.fieldNames)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: AnyKey.self)
        try c.putIfPresent(choice?.rawValue, "choice")
        try c.encode(celebrated, forKey: AnyKey("celebrated"))
        try c.putUnknownMembers(unknownFields, excluding: Self.fieldNames, absent: [choice == nil ? "choice" : nil])
    }

    public static func read(in store: PersistedStore) -> HatSettings {
        store.value(HatSettings.self, for: .peekHat) ?? HatSettings()
    }
}

public enum HatRules {
    public static func isEarned(_ record: [String: String]) -> Bool {
        record[MilestoneKind.januaryHat.rawValue] != nil
    }

    public static func hat(record: [String: String], choice: HatSettings.Choice?) -> PeekHat? {
        guard isEarned(record) else { return nil }
        switch choice {
        case nil: return .january
        case .hat?: return .always
        case .streak?: return nil
        }
    }

    public static func hat(in store: PersistedStore) -> PeekHat? {
        hat(record: MilestoneRules.read(in: store), choice: HatSettings.read(in: store).choice)
    }

    public static func choice(wearsHat: Bool, on day: String) -> HatSettings.Choice? {
        if wearsHat == PeekHat.isJanuary(day) { return nil }
        return wearsHat ? .hat : .streak
    }

    public static func momentWaits(record: [String: String], settings: HatSettings, onboarded: Bool, today: String) -> Bool {
        guard onboarded, isEarned(record), !settings.celebrated, PeekHat.isJanuary(today) else { return false }
        return record[MilestoneKind.dayOne.rawValue] != today
    }
}

public enum StreakForecast {
    public static let targets = [3, 7, 14, 30, 60, 100, 365]

    public struct Next: Equatable, Sendable {
        public var target: Int
        public var date: String
        public var daysLeft: Int

        public init(target: Int, date: String, daysLeft: Int) {
            self.target = target
            self.date = date
            self.daysLeft = daysLeft
        }
    }

    public static func next(streak: Int, keptToday: Bool, today: String) -> Next? {
        guard let target = targets.first(where: { $0 > streak }), let day = ItemRules.dayNumber(today) else { return nil }
        let left = target - streak
        let offset = keptToday ? left : left - 1
        return Next(target: target, date: ItemRules.dayKey(day + offset), daysLeft: left)
    }

    public static func current(dailies: [Daily], habits: [Habit], today: String) -> (streak: Int, keptToday: Bool) {
        var best = 0, kept = false
        func consider(_ streak: Int, _ done: [String]?, _ frozen: [String]?) {
            let keptNow = (done ?? []).contains(today) || (frozen ?? []).contains(today)
            if streak > best || (streak == best && keptNow) { best = streak; kept = keptNow }
        }
        for daily in dailies { consider(ItemRules.dailyStreak(daily, today: today), daily.completedDates, daily.frozenDates) }
        for habit in habits { consider(ItemRules.habitStreak(habit, today: today), habit.completedDates, habit.frozenDates) }
        return (best, kept)
    }
}

public enum ScheduleTemplate: String, CaseIterable, Sendable {
    case focusedMornings = "focused_mornings"
    case workHours = "work_hours"
    case schoolHours = "school_hours"
    case quietEvenings = "quiet_evenings"
    case weekendReset = "weekend_reset"

    public var startTime: String {
        switch self {
        case .focusedMornings, .workHours: return "09:00"
        case .schoolHours: return "08:00"
        case .quietEvenings: return "20:00"
        case .weekendReset: return "10:00"
        }
    }

    public var endTime: String {
        switch self {
        case .focusedMornings: return "12:00"
        case .workHours: return "17:00"
        case .schoolHours: return "15:00"
        case .quietEvenings: return "22:00"
        case .weekendReset: return "18:00"
        }
    }

    public var days: [Int] {
        switch self {
        case .focusedMornings, .workHours, .schoolHours: return [1, 2, 3, 4, 5]
        case .quietEvenings: return [0, 1, 2, 3, 4, 5, 6]
        case .weekendReset: return [0, 6]
        }
    }

    public static func suggestions(existing: [ScheduledBlock], limit: Int = 3) -> [ScheduleTemplate] {
        let taken = Set(existing.map { "\($0.startTime)-\($0.endTime)" })
        return Array(allCases.filter { !taken.contains("\($0.startTime)-\($0.endTime)") }.prefix(limit))
    }
}

public enum SleepLevel: String, CaseIterable, Sendable {
    case windDown = "wind_down"
    case allNight = "all_night"
}

public struct SleepSettings: Codable, Equatable, Hashable, Sendable {
    public static let fieldNames = ["enabled", "bedtime", "wake", "blockId", "level"]

    public var enabled: Bool
    public var bedtime: String
    public var wake: String
    public var blockId: String?
    public var level: SleepLevel
    public var unknownFields: [String: JSONValue]

    public init(enabled: Bool = false, bedtime: String = "23:00", wake: String = "07:00", blockId: String? = nil, level: SleepLevel = .windDown, unknownFields: [String: JSONValue] = [:]) {
        self.enabled = enabled
        self.bedtime = bedtime
        self.wake = wake
        self.blockId = blockId
        self.level = level
        self.unknownFields = unknownFields
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        enabled = try c.optional("enabled", as: Bool.self) ?? false
        bedtime = try c.optional("bedtime", as: String.self) ?? "23:00"
        wake = try c.optional("wake", as: String.self) ?? "07:00"
        blockId = try c.optional("blockId", as: String.self)
        level = try c.optional("level", as: String.self).flatMap(SleepLevel.init(rawValue:)) ?? .windDown
        unknownFields = try c.unknownMembers(excluding: Self.fieldNames)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: AnyKey.self)
        try c.encode(enabled, forKey: AnyKey("enabled"))
        try c.encode(bedtime, forKey: AnyKey("bedtime"))
        try c.encode(wake, forKey: AnyKey("wake"))
        try c.putIfPresent(blockId, "blockId")
        try c.putIfPresent(level == .allNight ? level.rawValue : nil, "level")
        try c.putUnknownMembers(unknownFields, excluding: Self.fieldNames, absent: [blockId == nil ? "blockId" : nil])
    }
}

public enum SleepRules {
    public static func minutes(bedtime: String, wake: String) -> Int {
        guard let start = clockMinutes(bedtime), let end = clockMinutes(wake) else { return 0 }
        return ((end - start) % 1440 + 1440) % 1440
    }

    public static func scheduleAction(from old: SleepSettings, to new: SleepSettings, blocks: [ScheduledBlock], newId: String, label: String) -> BlockerRules.ScheduleAction? {
        let existing = old.blockId.flatMap { id in blocks.first { $0.id == id } }
        if new.enabled {
            if let existing {
                guard existing.startTime != new.bedtime || existing.endTime != new.wake || !existing.enabled || existing.days.count != 7 else { return nil }
                return .edit(id: existing.id, updates: BlockerRules.ScheduleUpdates(startTime: new.bedtime, endTime: new.wake, days: [0, 1, 2, 3, 4, 5, 6], enabled: true))
            }
            return .add(block: ScheduledBlock(id: newId, label: label, startTime: new.bedtime, endTime: new.wake, days: [0, 1, 2, 3, 4, 5, 6], enabled: true))
        }
        if let existing { return .delete(id: existing.id) }
        return nil
    }

    public static func telemetryAction(from old: SleepSettings, to new: SleepSettings) -> String? {
        switch (old.enabled, new.enabled) {
        case (false, true): return "enabled"
        case (true, false): return "disabled"
        case (true, true): return old.bedtime != new.bedtime || old.wake != new.wake || old.level != new.level ? "edited" : nil
        default: return nil
        }
    }

    public static func event(from old: SleepSettings, to new: SleepSettings, source: String) -> (TelemetryEvent, [String: TelemetryProp?])? {
        guard let action = telemetryAction(from: old, to: new) else { return nil }
        return (.sleepLockChanged, ["action": .string(action), "source": .string(source), "hours": .number(Double(minutes(bedtime: new.bedtime, wake: new.wake) / 60)), "level": .string(new.level.rawValue)])
    }

    @discardableResult
    public static func apply(_ new: SleepSettings, in store: PersistedStore, newId: String, label: String) throws -> BlockerRules.Event? {
        let old = store.value(SleepSettings.self, for: .sleep) ?? SleepSettings()
        let blocks = store.list(ScheduledBlock.self, for: .schedules)?.items ?? []
        var saved = new
        var event: BlockerRules.Event?
        if let action = scheduleAction(from: old, to: new, blocks: blocks, newId: newId, label: label) {
            event = try BlockerRules.apply(action, to: store).event
            switch action {
            case .add(let block): saved.blockId = block.id
            case .delete: saved.blockId = nil
            default: saved.blockId = old.blockId
            }
        } else {
            saved.blockId = new.enabled ? old.blockId : nil
        }
        try store.write(saved, for: .sleep)
        return event
    }
}

public struct WaitingRoomSettings: Codable, Equatable, Hashable, Sendable {
    public static let fieldNames = ["enabled", "seconds"]
    public static let choices = [10, 30, 60]

    public var enabled: Bool
    public var seconds: Int
    public var unknownFields: [String: JSONValue]

    public init(enabled: Bool = true, seconds: Int = 30, unknownFields: [String: JSONValue] = [:]) {
        self.enabled = enabled
        self.seconds = seconds
        self.unknownFields = unknownFields
    }

    public static let standard = WaitingRoomSettings()

    public var wait: Int {
        Self.choices.min { abs($0 - seconds) < abs($1 - seconds) } ?? 30
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        enabled = try c.optional("enabled", as: Bool.self) ?? true
        seconds = try c.optional("seconds", as: Int.self) ?? 30
        unknownFields = try c.unknownMembers(excluding: Self.fieldNames)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: AnyKey.self)
        try c.encode(enabled, forKey: AnyKey("enabled"))
        try c.encode(seconds, forKey: AnyKey("seconds"))
        try c.putUnknownMembers(unknownFields, excluding: Self.fieldNames)
    }

    public static func read(in store: PersistedStore) -> WaitingRoomSettings {
        store.value(WaitingRoomSettings.self, for: .waitingRoom) ?? standard
    }
}

public struct CalendarWindow: Codable, Equatable, Hashable, Sendable {
    public var id: String
    public var start: String
    public var end: String

    public init(id: String, start: String, end: String) {
        self.id = id
        self.start = start
        self.end = end
    }
}

public struct CalendarSettings: Codable, Equatable, Hashable, Sendable {
    public static let fieldNames = ["enabled", "calendarIds", "windows", "skipped"]

    public var enabled: Bool
    public var calendarIds: [String]?
    public var windows: [CalendarWindow]
    public var skipped: [String]
    public var unknownFields: [String: JSONValue]

    public init(enabled: Bool = false, calendarIds: [String]? = nil, windows: [CalendarWindow] = [], skipped: [String] = [], unknownFields: [String: JSONValue] = [:]) {
        self.enabled = enabled
        self.calendarIds = calendarIds
        self.windows = windows
        self.skipped = skipped
        self.unknownFields = unknownFields
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        enabled = try c.optional("enabled", as: Bool.self) ?? false
        calendarIds = try c.optional("calendarIds", as: [String].self)
        windows = (try? c.optional("windows", as: [CalendarWindow].self)) ?? []
        skipped = (try? c.optional("skipped", as: [String].self)) ?? []
        unknownFields = try c.unknownMembers(excluding: Self.fieldNames)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: AnyKey.self)
        try c.encode(enabled, forKey: AnyKey("enabled"))
        try c.putIfPresent(calendarIds, "calendarIds")
        try c.encode(windows, forKey: AnyKey("windows"))
        if !skipped.isEmpty { try c.put(skipped, "skipped") }
        try c.putUnknownMembers(unknownFields, excluding: Self.fieldNames, absent: [calendarIds == nil ? "calendarIds" : nil])
    }

    public static func read(in store: PersistedStore) -> CalendarSettings {
        store.value(CalendarSettings.self, for: .calendar) ?? CalendarSettings()
    }
}

public struct CalendarEventInput: Equatable, Sendable {
    public var identifier: String
    public var title: String
    public var calendarId: String
    public var start: Date
    public var end: Date
    public var allDay: Bool
    public var declined: Bool
    public var free: Bool

    public init(identifier: String, title: String = "", calendarId: String = "", start: Date, end: Date, allDay: Bool = false, declined: Bool = false, free: Bool = false) {
        self.identifier = identifier
        self.title = title
        self.calendarId = calendarId
        self.start = start
        self.end = end
        self.allDay = allDay
        self.declined = declined
        self.free = free
    }
}

public struct CalendarLockEvent: Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var calendarId: String
    public var start: Date
    public var end: Date
    public var lockEnd: Date
    public var skipped: Bool

    public func isRunning(at now: Date) -> Bool { !skipped && start <= now && now < lockEnd }
}

public enum CalendarRules {
    public static let minimumMinutes = 15.0
    public static let longestHours = 12.0
    public static let lookAheadDays = 7.0
    public static let maxWindows = 24

    public static func horizon(from now: Date) -> Date { now.addingTimeInterval(lookAheadDays * 24 * 3600) }

    public static func upcoming(_ events: [CalendarEventInput], skipped: [String] = [], now: Date) -> [CalendarLockEvent] {
        let horizon = horizon(from: now)
        let left = Set(skipped)
        return events
            .compactMap { event -> CalendarLockEvent? in
                let length = event.end.timeIntervalSince(event.start)
                guard !event.allDay, !event.declined, !event.free, length > 0, length <= longestHours * 3600 else { return nil }
                let lockEnd = max(event.end, event.start.addingTimeInterval(minimumMinutes * 60))
                guard lockEnd > now, event.start < horizon else { return nil }
                let id = eventId(event.identifier, event.start)
                return CalendarLockEvent(
                    id: id, title: event.title.trimmingCharacters(in: .whitespacesAndNewlines), calendarId: event.calendarId,
                    start: event.start, end: event.end, lockEnd: lockEnd, skipped: left.contains(id)
                )
            }
            .sorted { ($0.start, $0.end, $0.id) < ($1.start, $1.end, $1.id) }
    }

    public static func windows(_ events: [CalendarLockEvent]) -> [CalendarWindow] {
        var merged: [(start: Date, end: Date, id: String)] = []
        for event in events where !event.skipped {
            if let last = merged.last, event.start <= last.end {
                merged[merged.count - 1].end = max(last.end, event.lockEnd)
            } else {
                merged.append((event.start, event.lockEnd, event.id))
            }
        }
        return merged.prefix(maxWindows).map { span in
            CalendarWindow(
                id: windowId(span.id, span.start, span.end),
                start: BlockerRules.isoString(span.start),
                end: BlockerRules.isoString(span.end)
            )
        }
    }

    static func eventId(_ identifier: String, _ start: Date) -> String {
        hash("\(identifier)|\(Int(start.timeIntervalSince1970))")
    }

    static func windowId(_ identifier: String, _ start: Date, _ end: Date) -> String {
        hash("\(identifier)|\(Int(start.timeIntervalSince1970))|\(Int(end.timeIntervalSince1970))")
    }

    private static func hash(_ text: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return String(hash, radix: 16)
    }

    public static func runningEnd(_ windows: [CalendarWindow], now: Date) -> Date? {
        windows.lazy.compactMap { window -> Date? in
            guard let start = BlockerRules.date(fromISO: window.start), let end = BlockerRules.date(fromISO: window.end),
                  start <= now, now < end else { return nil }
            return end
        }.first
    }
}

public enum BlockStats {
    public struct Day: Equatable, Identifiable, Sendable {
        public var date: String
        public var count: Int
        public var id: String { date }
    }

    public struct Summary: Equatable, Sendable {
        public var week: [Day]
        public var weekTotal: Int
        public var lastWeekTotal: Int
        public var monthTotal: Int
        public var busiest: Day?
        public var scheduledMinutesPerWeek: Int
    }

    public static func summary(days: [String: Int], schedules: [ScheduledBlock], today: String) -> Summary {
        guard let todayNumber = ItemRules.dayNumber(today) else {
            return Summary(week: [], weekTotal: 0, lastWeekTotal: 0, monthTotal: 0, busiest: nil, scheduledMinutesPerWeek: 0)
        }
        func count(_ offset: Int) -> Int { max(0, days[ItemRules.dayKey(todayNumber - offset)] ?? 0) }
        let week = (0..<7).reversed().map { Day(date: ItemRules.dayKey(todayNumber - $0), count: count($0)) }
        let weekTotal = week.reduce(0) { $0 + $1.count }
        let lastWeekTotal = (7..<14).reduce(0) { $0 + count($1) }
        let monthTotal = (0..<30).reduce(0) { $0 + count($1) }
        let busiest = week.max { $0.count < $1.count }.flatMap { $0.count > 0 ? $0 : nil }
        let minutes = schedules.filter(\.enabled).reduce(0) { total, block in
            guard let start = clockMinutes(block.startTime), let end = clockMinutes(block.endTime) else { return total }
            let length = end > start ? end - start : 1440 - start + end
            return total + length * Set(block.days.filter { (0...6).contains($0) }).count
        }
        return Summary(week: week, weekTotal: weekTotal, lastWeekTotal: lastWeekTotal, monthTotal: monthTotal, busiest: busiest, scheduledMinutesPerWeek: minutes)
    }
}

func clockMinutes(_ time: String) -> Int? {
    let parts = time.split(separator: ":")
    guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
          (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
    return hour * 60 + minute
}
