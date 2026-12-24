import Foundation

/// The Dailies and Habits tabs' pure rules (roadmap P3-02): ports of
/// src/lib/itemActions.ts (the daily, habit and emergency pass reducers), the
/// streaks of src/lib/storeLogic.ts and the freezes of src/lib/streakInsurance.ts.
/// Held to `src/lib/__fixtures__/item-rules.json`, generated from the TypeScript.
/// Days are local `YYYY-MM-DD` keys; the arithmetic is on the calendar day
/// numbers, so no time zone or daylight saving change can move a date.
public enum ItemRules {
    public struct Event: Equatable {
        public let event: TelemetryEvent
        public let props: [String: TelemetryProp]
    }

    public struct FirstLocking: Equatable {
        public let source: String
        public let userSet: Bool
    }

    public struct Result<Item: Equatable>: Equatable {
        public let items: [Item]
        public let events: [Event]
        public let firstLocking: FirstLocking?
        public let deleted: Item?

        init(items: [Item], events: [Event] = [], firstLocking: FirstLocking? = nil, deleted: Item? = nil) {
            self.items = items
            self.events = events
            self.firstLocking = firstLocking
            self.deleted = deleted
        }
    }

    private static func flag(_ value: Bool) -> TelemetryProp { .string(value ? "true" : "false") }

    // MARK: Dailies

    /// What a daily's form saves: everything but the id and the done days.
    public struct DailyFields: Equatable {
        public var title: String
        public var emoji: String
        public var targetDays: [Int]
        public var time: String?
        public var isLocking: Bool
        public var barcode: String?
        public var frozenDates: [String]?

        public init(title: String, emoji: String, targetDays: [Int], time: String? = nil, isLocking: Bool, barcode: String? = nil, frozenDates: [String]? = nil) {
            self.title = title
            self.emoji = emoji
            self.targetDays = targetDays
            self.time = time
            self.isLocking = isLocking
            self.barcode = barcode
            self.frozenDates = frozenDates
        }
    }

    public enum DailyAction: Equatable {
        case add(id: String, fields: DailyFields, source: String, userSet: Bool)
        case edit(id: String, fields: DailyFields)
        case toggle(id: String, today: String)
        case complete(id: String, today: String)
        case delete(id: String)
        case undoDelete(Daily)
        case applyFreeze(id: String, date: String)
    }

    /// Applies a form's fields over a daily, as `{ ...d, ...updates }` does.
    /// A field the form leaves out (nil here) is left as it was only where the
    /// web layer's object would not carry the key either.
    private static func merged(_ daily: Daily, _ f: DailyFields) -> Daily {
        var copy = daily
        copy.title = f.title
        copy.emoji = f.emoji
        copy.targetDays = f.targetDays
        copy.time = f.time
        copy.isLocking = f.isLocking
        copy.barcode = f.barcode
        if let frozen = f.frozenDates { copy.frozenDates = frozen }
        return copy
    }

