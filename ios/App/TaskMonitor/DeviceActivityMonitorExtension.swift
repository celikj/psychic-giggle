import Foundation
import DeviceActivity
import ManagedSettings

#if canImport(FamilyControls)
import FamilyControls
#endif

/// Runs headless whenever one of TaskLock's DeviceActivity schedules ticks
/// over: the daily midnight schedule (all-day locking items), the per-time
/// schedules for timed locking dailies, a focus session, a scheduled block or
/// an emergency pass. Each kind owns one named shield store (ShieldContext in
/// TaskLockShield.swift) and only ever changes that one, so apps re-lock and
/// unlock on time even when TaskLock itself is never opened, and the end of
/// one can't lift another's shield.
class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        migrateLegacyShieldIfNeeded()

        guard let defaults = TaskLockShared.defaults,
              defaults.bool(forKey: TaskLockShared.enabledKey) else { return }

        let today = TaskLockShared.localDateString()
        let name = activity.rawValue

        #if canImport(FamilyControls)
        if name.hasPrefix("tasklock.focus.") {
            if let selection = TaskLockShared.loadSelection(key: TaskLockShared.focusSelectionKey) {
                TaskLockShared.setShield(.focus, on: true, selection: selection)
            }
            return
        }

        if name.hasPrefix(TaskLockShared.scheduledBlockActivityPrefix) {
            if let selection = TaskLockShared.loadSelection(key: TaskLockShared.selectionKey) {
                TaskLockShared.setShield(.schedule, on: true, selection: selection)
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
            TaskLockShared.setShield(.tasks, on: true, selection: selection)
        }
        #endif
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        migrateLegacyShieldIfNeeded()

        guard let defaults = TaskLockShared.defaults else { return }
        let name = activity.rawValue
        let enabled = defaults.bool(forKey: TaskLockShared.enabledKey)

        #if canImport(FamilyControls)
        // A focus session's end lifts the focus shield, whether or not task
        // blocking is on (focus sessions work without it).
        if name.hasPrefix("tasklock.focus.") {
            TaskLockShared.clearShield(.focus)
            return
        }

        // A scheduled block's end lifts the schedule shield, unless another
        // block is still in its window (overlapping blocks share the store).
        // With task blocking off, no block may shield at all.
        if name.hasPrefix(TaskLockShared.scheduledBlockActivityPrefix) {
            let anotherBlockActive = enabled && TaskLockShared.scheduledBlockActive(excluding: activity)
            TaskLockShared.setShield(.schedule, on: anotherBlockActive, selection: mainSelection())
            return
        }

        guard enabled else { return }

        // The emergency pass paused the task lock and scheduled blocks; bring
        // back whichever still applies. tasksLockShouldHold also counts a
        // timed locking daily that started during the pass: a pass ending at
        // 22:10 with a 21:30 routine still open must re-lock.
        if name == TaskLockShared.emergencyActivityName {
            TaskLockShared.setShield(.tasks, on: TaskLockShared.tasksLockShouldHold(), selection: mainSelection())
            TaskLockShared.setShield(.schedule, on: TaskLockShared.scheduledBlockActive(), selection: mainSelection())
            return
        }

        // The day schedules' 23:59 ends (midnight and timed dailies): keep the
        // task lock if locking items are still pending today, else lift it.
        let today = TaskLockShared.localDateString()
        let pending = defaults.stringArray(forKey: TaskLockShared.pendingDatesKey) ?? []
        TaskLockShared.setShield(.tasks, on: pending.contains(today), selection: mainSelection())
        #endif
    }

    #if canImport(FamilyControls)
    private func mainSelection() -> FamilyActivitySelection? {
        TaskLockShared.loadSelection(key: TaskLockShared.selectionKey)
    }
    #endif

    /// The first callback after the update to named stores hands the old
    /// default store's shield over to them (see TaskLockShield.swift).
    private func migrateLegacyShieldIfNeeded() {
        #if canImport(FamilyControls)
        TaskLockShared.migrateLegacyShieldIfNeeded(scheduleActive: { TaskLockShared.scheduledBlockActive() })
        #endif
    }
}
