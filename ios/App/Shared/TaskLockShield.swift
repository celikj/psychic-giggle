import Foundation

#if canImport(FamilyControls)
import FamilyControls
import ManagedSettings
#endif

#if canImport(DeviceActivity)
import DeviceActivity
#endif

/// The Screen Time half of the shared layer: reading back the user's app
/// selection and turning it into a shield. Split out of TaskLockShared.swift
/// because importing FamilyControls / ManagedSettings makes a target a Screen
/// Time API user in App Review's automated analysis, which then requires the
/// Family Controls entitlement on that target. Only the app and the
/// DeviceActivity monitor extension compile this file — both carry the
/// entitlement; the widget extension does not and must not link these
/// frameworks.
extension TaskLockShared {
    #if canImport(FamilyControls)
    static func loadSelection(key: String = selectionKey) -> FamilyActivitySelection? {
        guard let data = defaults?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(FamilyActivitySelection.self, from: data)
    }

    static func saveSelection(_ selection: FamilyActivitySelection, key: String = selectionKey) {
        if let data = try? JSONEncoder().encode(selection) {
            defaults?.set(data, forKey: key)
        }
    }

    static func applyShield(_ selection: FamilyActivitySelection, to store: ManagedSettingsStore) {
        store.shield.applications = selection.applicationTokens.isEmpty ? nil : selection.applicationTokens
        store.shield.applicationCategories = selection.categoryTokens.isEmpty
            ? nil
            : .specific(selection.categoryTokens)
        store.shield.webDomains = selection.webDomainTokens.isEmpty ? nil : selection.webDomainTokens
        // The uninstall lock (P3-20) rides on the shield: on while this store shields and the setting is on, and lifted with the shield (`clearShield`).
        store.application.denyAppRemoval = uninstallLockWanted() && isShielding(store) ? true : nil
    }
    #endif
}

// MARK: - One shield store per feature (roadmap P1-06)

/// What a shield is for. Each context has its own named ManagedSettingsStore,
/// so ending one (a focus session, a scheduled block, the day's tasks) can
/// never lift another's shield: iOS blocks an app while any store shields it.
/// Before P1-06 all three shared the unnamed default store, so e.g. a focus
/// session ending inside a scheduled block unlocked the apps.
enum ShieldContext: String, CaseIterable {
    /// Locking to-dos and dailies still pending today. Main selection.
    case tasks
    /// Inside a scheduled block's window. Main selection.
    case schedule
    /// A focus session is running. Focus selection.
    case focus
}

extension TaskLockShared {
    /// Set once the shield of the unnamed default store (every build before
    /// P1-06) has been handed over to the named stores.
    static let legacyStoreMigratedKey = "tasklock.shieldStoresMigrated"
    /// DeviceActivity name of the emergency pass's re-lock.
    static let emergencyActivityName = "tasklock.emergency"
    /// Prefix of every scheduled block's DeviceActivity name; the same string
    /// as schedActivityPrefix in TaskLockShared.swift (private there).
    static let scheduledBlockActivityPrefix = "tasklock.sched."
    /// Prefix of every calendar lock's DeviceActivity name (P3-14): a one-shot
    /// window for a calendar event, shielded in the schedule store like a
    /// scheduled block.
    static let calendarActivityPrefix = "tasklock.cal."

    /// Whether an activity shields the schedule store: a scheduled block or a calendar window.
    static func isScheduleActivity(_ name: String) -> Bool {
        name.hasPrefix(scheduledBlockActivityPrefix) || name.hasPrefix(calendarActivityPrefix)
    }

    /// Whether `date` falls inside a one-shot window given as full date components (a calendar window), end exclusive.
    static func dateWindowContains(start: DateComponents, end: DateComponents, date: Date,
                                   calendar: Calendar = .current) -> Bool {
        guard let from = calendar.date(from: start), let to = calendar.date(from: end) else { return false }
        return from <= date && date < to
    }
    /// Prefix of every focus session's DeviceActivity name; the same string as
    /// focusActivityPrefix in TaskLockShared.swift (private there).
    static let focusActivityNamePrefix = "tasklock.focus."