    public static func apply(_ dailies: [Daily], _ action: DailyAction) -> Result<Daily> {
        let same = Result<Daily>(items: dailies)
        func find(_ id: String) -> Daily? { dailies.first { $0.id == id } }
        func done(_ d: Daily, _ day: String) -> Bool { (d.completedDates ?? []).contains(day) }

        switch action {
        case let .add(id, fields, source, userSet):
            guard find(id) == nil else { return same }
            let daily = merged(Daily(id: id, title: "", emoji: "", targetDays: [], isLocking: false, completedDates: []), fields)
            return Result(
                items: dailies + [daily],
                events: [Event(event: .addDaily, props: ["isLocking": flag(fields.isLocking), "source": .string(source)])],
                firstLocking: fields.isLocking ? FirstLocking(source: source, userSet: userSet) : nil
            )
        case let .edit(id, fields):
            guard let before = find(id) else { return same }
            return Result(
                items: dailies.map { $0.id == id ? merged($0, fields) : $0 },
                events: [Event(event: .itemEdited, props: ["type": .string("daily"), "is_locking": .bool(fields.isLocking), "locking_changed": .bool(before.isLocking != fields.isLocking)])]
            )
        case let .toggle(id, today):
            guard let before = find(id) else { return same }
            let wasDone = done(before, today)
            let items = dailies.map { d -> Daily in
                guard d.id == id else { return d }
                var copy = d
                let dates = d.completedDates ?? []
                copy.completedDates = wasDone ? dates.filter { $0 != today } : dates + [today]
                return copy
            }
            let event = wasDone
                ? Event(event: .itemUnchecked, props: ["type": .string("daily"), "is_locking": .bool(before.isLocking)])
                : Event(event: .checkoffDaily, props: ["isLocking": flag(before.isLocking)])
            return Result(items: items, events: [event])
        case let .complete(id, today):
            guard let before = find(id), !done(before, today) else { return same }
            let items = dailies.map { d -> Daily in
                guard d.id == id else { return d }
                var copy = d
                copy.completedDates = (d.completedDates ?? []) + [today]
                return copy
            }
            return Result(items: items, events: [Event(event: .checkoffDaily, props: ["isLocking": flag(before.isLocking)])])
        case let .delete(id):
            guard let before = find(id) else { return same }
            return Result(
                items: dailies.filter { $0.id != id },
                events: [Event(event: .itemDeleted, props: ["type": .string("daily"), "is_locking": .bool(before.isLocking)])],
                deleted: before
            )
        case let .undoDelete(daily):
            guard find(daily.id) == nil else { return same }
            return Result(
                items: dailies + [daily],
                events: [Event(event: .itemDeleteUndone, props: ["type": .string("daily"), "is_locking": .bool(daily.isLocking)])]
            )
        case let .applyFreeze(id, date):
            guard find(id) != nil else { return same }
            let items = dailies.map { d -> Daily in
                guard d.id == id else { return d }
                var copy = d
                copy.frozenDates = (d.frozenDates ?? []) + [date]
                return copy
            }
            return Result(items: items, events: [Event(event: .applyFreeze, props: ["type": .string("daily")])])
        }
    }

    // MARK: Habits

    public struct HabitFields: Equatable {
        public var title: String
        public var emoji: String
        public var color: String
        public var targetDays: [Int]

        public init(title: String, emoji: String, color: String, targetDays: [Int]) {
            self.title = title
            self.emoji = emoji
            self.color = color
            self.targetDays = targetDays
        }
    }

    public enum HabitAction: Equatable {
        case add(id: String, fields: HabitFields)
        case edit(id: String, fields: HabitFields)
        case toggle(id: String, date: String)
        case delete(id: String)
        case undoDelete(Habit)
        case applyFreeze(id: String, date: String)
    }

    public static func apply(_ habits: [Habit], _ action: HabitAction) -> Result<Habit> {
        let same = Result<Habit>(items: habits)
        func find(_ id: String) -> Habit? { habits.first { $0.id == id } }
        func with(_ h: Habit, _ change: (inout Habit) -> Void) -> Habit {
            var copy = h
            change(&copy)
            return copy
        }

        switch action {
        case let .add(id, f):
            guard find(id) == nil else { return same }
            let habit = Habit(id: id, title: f.title, emoji: f.emoji, completedDates: [], color: f.color, targetDays: f.targetDays)
            return Result(items: habits + [habit], events: [Event(event: .addHabit, props: [:])])
        case let .edit(id, f):
            guard find(id) != nil else { return same }
            return Result(
                items: habits.map { $0.id == id ? with($0) { $0.title = f.title; $0.emoji = f.emoji; $0.color = f.color; $0.targetDays = f.targetDays } : $0 },
                events: [Event(event: .itemEdited, props: ["type": .string("habit"), "is_locking": .bool(false), "locking_changed": .bool(false)])]
            )
        case let .toggle(id, date):
            guard let before = find(id) else { return same }
            let wasDone = (before.completedDates ?? []).contains(date)
            let items = habits.map { h -> Habit in
                guard h.id == id else { return h }
                return with(h) {
                    let dates = h.completedDates ?? []
                    $0.completedDates = wasDone ? dates.filter { $0 != date } : dates + [date]
                }
            }
            let event = wasDone
                ? Event(event: .itemUnchecked, props: ["type": .string("habit"), "is_locking": .bool(false)])
                : Event(event: .checkoffHabit, props: [:])
            return Result(items: items, events: [event])
        case let .delete(id):
            guard let before = find(id) else { return same }
            return Result(
                items: habits.filter { $0.id != id },
                events: [Event(event: .itemDeleted, props: ["type": .string("habit"), "is_locking": .bool(false)])],
                deleted: before
            )
        case let .undoDelete(habit):
            guard find(habit.id) == nil else { return same }
            return Result(items: habits + [habit], events: [Event(event: .itemDeleteUndone, props: ["type": .string("habit"), "is_locking": .bool(false)])])
        case let .applyFreeze(id, date):
            guard find(id) != nil else { return same }
            return Result(
                items: habits.map { $0.id == id ? with($0) { $0.frozenDates = ($0.frozenDates ?? []) + [date] } : $0 },
                events: [Event(event: .applyFreeze, props: ["type": .string("habit")])]
            )
        }
    }

