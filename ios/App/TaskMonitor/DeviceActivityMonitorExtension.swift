import Foundation
import DeviceActivity
import ManagedSettings

#if canImport(FamilyControls)
import FamilyControls
#endif

#if canImport(WidgetKit)
import WidgetKit
#endif

class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        defer { Self.reloadWidgetsIfShown(activity) }
        migrateLegacyShieldIfNeeded()

        #if canImport(FamilyControls)
        let name = activity.rawValue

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
        if TaskLockShared.isScheduleActivity(name) {
            if TaskLockShared.blockSnoozed(activityName: name) { return }
            if let selection = TaskLockShared.loadSelection(key: TaskLockShared.selectionKey) {
                TaskLockShared.setShield(.schedule, on: true, selection: selection)
            }
            return
        }

        if name == TaskLockShared.midnightActivityName {
            TaskLockShared.setShield(.tasks, on: TaskLockShared.tasksLockShouldHold(), selection: mainSelection())
            return
        }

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
        if name.hasPrefix(TaskLockShared.focusActivityNamePrefix) {
            let newerSessionRunning = TaskLockShared.focusSessionActive(excluding: activity)
            DeviceActivityCenter().stopMonitoring([activity])
            if !newerSessionRunning { TaskLockShared.clearShield(.focus) }
            return
        }

        if TaskLockShared.isScheduleActivity(name) {
            let anotherBlockActive = enabled && TaskLockShared.scheduledBlockActive(excluding: activity)
            if name.hasPrefix(TaskLockShared.calendarActivityPrefix) { DeviceActivityCenter().stopMonitoring([activity]) }
            TaskLockShared.setShield(.schedule, on: anotherBlockActive, selection: mainSelection())
            return
        }

        guard enabled else { return }

        if name == TaskLockShared.emergencyActivityName {
            TaskLockShared.setShield(.tasks, on: TaskLockShared.tasksLockShouldHold(), selection: mainSelection())
            TaskLockShared.setShield(.schedule, on: TaskLockShared.scheduledBlockActive(), selection: mainSelection())
            return
        }

        TaskLockShared.setShield(
            .tasks,
            on: TaskLockShared.tasksLockShouldHold(at: Self.dayEndReference(for: Date())),
            selection: mainSelection()
        )
        #endif
    }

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

    private func migrateLegacyShieldIfNeeded() {
        #if canImport(FamilyControls)
        TaskLockShared.migrateLegacyShieldIfNeeded(scheduleActive: { TaskLockShared.scheduledBlockActive() })
        #endif
    }

    static func widgetsShow(_ activityName: String) -> Bool {
        !activityName.hasPrefix(TaskLockShared.focusActivityNamePrefix)
            && !TaskLockShared.isScheduleActivity(activityName)
    }

    static func reloadWidgetsIfShown(_ activity: DeviceActivityName) {
        guard widgetsShow(activity.rawValue) else { return }
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}