    /// Whether the task lock should be on at `date`, from what the app last
    /// synced: a locking to-do or all-day locking daily pending that day, or
    /// a timed locking daily pending that day whose start time has passed.
    /// The native counterpart of `!allLockingDone` in src/lib/storeLogic.ts.
    static func tasksLockShouldHold(at date: Date = Date()) -> Bool {
        let day = localDateString(date)
        if (defaults?.stringArray(forKey: pendingDatesKey) ?? []).contains(day) { return true }
        let comps = Calendar.current.dateComponents([.hour, .minute], from: date)
        let minutes = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        return loadPendingTimedDates().contains { time, dates in
            guard dates.contains(day), let start = hourMinute(from: time) else { return false }
            return start.hour * 60 + start.minute <= minutes
        }
    }

    /// Whether `date` falls inside a weekly window given as DeviceActivity
    /// schedule components (weekday 1 = Sunday, hour, minute), end exclusive.
    /// A window whose end is at or before its start runs into the next week,
    /// e.g. Saturday 22:00 to Sunday 06:00. Mirrors computeActiveSchedules in
    /// src/lib/focusSessions.ts.
    static func weeklyWindowContains(start: DateComponents, end: DateComponents, date: Date,
                                     calendar: Calendar = .current) -> Bool {
        guard let sw = start.weekday, let sh = start.hour, let sm = start.minute,
              let ew = end.weekday, let eh = end.hour, let em = end.minute else { return false }
        let now = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        guard let nw = now.weekday, let nh = now.hour, let nm = now.minute else { return false }
        let week = 7 * 24 * 60
        func minuteOfWeek(_ weekday: Int, _ hour: Int, _ minute: Int) -> Int {
            (weekday - 1) * 24 * 60 + hour * 60 + minute
        }
        let s = minuteOfWeek(sw, sh, sm)
        var e = minuteOfWeek(ew, eh, em)
        if e <= s { e += week }
        var n = minuteOfWeek(nw, nh, nm)
        if n < s { n += week }
        return n < e
    }

    #if canImport(DeviceActivity)
    /// Whether a scheduled block is in its window at `date`, read from the
    /// DeviceActivity schedules the app registered (one per block and
    /// weekday), so the app and the monitor extension agree without another
    /// copy of the blocks. `excluding` leaves out the block whose interval
    /// just ended, in case its callback runs a moment early.
    static func scheduledBlockActive(at date: Date = Date(), excluding: DeviceActivityName? = nil) -> Bool {
        let center = DeviceActivityCenter()
        return center.activities.contains { activity in
            guard isScheduleActivity(activity.rawValue), activity != excluding,
                  // A block on a break (P3-20) is registered but holds nothing until its break ends.
                  !blockSnoozed(activityName: activity.rawValue, at: date),
                  let schedule = center.schedule(for: activity) else { return false }
            if activity.rawValue.hasPrefix(calendarActivityPrefix) {
                return dateWindowContains(start: schedule.intervalStart, end: schedule.intervalEnd, date: date)
            }
            return weeklyWindowContains(start: schedule.intervalStart, end: schedule.intervalEnd, date: date)
        }
    }

    /// Whether a one-shot window (a calendar event's, or the rest of a block's after its break) is running at `date`, read from what is registered: what the app shields by, so it never shields a window nothing would end.
    static func oneShotWindowActive(at date: Date = Date()) -> Bool {
        let center = DeviceActivityCenter()
        return center.activities.contains { activity in
            guard activity.rawValue.hasPrefix(calendarActivityPrefix), let schedule = center.schedule(for: activity) else { return false }
            return dateWindowContains(start: schedule.intervalStart, end: schedule.intervalEnd, date: date)
        }
    }

