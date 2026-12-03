import Foundation
import DeviceActivity
import ManagedSettings

#if canImport(FamilyControls)
import FamilyControls
#endif

/// Runs headless whenever one of TaskLock's DeviceActivity schedules ticks
/// over: the daily midnight schedule (all-day locking items), or one of the
/// per-time schedules registered for timed locking dailies. Either way, if
/// today is in the relevant pending-dates set (as last synced by the app),
/// it re-applies the shield — so apps re-lock even when TaskLock itself is
/// never opened.
class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    private let store = ManagedSettingsStore()

    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)

        guard let defaults = TaskLockShared.defaults,
              defaults.bool(forKey: TaskLockShared.enabledKey) else { return }

        let today = TaskLockShared.localDateString()
        let name = activity.rawValue
        
        #if canImport(FamilyControls)
        if name.hasPrefix("tasklock.focus.") {
            if let selection = TaskLockShared.loadSelection(key: TaskLockShared.focusSelectionKey) {
                TaskLockShared.applyShield(selection, to: store)
            }
            return
        }
        
        if name.hasPrefix("tasklock.sched.") {
            if let selection = TaskLockShared.loadSelection(key: TaskLockShared.selectionKey) {
                TaskLockShared.applyShield(selection, to: store)
            }
            return
        }
        #endif

        let isPending: Bool
        if name == TaskLockShared.midnightActivityName {
            let pending = defaults.stringArray(forKey: TaskLockShared.pendingDatesKey) ?? []
            isPending = pending.contains(today)
        } else if let time = TaskLockShared.time(fromActivityName: name) {
            let pendingByTime = TaskLockShared.loadPendingTimedDates()
            isPending = pendingByTime[time]?.contains(today) ?? false
        } else {
            isPending = false
        }
        guard isPending else { return }

        #if canImport(FamilyControls)
        if let selection = TaskLockShared.loadSelection(key: TaskLockShared.selectionKey) {
            TaskLockShared.applyShield(selection, to: store)
        }
        #endif
    }
    
    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)

        guard let defaults = TaskLockShared.defaults else { return }
        let name = activity.rawValue

        guard defaults.bool(forKey: TaskLockShared.enabledKey) else {
            // Focus sessions shield apps whether or not task blocking is on,
            // so a focus session's end has to lift its shield either way.
            // This guard used to return first, leaving the focus apps locked
            // until TaskLock was next opened. With task blocking off, nothing
            // else is allowed to hold a shield, so clearing is safe.
            if name.hasPrefix("tasklock.focus.") { clearShield() }
            return
        }

        // There is a single ManagedSettingsStore shield, so the end of a focus
        // session, scheduled block or emergency pass can't just clear it:
        // re-apply the task shield if locking items are still pending today,
        // otherwise clear it. (Whether another scheduled block is still active
        // isn't known here; the app re-syncs when it's next opened.)
        #if canImport(FamilyControls)
        let today = TaskLockShared.localDateString()
        let pending = defaults.stringArray(forKey: TaskLockShared.pendingDatesKey) ?? []

        // pendingDates only covers to-dos and all-day dailies. A timed locking
        // daily that has already started keeps apps locked too — e.g. an
        // emergency pass ending at 22:10 while a 21:30 routine is still open
        // used to leave apps unlocked for the rest of the night. Not applied
        // to the day schedules' own 23:59 ends, whose behaviour is unchanged.
        let isDayScheduleEnd = name == TaskLockShared.midnightActivityName
            || TaskLockShared.time(fromActivityName: name) != nil
        let tasksPending = pending.contains(today)
            || (!isDayScheduleEnd && timedLockHasStarted(today: today))

        if tasksPending {
            if let selection = TaskLockShared.loadSelection(key: TaskLockShared.selectionKey) {
                TaskLockShared.applyShield(selection, to: store)
            }
        } else {
            clearShield()
        }
        #endif
    }

    private func clearShield() {
        store.shield.applications = nil
        store.shield.applicationCategories = nil
        store.shield.webDomains = nil
    }

    /// True if a timed locking daily due today has reached its start time and
    /// was still open when the app last synced.
    private func timedLockHasStarted(today: String, now: Date = Date()) -> Bool {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: now)
        let nowMinutes = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        return TaskLockShared.loadPendingTimedDates().contains { entry in
            guard entry.value.contains(today),
                  let start = TaskLockShared.hourMinute(from: entry.key) else { return false }
            return start.hour * 60 + start.minute <= nowMinutes
        }
    }
}
