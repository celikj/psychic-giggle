import Foundation

// The engagement pack (P3-14): milestones, the streak forecast, schedule
// templates, the sleep lock, the waiting room before a pass, calendar locks
// and the block statistics. The decisions are here, pure where they can be;
// the screens are EngagementScreens.swift. Every stored value is native's
// alone, absent on every install before P3-14, and keeps fields this build
// does not know.

// MARK: - Milestones

/// A milestone, in the order the page shows them. The raw value is the stored key and the `milestone` of `milestone_earned`.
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

    public enum Family: Hashable, Sendable { case start, streak, tasks, routines, setup }

    public var family: Family {
        switch self {
        case .dayOne: return .start
        case .streak3, .streak7, .streak14, .streak30, .streak60, .streak100: return .streak
        case .tasks1, .tasks10, .tasks50, .tasks100, .tasks500: return .tasks
        case .routines10, .routines100, .routines500: return .routines
        case .firstSchedule, .sleepLock, .calendarLock: return .setup
        }
    }

    /// The count that earns it.
    public var target: Int {
        switch self {
        case .dayOne, .tasks1, .firstSchedule, .sleepLock, .calendarLock: return 1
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

/// What the milestones are counted from, read from the store.
public struct MilestoneInput: Equatable, Sendable {
    /// The longest streak running today among the routines and habits.
    public var streak: Int
    /// To-dos ticked off that are still on the list.
    public var tasksDone: Int
    /// Routine and habit days done, over their whole history.
    public var routineDays: Int
    public var hasSchedule: Bool
    public var sleepOn: Bool
    public var calendarOn: Bool

    public init(streak: Int = 0, tasksDone: Int = 0, routineDays: Int = 0, hasSchedule: Bool = false, sleepOn: Bool = false, calendarOn: Bool = false) {
        self.streak = streak
        self.tasksDone = tasksDone
        self.routineDays = routineDays
        self.hasSchedule = hasSchedule
        self.sleepOn = sleepOn
        self.calendarOn = calendarOn
    }
}

/// One milestone as the page shows it.
public struct MilestoneProgress: Equatable, Identifiable, Sendable {
    public var kind: MilestoneKind
    /// The day it was earned, `YYYY-MM-DD`; nil while it is not.
    public var earnedOn: String?
    /// The count so far, never above the target.
    public var progress: Int
    public var id: String { kind.rawValue }
    public var earned: Bool { earnedOn != nil }
}

public enum MilestoneRules {
    /// The count each milestone is measured by.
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
        }
    }

    /// The milestones reached now that the record does not hold yet, in page order. Earned is kept: a streak that breaks later does not take a milestone back.
    public static func newlyEarned(_ input: MilestoneInput, record: [String: String]) -> [MilestoneKind] {
        MilestoneKind.allCases.filter { record[$0.rawValue] == nil && count($0, input) >= $0.target }
    }

    /// The record with `kinds` earned `today`.
    public static func recording(_ kinds: [MilestoneKind], today: String, in record: [String: String]) -> [String: String] {
        var next = record
        for kind in kinds where next[kind.rawValue] == nil { next[kind.rawValue] = today }
        return next
    }

    /// Every milestone with its progress, for the page.
    public static func progress(_ input: MilestoneInput, record: [String: String]) -> [MilestoneProgress] {
        MilestoneKind.allCases.map { kind in
            let earnedOn = record[kind.rawValue]
            return MilestoneProgress(kind: kind, earnedOn: earnedOn, progress: earnedOn != nil ? kind.target : min(kind.target, count(kind, input)))
        }
    }

    /// The input, read from the items: the best streak running today, the to-dos done, the routine and habit days done.
    public static func input(tasks: [ToDo], dailies: [Daily], habits: [Habit], schedules: [ScheduledBlock], sleep: SleepSettings?, calendar: CalendarSettings?, today: String) -> MilestoneInput {
        var streak = 0
        for daily in dailies { streak = max(streak, ItemRules.dailyStreak(daily, today: today)) }
        for habit in habits { streak = max(streak, ItemRules.habitStreak(habit, today: today)) }
        let routineDays = dailies.reduce(0) { $0 + ($1.completedDates?.count ?? 0) } + habits.reduce(0) { $0 + ($1.completedDates?.count ?? 0) }
        return MilestoneInput(
            streak: streak,
            tasksDone: tasks.filter(\.completed).count,
            routineDays: routineDays,
            // The sleep lock's own block is its milestone, not the first schedule's.
            hasSchedule: schedules.contains { $0.id != sleep?.blockId },
            sleepOn: sleep?.enabled ?? false,
            calendarOn: calendar?.enabled ?? false
        )
    }

    /// The stored record, or an empty one.
    public static func read(in store: PersistedStore) -> [String: String] {
        store.value([String: String].self, for: .milestones) ?? [:]
    }
}