    /// Stops every focus-session schedule except `keeping`. Each session
    /// registers its own one-shot activity, and nothing stopped them when a
    /// session ended with the app closed, so they could pile up: iOS limits
    /// how many activities an app can monitor (scheduled blocks already use
    /// one per weekday), and once full, registering a block or a timed daily
    /// fails silently. Called after a new session registers (keeping it), on
    /// cancel (keeping none), and by the monitor when a session ends, so at
    /// most one is ever registered.
    ///
    /// Stopping an activity can deliver its intervalDidEnd (reported on the
    /// Apple Developer Forums, thread 774285), and an old session's end can
    /// also arrive late. That's why a new session registers before the old
    /// ones are stopped, and why the monitor keeps the focus shield while
    /// focusSessionActive says another session is running.
    static func stopFocusActivities(keeping: DeviceActivityName? = nil) {
        let center = DeviceActivityCenter()
        let focus = center.activities.filter {
            $0.rawValue.hasPrefix(focusActivityNamePrefix) && $0 != keeping
        }
        if !focus.isEmpty { center.stopMonitoring(focus) }
    }

    /// Whether a registered focus session other than `excluding` is in its
    /// window at `date`. The monitor asks this when a focus schedule ends:
    /// the focus store is shared by all sessions, so an older session's end
    /// (late, or caused by stopping it) must not lift a newer session's
    /// shield.
    static func focusSessionActive(at date: Date = Date(), excluding: DeviceActivityName? = nil) -> Bool {
        let center = DeviceActivityCenter()
        return center.activities.contains { activity in
            guard activity.rawValue.hasPrefix(focusActivityNamePrefix), activity != excluding,
                  let schedule = center.schedule(for: activity) else { return false }
            return dailyWindowContains(start: schedule.intervalStart, end: schedule.intervalEnd, date: date)
        }
    }
    #endif

    /// Whether `date`'s time of day falls inside a window given as
    /// DeviceActivity schedule components (hour, minute, second), end
    /// exclusive. A window whose end is at or before its start runs past
    /// midnight, like a focus session started at 23:50.
    static func dailyWindowContains(start: DateComponents, end: DateComponents, date: Date,
                                    calendar: Calendar = .current) -> Bool {
        guard let sh = start.hour, let sm = start.minute, let eh = end.hour, let em = end.minute else { return false }
        let now = calendar.dateComponents([.hour, .minute, .second], from: date)
        func secondOfDay(_ hour: Int, _ minute: Int, _ second: Int) -> Int { hour * 3600 + minute * 60 + second }
        let s = secondOfDay(sh, sm, start.second ?? 0)
        let e = secondOfDay(eh, em, end.second ?? 0)
        let n = secondOfDay(now.hour ?? 0, now.minute ?? 0, now.second ?? 0)
        return e > s ? (n >= s && n < e) : (n >= s || n < e)
    }

    #if canImport(FamilyControls)
    static func store(_ context: ShieldContext) -> ManagedSettingsStore {
        ManagedSettingsStore(named: ManagedSettingsStore.Name("tasklock.shield.\(context.rawValue)"))
    }

    static func isShielding(_ context: ShieldContext) -> Bool {
        isShielding(store(context))
    }

    static func clearShield(_ context: ShieldContext) {
        clearShield(store(context))
    }

    /// Shields `selection` in the context's store, or lifts that store's
    /// shield when `on` is false or there is nothing to shield.
    static func setShield(_ context: ShieldContext, on: Bool, selection: FamilyActivitySelection?) {
        if on, let selection = selection {
            applyShield(selection, to: store(context))
        } else {
            clearShield(context)
        }
    }

    private static func isShielding(_ store: ManagedSettingsStore) -> Bool {
        store.shield.applications != nil
            || store.shield.applicationCategories != nil
            || store.shield.webDomains != nil
    }

