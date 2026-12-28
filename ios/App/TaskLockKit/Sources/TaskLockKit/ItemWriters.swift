import Foundation

extension ItemRules {
    @discardableResult
    public static func apply(_ action: DailyAction, to store: PersistedStore) throws -> Result<Daily> {
        var result = Result<Daily>(items: [])
        try store.updateList(Daily.self, for: .dailies) { stored in
            result = apply(stored, action)
            stored = result.items
        }
        return result
    }

    @discardableResult
    public static func apply(_ action: HabitAction, to store: PersistedStore) throws -> Result<Habit> {
        var result = Result<Habit>(items: [])
        try store.updateList(Habit.self, for: .habits) { stored in
            result = apply(stored, action)
            stored = result.items
        }
        return result
    }

    public static let emergencyPassMinutes = 15

    @discardableResult
    public static func startEmergencyPass(in store: PersistedStore, today: String, now: Double, minutes: Int = emergencyPassMinutes, strictEnabled: Bool, perDay: Int = 1) throws -> (pass: TaskLockKit.EmergencyPass?, events: [Event]) {
        var outcome: (pass: TaskLockKit.EmergencyPass?, events: [Event]) = (nil, [])
        try store.update(TaskLockKit.EmergencyPass.self, for: .emergencyPass, replacingUnreadable: true) { stored in
            let before = stored.map { ItemRules.EmergencyPass(date: $0.date, expiresAt: $0.expiresAt, uses: $0.uses) }
            let result = startEmergencyPass(before, today: today, now: now, minutes: minutes, strictEnabled: strictEnabled, perDay: perDay)
            if !result.events.isEmpty, let pass = result.pass {
                stored = TaskLockKit.EmergencyPass(date: pass.date, expiresAt: pass.expiresAt, uses: pass.uses)
            }
            outcome = (stored, result.events)
        }
        return outcome
    }

    public static func month(of day: String) -> String {
        String(day.prefix(7))
    }

    @discardableResult
    public static func resetFreezesIfNewMonth(in store: PersistedStore, today: String) throws -> Bool {
        let current = month(of: today)
        guard let stored = try storedFreezeMonth(store) else {
            try store.update(String.self, for: .freezeMonth) { if $0 == nil { $0 = current } }
            return false
        }
        guard stored != current else { return false }
        try store.update(Int.self, for: .freezesUsed) { $0 = 0 }
        try store.update(String.self, for: .freezeMonth) { $0 = current }
        return true
    }

    @discardableResult
    public static func noteFreezesUsed(_ count: Int, in store: PersistedStore) throws -> Int {
        var total = 0
        try store.update(Int.self, for: .freezesUsed) { used in
            total = (used ?? 0) + count
            used = total
        }
        return total
    }

    static func storedFreezesUsed(_ store: PersistedStore) throws -> Int {
        guard let text = try store.text(forKey: StoredKey.freezesUsed.rawKey), text != "null" else { return 0 }
        guard let used = StoredJSON.decode(Int.self, text) else { throw PersistedStore.StoreError.valueNotReadable(.freezesUsed) }
        return used
    }

    static func storedFreezeMonth(_ store: PersistedStore) throws -> String? {
        guard let text = try store.text(forKey: StoredKey.freezeMonth.rawKey), text != "null" else { return nil }
        guard let month = StoredJSON.decode(String.self, text) else { throw PersistedStore.StoreError.valueNotReadable(.freezeMonth) }
        return month
    }
}

extension Telemetry {
    public func track<Item: Equatable>(_ result: ItemRules.Result<Item>) {
        track(result.events)
        if let first = result.firstLocking,
           trackOnce(.firstBlockCreated, ["type": .string("daily"), "source": .string(first.source), "user_set": .bool(first.userSet)]) {
            rememberFirstLocking(userSet: first.userSet)
        }
    }

    public func track(_ events: [ItemRules.Event]) {
        for event in events { track(event.event, event.props.mapValues { Optional($0) }) }
    }
}
