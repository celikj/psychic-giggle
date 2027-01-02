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
        defer {
            TaskLockShared.armNextCalendarWindows()
            Self.reloadWidgetsIfShown(activity)
        }
        migrateLegacyShieldIfNeeded()
        if opensEverything(activity) { return }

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
            if TaskLockShared.blockSnoozed(activityName: name) || TaskLockShared.passRuns() { return }
            if let selection = TaskLockShared.loadSelection(key: TaskLockShared.selectionKey) {
                TaskLockShared.setShield(.schedule, on: true, selection: selection)
            }
            return
        }

        if name == TaskLockShared.midnightActivityName {
            holdTasks(TaskLockShared.tasksLockShouldHold())
            return
        }

        if let time = TaskLockShared.time(fromActivityName: name), TaskLockShared.timeReached(time),
           TaskLockShared.loadPendingTimedDates()[time]?.contains(TaskLockShared.localDateString()) ?? false {
            holdTasks(true)
        }
        #endif
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        defer {
            TaskLockShared.armNextCalendarWindows()
            Self.reloadWidgetsIfShown(activity)
        }
        migrateLegacyShieldIfNeeded()
        if opensEverything(activity) { return }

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
            let oneShot = name.hasPrefix(TaskLockShared.calendarActivityPrefix)
            let endedEarly = !oneShot && TaskLockShared.scheduleHolds(activity, at: Date().addingTimeInterval(Self.endTolerance))
            let holds = enabled && !TaskLockShared.passRuns() && (endedEarly || TaskLockShared.scheduledBlockActive(excluding: activity))
            if oneShot { DeviceActivityCenter().stopMonitoring([activity]) }
            TaskLockShared.setShield(.schedule, on: holds, selection: mainSelection())
            return
        }

        guard enabled else { return }

        if name == TaskLockShared.emergencyActivityName {
            if TaskLockShared.passRuns(at: Date().addingTimeInterval(Self.endTolerance)) { return }
            TaskLockShared.savePassEnd(nil)
            TaskLockShared.setShield(.tasks, on: TaskLockShared.tasksLockShouldHold(), selection: mainSelection())
            TaskLockShared.setShield(.schedule, on: TaskLockShared.scheduledBlockActive(), selection: mainSelection())
            return
        }

        holdTasks(TaskLockShared.tasksLockShouldHold(at: Self.dayEndReference(for: Date())))
        #endif
    }

    private static let endTolerance: TimeInterval = 60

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

    private func holdTasks(_ on: Bool) {
        TaskLockShared.setShield(.tasks, on: on && !TaskLockShared.passRuns(), selection: mainSelection())
    }
    #endif

    private func opensEverything(_ activity: DeviceActivityName) -> Bool {
        let own = activity.rawValue == TaskLockShared.accessActivityName
        guard TaskLockShared.accessEnded(at: Date().addingTimeInterval(own ? Self.endTolerance : 0)) else { return own }
        #if canImport(FamilyControls)
        TaskLockShared.openEverything()
        #endif
        return true
    }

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