    private static func clearShield(_ store: ManagedSettingsStore) {
        store.shield.applications = nil
        store.shield.applicationCategories = nil
        store.shield.webDomains = nil
        // No shield, no uninstall lock (P3-20): it can never outlive the block that set it.
        store.application.denyAppRemoval = nil
    }

    /// The uninstall lock (P3-20) on every shield store as the setting says now: on for each store that shields while the setting is on, off everywhere else. The app calls it when the setting changes (a reset included) and at launch; a shield set or lifted later carries it itself (`applyShield`, `clearShield`).
    static func applyUninstallLock() {
        let wanted = uninstallLockWanted()
        for context in ShieldContext.allCases {
            let shieldStore = store(context)
            shieldStore.application.denyAppRemoval = wanted && isShielding(shieldStore) ? true : nil
        }
    }

    /// Whether any shield store holds the uninstall lock now.
    static func uninstallLockHeld() -> Bool {
        ShieldContext.allCases.contains { store($0).application.denyAppRemoval == true }
    }

    /// Whether a store shields exactly what applyShield sets for `selection`:
    /// its apps, its sites and its categories. Categories count too, since
    /// category-only selections are common; without them two such
    /// selections would always look alike.
    private static func shieldMatches(_ store: ManagedSettingsStore, _ selection: FamilyActivitySelection) -> Bool {
        let shieldedCategories: Set<ActivityCategoryToken>
        if let policy = store.shield.applicationCategories {
            guard case let .specific(categories, _) = policy else { return false }
            shieldedCategories = categories
        } else {
            shieldedCategories = []
        }
        return (store.shield.applications ?? []) == selection.applicationTokens
            && (store.shield.webDomains ?? []) == selection.webDomainTokens
            && shieldedCategories == selection.categoryTokens
    }

    /// One-time hand-over from the unnamed default store, which every build
    /// before P1-06 used for all three contexts, to the named stores. Runs
    /// before anything else touches a shield, in the app (plugin load) and in
    /// the monitor extension (any callback), whichever comes first after the
    /// update; it is idempotent, so both running it is harmless.
    ///
    /// The named stores are filled first, from the same state the app and
    /// the monitor decide with, and only then is the old store cleared, so
    /// an update never unlocks apps that should stay locked:
    /// - tasks: when today's locking items are pending (tasksLockShouldHold);
    /// - schedule: when a scheduled block is in its window;
    /// - focus: when the old shield is exactly the focus selection (and not
    ///   the main one), i.e. a focus session started before the update is
    ///   still running. Builds before P1-06 never scheduled a focus session's
    ///   native end (the date-parsing bug fixed here), so no callback will
    ///   lift it: it stays until TaskLock is opened and its sync sees the
    ///   session is over, just as it did before the update. Sessions started
    ///   after the update end natively.
    /// Whatever the old store held beyond that was left over (e.g. the 23:59
    /// carry-over this task also fixes) and is dropped. Each store's own
    /// owner (the app's sync, or the monitor's callbacks) corrects it from
    /// then on.
    static func migrateLegacyShieldIfNeeded(scheduleActive: () -> Bool, now: Date = Date()) {
        guard let defaults = defaults, !defaults.bool(forKey: legacyStoreMigratedKey) else { return }
        let legacy = ManagedSettingsStore()
        if isShielding(legacy) {
            let main = loadSelection(key: selectionKey)
            if defaults.bool(forKey: enabledKey), let main = main {
                if tasksLockShouldHold(at: now) { applyShield(main, to: store(.tasks)) }
                if scheduleActive() { applyShield(main, to: store(.schedule)) }
            }
            if let focus = loadSelection(key: focusSelectionKey),
               shieldMatches(legacy, focus),
               !(main.map { shieldMatches(legacy, $0) } ?? false) {
                applyShield(focus, to: store(.focus))
            }
        }
        // The old builds only ever set shield settings here.
        legacy.clearAllSettings()
        defaults.set(true, forKey: legacyStoreMigratedKey)
    }
    #endif
}
