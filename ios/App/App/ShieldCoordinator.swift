import Foundation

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

/// What the coordinator refuses a call with. The texts are the ScreenTime
/// plugin's own, word for word, so the web layer reads the same rejects it
/// read before the bodies moved here (P3-04b).
enum ShieldCoordinatorFailure: LocalizedError {
    case missingFocusSession
    case focusSelectionEmpty
    case midnightSchedule(String)
    case missingShieldSnapshot
    case shieldSnapshotUnreadable

    var errorDescription: String? {
        switch self {
        case .missingFocusSession: return "Missing focus session id or endsAt."
        case .focusSelectionEmpty: return "Pick at least one app for focus sessions first."
        case .missingShieldSnapshot: return "Missing shield snapshot."
        case .midnightSchedule(let reason): return "Could not schedule the midnight re-lock. (\(reason))"
        case .shieldSnapshotUnreadable: return "Shield snapshot could not be read or stored."
        }
    }
}

/// The key the app used for the selection before the App Group existed.
private let legacySelectionKey = "tasklock.familyActivitySelection"

/// The app's one Screen Time driver, over `TaskLockShared`: the three shield
/// stores, the DeviceActivity schedules, and the two App Group snapshots the
/// shield, the widget and the monitor read (roadmap P3-04b;
/// docs/research/native-blocker-plan.md, section 3, step 2).
///
/// Until the handovers (steps 3 to 5) nothing here decides anything: the
/// bodies are the ScreenTime plugin's, moved as they were, and the web layer
/// still calls them through the plugin. From step 3 on the coordinator runs
/// the same bodies itself, from the store, and the web effects step back one
/// by one. It runs on the main actor: the later steps present the picker and
/// keep observers from here, and nothing in the bodies minds the thread.
@MainActor
final class ShieldCoordinator {
    /// The app's one coordinator: the plugin, the root view controller and
    /// (from the switch on) the native Blocker screen all reach it here.
    static let shared = ShieldCoordinator()

    private init() {}

    // MARK: The selection

