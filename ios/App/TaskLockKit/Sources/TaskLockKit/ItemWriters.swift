import Foundation

// The native writers of the Dailies and Habits tabs' keys (roadmap P3-02;
// docs/research/native-dailies-habits-plan.md, section 1): `tl_dailies`,
// `tl_habits`, `tl_emergency_pass`, `tl_freezes_used` and `tl_freeze_month`.
// They follow the one writer of `tl_tasks` (`TaskRules.apply(_:to:)`, P3-01b)
// in every detail:
//
// - **From the store, never from a copy.** Each write reads the key from
//   `PersistedStore` under its lock, changes what it read and stores the
//   result in one step (`updateList` for a list, `update` for a value), so a
//   backup restore or Clear data that changed the key a moment earlier is never
//   written over from a stale list a screen was holding.
// - **What could not be fully read is never replaced.** A list holding an
//   element this build cannot read, text that is not a list, or a value that
//   does not read as its model: the call throws, nothing is stored, nothing is
//   heard, and the caller sends nothing.
// - **Nothing here sends telemetry.** The writers return the events the change
//   caused; `Telemetry.track(_:)` below sends them, once, from where the action
//   was carried out (a screen's model, the `Items` bridge, the freeze driver).
// - **Formats unchanged.** `Daily`, `Habit` and `EmergencyPass` read and write
//   the web layer's JSON losslessly, unknown fields included (P2-02a), so no
//   migration is needed; the old-format fixture tests hold that.

extension ItemRules {
    /// The one native writer of `tl_dailies`. Reads the stored list, applies `action` to what it read and stores the result, all inside `PersistedStore.updateList`.
    @discardableResult
    public static func apply(_ action: DailyAction, to store: PersistedStore) throws -> Result<Daily> {
        var result = Result<Daily>(items: [])
        try store.updateList(Daily.self, for: .dailies) { stored in
            result = apply(stored, action)
            stored = result.items
        }
        return result
    }

    /// The one native writer of `tl_habits`, as the one of `tl_dailies`.
    @discardableResult
    public static func apply(_ action: HabitAction, to store: PersistedStore) throws -> Result<Habit> {
        var result = Result<Habit>(items: [])
        try store.updateList(Habit.self, for: .habits) { stored in
            result = apply(stored, action)
            stored = result.items
        }
        return result
    }

    /// `EMERGENCY_PASS_MINUTES`: 15 minutes is the floor DeviceActivity allows for a scheduled interval, so at this length the native re-lock enforces even if the app is force-quit.
    public static let emergencyPassMinutes = 15

    /// The one native writer of `tl_emergency_pass`: `perDay` passes a day (one on the free plan, `emergencyPassesPerDay`), never two at once. `strictEnabled` is `tl_strict`, read by the caller before the call (the store must not be read inside its own lock). The stored record's unknown fields are kept when the pass was already used today, which writes nothing new.
    ///
    /// A stored record that does not read as a pass is replaced by the new pass, as the web layer's default did (review 6211499273). It is not data loss: the record is app state (the day the pass was last used and when it ends), with nothing of the user's in it. Refusing instead would leave the web layer's `BlockerView` lifting the shields with nothing recorded, so the pass could be used again and again.
    ///
    /// Returns the events (`emergency_pass_used` with `strict_mode`) and the pass as it now stands.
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

    // MARK: The freeze ledger (`tl_freezes_used`, `tl_freeze_month`)

    /// The month key of a local day: `YYYY-MM`, as `today.substring(0, 7)`.
    public static func month(of day: String) -> String {
        String(day.prefix(7))
    }

    /// A new month resets the count of freezes used (App.tsx's `resetFreezesForNewMonth`). The month the ledger is for, as stored. Absent counts as the current month, as the web hook's default does, and that month is written now, the count left as it is (review 6211499273): without it a ledger that never had a month (every install since #69 stopped writing defaults back) would never be reset. Answers whether a reset was written.
    ///
    /// The count is reset before the month is written: a stop between the two leaves the old month, so the next run resets again, and never a new month with an old count.
    @discardableResult
    public static func resetFreezesIfNewMonth(in store: PersistedStore, today: String) throws -> Bool {
        let current = month(of: today)
        guard let stored = try storedFreezeMonth(store) else {
            // Under the lock: a month written meanwhile is kept.
            try store.update(String.self, for: .freezeMonth) { if $0 == nil { $0 = current } }
            return false
        }
        guard stored != current else { return false }
        try store.update(Int.self, for: .freezesUsed) { $0 = 0 }
        try store.update(String.self, for: .freezeMonth) { $0 = current }
        return true
    }

    /// Adds `count` to the freezes used this month (`incrementFreezesUsed`, once per freeze applied), in one locked step. Answers the new count.
    @discardableResult
    public static func noteFreezesUsed(_ count: Int, in store: PersistedStore) throws -> Int {
        var total = 0
        try store.update(Int.self, for: .freezesUsed) { used in
            total = (used ?? 0) + count
            used = total
        }
        return total
    }

    /// The freezes used this month, as stored: 0 when the key is absent or `null`. Throws when it is there and does not read as a number: the driver then plans no freeze, since one it applied could not be counted.
    static func storedFreezesUsed(_ store: PersistedStore) throws -> Int {
        guard let text = try store.text(forKey: StoredKey.freezesUsed.rawKey), text != "null" else { return 0 }
        guard let used = StoredJSON.decode(Int.self, text) else { throw PersistedStore.StoreError.valueNotReadable(.freezesUsed) }
        return used
    }

    /// The month stored, nil when the key is absent or `null`. Throws when it is there and does not read as text: the ledger is then left alone.
    static func storedFreezeMonth(_ store: PersistedStore) throws -> String? {
        guard let text = try store.text(forKey: StoredKey.freezeMonth.rawKey), text != "null" else { return nil }
        guard let month = StoredJSON.decode(String.self, text) else { throw PersistedStore.StoreError.valueNotReadable(.freezeMonth) }
        return month
    }
}

extension Telemetry {
    /// Sends what applying one daily or habit action caused, as `useStore`'s
    /// actions do on the web side: the action's events, and for a new locking
    /// daily `first_block_created` once per install, whose firing records the
    /// install's first locking item (P1-14). Call it once per applied action,
    /// from where the action was applied and never from a view body.
    public func track<Item: Equatable>(_ result: ItemRules.Result<Item>) {
        track(result.events)
        if let first = result.firstLocking,
           trackOnce(.firstBlockCreated, ["type": .string("daily"), "source": .string(first.source), "user_set": .bool(first.userSet)]) {
            rememberFirstLocking(userSet: first.userSet)
        }
    }

    /// Sends item events (an emergency pass's, a freeze's), once each.
    public func track(_ events: [ItemRules.Event]) {
        for event in events { track(event.event, event.props.mapValues { Optional($0) }) }
    }
}
