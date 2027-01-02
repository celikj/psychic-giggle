import Foundation

#if canImport(FamilyControls)
import FamilyControls
import ManagedSettings
#endif

#if canImport(DeviceActivity)
import DeviceActivity
#endif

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

    static func loadRecentApps() -> [ApplicationToken] {
        guard let data = defaults?.data(forKey: recentAppsKey) else { return [] }
        return (try? JSONDecoder().decode([ApplicationToken].self, from: data)) ?? []
    }

    static func saveRecentApps(_ apps: [ApplicationToken]) {
        if let data = try? JSONEncoder().encode(apps) {
            defaults?.set(data, forKey: recentAppsKey)
        }
    }

    static func applyShield(_ selection: FamilyActivitySelection, to store: ManagedSettingsStore) {
        store.shield.applications = selection.applicationTokens.isEmpty ? nil : selection.applicationTokens
        store.shield.applicationCategories = selection.categoryTokens.isEmpty
            ? nil
            : .specific(selection.categoryTokens)
        store.shield.webDomains = selection.webDomainTokens.isEmpty ? nil : selection.webDomainTokens
        store.application.denyAppRemoval = uninstallLockWanted() && isShielding(store) ? true : nil
    }
    #endif
}

enum ShieldContext: String, CaseIterable {
    case tasks
    case schedule
    case focus
}

extension TaskLockShared {
    static let legacyStoreMigratedKey = "tasklock.shieldStoresMigrated"
    static let emergencyActivityName = "tasklock.emergency"
    static let scheduledBlockActivityPrefix = "tasklock.sched."

    static func isScheduleActivity(_ name: String) -> Bool {
        name.hasPrefix(scheduledBlockActivityPrefix) || name.hasPrefix(calendarActivityPrefix)
    }

    static func dateWindowContains(start: DateComponents, end: DateComponents, date: Date,
                                   calendar: Calendar = .current) -> Bool {
        guard let from = calendar.date(from: start), let to = calendar.date(from: end) else { return false }
        return from <= date && date < to
    }
    static let focusActivityNamePrefix = "tasklock.focus."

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
    static func scheduledBlockActive(at date: Date = Date(), excluding: DeviceActivityName? = nil) -> Bool {
        DeviceActivityCenter().activities.contains { $0 != excluding && scheduleHolds($0, at: date) }
    }

    static func scheduleHolds(_ activity: DeviceActivityName, at date: Date) -> Bool {
        let name = activity.rawValue
        guard isScheduleActivity(name), !blockSnoozed(activityName: name, at: date),
              let schedule = DeviceActivityCenter().schedule(for: activity) else { return false }
        if name.hasPrefix(calendarActivityPrefix) {
            return dateWindowContains(start: schedule.intervalStart, end: schedule.intervalEnd, date: date)
        }
        return weeklyWindowContains(start: schedule.intervalStart, end: schedule.intervalEnd, date: date)
    }

    static func oneShotWindowActive(at date: Date = Date()) -> Bool {
        let center = DeviceActivityCenter()
        return center.activities.contains { activity in
            guard activity.rawValue.hasPrefix(calendarActivityPrefix), let schedule = center.schedule(for: activity) else { return false }
            return dateWindowContains(start: schedule.intervalStart, end: schedule.intervalEnd, date: date)
        }
    }

    static func windowSchedule(from start: Date, to end: Date, now: Date, calendar: Calendar = .current) -> DeviceActivitySchedule? {
        let from = max(start, now)
        guard let until = registeredEnd(from: from, end: end) else { return nil }
        let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        return DeviceActivitySchedule(
            intervalStart: calendar.dateComponents(parts, from: from),
            intervalEnd: calendar.dateComponents(parts, from: until),
            repeats: false
        )
    }

    static func armNextCalendarWindows(at now: Date = Date()) {
        guard defaults?.bool(forKey: enabledKey) ?? false, !accessEnded(at: now) else { return }
        let next = nextWindows(loadCalendarQueue(), at: now)
        guard !next.isEmpty else { return }
        let center = DeviceActivityCenter()
        let registered = Set(center.activities.map(\.rawValue))
        for window in next where !registered.contains(window.activityName) {
            guard let schedule = windowSchedule(from: window.start, to: window.end, now: now) else { continue }
            try? center.startMonitoring(DeviceActivityName(window.activityName), during: schedule)
        }
    }

    static func stopFocusActivities(keeping: DeviceActivityName? = nil) {
        let center = DeviceActivityCenter()
        let focus = center.activities.filter {
            $0.rawValue.hasPrefix(focusActivityNamePrefix) && $0 != keeping
        }
        if !focus.isEmpty { center.stopMonitoring(focus) }
    }

    static func focusSessionActive(at date: Date = Date(), excluding: DeviceActivityName? = nil) -> Bool {
        let center = DeviceActivityCenter()
        return center.activities.contains { activity in
            guard activity.rawValue.hasPrefix(focusActivityNamePrefix), activity != excluding,
                  let schedule = center.schedule(for: activity) else { return false }
            return dailyWindowContains(start: schedule.intervalStart, end: schedule.intervalEnd, date: date)
        }
    }
    #endif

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
        store.application.denyAppRemoval = nil
    }

    static func openEverything() {
        saveUninstallLock(false)
        for context in ShieldContext.allCases { clearShield(context) }
    }

    static func applyUninstallLock() {
        let wanted = uninstallLockWanted()
        for context in ShieldContext.allCases {
            let shieldStore = store(context)
            shieldStore.application.denyAppRemoval = wanted && isShielding(shieldStore) ? true : nil
        }
    }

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
        legacy.clearAllSettings()
        defaults.set(true, forKey: legacyStoreMigratedKey)
    }
    #endif
}