// MARK: - Streak forecast

public enum StreakForecast {
    /// The streak lengths worth looking ahead to.
    public static let targets = [3, 7, 14, 30, 60, 100, 365]

    public struct Next: Equatable, Sendable {
        public var target: Int
        /// The day it is reached if every day is kept from today, `YYYY-MM-DD`.
        public var date: String
        public var daysLeft: Int

        public init(target: Int, date: String, daysLeft: Int) {
            self.target = target
            self.date = date
            self.daysLeft = daysLeft
        }
    }

    /// The next target above `streak` and the day it falls on, counting today as one of the days still to keep when today is not kept yet. Nil past the last target.
    public static func next(streak: Int, keptToday: Bool, today: String) -> Next? {
        guard let target = targets.first(where: { $0 > streak }), let day = ItemRules.dayNumber(today) else { return nil }
        let left = target - streak
        // Kept today: the next kept day is tomorrow. Not yet: today can still count.
        let offset = keptToday ? left : left - 1
        return Next(target: target, date: ItemRules.dayKey(day + offset), daysLeft: left)
    }

    /// The best streak running today and whether it was kept today.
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

// MARK: - Schedule templates

/// Ready-made schedules: the Blocker's suggestions, the form's starting points.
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

    /// 0 is Sunday.
    public var days: [Int] {
        switch self {
        case .focusedMornings, .workHours, .schoolHours: return [1, 2, 3, 4, 5]
        case .quietEvenings: return [0, 1, 2, 3, 4, 5, 6]
        case .weekendReset: return [0, 6]
        }
    }

    /// The templates to suggest: those whose times no block already has, at most `limit`.
    public static func suggestions(existing: [ScheduledBlock], limit: Int = 3) -> [ScheduleTemplate] {
        let taken = Set(existing.map { "\($0.startTime)-\($0.endTime)" })
        return Array(allCases.filter { !taken.contains("\($0.startTime)-\($0.endTime)") }.prefix(limit))
    }
}

// MARK: - Sleep

/// `tl_sleep`: the nightly lock. Its block lives in `tl_schedules` like any other, under `blockId`.
public struct SleepSettings: Codable, Equatable, Hashable, Sendable {
    public static let fieldNames = ["enabled", "bedtime", "wake", "blockId"]

    public var enabled: Bool
    /// `HH:MM`.
    public var bedtime: String
    public var wake: String
    public var blockId: String?
    public var unknownFields: [String: JSONValue]

    public init(enabled: Bool = false, bedtime: String = "23:00", wake: String = "07:00", blockId: String? = nil, unknownFields: [String: JSONValue] = [:]) {
        self.enabled = enabled
        self.bedtime = bedtime
        self.wake = wake
        self.blockId = blockId
        self.unknownFields = unknownFields
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        enabled = try c.optional("enabled", as: Bool.self) ?? false
        bedtime = try c.optional("bedtime", as: String.self) ?? "23:00"
        wake = try c.optional("wake", as: String.self) ?? "07:00"
        blockId = try c.optional("blockId", as: String.self)
        unknownFields = try c.unknownMembers(excluding: Self.fieldNames)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: AnyKey.self)
        try c.encode(enabled, forKey: AnyKey("enabled"))
        try c.encode(bedtime, forKey: AnyKey("bedtime"))
        try c.encode(wake, forKey: AnyKey("wake"))
        try c.putIfPresent(blockId, "blockId")
        try c.putUnknownMembers(unknownFields, excluding: Self.fieldNames, absent: [blockId == nil ? "blockId" : nil])
    }
}

