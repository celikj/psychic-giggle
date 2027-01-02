import Foundation
import TaskLockKit
import UIKit

#if canImport(FamilyControls)
import FamilyControls
import ManagedSettings
#endif

#if canImport(DeviceActivity)
import DeviceActivity
#endif

#if canImport(WidgetKit)
import WidgetKit
#endif

enum ShieldCoordinatorFailure: LocalizedError {
    case missingFocusSession
    case focusSelectionEmpty
    case focusEndRefused(String)
    case midnightSchedule(String)
    case missingShieldSnapshot
    case shieldSnapshotUnreadable

    var errorDescription: String? {
        switch self {
        case .missingFocusSession: return "Missing focus session id or endsAt."
        case .focusSelectionEmpty: return "Pick at least one app for focus sessions first."
        case .focusEndRefused(let reason): return "Could not schedule the end of the focus session. (\(reason))"
        case .missingShieldSnapshot: return "Missing shield snapshot."
        case .midnightSchedule(let reason): return "Could not schedule the midnight re-lock. (\(reason))"
        case .shieldSnapshotUnreadable: return "Shield snapshot could not be read or stored."
        }
    }
}

private let legacySelectionKey = "tasklock.familyActivitySelection"

@MainActor
final class ShieldCoordinator {
    static let shared = ShieldCoordinator()

    private init() {}

