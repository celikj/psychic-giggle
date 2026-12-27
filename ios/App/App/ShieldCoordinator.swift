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
/// Until the handovers (steps 3 to 5) nothing here decided anything: the
/// bodies were the ScreenTime plugin's, moved as they were, and the web layer
/// called them through the plugin. From step 3 on the coordinator keeps the
/// widgets' snapshot and the block screen's current itself, from the store
/// (`start()`); from step 4 the schedules (`syncSchedules()`); from step 5
/// every shield store (`syncShields()`), the native Blocker screen being the
/// screen whose actions reach it (`BlockerScreenTime`). On a device the web
/// layer's effects return early, and nothing that changes a shield or a
/// schedule is a plugin method. It runs on the main actor: it keeps observers
/// from here, the picker is presented from its callers, and nothing in the
/// bodies minds the thread.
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

    /// Syncs the native re-arm schedules. Called by `syncSchedules()` whenever
    /// the set of dates with pending locking to-dos/all-day dailies, or the
    /// per-time pending dates for timed locking dailies, changes. Returns
    /// whether anything is monitored.
    ///
    /// Two kinds of DeviceActivity schedule keep TaskMonitor woken up without
    /// the app running: one repeating midnight schedule for all-day items,
    /// and one repeating schedule per distinct daily start time (e.g. 21:00
    /// for "Brush teeth") so a timed locking daily re-locks apps right on
    /// time even if TaskLock was never opened that day.
    func updateSchedule(dates: [String], enabled: Bool, timedDates: [String: [String]]) throws -> Bool {
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        // The monitor's three inputs, written before either gate below, as
        // the plugin wrote them (P3-04b, step 4: one call, the same bytes).
        TaskLockShared.saveScheduleInputs(dates: dates, timedDates: timedDates, enabled: enabled, store: TaskLockShared.defaults)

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

        let arming = BlockerRules.scheduleArming(
            enabled: enabled,
            approved: authorization == .approved,
            hasSelection: (Self.loadSelection().map { Self.selectionCount($0) > 0 } ?? false),
            dates: dates,
            timedDates: timedDates
        )

        // Midnight schedule — all-day locking to-dos and dailies.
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

        // Per-time schedules — one per distinct timed locking daily start time.
        let desiredTimes = arming.times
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
            do { try center.startMonitoring(activity, during: schedule) } catch { refused("timed", error) }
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
    /// through (false only where the frameworks are missing). From step 4 on
    /// (P3-04b) `syncSchedules()` is the caller, with `enabled` true and
    /// whatever the switch and the authorization say, as the web layer called
    /// it: the monitor holds a block back itself while
    /// `tasklock.blockingEnabled` is false.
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
                    endComps.weekday = TaskLockShared.blockEndWeekday(day: day, startMinutes: startMinutes, endMinutes: endMinutes)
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
            do { try center.startMonitoring(name, during: schedule) } catch { refused("block", error) }
        }
        return true
        #else
        return false
        #endif
    }

    /// The one-shot windows: the calendar lock's (P3-14) and the rest of a block's window after its break (`ScheduleSnoozeRules.resumeWindows`). One DeviceActivity schedule each, by full date, under `tasklock.cal.<id>`. A window already registered is left alone, since its id carries its end; one no longer wanted, or over, is stopped; a new one with less than iOS's 15 minutes left is not registered. The monitor shields the schedule store for the window, as for a block, and unregisters it at its end; `syncShields`, which every caller runs next, shields one already running.
    ///
    /// New windows are registered before old ones are stopped, as for focus sessions: stopping one can deliver its end, which must find the window that replaced it. When iOS has no room for both, the refused ones are tried again after the stop.
    func updateCalendarWindows(_ windows: [CalendarWindow], now: Date) -> Bool {
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        let center = DeviceActivityCenter()
        let calendar = Calendar.current
        let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        var wanted = Set<DeviceActivityName>()
        var missing: [(DeviceActivityName, DeviceActivitySchedule)] = []
        let registered = center.activities.filter { $0.rawValue.hasPrefix(TaskLockShared.calendarActivityPrefix) }
        for window in windows {
            guard let start = BlockerRules.date(fromISO: window.start), let end = BlockerRules.date(fromISO: window.end), end > now else { continue }
            let name = DeviceActivityName(TaskLockShared.calendarActivityPrefix + window.id)
            let from = max(start, now)
            guard wanted.insert(name).inserted, !registered.contains(name),
                  let until = CalendarRules.registeredEnd(from: from, end: end) else { continue }
            missing.append((name, DeviceActivitySchedule(
                intervalStart: calendar.dateComponents(parts, from: from),
                intervalEnd: calendar.dateComponents(parts, from: until),
                repeats: false
            )))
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
    /// iOS refused a block's, the midnight's or a timed daily's schedule because the app monitors as many as it may.
    private static func isFull(_ error: Error) -> Bool {
        if case .excessiveActivities? = error as? DeviceActivityCenter.MonitoringError { return true }
        return false
    }

    /// A block's, the midnight's or a timed daily's schedule was refused: noted for `reportScheduleFailures`, and for `syncSchedules` when room is what was missing.
    private func refused(_ family: String, _ error: Error) {
        if Self.isFull(error) { slotsFull = true }
        scheduleFailures[family] = Self.failureReason(error)
    }

    /// Why iOS refused a schedule, as one of a fixed set of words (`lock_schedule_failed.reason`).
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

    /// Registers a schedule that goes before the one-shot windows (a focus session's end, the pass's re-lock): when iOS has no room, the windows make it, the furthest first.
    private func startMonitoringFirst(_ name: DeviceActivityName, family: String, during schedule: DeviceActivitySchedule) {
        let center = DeviceActivityCenter()
        var windows = Self.oneShotWindowsLatestFirst()[...]
        while true {
            do {
                try center.startMonitoring(name, during: schedule)
                return
            } catch {
                guard Self.isFull(error), let window = windows.popFirst() else {
                    reportScheduleFailure(family, reason: Self.failureReason(error))
                    return
                }
                center.stopMonitoring([window])
            }
        }
    }
    #endif

    // MARK: Focus sessions

    /// Start a focus session: shield the focus app selection immediately, and
    /// register a one-shot DeviceActivity interval so the monitor lifts it at
    /// `endsAt` even if the app is killed. (DeviceActivity intervals must be
    /// at least 15 min; the 25/50/90-minute presets satisfy this.) From step 5
    /// on (P3-04b) the callers are the native Blocker screen's model and the
    /// `Blocker` bridge, after the session was written; the web's `startFocus`
    /// is the browser build's.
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
        // The install's first shield, when the focus store now shields (the web's `trackFirstShield('focus')`).
        if TaskLockShared.isShielding(.focus) { firstShieldApplied("focus", tryNow: seedFromMain) }

        let activity = DeviceActivityName(TaskLockShared.focusActivityName(for: id))
        if let endDate = Self.dateFromJS(endsAt) {
            let cal = Calendar.current
            let startComps = cal.dateComponents([.hour, .minute, .second], from: Date())
            let endComps = cal.dateComponents([.hour, .minute, .second], from: endDate)
            let schedule = DeviceActivitySchedule(intervalStart: startComps, intervalEnd: endComps, repeats: false)
            // If scheduling fails (e.g. interval < 15 min), the shield is still
            // applied; the app's own timer lifts it while foregrounded.
            startMonitoringFirst(activity, family: "focus", during: schedule)
        }
        // One focus schedule at a time: drop any left by an earlier session,
        // only now that this one is registered. Their end callbacks (late, or
        // caused by stopping them) then find this session running and leave
        // the focus shield alone (see the monitor's intervalDidEnd).
        TaskLockShared.stopFocusActivities(keeping: activity)
        Self.shieldsChanged()
        #endif
    }

    /// Parses a timestamp in the stored format, the one JS
    /// `Date.prototype.toISOString()` writes: with its milliseconds
    /// ("2026-12-04T05:00:00.000Z"), which a default ISO8601DateFormatter
    /// rejects: startFocus used to get nil, so the focus session's end was
    /// never scheduled natively and, with the app killed mid-session, the
    /// focus apps stayed shielded until it was opened. Accepts the string
    /// with or without fractional seconds.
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
            startMonitoringFirst(DeviceActivityName(TaskLockShared.emergencyActivityName), family: "pass", during: schedule)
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

    // MARK: The two snapshots, kept current natively (step 3)

    /// The keys the two snapshots read: the items, the session and the blocks of `useStore`, Strict Mode, and the block screen's look (`useShieldSettings`).
    private static let snapshotKeys: Set<String> = Set(
        [StoredKey.tasks, .dailies, .focus, .schedules, .strict, .shieldTheme, .shieldMessage].map(\.rawValue)
    )

    private var started = false
    private var storeObservation: PersistedStore.Observation?
    private var premiumListener: PurchaseService.Listener?
    private var observers: [NSObjectProtocol] = []
    /// The local day the block screen's snapshot was last built for, and the clock that notices a new one while the app stays open.
    private var snapshotDay = ""
    private var dayClock: Timer?
    /// What was written last: the snapshot's content key and the widget state, so an unchanged value is not written, and the widgets not reloaded, again.
    private var lastSnapshotKey: String?
    private var lastWidgetState: ShieldSnapshotBuilder.WidgetState?
    /// The lock as the last clock tick read it (`ShieldTickMemory`): a lock that turns with no key changing has the shields read again.
    private var tickMemory = ShieldTickMemory()

    /// What the two snapshots are built from, read from the store as the web layer's hooks held it (and the pass, for the tick's question whether a shield could turn).
    private struct Inputs {
        var now: Date
        var tasks: [ToDo]
        var dailies: [Daily]
        var focusSession: FocusSession?
        var scheduledBlocks: [ScheduledBlock]
        var strictEnabled: Bool
        var emergencyPass: EmergencyPass?
        var prefs: ShieldSnapshotBuilder.Prefs
    }

    /// From step 3 on (P3-04b) the coordinator keeps the widgets' snapshot and the block screen's current on a device, where the web layer's two effects return early: at start, on every change of a key they read, when Premium is answered or changes, at every foreground, and at a day change while the app stays open (the agenda starts at today). The rules are the web's: the widget state from the lock state over the store, the snapshot from `ShieldSnapshotBuilder.build` with the look `effectiveShieldStyle` gates; each is written only when it changed, never before the store is read (natively that is at once), and each write reloads the widgets. The block screen's snapshot waits for RevenueCat's answer (`writeShieldSnapshot`), as the web's hook waited for the monetization to be ready. From step 4 on the same events, less Premium, run the schedule sync (`syncSchedules()`), and from step 5 the shield sync (`syncShields()`). At start the old shield store's handover runs first, then the snapshots, the schedules, the shields, a session that ended while the app was closed, and the one-shot timer. Called once, from `RootViewController.viewDidLoad`.
    func start() {
        guard !started else { return }
        started = true
        // The old single shield store's handover to the named ones (P1-06), once, before the first sync: the ScreenTime plugin ran it at `load()` until P3-04b; the monitor runs it at its callbacks.
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        TaskLockShared.migrateLegacyShieldIfNeeded(scheduleActive: { TaskLockShared.scheduledBlockActive() })
        #endif
        checkLockHealth(now: Date())
        refreshSnapshots()
        syncSchedules()
        syncShields()
        syncUninstallLock()
        // The shields were just read: the tick's memory starts from the lock as it is now.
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
        // Before anything repairs the shields on the way to the front (P3-29).
        observers.append(center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkLockHealth(now: Date()) }
        })
        // The day changes while the app stays open (App.tsx's effects re-ran on `store.today`): at midnight, or a time zone or clock change.
        observers.append(center.addObserver(forName: UIApplication.significantTimeChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        })
        // The lock moves when a timed routine's start time passes, with no key changing: the web store re-judged it on its own tick. The clock ticks as the tabs' clocks do.
        dayClock = Timer.scheduledTimer(withTimeInterval: TasksModel.clockTickSeconds, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        premiumListener = PurchaseService.shared.listen { [weak self] in
            // The store's every update: the answer the block screen's snapshot waited for at start, or a change of Premium. Each snapshot is written only when its content changed.
            self?.refreshSnapshots()
            // The uninstall lock is Premium's (P3-27): it holds or lets go with it.
            self?.syncUninstallLock()
        }
    }

    /// A key changed: each of the three reads again for the keys it reads, and the timer is armed again when the session or the pass moved.
    private func changed(snapshots: Bool, schedules: Bool, shields: Bool, turns: Bool) {
        if snapshots { refreshSnapshots() }
        if schedules { syncSchedules() }
        if shields { syncShields() }
        if turns { armDeadline() }
    }

    /// The widgets' snapshot and the block screen's, each written only when it changed since the last write. The widget's does not depend on Premium and is written at once; the block screen's waits for the answer (`writeShieldSnapshot`).
    private func refreshSnapshots() {
        let inputs = self.inputs(now: Date())
        snapshotDay = TasksFormat.localDay(inputs.now)
        writeWidgetState(inputs)
        writeShieldSnapshot(inputs)
    }

    /// The clock's tick while the app is open: the widget state follows the lock; the block screen's snapshot is rebuilt, and the schedules and the shields read again for the new day, only when the day changed. Between days the shields are read again while a block window, a session or a pass could turn, and whenever the lock turned since the last tick with no key changing (`ShieldTickMemory`: the web store re-judged `allLockingDone` on its tick, and its sync effect re-ran); a session that ran out is settled. The one-shot timer, not this clock, is what acts at the second a session or a pass ends; it is armed again at a day change.
    private func tick() {
        // An app that was suspended can tick, and repair the shields, before it is told it comes to the front.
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

    /// The lock over today's items as the widget state reads it (`allLockingDone`), for the tick's memory.
    private func allLockingDone(_ inputs: Inputs, today: String) -> Bool {
        TaskRules.lockState(
            tasks: inputs.tasks, dailies: inputs.dailies, today: today,
            weekday: TasksFormat.weekday(inputs.now), nowMinutes: TasksFormat.minutesOfDay(inputs.now)
        ).allLockingDone
    }

    private func inputs(now: Date) -> Inputs {
        let store = PersistedStore.shared
        return Inputs(
            now: now,
            tasks: store.list(ToDo.self, for: .tasks)?.items ?? [],
            dailies: store.list(Daily.self, for: .dailies)?.items ?? [],
            focusSession: store.value(FocusSession.self, for: .focus),
            scheduledBlocks: store.list(ScheduledBlock.self, for: .schedules)?.items ?? [],
            strictEnabled: store.value(Bool.self, for: .strict) ?? false,
            emergencyPass: store.value(EmergencyPass.self, for: .emergencyPass),
            // Anything but a string is the default, as `useShieldSettings` reads it.
            prefs: ShieldSnapshotBuilder.Prefs(
                theme: store.value(String.self, for: .shieldTheme) ?? ShieldSnapshotBuilder.defaultThemeId,
                message: store.value(String.self, for: .shieldMessage) ?? ""
            )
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
        // The block screen's look is Premium's, and Premium is not known before RevenueCat has answered in this process (the day-7 check waits for the same answer): the snapshot waits too, as the web's hook waited for the monetization to be ready (`useShieldSnapshotSync`'s `ready`). Until the answer the stored snapshot stays, and the Premium listener writes this one; written at once, it came from the free tier at every launch, so a subscriber whose apps were locked saw the default block screen until the rebuild, and until the next launch if the app was killed first (review of #98).
        guard PurchaseService.shared.answered else { return }
        let style = ShieldSnapshotBuilder.effectiveShieldStyle(prefs: inputs.prefs, isPremium: PurchaseService.shared.isPremium)
        let snapshot = ShieldSnapshotBuilder.build(ShieldSnapshotBuilder.Input(
            tasks: inputs.tasks, dailies: inputs.dailies,
            // P3-19: the habits are no longer shown, so the block screen's streak counts the dailies alone.
            habits: [], focusSession: inputs.focusSession,
            scheduledBlocks: inputs.scheduledBlocks, strictEnabled: inputs.strictEnabled, style: style, now: inputs.now
        ))
        let key = ShieldSnapshotBuilder.contentKey(snapshot)
        guard key != lastSnapshotKey else { return }
        // A snapshot this build cannot read is not stored, and the next change tries again, as the web hook did.
        if (try? updateShieldState(json: ShieldSnapshotBuilder.serialize(snapshot))) != nil {
            lastSnapshotKey = key
        }
    }

    // MARK: The schedules, registered natively (step 4)

    /// The keys the schedule sync reads: the to-dos and the routines (the pending dates and times), the blocks and the switch. In this step's build the switch is still the web tab's, so it reaches the sync through its key.
    private static let scheduleKeys: Set<String> = Set(
        [StoredKey.tasks, .dailies, .schedules, .screenTimeEnabled, .calendar].map(\.rawValue)
    )

    /// A `notDetermined` reading waited for: both syncs read again 1.5 s later, once per wait (the web layer's status refresh asked again after 1.5 s, once). One work item for the two, whichever of them waited: the schedules (with the switch on) or the shields (whatever the switch says).
    private var syncRetry: DispatchWorkItem?

    /// The authorization as the kit names it, read fresh each time (`getStatus`'s reading).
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

    /// From step 4 on (P3-04b) the coordinator registers and stops every DeviceActivity schedule on a device, where the web layer's two schedule effects return early: the midnight re-lock and one per timed start (`updateSchedule`, from the pending dates of `BlockerRules.pendingLockSchedules`) and one per weekday of each enabled block (`updateScheduledBlocks`). It runs on the events those effects ran on, and no others: at start, on every change of the to-dos, the routines, the blocks and the switch, when a main selection is saved (`ScreenTimeAccess.presentPicker`), after an authorization request, at every foreground and at a day change while the app stays open. The authorization is read fresh each time, so the web's status refresh after its actions has no counterpart.
    ///
    /// Two families are gated as the web gated them (`shouldSyncNativeSchedules`: `tasklock.daily` and `tasklock.time.*` only once the switch is read, and with the switch on only on a definite answer); the blocks' registrations are not, as the web registered them whatever the switch and the authorization said, because the monitor holds a block back itself while `tasklock.blockingEnabled` is false. A switch-off goes through whatever the answer is, so `tasklock.blockingEnabled` is written false and both gated families are stopped.
    func syncSchedules() {
        let store = PersistedStore.shared
        let now = Date()
        // Anything but true is off, as `useScreenTime` reads the switch.
        let enabled = store.value(Bool.self, for: .screenTimeEnabled) ?? false
        let authorization = Self.authorization()

        let stored = store.list(ScheduledBlock.self, for: .schedules)?.items ?? []
        // A block on a break (P3-20): one with no end is not registered, as a switched-off block; a dated one stays registered and the monitor holds it back until the end it reads here, so it resumes on time without the app.
        TaskLockShared.saveSnoozedBlocks(ScheduleSnoozeRules.monitorSnoozes(stored, now: now))
        let blocks = stored.map { block -> [String: Any] in
            ["id": block.id, "enabled": ScheduleSnoozeRules.registers(block), "startTime": block.startTime, "endTime": block.endTime, "days": block.days]
        }
        // The calendar lock's next windows (P3-14) and the rest of a window its block's break ends in: the monitor holds them back while the switch is off.
        let calendar = CalendarSettings.read(in: store)
        let windows = ScheduleSnoozeRules.resumeWindows(stored, now: now) + (calendar.enabled ? calendar.windows : [])
        // The tasks' and the blocks' schedules come first: iOS limits how many an app monitors, and the one-shot windows only take what is left. When windows from an earlier sync hold a slot one of them needs, the furthest goes and it is asked again, so the one running now is the last to go; the next sync arms the windows there is room for.
        slotsFull = false
        scheduleFailures = [:]
        // Whichever way this returns, what is still refused by then is reported. Without access iOS refuses every block's schedule, which is no failure.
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

    /// iOS refused a schedule for lack of room since this was last cleared (`syncSchedules`).
    private var slotsFull = false

    /// The schedules iOS refused in the sync under way, the reason by family (`midnight`, `timed`, `block`, `window`).
    private var scheduleFailures: [String: String] = [:]
    /// What the lock's health events reported in this process.
    private var healthReported = LockHealth.Reported()
    /// Screen Time access read as denied when the shields were last synced.
    private var accessWasDenied = false

    private func reportScheduleFailures() {
        for (family, reason) in scheduleFailures.sorted(by: { $0.key < $1.key }) { reportScheduleFailure(family, reason: reason) }
    }

    /// `lock_schedule_failed`, once per family and reason per process: the sync asks again at every change and would be refused again.
    private func reportScheduleFailure(_ family: String, reason: String) {
        guard healthReported.isNew("schedule", family, reason) else { return }
        Telemetry.shared.track(.lockScheduleFailed, ["family": .string(family), "reason": .string(reason)])
    }

    /// `lock_out_of_step` (P3-29): the shields as the monitor left them, against what the app last handed it, read when the app starts or comes to the front and before the syncs write either. Once per store, state and day per process.
    private func checkLockHealth(now: Date) {
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        // Access that was refused at the last sync and is back now: iOS lifted the shields with it, which is no failure.
        guard Self.authorization() == .approved, !accessWasDenied, LockHealth.judges(at: now) else { return }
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
    /// The registered one-shot windows, the one that starts last first: the order they make room in. Read once, so making room ends whatever iOS lists after a stop.
    private static func oneShotWindowsLatestFirst() -> [DeviceActivityName] {
        let center = DeviceActivityCenter()
        return center.activities
            .filter { $0.rawValue.hasPrefix(TaskLockShared.calendarActivityPrefix) }
            .map { (name: $0, start: center.schedule(for: $0).flatMap { Calendar.current.date(from: $0.intervalStart) } ?? .distantFuture) }
            .sorted { $0.start > $1.start }
            .map { $0.name }
    }
    #endif

    /// The blocks', the midnight's and the timed dailies' schedules.
    private func syncRepeatingSchedules(blocks: [[String: Any]], store: PersistedStore, now: Date, enabled: Bool, authorization: ScreenTimeAuthorization) {
        _ = updateScheduledBlocks(enabled: true, blocks: blocks)
        guard ShieldSync.shouldSyncNativeSchedules(storeReady: true, enabledReady: true, enabled: enabled, authorization: authorization) else {
            // The switch is on and the answer is not definite yet: nothing of the gated families is registered or stopped until it is.
            if enabled, authorization == .notDetermined { retrySync() }
            return
        }
        let pending = BlockerRules.pendingLockSchedules(
            tasks: store.list(ToDo.self, for: .tasks)?.items ?? [],
            dailies: store.list(Daily.self, for: .dailies)?.items ?? [],
            today: TasksFormat.localDay(now),
            now: now
        )
        // A refused midnight registration was swallowed by the web layer too (`useScreenTime.updateSchedule`).
        _ = try? updateSchedule(dates: pending.dates, enabled: enabled, timedDates: pending.timedDates)
    }

    /// Reads both syncs again 1.5 s from now, once per wait: `AuthorizationCenter` can read `notDetermined` for a moment after launch, and the next foreground reads again anyway. Armed by whichever sync read it (`syncSchedules` with the switch on, `syncShields` whatever the switch says); a second ask while one is on its way arms nothing more.
    private func retrySync() {
        guard syncRetry == nil else { return }
        let retry = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.syncRetried() }
        }
        syncRetry = retry
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: retry)
    }

    /// The waited-for read: both syncs, so a shield that should lift at launch does not wait for the next foreground (review of #98). The item is still `syncRetry` while the two run, so a reading that is still `notDetermined` arms nothing: the web layer refreshed once, and the next foreground or key change reads again.
    private func syncRetried() {
        syncSchedules()
        syncShields()
        syncRetry = nil
    }

    /// After an authorization request, whichever screen asked (the plugin's, for the React intro's fallback; the native onboarding's; the Blocker screen's): the answer may be new, the schedules waited for a definite one (step 4) and the shields for an approval (step 5), as the web layer's status refresh ran its effects after the call.
    func authorizationAnswered() {
        syncSchedules()
        syncShields()
    }

    /// After a main selection was saved (`ScreenTimeAccess.presentPicker`, whichever screen opened it): the schedules are armed for a selection (step 4), and a shield the plan held back for an empty selection can come on now (step 5). The web layer's status refresh ran both effects after the picker.
    func selectionSaved() {
        syncSchedules()
        syncShields()
    }

    // MARK: The shield stores, driven natively (step 5)

    /// The keys the shield sync reads: the items (the lock state), the session, the blocks, the calendar lock, Strict Mode, the pass and the switch. In the web layer App.tsx's sync effect ran on each of them.
    private static let syncKeys: Set<String> = Set(
        [StoredKey.tasks, .dailies, .focus, .schedules, .strict, .emergencyPass, .screenTimeEnabled, .calendar].map(\.rawValue)
    )

    /// The session whose end was last settled (its schedule stopped, its shield lifted, its end reported), so the tick does not settle it again.
    private var focusSettled: String?

    /// From step 5 on (P3-04b) the coordinator keeps the three shield stores in step with the app on a device, where the web layer's sync effect returns early: on every change of a key the plan reads, at every foreground, at a day change while the app stays open, between days while a block window, a session or a pass could turn, after an authorization request, when a main selection was saved, and at start, after the migration. The plan is the web's (`ShieldSync.plan` over `blockerInputs` and the status read from the OS now): nothing changes unless access reads approved, and a shield on the main selection is lifted when there are no apps to block. A `notDetermined` reading changes nothing, as it must, and is read again 1.5 s later with the schedules (`retrySync`), as the web's status refresh did: a launch can read `notDetermined` for a moment, and without that second read a lift that is due at launch (the last item done from the widget just before) waited for the next foreground.
    func syncShields() {
        let store = PersistedStore.shared
        let now = Date()
        let inputs = BlockerRules.Input(
            tasks: store.list(ToDo.self, for: .tasks)?.items ?? [],
            dailies: store.list(Daily.self, for: .dailies)?.items ?? [],
            scheduledBlocks: store.list(ScheduledBlock.self, for: .schedules)?.items ?? [],
            focusSession: store.value(FocusSession.self, for: .focus),
            emergencyPass: store.value(EmergencyPass.self, for: .emergencyPass),
            enabled: store.value(Bool.self, for: .screenTimeEnabled) ?? false,
            today: TasksFormat.localDay(now),
            now: now,
            calendarActive: Self.oneShotWindowActive(at: now)
        )
        let status = Self.status()
        if status.authorization == .notDetermined { retrySync() }
        accessWasDenied = status.authorization == .denied
        let plan = ShieldSync.plan(ShieldSync.desiredShields(BlockerRules.blockerInputs(inputs)), status: status)
        if let plan { _ = setShields(tasks: plan.tasks, schedule: plan.schedule, focus: plan.focus) }
        // Also when nothing changed: the monitor may have raised the lock first (P3-30).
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

    // MARK: The uninstall lock (P3-20)

    /// "Prevent uninstall while blocking" as stored, copied to the App Group for the monitor and put on every shield store now, as long as the user has Premium (P3-27; until the store has answered, the App Group's last copy stands): on for each store that shields, off everywhere when the setting is off. At start, at every store update and whenever `tl_uninstall_lock` changes, a "Reset app data" (which removes it) included, so the lock never outlives the setting. A shield set or lifted later carries the lock itself (`TaskLockShared.applyShield`, `clearShield`), so it never outlives its shield either.
    func syncUninstallLock() {
        let before = TaskLockShared.uninstallLockWanted()
        TaskLockShared.saveUninstallLock(UninstallLock.holds(stored: UninstallLock.read(in: PersistedStore.shared), premium: PurchaseService.shared.premiumIfAnswered, before: before))
        #if canImport(FamilyControls)
        TaskLockShared.applyUninstallLock()
        #endif
    }

    /// Whether any shield is up now (the task lock, a block or a focus session): while one is, the uninstall lock cannot be switched off.
    nonisolated static func anyShieldUp() -> Bool {
        #if canImport(FamilyControls)
        return isMainShielded() || TaskLockShared.isShielding(.focus)
        #else
        return false
        #endif
    }

    /// `ScreenTime.getStatus` as the kit's status, read from the OS now.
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

    /// A focus session that is over: its schedule stopped, its shield lifted (`cancelFocus`, as the web's runout effect and the monitor's end do), and its end reported once through the marker (`reportFocusEndIfDue`, the web's end-report effect). Called at start, for a session that ended while the app was closed; at the foreground and at every tick; and by the one-shot timer, at the second one runs out with the app open. A session still running, and one cancelled (completed, already settled by its cancel), are left alone.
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

    // MARK: The one-shot timer (the web acted at the second itself)

    /// The keys whose change can move the next deadline: the session and the pass.
    private static let deadlineKeys: Set<String> = Set([StoredKey.focus, .emergencyPass].map(\.rawValue))

    /// The timer for the next instant the coordinator must act on its own (`BlockerRules.nextDeadline`): the end of the stored focus session, or of the stored emergency pass, whichever comes first. The web layer acted at that second itself: `useStore` armed `setTimeout(report, left)` when a session started, so `focus_ended` with `completed` went out as it ran out, and its one-second tick lifted the focus shield and re-locked after the pass. The 30-second `tick()` alone came up to 30 s late, and a session started inside that window wrote over the one that ran out before its end was reported (review of #98).
    private var deadlineTimer: Timer?

    /// Arms the timer for the next deadline the store holds, the one armed before cancelled: at `start()`, at the foreground, when `tl_focus` or `tl_emergency_pass` changes, at a day change, and after the timer fired. The decision is the kit's (`nextDeadline`): nothing is armed when it answers nil, an end that is over or more than a day away included.
    private func armDeadline() {
        deadlineTimer?.invalidate()
        deadlineTimer = nil
        let store = PersistedStore.shared
        let now = Date()
        // The Live Activity follows the same two records, at the same moments.
        LockCountdownDriver.sync(store: store, now: now)
        guard let deadline = BlockerRules.nextDeadline(
            session: store.value(FocusSession.self, for: .focus),
            emergencyPass: store.value(EmergencyPass.self, for: .emergencyPass),
            now: now
        ) else { return }
        let timer = Timer(timeInterval: deadline.timeIntervalSince(now), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.deadlineReached() }
        }
        // In the common run-loop modes, so a scroll under way (a tracking mode) does not hold the second back.
        RunLoop.main.add(timer, forMode: .common)
        deadlineTimer = timer
    }

    /// The timer fired: a session that ran out is settled (its shield lifted, its end reported once through the marker), and the shields are read again, which is all the pass's end needs: nothing of the pass is written, its record stays as the day's and `emergencyActive` turns false by the clock, so the plan puts the task lock and the blocks back on. Then the timer is armed for what is stored now.
    private func deadlineReached() {
        deadlineTimer = nil
        settleFocus(now: Date())
        syncShields()
        armDeadline()
    }

    /// `first_shield_applied`, once per install through the shared once-set (the web's `trackFirstShield`), when a sync leaves the main selection shielded, whoever raised the shield (P3-30), or a focus start shielded. Since P3-08 the RevenueCat milestone is recorded here, into `tl_rc_attributes` (the web layer's `takeFirstShield()` handover went with it): the first context only, `setOnce`'s first-value-wins, and only when the event went out now (the kit names the milestone then and only then, the final audit's F10).
    private func firstShieldApplied(_ context: String, tryNow: Bool) {
        guard let milestone = Telemetry.shared.trackFirstShield(context: context, tryNow: tryNow) else { return }
        RevenueAttributes.setOnce(milestone)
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