public enum SleepRules {
    /// The minutes between bedtime and wake-up, past midnight; 0 when they are the same or do not read as `HH:MM`.
    public static func minutes(bedtime: String, wake: String) -> Int {
        guard let start = clockMinutes(bedtime), let end = clockMinutes(wake) else { return 0 }
        return ((end - start) % 1440 + 1440) % 1440
    }

    /// What turning the lock on, changing its times or turning it off does to `tl_schedules`: the action, or nil when nothing changes there.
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

    /// `sleep_lock_changed`'s `action` for a change, or nil when the lock did not change as the user sees it.
    public static func telemetryAction(from old: SleepSettings, to new: SleepSettings) -> String? {
        switch (old.enabled, new.enabled) {
        case (false, true): return "enabled"
        case (true, false): return "disabled"
        case (true, true): return old.bedtime != new.bedtime || old.wake != new.wake ? "edited" : nil
        default: return nil
        }
    }

    /// The event for a change: `action`, `source`, and the night's whole hours.
    public static func event(from old: SleepSettings, to new: SleepSettings, source: String) -> (TelemetryEvent, [String: TelemetryProp?])? {
        guard let action = telemetryAction(from: old, to: new) else { return nil }
        return (.sleepLockChanged, ["action": .string(action), "source": .string(source), "hours": .number(Double(minutes(bedtime: new.bedtime, wake: new.wake) / 60))])
    }

    /// Applies a change: the block through the one writer of `tl_schedules` (its event returned), then `tl_sleep` with the block's id.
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

// MARK: - Waiting room

/// `tl_waiting_room`: a pause before an emergency pass unlocks.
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

    /// Absent: on, 30 seconds.
    public static let standard = WaitingRoomSettings()

    /// The wait in seconds, one of the choices (an odd stored value reads as the nearest).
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

// MARK: - Calendar

/// One window the calendar lock arms: an event's time, nothing else of it.
public struct CalendarWindow: Codable, Equatable, Hashable, Sendable {
    /// A hash of the event's identifier, start and end, never the event's own text.
    public var id: String
    /// ISO 8601 timestamps.
    public var start: String
    public var end: String

    public init(id: String, start: String, end: String) {
        self.id = id
        self.start = start
        self.end = end
    }
}

/// `tl_calendar`: lock the chosen apps during events of the chosen calendars. `windows` are the next few events' times, refreshed by the app; the coordinator arms them.
public struct CalendarSettings: Codable, Equatable, Hashable, Sendable {
    public static let fieldNames = ["enabled", "calendarIds", "windows"]

    public var enabled: Bool
    /// The calendars to follow; nil or empty is every calendar.
    public var calendarIds: [String]?
    public var windows: [CalendarWindow]
    public var unknownFields: [String: JSONValue]

    public init(enabled: Bool = false, calendarIds: [String]? = nil, windows: [CalendarWindow] = [], unknownFields: [String: JSONValue] = [:]) {
        self.enabled = enabled
        self.calendarIds = calendarIds
        self.windows = windows
        self.unknownFields = unknownFields
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        enabled = try c.optional("enabled", as: Bool.self) ?? false
        calendarIds = try c.optional("calendarIds", as: [String].self)
        windows = (try? c.optional("windows", as: [CalendarWindow].self)) ?? []
        unknownFields = try c.unknownMembers(excluding: Self.fieldNames)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: AnyKey.self)
        try c.encode(enabled, forKey: AnyKey("enabled"))
        try c.putIfPresent(calendarIds, "calendarIds")
        try c.encode(windows, forKey: AnyKey("windows"))
        try c.putUnknownMembers(unknownFields, excluding: Self.fieldNames, absent: [calendarIds == nil ? "calendarIds" : nil])
    }

    public static func read(in store: PersistedStore) -> CalendarSettings {
        store.value(CalendarSettings.self, for: .calendar) ?? CalendarSettings()
    }
}

/// An event as the calendar rules need it.
public struct CalendarEventInput: Equatable, Sendable {
    public var identifier: String
    public var start: Date
    public var end: Date
    public var allDay: Bool
    public var declined: Bool

    public init(identifier: String, start: Date, end: Date, allDay: Bool = false, declined: Bool = false) {
        self.identifier = identifier
        self.start = start
        self.end = end
        self.allDay = allDay
        self.declined = declined
    }
}