    #if canImport(FamilyControls)
    nonisolated static func loadSelection() -> FamilyActivitySelection? {
        if let selection = TaskLockShared.loadSelection() { return selection }
        if let data = UserDefaults.standard.data(forKey: legacySelectionKey),
           let selection = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data) {
            TaskLockShared.saveSelection(selection)
            UserDefaults.standard.removeObject(forKey: legacySelectionKey)
            return selection
        }
        return nil
    }

    nonisolated static func selectionCount(_ selection: FamilyActivitySelection) -> Int {
        selection.applicationTokens.count + selection.categoryTokens.count + selection.webDomainTokens.count
    }

    nonisolated static func isMainShielded() -> Bool {
        TaskLockShared.isShielding(.tasks) || TaskLockShared.isShielding(.schedule)
    }
    #endif

    func setShields(tasks: Bool, schedule: Bool, focus: Bool?) -> Bool {
        #if canImport(FamilyControls)
        let main = Self.loadSelection().flatMap { Self.selectionCount($0) > 0 ? $0 : nil }
        TaskLockShared.setShield(.tasks, on: tasks, selection: main)
        TaskLockShared.setShield(.schedule, on: schedule, selection: main)
        if let focusOn = focus {
            let selection = TaskLockShared.loadSelection(key: TaskLockShared.focusSelectionKey)
                .flatMap { Self.selectionCount($0) > 0 ? $0 : nil }
            TaskLockShared.setShield(.focus, on: focusOn, selection: selection)
        }
        Self.shieldsChanged()
        return Self.isMainShielded()
        #else
        return false
        #endif
    }

    func stopBlocking() {
        #if canImport(FamilyControls)
        TaskLockShared.clearShield(.tasks)
        TaskLockShared.clearShield(.schedule)
        Self.shieldsChanged()
        #endif
    }

    func updateSchedule(dates: [String], enabled: Bool, timedDates: [String: [String]]) throws -> Bool {
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        TaskLockShared.saveScheduleInputs(dates: dates, timedDates: timedDates, enabled: enabled, store: TaskLockShared.defaults)

        let center = DeviceActivityCenter()
        let authorization = AuthorizationCenter.shared.authorizationStatus

        if enabled && authorization == .notDetermined {
            let registered = center.activities.contains {
                $0.rawValue == TaskLockShared.midnightActivityName
                    || TaskLockShared.time(fromActivityName: $0.rawValue) != nil
            }
            return registered
        }

        let arming = BlockerRules.scheduleArming(
            enabled: enabled,
            approved: authorization == .approved,
            hasSelection: (Self.loadSelection().map { Self.selectionCount($0) > 0 } ?? false),
            dates: dates,
            timedDates: timedDates
        )

        let midnight = DeviceActivityName(TaskLockShared.midnightActivityName)
        let shouldMonitorMidnight = arming.midnight
        if shouldMonitorMidnight {
            if !center.activities.contains(midnight) {
                let schedule = DeviceActivitySchedule(
                    intervalStart: DateComponents(hour: 0, minute: 0),
                    intervalEnd: DateComponents(hour: 23, minute: 59),
                    repeats: true
                )
                do {
                    try center.startMonitoring(midnight, during: schedule)
                } catch {
                    refused("midnight", error)
                    throw ShieldCoordinatorFailure.midnightSchedule(error.localizedDescription)
                }
            }
        } else {
            center.stopMonitoring([midnight])
        }

        let desiredTimes = arming.times
        let currentTimes = Set(center.activities.compactMap { TaskLockShared.time(fromActivityName: $0.rawValue) })

        let namesToStop = currentTimes.subtracting(desiredTimes).map {
            DeviceActivityName(TaskLockShared.timedActivityName(for: $0))
        }
        if !namesToStop.isEmpty { center.stopMonitoring(namesToStop) }

        for time in desiredTimes.subtracting(currentTimes) {
            guard let comps = TaskLockShared.hourMinute(from: time) else { continue }
            let activity = DeviceActivityName(TaskLockShared.timedActivityName(for: time))
            let end = TaskLockShared.timedWindowEnd(hour: comps.hour, minute: comps.minute)
            let schedule = DeviceActivitySchedule(
                intervalStart: DateComponents(hour: comps.hour, minute: comps.minute),
                intervalEnd: DateComponents(hour: end.hour, minute: end.minute),
                repeats: true
            )
            do { try center.startMonitoring(activity, during: schedule) } catch { refused("timed", error) }
        }

        return shouldMonitorMidnight || !desiredTimes.isEmpty
        #else
        return false
        #endif
    }

    #if canImport(DeviceActivity)
    private func blockSchedules(_ blocks: [[String: Any]]) -> [DeviceActivityName: DeviceActivitySchedule] {
        var desired: [DeviceActivityName: DeviceActivitySchedule] = [:]
        for block in blocks {
            guard let id = block["id"] as? String,
                  (block["enabled"] as? Bool) ?? true,
                  let startTime = block["startTime"] as? String,
                  let endTime = block["endTime"] as? String,
                  let start = TaskLockShared.hourMinute(from: startTime),
                  let end = TaskLockShared.hourMinute(from: endTime) else { continue }
            let days = (block["days"] as? [Int]) ?? []
            let startMinutes = start.hour * 60 + start.minute
            let endMinutes = end.hour * 60 + end.minute
            for day in days {
                let name = DeviceActivityName(TaskLockShared.schedActivityName(for: id, day: day))
                var startComps = DateComponents()
                startComps.weekday = day + 1
                startComps.hour = start.hour
                startComps.minute = start.minute
                var endComps = DateComponents()
                endComps.weekday = TaskLockShared.blockEndWeekday(day: day, startMinutes: startMinutes, endMinutes: endMinutes)
                endComps.hour = end.hour
                endComps.minute = end.minute
                desired[name] = DeviceActivitySchedule(intervalStart: startComps, intervalEnd: endComps, repeats: true)
            }
        }
        return desired
    }

    private func stopOldBlockSchedules(_ desired: [DeviceActivityName: DeviceActivitySchedule], approved: Bool) {
        let center = DeviceActivityCenter()
        let old = center.activities.filter { name in
            guard name.rawValue.hasPrefix(TaskLockShared.scheduledBlockActivityPrefix) else { return false }
            guard let wanted = desired[name] else { return true }
            guard approved, let registered = center.schedule(for: name) else { return false }
            return !TaskLockShared.sameWeeklyTime(registered.intervalStart, wanted.intervalStart)
                || !TaskLockShared.sameWeeklyTime(registered.intervalEnd, wanted.intervalEnd)
        }
        if !old.isEmpty { center.stopMonitoring(old) }
    }

    private func startNewBlockSchedules(_ desired: [DeviceActivityName: DeviceActivitySchedule]) {
        let center = DeviceActivityCenter()
        let registered = Set(center.activities)
        for (name, schedule) in desired where !registered.contains(name) {
            do { try center.startMonitoring(name, during: schedule) } catch { refused("block", error) }
        }
    }
    #endif

    private static func queued(_ windows: [CalendarWindow]) -> [TaskLockShared.QueuedWindow] {
        windows.compactMap { window in
            guard let start = BlockerRules.date(fromISO: window.start), let end = BlockerRules.date(fromISO: window.end) else { return nil }
            return TaskLockShared.QueuedWindow(id: window.id, start: start, end: end)
        }
    }

    func updateCalendarWindows(_ windows: [TaskLockShared.QueuedWindow], now: Date) -> Bool {
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        let center = DeviceActivityCenter()
        var wanted = Set<DeviceActivityName>()
        var missing: [(DeviceActivityName, DeviceActivitySchedule)] = []
        let registered = center.activities.filter { $0.rawValue.hasPrefix(TaskLockShared.calendarActivityPrefix) }
        for window in windows where window.end > now {
            let name = DeviceActivityName(window.activityName)
            guard wanted.insert(name).inserted, !registered.contains(name),
                  let schedule = TaskLockShared.windowSchedule(from: window.start, to: window.end, now: now) else { continue }
            missing.append((name, schedule))
        }
        var retried: [(DeviceActivityName, DeviceActivitySchedule)] = []
        for (name, schedule) in missing {
            do { try center.startMonitoring(name, during: schedule) } catch { retried.append((name, schedule)) }
        }
        let toStop = registered.filter { !wanted.contains($0) }
        if !toStop.isEmpty { center.stopMonitoring(toStop) }
        for (name, schedule) in retried {
            do { try center.startMonitoring(name, during: schedule) } catch { scheduleFailures["window"] = Self.failureReason(error) }
        }
        return true
        #else
        return false
        #endif
    }

    #if canImport(DeviceActivity)
    private static func isFull(_ error: Error) -> Bool {
        if case .excessiveActivities? = error as? DeviceActivityCenter.MonitoringError { return true }
        return false
    }

    private func refused(_ family: String, _ error: Error) {
        if Self.isFull(error) { slotsFull = true }
        scheduleFailures[family] = Self.failureReason(error)
    }

    private static func failureReason(_ error: Error) -> String {
        guard let error = error as? DeviceActivityCenter.MonitoringError else { return "other" }
        switch error {
        case .excessiveActivities: return "full"
        case .intervalTooShort, .intervalTooLong: return "interval"
        case .invalidDateComponents: return "dates"
        case .unauthorized: return "unauthorized"
        default: return "other"
        }
    }

    private func startMonitoringFirst(_ name: DeviceActivityName, family: String, during schedule: DeviceActivitySchedule) -> String? {
        let center = DeviceActivityCenter()
        var windows = Self.oneShotWindowsLatestFirst()[...]
        while true {
            do {
                try center.startMonitoring(name, during: schedule)
                return nil
            } catch {
                guard Self.isFull(error), let window = windows.popFirst() else {
                    let reason = Self.failureReason(error)
                    reportScheduleFailure(family, reason: reason)
                    return reason
                }
                center.stopMonitoring([window])
            }
        }
    }
    #endif

    func startFocus(id: String?, endsAt: String?, seedFromMain: Bool) throws {
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        guard let id, let endsAt else {
            throw ShieldCoordinatorFailure.missingFocusSession
        }
        if seedFromMain {
            let focus = TaskLockShared.loadSelection(key: TaskLockShared.focusSelectionKey)
            if focus.map({ Self.selectionCount($0) == 0 }) ?? true,
               let main = Self.loadSelection(), Self.selectionCount(main) > 0 {
                TaskLockShared.saveSelection(main, key: TaskLockShared.focusSelectionKey)
            }
        }
        guard let selection = TaskLockShared.loadSelection(key: TaskLockShared.focusSelectionKey),
              Self.selectionCount(selection) > 0 else {
            throw ShieldCoordinatorFailure.focusSelectionEmpty
        }
        let activity = DeviceActivityName(TaskLockShared.focusActivityName(for: id))
        if let endDate = Self.dateFromJS(endsAt) {
            let cal = Calendar.current
            let startComps = cal.dateComponents([.hour, .minute, .second], from: Date())
            let endComps = cal.dateComponents([.hour, .minute, .second], from: endDate)
            let schedule = DeviceActivitySchedule(intervalStart: startComps, intervalEnd: endComps, repeats: false)
            if let reason = startMonitoringFirst(activity, family: "focus", during: schedule), reason != "interval" {
                throw ShieldCoordinatorFailure.focusEndRefused(reason)
            }
        }
        TaskLockShared.stopFocusActivities(keeping: activity)
        TaskLockShared.setShield(.focus, on: true, selection: selection)
        if TaskLockShared.isShielding(.focus) { firstShieldApplied("focus", tryNow: seedFromMain) }
        Self.shieldsChanged()
        #endif
    }

    nonisolated static func dateFromJS(_ string: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return withFraction.date(from: string) ?? ISO8601DateFormatter().date(from: string)
    }

    func cancelFocus() {
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        TaskLockShared.stopFocusActivities()
        TaskLockShared.clearShield(.focus)
        Self.shieldsChanged()
        #endif
    }

    func startEmergencyPass(minutes: Int) {
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        TaskLockShared.clearShield(.tasks)
        TaskLockShared.clearShield(.schedule)
        TaskLockShared.savePassEnd(nil)
        if minutes >= TaskLockShared.shortestWindowMinutes {
            let cal = Calendar.current
            let now = Date()
            let end = now.addingTimeInterval(Double(minutes) * 60)
            let startComps = cal.dateComponents([.hour, .minute, .second], from: now)
            let endComps = cal.dateComponents([.hour, .minute, .second], from: end)
            let schedule = DeviceActivitySchedule(intervalStart: startComps, intervalEnd: endComps, repeats: false)
            if startMonitoringFirst(DeviceActivityName(TaskLockShared.emergencyActivityName), family: "pass", during: schedule) == nil {
                TaskLockShared.savePassEnd(end)
            }
        }
        Self.shieldsChanged()
        #endif
    }

    func updateWidgetState(_ state: TaskLockWidgetState) {
        TaskLockShared.saveWidgetState(state)
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    func updateShieldState(json: String?) throws {
        guard let json else { throw ShieldCoordinatorFailure.missingShieldSnapshot }
        guard TaskLockShared.saveShieldSnapshot(json: json) else {
            throw ShieldCoordinatorFailure.shieldSnapshotUnreadable
        }
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    private static let snapshotKeys: Set<String> = Set(
        [StoredKey.tasks, .dailies, .focus, .schedules, .strict, .shieldTheme, .shieldMessage, .milestones, .peekHat, .calendar].map(\.rawValue)
    )

    private var started = false
    private var storeObservation: PersistedStore.Observation?
    private var premiumListener: PurchaseService.Listener?
    private var observers: [NSObjectProtocol] = []
    private var snapshotDay = ""
    private var dayClock: Timer?
    private var lastSnapshotKey: String?
    private var lastWidgetState: ShieldSnapshotBuilder.WidgetState?
    private var tickMemory = ShieldTickMemory()

    private struct Inputs {
        var now: Date
        var tasks: [ToDo]
        var dailies: [Daily]
        var focusSession: FocusSession?
        var scheduledBlocks: [ScheduledBlock]
        var calendarWindows: [CalendarWindow]
        var strictEnabled: Bool
        var emergencyPass: EmergencyPass?
        var prefs: ShieldSnapshotBuilder.Prefs
        var hat: PeekHat?
    }

    func start() {
        guard !started else { return }
        started = true
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        TaskLockShared.migrateLegacyShieldIfNeeded(scheduleActive: { TaskLockShared.scheduledBlockActive() })
        #endif
        checkLockHealth(now: Date())
        refreshSnapshots()
        syncSchedules()
        syncShields()
        syncUninstallLock()
        tickMemory.remember(allLockingDone: allLockingDone(inputs(now: Date()), today: TasksFormat.localDay(Date())))
        settleFocus(now: Date())
        armDeadline()
        storeObservation = PersistedStore.shared.observe { [weak self] change in
            let snapshots = Self.snapshotKeys.contains(change.key)
            let schedules = Self.scheduleKeys.contains(change.key)
            let shields = Self.syncKeys.contains(change.key)
            let turns = Self.deadlineKeys.contains(change.key)
            if change.key == StoredKey.uninstallLock.rawValue {
                if Thread.isMainThread {
                    MainActor.assumeIsolated { self?.syncUninstallLock() }
                } else {
                    Task { @MainActor in self?.syncUninstallLock() }
                }
            }
            guard snapshots || schedules || shields || turns else { return }
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.changed(snapshots: snapshots, schedules: schedules, shields: shields, turns: turns) }
            } else {
                Task { @MainActor in self?.changed(snapshots: snapshots, schedules: schedules, shields: shields, turns: turns) }
            }
        }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.checkLockHealth(now: Date())
                self?.refreshSnapshots()
                self?.syncSchedules()
                self?.syncShields()
                self?.settleFocus(now: Date())
                self?.armDeadline()
            }
        })
        observers.append(center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkLockHealth(now: Date()) }
        })
        observers.append(center.addObserver(forName: UIApplication.significantTimeChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        })
        dayClock = Timer.scheduledTimer(withTimeInterval: TasksModel.clockTickSeconds, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        premiumListener = PurchaseService.shared.listen { [weak self] in
            self?.refreshSnapshots()
            self?.syncUninstallLock()
            self?.syncAccessEnd()
        }
        syncAccessEnd()
    }

    private static var accessClosed: Bool { AccessGate.shared.closed }

    func accessChanged() {
        guard started else { return }
        if Self.accessClosed {
            Telemetry.shared.track((try? BlockerRules.cancelFocus(reason: .cancelled, in: .shared, now: Date())) ?? [])
            cancelFocus()
        }
        refreshSnapshots()
        syncSchedules()
        syncShields()
        syncUninstallLock()
        syncAccessEnd()
        armDeadline()
    }

    private func syncAccessEnd() {
        let end = AccessRules.locksEnd(AccessGate.shared.record, premium: PurchaseService.shared.isPremium, cancelledEnd: PurchaseService.shared.cancelledEnd)
        TaskLockShared.saveAccessEnd(end)
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        let center = DeviceActivityCenter()
        let name = DeviceActivityName(TaskLockShared.accessActivityName)
        guard let end, end > Date(), Self.authorization() == .approved else {
            if center.activities.contains(name) { center.stopMonitoring([name]) }
            return
        }
        let calendar = Calendar.current
        let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        let start = calendar.dateComponents(parts, from: end)
        if let set = center.schedule(for: name).flatMap({ calendar.date(from: $0.intervalStart) }), abs(set.timeIntervalSince(end)) < 2 { return }
        let until = end.addingTimeInterval(Double(TaskLockShared.shortestWindowMinutes) * 120)
        center.stopMonitoring([name])
        try? center.startMonitoring(name, during: DeviceActivitySchedule(intervalStart: start, intervalEnd: calendar.dateComponents(parts, from: until), repeats: false))
        #endif
    }

    private func changed(snapshots: Bool, schedules: Bool, shields: Bool, turns: Bool) {
        if snapshots { refreshSnapshots() }
        if schedules { syncSchedules() }
        if shields { syncShields() }
        if turns { armDeadline() }
    }

    private func refreshSnapshots() {
        let inputs = self.inputs(now: Date())
        snapshotDay = TasksFormat.localDay(inputs.now)
        writeWidgetState(inputs)
        writeShieldSnapshot(inputs)
    }

    private func tick() {
        AccessGate.shared.refresh()
        AccessWall.presentIfDue()
        if UIApplication.shared.applicationState != .active { checkLockHealth(now: Date()) }
        let inputs = self.inputs(now: Date())
        let today = TasksFormat.localDay(inputs.now)
        writeWidgetState(inputs)
        let readsShields = tickMemory.readsShields(
            allLockingDone: allLockingDone(inputs, today: today),
            blockStored: !inputs.scheduledBlocks.isEmpty, sessionStored: inputs.focusSession != nil, passStored: inputs.emergencyPass != nil
        )
        if today != snapshotDay {
            snapshotDay = today
            writeShieldSnapshot(inputs)
            syncSchedules()
            syncShields()
            armDeadline()
        } else if readsShields {
            syncShields()
        }
        settleFocus(now: inputs.now)
    }

    private func allLockingDone(_ inputs: Inputs, today: String) -> Bool {
        TaskRules.lockState(
            tasks: inputs.tasks, dailies: inputs.dailies, today: today,
            weekday: TasksFormat.weekday(inputs.now), nowMinutes: TasksFormat.minutesOfDay(inputs.now)
        ).allLockingDone
    }

    private func inputs(now: Date) -> Inputs {
        let store = PersistedStore.shared
        let closed = Self.accessClosed
        let calendar = CalendarSettings.read(in: store)
        return Inputs(
            now: now,
            tasks: closed ? [] : store.list(ToDo.self, for: .tasks)?.items ?? [],
            dailies: closed ? [] : store.list(Daily.self, for: .dailies)?.items ?? [],
            focusSession: store.value(FocusSession.self, for: .focus),
            scheduledBlocks: closed ? [] : store.list(ScheduledBlock.self, for: .schedules)?.items ?? [],
            calendarWindows: closed || !calendar.enabled ? [] : calendar.windows,
            strictEnabled: store.value(Bool.self, for: .strict) ?? false,
            emergencyPass: store.value(EmergencyPass.self, for: .emergencyPass),
            prefs: ShieldSnapshotBuilder.Prefs(
                theme: store.value(String.self, for: .shieldTheme) ?? ShieldSnapshotBuilder.defaultThemeId,
                message: store.value(String.self, for: .shieldMessage) ?? ""
            ),
            hat: HatRules.hat(in: store)
        )
    }

    private func writeWidgetState(_ inputs: Inputs) {
        let state = ShieldSnapshotBuilder.widgetState(tasks: inputs.tasks, dailies: inputs.dailies, now: inputs.now)
        guard state != lastWidgetState else { return }
        lastWidgetState = state
        updateWidgetState(TaskLockWidgetState(
            date: state.date, lockingLeft: state.lockingLeft, allLockingDone: state.allLockingDone, hasLockingToday: state.hasLockingToday
        ))
    }

    private func writeShieldSnapshot(_ inputs: Inputs) {
        guard PurchaseService.shared.answered else { return }
        let style = ShieldSnapshotBuilder.effectiveShieldStyle(prefs: inputs.prefs, isPremium: PurchaseService.shared.isPremium)
        let snapshot = ShieldSnapshotBuilder.build(ShieldSnapshotBuilder.Input(
            tasks: inputs.tasks, dailies: inputs.dailies,
            habits: [], focusSession: inputs.focusSession,
            scheduledBlocks: inputs.scheduledBlocks, calendarWindows: inputs.calendarWindows, strictEnabled: inputs.strictEnabled, style: style, hat: inputs.hat, now: inputs.now
        ))
        let key = ShieldSnapshotBuilder.contentKey(snapshot)
        guard key != lastSnapshotKey else { return }
        if (try? updateShieldState(json: ShieldSnapshotBuilder.serialize(snapshot))) != nil {
            lastSnapshotKey = key
        }
    }

    private static let scheduleKeys: Set<String> = Set(
        [StoredKey.tasks, .dailies, .schedules, .screenTimeEnabled, .calendar].map(\.rawValue)
    )

    private var syncRetry: DispatchWorkItem?

    nonisolated static func authorization() -> ScreenTimeAuthorization {
        #if canImport(FamilyControls)
        switch AuthorizationCenter.shared.authorizationStatus {
        case .approved: return .approved
        case .denied: return .denied
        default: return .notDetermined
        }
        #else
        return .unavailable
        #endif
    }

    func syncSchedules() {
        let store = PersistedStore.shared
        let now = Date()
        let enabled = !Self.accessClosed && store.value(Bool.self, for: .screenTimeEnabled) ?? false
        let authorization = Self.authorization()

        let stored = store.list(ScheduledBlock.self, for: .schedules)?.items ?? []
        TaskLockShared.saveSnoozedBlocks(ScheduleSnoozeRules.monitorSnoozes(stored, now: now))
        let blocks = stored.map { block -> [String: Any] in
            ["id": block.id, "enabled": ScheduleSnoozeRules.registers(block), "startTime": block.startTime, "endTime": block.endTime, "days": block.days]
        }
        let calendar = CalendarSettings.read(in: store)
        let queue = Self.queued(calendar.enabled ? calendar.windows : [])
        TaskLockShared.saveCalendarQueue(queue)
        let windows = Self.queued(ScheduleSnoozeRules.resumeWindows(stored, now: now)) + TaskLockShared.nextWindows(queue, at: now)
        slotsFull = false
        scheduleFailures = [:]
        defer { if authorization == .approved { reportScheduleFailures() } }
        syncRepeatingSchedules(blocks: blocks, store: store, now: now, enabled: enabled, authorization: authorization)
        guard slotsFull else {
            _ = updateCalendarWindows(windows, now: now)
            return
        }
        #if canImport(DeviceActivity)
        for window in Self.oneShotWindowsLatestFirst() where slotsFull {
            DeviceActivityCenter().stopMonitoring([window])
            slotsFull = false
            scheduleFailures = [:]
            syncRepeatingSchedules(blocks: blocks, store: store, now: now, enabled: enabled, authorization: authorization)
        }
        #endif
    }

    private var slotsFull = false

    private var scheduleFailures: [String: String] = [:]
    private var healthReported = LockHealth.Reported()
    private var accessWasDenied = false

    private func reportScheduleFailures() {
        for (family, reason) in scheduleFailures.sorted(by: { $0.key < $1.key }) { reportScheduleFailure(family, reason: reason) }
    }

    private func reportScheduleFailure(_ family: String, reason: String) {
        guard healthReported.isNew("schedule", family, reason) else { return }
        Telemetry.shared.track(.lockScheduleFailed, ["family": .string(family), "reason": .string(reason)])
    }

    private func checkLockHealth(now: Date) {
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        guard !Self.accessClosed, Self.authorization() == .approved, !accessWasDenied, LockHealth.judges(at: now) else { return }
        let before = now.addingTimeInterval(-LockHealth.grace)
        let store = PersistedStore.shared
        let session = store.value(FocusSession.self, for: .focus)
        let focusApps = TaskLockShared.loadSelection(key: TaskLockShared.focusSelectionKey).map { Self.selectionCount($0) } ?? 0
        var readings = [LockHealth.Reading(
            context: ShieldContext.focus.rawValue, shielding: TaskLockShared.isShielding(.focus),
            wanted: BlockerRules.isFocusActive(session, now: now), wantedBefore: BlockerRules.isFocusActive(session, now: before),
            hasSelection: focusApps > 0
        )]
        if !LockHealth.passRecent(store.value(EmergencyPass.self, for: .emergencyPass), now: now) {
            let on = TaskLockShared.defaults?.bool(forKey: TaskLockShared.enabledKey) ?? false
            let hasApps = (Self.loadSelection().map { Self.selectionCount($0) } ?? 0) > 0
            readings.append(LockHealth.Reading(
                context: ShieldContext.tasks.rawValue, shielding: TaskLockShared.isShielding(.tasks),
                wanted: on && TaskLockShared.tasksLockShouldHold(at: now), wantedBefore: on && TaskLockShared.tasksLockShouldHold(at: before),
                hasSelection: hasApps
            ))
            readings.append(LockHealth.Reading(
                context: ShieldContext.schedule.rawValue, shielding: TaskLockShared.isShielding(.schedule),
                wanted: on && TaskLockShared.scheduledBlockActive(at: now), wantedBefore: on && TaskLockShared.scheduledBlockActive(at: before),
                hasSelection: hasApps
            ))
        }
        for reading in readings {
            guard let state = LockHealth.state(reading),
                  healthReported.isNew("step", reading.context, state.rawValue, TasksFormat.localDay(now)) else { continue }
            Telemetry.shared.track(.lockOutOfStep, ["context": .string(reading.context), "state": .string(state.rawValue)])
        }
        #endif
    }

    #if canImport(DeviceActivity)
    private static func oneShotWindowsLatestFirst() -> [DeviceActivityName] {
        let center = DeviceActivityCenter()
        return center.activities
            .filter { $0.rawValue.hasPrefix(TaskLockShared.calendarActivityPrefix) }
            .map { (name: $0, start: center.schedule(for: $0).flatMap { Calendar.current.date(from: $0.intervalStart) } ?? .distantFuture) }
            .sorted { $0.start > $1.start }
            .map { $0.name }
    }
    #endif

    private func syncRepeatingSchedules(blocks: [[String: Any]], store: PersistedStore, now: Date, enabled: Bool, authorization: ScreenTimeAuthorization) {
        #if canImport(DeviceActivity)
        let desired = blockSchedules(blocks)
        stopOldBlockSchedules(desired, approved: authorization == .approved)
        defer { startNewBlockSchedules(desired) }
        #endif
        guard ShieldSync.shouldSyncNativeSchedules(storeReady: true, enabledReady: true, enabled: enabled, authorization: authorization) else {
            if enabled, authorization == .notDetermined { retrySync() }
            return
        }
        let pending = BlockerRules.pendingLockSchedules(
            tasks: store.list(ToDo.self, for: .tasks)?.items ?? [],
            dailies: store.list(Daily.self, for: .dailies)?.items ?? [],
            today: TasksFormat.localDay(now),
            now: now
        )
        _ = try? updateSchedule(dates: pending.dates, enabled: enabled, timedDates: pending.timedDates)
    }

    private func retrySync() {
        guard syncRetry == nil else { return }
        let retry = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.syncRetried() }
        }
        syncRetry = retry
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: retry)
    }

    private func syncRetried() {
        syncSchedules()
        syncShields()
        syncRetry = nil
    }

    func authorizationAnswered() {
        syncSchedules()
        syncShields()
    }

    func selectionSaved() {
        syncSchedules()
        syncShields()
    }

    private static let syncKeys: Set<String> = Set(
        [StoredKey.tasks, .dailies, .focus, .schedules, .strict, .emergencyPass, .screenTimeEnabled, .calendar].map(\.rawValue)
    )

    private var focusSettled: String?

    func syncShields() {
        let store = PersistedStore.shared
        let now = Date()
        let inputs = BlockerRules.Input(
            tasks: store.list(ToDo.self, for: .tasks)?.items ?? [],
            dailies: store.list(Daily.self, for: .dailies)?.items ?? [],
            scheduledBlocks: store.list(ScheduledBlock.self, for: .schedules)?.items ?? [],
            focusSession: Self.accessClosed ? nil : store.value(FocusSession.self, for: .focus),
            emergencyPass: store.value(EmergencyPass.self, for: .emergencyPass),
            enabled: !Self.accessClosed && store.value(Bool.self, for: .screenTimeEnabled) ?? false,
            today: TasksFormat.localDay(now),
            now: now,
            calendarActive: Self.oneShotWindowActive(at: now)
        )
        let status = Self.status()
        if status.authorization == .notDetermined { retrySync() }
        accessWasDenied = status.authorization == .denied
        let plan = ShieldSync.plan(ShieldSync.desiredShields(BlockerRules.blockerInputs(inputs)), status: status)
        if let plan { _ = setShields(tasks: plan.tasks, schedule: plan.schedule, focus: plan.focus) }
        if let context = BlockerRules.shieldContextAfterSync(plan: plan, status: status) {
            firstShieldApplied(context, tryNow: false)
        }
    }

    private static func oneShotWindowActive(at now: Date) -> Bool {
        #if canImport(DeviceActivity)
        return TaskLockShared.oneShotWindowActive(at: now)
        #else
        return false
        #endif
    }

    func syncUninstallLock() {
        let before = TaskLockShared.uninstallLockWanted()
        TaskLockShared.saveUninstallLock(UninstallLock.holds(stored: UninstallLock.read(in: PersistedStore.shared), premium: PurchaseService.shared.premiumIfAnswered, before: before))
        #if canImport(FamilyControls)
        TaskLockShared.applyUninstallLock()
        #endif
    }

    nonisolated static func anyShieldUp() -> Bool {
        #if canImport(FamilyControls)
        return isMainShielded() || TaskLockShared.isShielding(.focus)
        #else
        return false
        #endif
    }

    nonisolated static func status() -> ShieldSync.Status {
        #if canImport(FamilyControls)
        return ShieldSync.Status(
            authorization: authorization(),
            selectionCount: loadSelection().map { selectionCount($0) } ?? 0,
            tasksBlocking: TaskLockShared.isShielding(.tasks),
            scheduleBlocking: TaskLockShared.isShielding(.schedule),
            focusBlocking: TaskLockShared.isShielding(.focus)
        )
        #else
        return .unavailable
        #endif
    }

    private func settleFocus(now: Date) {
        let store = PersistedStore.shared
        let session = store.value(FocusSession.self, for: .focus)
        guard let session, !session.completed, session.id != focusSettled,
              !BlockerRules.isFocusActive(session, now: now) else { return }
        focusSettled = session.id
        cancelFocus()
        if let event = try? BlockerRules.reportFocusEndIfDue(in: store, now: now) {
            Telemetry.shared.track(event)
        }
    }

    private static let deadlineKeys: Set<String> = Set([StoredKey.focus, .emergencyPass].map(\.rawValue))

    private var deadlineTimer: Timer?

    private func armDeadline() {
        deadlineTimer?.invalidate()
        deadlineTimer = nil
        let store = PersistedStore.shared
        let now = Date()
        LockCountdownDriver.sync(store: store, now: now)
        if !BlockerRules.emergencyActive(store.value(EmergencyPass.self, for: .emergencyPass), nowMs: now.timeIntervalSince1970 * 1000) {
            TaskLockShared.savePassEnd(nil)
        }
        guard let deadline = BlockerRules.nextDeadline(
            session: store.value(FocusSession.self, for: .focus),
            emergencyPass: store.value(EmergencyPass.self, for: .emergencyPass),
            now: now
        ) else { return }
        let timer = Timer(timeInterval: deadline.timeIntervalSince(now), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.deadlineReached() }
        }
        RunLoop.main.add(timer, forMode: .common)
        deadlineTimer = timer
    }

    private func deadlineReached() {
        deadlineTimer = nil
        settleFocus(now: Date())
        syncShields()
        armDeadline()
    }

    private func firstShieldApplied(_ context: String, tryNow: Bool) {
        guard let milestone = Telemetry.shared.trackFirstShield(context: context, tryNow: tryNow) else { return }
        RevenueAttributes.setOnce(milestone)
    }

    static func shieldsChanged() {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .tasklockShieldsChanged, object: nil)
        }
    }
}

extension Notification.Name {
    static let tasklockShieldsChanged = Notification.Name("tasklock.shieldsChanged")
}