    // MARK: The emergency pass

    /// `tl_emergency_pass`: the day it was last used, when it ends (epoch ms) and how many were used that day (nil: one).
    public struct EmergencyPass: Equatable {
        public let date: String
        public let expiresAt: Double
        public let uses: Int?

        public init(date: String, expiresAt: Double, uses: Int? = nil) {
            self.date = date
            self.expiresAt = expiresAt
            self.uses = uses
        }

        /// Passes used on `day`.
        public func usesOn(_ day: String) -> Int {
            TaskLockKit.EmergencyPass.uses(uses, of: date, on: day)
        }
    }

    /// Passes a day: one on the free plan, as it always was; Premium gets three (inspired by daily break allowances in other blockers, roadmap "Opal-inspired features").
    public static func emergencyPassesPerDay(isPremium: Bool) -> Int {
        isPremium ? 3 : 1
    }

    /// The passes still free today, never below zero.
    public static func emergencyPassesLeft(_ pass: EmergencyPass?, today: String, perDay: Int) -> Int {
        max(0, perDay - (pass?.usesOn(today) ?? 0))
    }

    /// Up to `perDay` passes a day, one at a time: none while one is running, none once the day's are used. `minutes` is EMERGENCY_PASS_MINUTES. With `perDay` 1 this is the old rule exactly (once per day, no exceptions), and the first pass of a day stores no `uses`.
    public static func startEmergencyPass(_ pass: EmergencyPass?, today: String, now: Double, minutes: Int, strictEnabled: Bool, perDay: Int = 1) -> (pass: EmergencyPass?, events: [Event]) {
        let used = pass?.usesOn(today) ?? 0
        if used >= max(1, perDay) { return (pass, []) }
        // Today's pass still running: the next waits. (Yesterday's running past midnight does not hold today's first back, as before.)
        if used > 0, let pass, pass.expiresAt > now { return (pass, []) }
        return (
            EmergencyPass(date: today, expiresAt: now + Double(minutes) * 60_000, uses: used == 0 ? nil : used + 1),
            [Event(event: .emergencyPassUsed, props: ["strict_mode": .bool(strictEnabled)])]
        )
    }

    // MARK: Days

    /// Days since 1970-01-01 of a `YYYY-MM-DD` key.
    static func dayNumber(_ day: String) -> Int? {
        TelemetryBuckets.daysBetween(from: "1970-01-01", to: day)
    }

    /// The `YYYY-MM-DD` key of a day number.
    static func dayKey(_ number: Int) -> String {
        TelemetryBuckets.localDay(Date(timeIntervalSince1970: Double(number) * 86_400), timeZone: TimeZone(identifier: "UTC")!)
    }

    /// 0 for Sunday, as `Date.getDay()` counts.
    static func weekday(_ number: Int) -> Int {
        ((number + 4) % 7 + 7) % 7
    }

    // MARK: Streaks (storeLogic.ts)

    /// Consecutive due days done or frozen; today counts if done or frozen, and never breaks the streak if not done yet.
    public static func dailyStreak(_ daily: Daily, today: String) -> Int {
        guard var d = dayNumber(today) else { return 0 }
        let done = Set(daily.completedDates ?? []), frozen = Set(daily.frozenDates ?? [])
        func due(_ n: Int) -> Bool { daily.targetDays.contains(weekday(n)) }
        func kept(_ n: Int) -> Bool { let k = dayKey(n); return done.contains(k) || frozen.contains(k) }
        var streak = 0
        if due(d) && kept(d) { streak += 1 }
        d -= 1
        for _ in 0..<3650 {
            if due(d) {
                if !kept(d) { break }
                streak += 1
            }
            d -= 1
        }
        return streak
    }