    #if canImport(FamilyControls)
    nonisolated static func loadSelection() -> FamilyActivitySelection? {
        if let selection = TaskLockShared.loadSelection() { return selection }
        // Migrate a selection saved before the App Group existed.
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

    /// The main selection is shielded by the task lock or a scheduled block.
    /// (Focus sessions shield their own selection, in their own store.)
    nonisolated static func isMainShielded() -> Bool {
        TaskLockShared.isShielding(.tasks) || TaskLockShared.isShielding(.schedule)
    }
    #endif

    // MARK: The shield stores

    /// Puts each shield store in the state the web layer computed (see
    /// src/lib/shieldSync.ts): `tasks` and `schedule` shield the main
    /// selection, `focus` the focus selection. A store whose selection is
    /// empty is cleared. Each store is set independently, so lifting one
    /// never touches another. Returns whether the main selection is shielded.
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

    /// "Lock until tasks done" was switched off: lift the task lock and
    /// scheduled blocks (both off with it). A running focus session keeps
    /// its shield; it works without the switch.
    func stopBlocking() {
        #if canImport(FamilyControls)
        TaskLockShared.clearShield(.tasks)
        TaskLockShared.clearShield(.schedule)
        Self.shieldsChanged()
        #endif
    }

    // MARK: The schedules

    /// `timedDates` as the plugin's payload carries it: an object whose values
    /// are arrays of strings.
    nonisolated static func timedDates(_ object: [String: Any]?) -> [String: [String]] {
        var timedDates: [String: [String]] = [:]
        for (key, value) in object ?? [:] {
            if let arr = value as? [String] {
                timedDates[key] = arr
            } else if let arr = value as? [Any] {
                timedDates[key] = arr.compactMap { $0 as? String }
            }
        }
        return timedDates
    }

    /// Syncs the native re-arm schedules. Called whenever the set of dates
    /// with pending locking to-dos/all-day dailies, or the per-time pending
    /// dates for timed locking dailies, changes. Returns whether anything is
    /// monitored.
    ///
    /// Two kinds of DeviceActivity schedule keep TaskMonitor woken up without
    /// the app running: one repeating midnight schedule for all-day items,
    /// and one repeating schedule per distinct daily start time (e.g. 21:00
    /// for "Brush teeth") so a timed locking daily re-locks apps right on
    /// time even if TaskLock was never opened that day.
    func updateSchedule(dates: [String], enabled: Bool, timedDates: [String: [String]]) throws -> Bool {
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        let defaults = TaskLockShared.defaults
        defaults?.set(dates, forKey: TaskLockShared.pendingDatesKey)
        TaskLockShared.savePendingTimedDates(timedDates)
        defaults?.set(enabled, forKey: TaskLockShared.enabledKey)

        let center = DeviceActivityCenter()
        let authorization = AuthorizationCenter.shared.authorizationStatus

        // AuthorizationCenter can read .notDetermined for a moment after
        // launch. Unregistering on that reading left the next midnight and
        // timed re-locks unscheduled until this ran again with .approved,
        // which never happens if the user leaves first. Only a definite
        // answer changes the registrations; the data above is saved either
        // way, and switching blocking off always disarms. (The web layer
        // also waits for a definite answer: shouldSyncNativeSchedules.)
        if enabled && authorization == .notDetermined {
            let registered = center.activities.contains {
                $0.rawValue == TaskLockShared.midnightActivityName
                    || TaskLockShared.time(fromActivityName: $0.rawValue) != nil
            }
            return registered
        }

        let armed = enabled
            && authorization == .approved
            && (Self.loadSelection().map { Self.selectionCount($0) > 0 } ?? false)

        // Midnight schedule — all-day locking to-dos and dailies.
        let midnight = DeviceActivityName(TaskLockShared.midnightActivityName)
        let shouldMonitorMidnight = armed && !dates.isEmpty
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
                    throw ShieldCoordinatorFailure.midnightSchedule(error.localizedDescription)
                }
            }
        } else {
            center.stopMonitoring([midnight])
        }

        // Per-time schedules — one per distinct timed locking daily start time.
        let desiredTimes: Set<String> = armed
            ? Set(timedDates.filter { !$0.value.isEmpty }.keys)
            : []
        let currentTimes = Set(center.activities.compactMap { TaskLockShared.time(fromActivityName: $0.rawValue) })

        let namesToStop = currentTimes.subtracting(desiredTimes).map {
            DeviceActivityName(TaskLockShared.timedActivityName(for: $0))
        }
        if !namesToStop.isEmpty { center.stopMonitoring(namesToStop) }

        for time in desiredTimes.subtracting(currentTimes) {
            guard let comps = TaskLockShared.hourMinute(from: time) else { continue }
            let activity = DeviceActivityName(TaskLockShared.timedActivityName(for: time))
            let schedule = DeviceActivitySchedule(
                intervalStart: DateComponents(hour: comps.hour, minute: comps.minute),
                intervalEnd: DateComponents(hour: 23, minute: 59),
                repeats: true
            )
            try? center.startMonitoring(activity, during: schedule)
        }

        return shouldMonitorMidnight || !desiredTimes.isEmpty
        #else
        return false
        #endif
    }

    /// Sync scheduled blocks to native. Each enabled block registers one
    /// weekly-repeating DeviceActivity schedule per selected weekday; the
    /// monitor extension shields the main selection in the schedule store for
    /// the window and lifts it at the end, unless another block is still in
    /// its window. These schedules are also what
    /// TaskLockShared.scheduledBlockActive reads. Returns whether the sync went
    /// through (false only where the frameworks are missing).
    func updateScheduledBlocks(enabled: Bool, blocks: [[String: Any]]) -> Bool {
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        let center = DeviceActivityCenter()

        var desired: [DeviceActivityName: DeviceActivitySchedule] = [:]
        if enabled {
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
                    startComps.weekday = day + 1 // JS 0=Sun -> Apple 1=Sun
                    startComps.hour = start.hour
                    startComps.minute = start.minute
                    var endComps = DateComponents()
                    // A block ending at/before its start crosses midnight into the next day.
                    endComps.weekday = endMinutes <= startMinutes ? ((day + 1) % 7) + 1 : day + 1
                    endComps.hour = end.hour
                    endComps.minute = end.minute
                    desired[name] = DeviceActivitySchedule(intervalStart: startComps, intervalEnd: endComps, repeats: true)
                }
            }
        }

        let currentSched = center.activities.filter { $0.rawValue.hasPrefix(TaskLockShared.scheduledBlockActivityPrefix) }
        let desiredNames = Set(desired.keys)
        let toStop = currentSched.filter { !desiredNames.contains($0) }
        if !toStop.isEmpty { center.stopMonitoring(toStop) }
        for (name, schedule) in desired where !center.activities.contains(name) {
            try? center.startMonitoring(name, during: schedule)
        }
        return true
        #else
        return false
        #endif
    }

    // MARK: Focus sessions

    /// Start a focus session: shield the focus app selection immediately, and
    /// register a one-shot DeviceActivity interval so the monitor lifts it at
    /// `endsAt` even if the app is killed. (DeviceActivity intervals must be
    /// at least 15 min; the 25/50/90-minute presets satisfy this.)
    func startFocus(id: String?, endsAt: String?, seedFromMain: Bool) throws {
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        guard let id, let endsAt else {
            throw ShieldCoordinatorFailure.missingFocusSession
        }
        // The first run's "try it now" lock (P1-14) passes `seedFromMain`: a
        // new user has chosen apps once, for the task lock, and has no focus
        // selection yet. Copy the main selection into the focus selection so
        // the shield, the monitor's focus start and later sessions all read
        // the same one. Only when no focus apps were chosen: a user's own
        // focus selection is never replaced.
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
        TaskLockShared.setShield(.focus, on: true, selection: selection)

        let activity = DeviceActivityName(TaskLockShared.focusActivityName(for: id))
        if let endDate = Self.dateFromJS(endsAt) {
            let cal = Calendar.current
            let startComps = cal.dateComponents([.hour, .minute, .second], from: Date())
            let endComps = cal.dateComponents([.hour, .minute, .second], from: endDate)
            let schedule = DeviceActivitySchedule(intervalStart: startComps, intervalEnd: endComps, repeats: false)
            // If scheduling fails (e.g. interval < 15 min), the shield is still
            // applied; the app's own timer lifts it while foregrounded.
            try? DeviceActivityCenter().startMonitoring(activity, during: schedule)
        }
        // One focus schedule at a time: drop any left by an earlier session,
        // only now that this one is registered. Their end callbacks (late, or
        // caused by stopping them) then find this session running and leave
        // the focus shield alone (see the monitor's intervalDidEnd).
        TaskLockShared.stopFocusActivities(keeping: activity)
        Self.shieldsChanged()
        #endif
    }

    /// Parses a timestamp from the web layer. JS `Date.prototype.toISOString()`
    /// always writes milliseconds ("2026-12-04T05:00:00.000Z"), which a
    /// default ISO8601DateFormatter rejects: startFocus used to get nil, so
    /// the focus session's end was never scheduled natively and, with the app
    /// killed mid-session, the focus apps stayed shielded until it was opened.
    /// Accepts the string with or without fractional seconds.
    /// focusSessions.test.ts pins the format the web layer sends.
    nonisolated static func dateFromJS(_ string: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return withFraction.date(from: string) ?? ISO8601DateFormatter().date(from: string)
    }

    /// Cancel a running focus session (or hand back the shield of one that
    /// just ran out with the app open): stop its schedule and lift the focus
    /// shield. The task lock and scheduled blocks have their own stores, so
    /// there is nothing to restore.
    func cancelFocus() {
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        // Every focus schedule, not just this session's: only one session
        // can run, so any other is a leftover.
        TaskLockShared.stopFocusActivities()
        TaskLockShared.clearShield(.focus)
        Self.shieldsChanged()
        #endif
    }

    // MARK: The emergency pass

    /// Emergency pass: pause the task lock and scheduled blocks now, and
    /// schedule a native re-lock. A running focus session keeps its shield:
    /// the user started it and can cancel it.
    /// DeviceActivity intervals have a 15-minute floor; the pass is 15 min, so
    /// the re-lock enforces even if the app is force-quit. (Shorter passes,
    /// were they ever configured, would fall back to the app timer +
    /// "pass ended" notification.)
    func startEmergencyPass(minutes: Int) {
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        TaskLockShared.clearShield(.tasks)
        TaskLockShared.clearShield(.schedule)
        if minutes >= 15 {
            let cal = Calendar.current
            let now = Date()
            let end = now.addingTimeInterval(Double(minutes) * 60)
            let startComps = cal.dateComponents([.hour, .minute, .second], from: now)
            let endComps = cal.dateComponents([.hour, .minute, .second], from: end)
            let schedule = DeviceActivitySchedule(intervalStart: startComps, intervalEnd: endComps, repeats: false)
            try? DeviceActivityCenter().startMonitoring(DeviceActivityName(TaskLockShared.emergencyActivityName), during: schedule)
        }
        Self.shieldsChanged()
        #endif
    }

    // MARK: The two snapshots the extensions read

    /// Stores today's lock-state snapshot for the home screen widget and asks
    /// WidgetKit to redraw.
    func updateWidgetState(_ state: TaskLockWidgetState) {
        TaskLockShared.saveWidgetState(state)
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    /// Stores a shield snapshot (src/lib/shieldSnapshot.ts's shape) in the
    /// App Group, where the ShieldConfig extension reads it, and redraws the
    /// widgets, which name the next item from it (P1-05). The shield needs no
    /// reload: the system asks the shield extension for a fresh configuration
    /// each time it draws the shield.
    ///
    /// Throws when the JSON does not read as a snapshot this build can decode
    /// (`shieldSnapshotUnreadable`): the previous snapshot stays then.
    func updateShieldState(json: String?) throws {
        guard let json else { throw ShieldCoordinatorFailure.missingShieldSnapshot }
        guard TaskLockShared.saveShieldSnapshot(json: json) else {
            throw ShieldCoordinatorFailure.shieldSnapshotUnreadable
        }
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    /// Tells this process that a shield store changed. The post is deferred to the next turn of the main run loop, so it comes after the change and after the caller's answer; the readers are on the main thread. The native first-unlock watch (P3-02b) reads the shields again on it.
    static func shieldsChanged() {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .tasklockShieldsChanged, object: nil)
        }
    }
}

extension Notification.Name {
    /// This process changed a shield store (the coordinator, on the web layer's ask until the handovers, then on its own). Posted on the main thread, after the change. The native first-unlock watch (P3-02b) reads the shields again on it.
    static let tasklockShieldsChanged = Notification.Name("tasklock.shieldsChanged")
}
