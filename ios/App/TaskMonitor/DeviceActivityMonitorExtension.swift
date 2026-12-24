import Foundation
import DeviceActivity
import ManagedSettings

#if canImport(FamilyControls)
import FamilyControls
#endif

#if canImport(WidgetKit)
import WidgetKit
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
        // Last, once the shield work below is done, whichever way it returns.
        defer { Self.reloadWidgetsIfShown(activity) }
        migrateLegacyShieldIfNeeded()

        #if canImport(FamilyControls)
        let name = activity.rawValue

        // A focus session's start: shield the focus selection. Before the
        // "Lock until tasks done" check below, because focus sessions work
        // without it (intervalDidEnd already treats them that way).
        if name.hasPrefix(TaskLockShared.focusActivityNamePrefix) {
            if let selection = TaskLockShared.loadSelection(key: TaskLockShared.focusSelectionKey) {
                TaskLockShared.setShield(.focus, on: true, selection: selection)
            }
            return
        }
        #endif

        guard let defaults = TaskLockShared.defaults,
              defaults.bool(forKey: TaskLockShared.enabledKey) else { return }

        #if canImport(FamilyControls)
        // A scheduled block's or a calendar window's start (P3-14): the same shield.
        if TaskLockShared.isScheduleActivity(name) {
            // A block on a dated break (P3-20) stays registered so it resumes on time without the app, and shields nothing until then.
            if TaskLockShared.blockSnoozed(activityName: name) { return }
            if let selection = TaskLockShared.loadSelection(key: TaskLockShared.selectionKey) {
                TaskLockShared.setShield(.schedule, on: true, selection: selection)
            }
            return
        }

        // A new day: the task lock follows the new day's items, on or off.
        // It used to only ever switch on here, so a lock left over from the
        // day before (re-applied at 23:59, see intervalDidEnd) stayed until
        // the app was opened. Only the tasks store is touched, so a focus
        // session or scheduled block running across midnight keeps its
        // shield. iOS may deliver this late, at the first use of the device
        // after midnight; tasksLockShouldHold judges the actual time, so a
        // timed daily that has started by then counts too.
        if name == TaskLockShared.midnightActivityName {
            TaskLockShared.setShield(.tasks, on: TaskLockShared.tasksLockShouldHold(), selection: mainSelection())
            return
        }

        // A timed locking daily's start time: lock if it's still open today.
        if let time = TaskLockShared.time(fromActivityName: name),
           TaskLockShared.loadPendingTimedDates()[time]?.contains(TaskLockShared.localDateString()) ?? false {
            TaskLockShared.setShield(.tasks, on: true, selection: mainSelection())
        }
        #endif
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        defer { Self.reloadWidgetsIfShown(activity) }
        migrateLegacyShieldIfNeeded()

        guard let defaults = TaskLockShared.defaults else { return }
        let name = activity.rawValue
        let enabled = defaults.bool(forKey: TaskLockShared.enabledKey)

        #if canImport(FamilyControls)
        // A focus session's end lifts the focus shield, whether or not task
        // blocking is on (focus sessions work without it), and unregisters
        // the session's one-shot schedule so they can't pile up. All sessions
        // share the focus store, so the shield stays while another session is
        // running: this end may be an older session's, delivered late or
        // caused by startFocus stopping it after registering a new one.
        if name.hasPrefix(TaskLockShared.focusActivityNamePrefix) {
            let newerSessionRunning = TaskLockShared.focusSessionActive(excluding: activity)
            DeviceActivityCenter().stopMonitoring([activity])
            if !newerSessionRunning { TaskLockShared.clearShield(.focus) }
            return
        }

        // A scheduled block's end lifts the schedule shield, unless another
        // block is still in its window (overlapping blocks share the store).
        // With task blocking off, no block may shield at all.
        // A calendar window is one-shot: it is unregistered at its end, so the windows never pile up.
        if TaskLockShared.isScheduleActivity(name) {
            let anotherBlockActive = enabled && TaskLockShared.scheduledBlockActive(excluding: activity)
            if name.hasPrefix(TaskLockShared.calendarActivityPrefix) { DeviceActivityCenter().stopMonitoring([activity]) }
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

        // The day schedules' 23:59 ends (midnight and timed dailies). This
        // used to re-apply the lock for today's still-pending items, which
        // then carried into the next morning. Now the lock follows the day
        // that starts at the coming midnight (dayEndReference), so today's
        // lock ends a minute early rather than hours late, and the next
        // day's all-day items lock a minute early.
        TaskLockShared.setShield(
            .tasks,
            on: TaskLockShared.tasksLockShouldHold(at: Self.dayEndReference(for: Date())),
            selection: mainSelection()
        )
        #endif
    }

    /// The moment a day schedule's 23:59 end is judged at. On time (during
    /// the day's last minute) it's the coming midnight, so the task lock
    /// already follows the new day. iOS only delivers callbacks while the
    /// device is in use, so the end can also arrive later, after midnight;
    /// then the new day has begun and it's judged at the actual time.
    static func dayEndReference(for now: Date, calendar: Calendar = .current) -> Date {
        let time = calendar.dateComponents([.hour, .minute], from: now)
        guard time.hour == 23, time.minute == 59,
              let nextMidnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
        else { return now }
        return nextMidnight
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

    /// Whether the widgets show what this activity changes. They show the
    /// task lock (locking items, the new day, the emergency pass ending), not
    /// focus sessions or scheduled blocks, so those skip the reload.
    static func widgetsShow(_ activityName: String) -> Bool {
        !activityName.hasPrefix(TaskLockShared.focusActivityNamePrefix)
            && !TaskLockShared.isScheduleActivity(activityName)
    }

    /// Redraws the widgets, so the lock state they show changes with this
    /// callback (a timed locking daily starting at its time, the new day at
    /// midnight) without waiting for the app to be opened (P1-05). Their own
    /// timelines already carry an entry for each start time; this covers a
    /// device that was asleep at that minute.
    ///
    /// Always the last thing a callback does (a `defer`): this extension
    /// runs under a very small memory limit, and if it is ever stopped, the
    /// shield must already be set. A stale widget is the lesser failure.
    static func reloadWidgetsIfShown(_ activity: DeviceActivityName) {
        guard widgetsShow(activity.rawValue) else { return }
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}