    /// Consecutive days done or frozen; today counts if done or frozen, and never breaks the streak if not done yet.
    public static func habitStreak(_ habit: Habit, today: String) -> Int {
        guard var d = dayNumber(today) else { return 0 }
        let done = Set(habit.completedDates ?? []), frozen = Set(habit.frozenDates ?? [])
        func kept(_ n: Int) -> Bool { let k = dayKey(n); return done.contains(k) || frozen.contains(k) }
        if !kept(d) { d -= 1 }
        var streak = 0
        while streak < 3650 {
            if !kept(d) { break }
            streak += 1
            d -= 1
        }
        return streak
    }

    // MARK: Freezes (streakInsurance.ts)

    /// Free: one a month; Premium: three.
    public static func freezesRemaining(isPremium: Bool, usedThisMonth: Int) -> Int {
        max(0, (isPremium ? 3 : 1) - usedThisMonth)
    }

    public struct PlannedFreeze: Equatable {
        public let isHabit: Bool
        public let id: String
        public let date: String
    }

    /// Which items yesterday's automatic freezes rescue, at most `inventory` of them.
    public static func planAutoFreezes(habits: [Habit], dailies: [Daily], today: String, inventory: Int) -> [PlannedFreeze] {
        var plan: [PlannedFreeze] = []
        guard inventory > 0, let t = dayNumber(today) else { return plan }
        let yesterday = t - 1
        let yKey = dayKey(yesterday), beforeKey = dayKey(yesterday - 1)
        func kept(_ completed: [String]?, _ frozen: [String]?, _ key: String) -> Bool {
            (completed ?? []).contains(key) || (frozen ?? []).contains(key)
        }
        for h in habits {
            if plan.count >= inventory { return plan }
            if !kept(h.completedDates, h.frozenDates, yKey) && kept(h.completedDates, h.frozenDates, beforeKey) {
                plan.append(PlannedFreeze(isHabit: true, id: h.id, date: yKey))
            }
        }
        for d in dailies {
            if plan.count >= inventory { return plan }
            guard d.targetDays.contains(weekday(yesterday)), !kept(d.completedDates, d.frozenDates, yKey) else { continue }
            var prev = yesterday - 1
            var i = 0
            while i < 7 && !d.targetDays.contains(weekday(prev)) { prev -= 1; i += 1 }
            if kept(d.completedDates, d.frozenDates, dayKey(prev)) {
                plan.append(PlannedFreeze(isHabit: false, id: d.id, date: yKey))
            }
        }
        return plan
    }
}

// MARK: - The starter builder (starterPlan.ts)

extension ItemRules {
    /// The free plan's locking-daily allowance (`LIMITS.FREE_LOCKING_DAILIES`).
    public static let freeLockingDailies = 1

    /// One routine the starter builder offers.
    public struct StarterQuestion: Equatable {
        public let title: String
        public let emoji: String
        public let targetDays: [Int]
        public let time: String
        public let isLocking: Bool

        public init(title: String, emoji: String, targetDays: [Int], time: String, isLocking: Bool) {
            self.title = title
            self.emoji = emoji
            self.targetDays = targetDays
            self.time = time
            self.isLocking = isLocking
        }
    }

    public struct StarterDaily: Equatable {
        public let index: Int
        public let title: String
        public let emoji: String
        public let targetDays: [Int]
        public let time: String
        public let isLocking: Bool
        /// A locking routine added as a regular daily because the free allowance is used up.
        public let lockingCapped: Bool
    }

    /// The dailies the builder adds, in question order, with the free plan's locking limit applied.
    public static func planStarterDailies(_ questions: [StarterQuestion], selected: Set<Int>, times: [String?], existing: [Daily], isPremium: Bool) -> [StarterDaily] {
        var lockingLeft = isPremium ? Int.max : max(0, freeLockingDailies - existing.filter(\.isLocking).count)
        var plan: [StarterDaily] = []
        for (index, q) in questions.enumerated() where selected.contains(index) {
            let keepsLock = q.isLocking && lockingLeft > 0
            if keepsLock { lockingLeft -= 1 }
            let time = (index < times.count ? times[index] : nil) ?? q.time
            plan.append(StarterDaily(index: index, title: q.title, emoji: q.emoji, targetDays: q.targetDays, time: time, isLocking: keepsLock, lockingCapped: q.isLocking && !keepsLock))
        }
        return plan
    }
}