public enum CalendarRules {
    /// iOS will not run a DeviceActivity interval shorter than this.
    public static let minimumMinutes = 15.0
    /// How far ahead events are read, and how many windows are armed at once: iOS limits how many schedules an app can monitor, and the blocks use one per weekday.
    public static let lookAheadHours = 48.0
    public static let maxWindows = 4

    /// The windows to arm: timed events not declined that end after `now` and start within the look-ahead, overlapping ones merged, each at least 15 minutes long (a shorter event's lock ends 15 minutes after it starts, or now when it already started), the soonest `maxWindows`.
    public static func windows(_ events: [CalendarEventInput], now: Date) -> [CalendarWindow] {
        let horizon = now.addingTimeInterval(lookAheadHours * 3600)
        var spans = events
            .filter { !$0.allDay && !$0.declined && $0.end > now && $0.start < horizon && $0.end > $0.start }
            .map { (start: max($0.start, now), end: $0.end, id: $0.identifier, original: $0.start, eventEnd: $0.end) }
            .sorted { $0.start < $1.start }
        for index in spans.indices where spans[index].end.timeIntervalSince(spans[index].start) < minimumMinutes * 60 {
            spans[index].end = spans[index].start.addingTimeInterval(minimumMinutes * 60)
        }
        var merged: [(start: Date, end: Date, id: String, original: Date, eventEnd: Date)] = []
        for span in spans {
            if let last = merged.last, span.start <= last.end {
                merged[merged.count - 1].end = max(last.end, span.end)
                merged[merged.count - 1].eventEnd = max(last.eventEnd, span.eventEnd)
            } else {
                merged.append(span)
            }
        }
        return merged.prefix(maxWindows).map { span in
            CalendarWindow(
                id: windowId(span.id, span.original, span.eventEnd),
                start: BlockerRules.isoString(span.start),
                end: BlockerRules.isoString(span.end)
            )
        }
    }

    /// A short stable id: FNV-1a of the event's identifier, start and end, in hex. The calendar's own text never leaves EventKit. The end is part of it because a registered window is never changed: an event whose end moves is another window. It is the calendar's end, not the 15-minute minimum's, which moves with `now` while an event runs.
    static func windowId(_ identifier: String, _ start: Date, _ end: Date) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in "\(identifier)|\(Int(start.timeIntervalSince1970))|\(Int(end.timeIntervalSince1970))".utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return String(hash, radix: 16)
    }

    /// The end to register a window with that is monitored from `from`, or nil when less than iOS's minimum is left. A running window's end can be exactly the minimum after the moment it was worked out, which is a little before the moment it is registered: up to a minute short is made up for, not refused.
    public static func registeredEnd(from: Date, end: Date) -> Date? {
        let minimum = from.addingTimeInterval(minimumMinutes * 60)
        guard minimum.timeIntervalSince(end) < 60 else { return nil }
        return max(end, minimum)
    }

    /// Whether a window is running at `now`.
    public static func active(_ windows: [CalendarWindow], now: Date) -> Bool {
        windows.contains { window in
            guard let start = BlockerRules.date(fromISO: window.start), let end = BlockerRules.date(fromISO: window.end) else { return false }
            return start <= now && now < end
        }
    }
}

// MARK: - Block statistics

public enum BlockStats {
    public struct Day: Equatable, Identifiable, Sendable {
        public var date: String
        public var count: Int
        public var id: String { date }
    }

    public struct Summary: Equatable, Sendable {
        /// The last seven days, oldest first, today last.
        public var week: [Day]
        public var weekTotal: Int
        /// The seven days before those.
        public var lastWeekTotal: Int
        /// The thirty days to today.
        public var monthTotal: Int
        /// The busiest of the seven days; nil when all are zero.
        public var busiest: Day?
        /// Minutes the enabled schedules lock in a week.
        public var scheduledMinutesPerWeek: Int
    }

    /// The summary from the shield's day counts (`BlockedAttempts.days`) and the schedules.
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

/// `HH:MM` as minutes after midnight; nil for anything else.
func clockMinutes(_ time: String) -> Int? {
    let parts = time.split(separator: ":")
    guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
          (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
    return hour * 60 + minute
}
