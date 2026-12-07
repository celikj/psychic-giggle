import Foundation
import Capacitor

#if canImport(FamilyControls)
import FamilyControls
import ManagedSettings
import SwiftUI
#endif

#if canImport(DeviceActivity)
import DeviceActivity
#endif

#if canImport(WidgetKit)
import WidgetKit
#endif

import StoreKit

/// Native bridge to Apple's Screen Time (Family Controls) framework.
///
/// Lets the web layer request authorization, pick which apps/categories to
/// block via the system picker, and shield/unshield them. TaskLock uses this
/// to keep distracting apps locked until the day's locking tasks are done.
/// The app targets iOS 17+, above the iOS 16 floor for individual Family
/// Controls authorization, so no runtime availability checks are needed.
@objc(ScreenTimePlugin)
public class ScreenTimePlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "ScreenTimePlugin"
    public let jsName = "ScreenTime"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "isSupported", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getStatus", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "requestAuthorization", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "selectApps", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "setShields", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "stopBlocking", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "updateSchedule", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "updateWidgetState", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "startEmergencyPass", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "startFocus", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "cancelFocus", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "updateScheduledBlocks", returnType: CAPPluginReturnPromise),
        // Implemented in ShieldStateBridge.swift (P1-03, P1-04, P1-05).
        CAPPluginMethod(name: "updateShieldState", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getBlockedAttempts", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "takePendingCompletions", returnType: CAPPluginReturnPromise),
        // App Store review prompt (P1-17); not Screen Time, but this is the
        // app's one local plugin, so no project file change is needed.
        CAPPluginMethod(name: "requestReview", returnType: CAPPluginReturnPromise),
    ]

    /**
     * Listener event: a widget's "mark done" button was tapped (P1-05). Carries
     * no data; the web layer asks for the tap with `takePendingCompletions`.
     */
    static let widgetCompletionEvent = "widgetCompletion"

    private let selectionKey = "tasklock.familyActivitySelection"

    /// Hands the old single shield store over to the named ones (P1-06)
    /// before the web layer reads or changes any shield.
    override public func load() {
        // A widget's "mark done" tap, queued in this process by
        // MarkLockingItemDoneIntent (P1-05): tell the web layer at once when
        // it is already loaded. A page that loads later asks for the queue
        // itself, so nothing depends on this event arriving.
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(self.widgetMarkDoneReceived),
            name: .tasklockWidgetMarkDone,
            object: nil
        )
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        TaskLockShared.migrateLegacyShieldIfNeeded(scheduleActive: { TaskLockShared.scheduledBlockActive() })
        #endif
    }

    /// Hands iOS a request for the App Store review prompt (P1-17). The web
    /// layer decides when (src/lib/reviewPrompt.ts); iOS decides whether a
    /// prompt is actually shown and never says, so `requested` only means
    /// there was an active window scene to ask in.
    @objc func requestReview(_ call: CAPPluginCall) {
        Task { @MainActor in
            let scene = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .first { $0.activationState == .foregroundActive }
            guard let scene else {
                call.resolve(["requested": false])
                return
            }
            AppStore.requestReview(in: scene)
            call.resolve(["requested": true])
        }
    }

    #if canImport(FamilyControls)
    private func loadSelection() -> FamilyActivitySelection? {
        if let selection = TaskLockShared.loadSelection() { return selection }
        // Migrate a selection saved before the App Group existed.
        if let data = UserDefaults.standard.data(forKey: selectionKey),
           let selection = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data) {
            TaskLockShared.saveSelection(selection)
            UserDefaults.standard.removeObject(forKey: selectionKey)
            return selection
        }
        return nil
    }

    private func selectionCount(_ selection: FamilyActivitySelection) -> Int {
        selection.applicationTokens.count + selection.categoryTokens.count + selection.webDomainTokens.count
    }

    /// The main selection is shielded by the task lock or a scheduled block.
    /// (Focus sessions shield their own selection, in their own store.)
    private func isMainShielded() -> Bool {
        TaskLockShared.isShielding(.tasks) || TaskLockShared.isShielding(.schedule)
    }

    /// Stable, PII-free code for a failed authorization request. Read by
    /// src/lib/screenTimeAuth.ts (AUTH_ERROR_CODES), and sent as the `code`
    /// of the screen_time_auth_denied/_failed events. Keep the strings in
    /// sync with it: screenTimeAuth.test.ts compares the two lists.
    static func authorizationErrorCode(_ error: Error) -> String {
        guard let familyControlsError = error as? FamilyControlsError else { return "unknown" }
        switch familyControlsError {
        case .authorizationCanceled: return "canceled"
        case .restricted: return "restricted"
        case .unavailable: return "unavailable"
        case .invalidAccountType: return "invalidAccountType"
        case .invalidArgument: return "invalidArgument"
        case .authorizationConflict: return "conflict"
        case .networkError: return "network"
        case .authenticationMethodUnavailable: return "noPasscode"
        // Added in the iOS 26.4 SDK. Matching the case needs no #available
        // check (an older OS can never produce it), but it does need Xcode
        // 26.4 or later to compile; CI and release builds use the runner's
        // current Xcode.
        case .unauthorized: return "unauthorized"
        @unknown default: return "unknown"
        }
    }
    #endif

    @objc func isSupported(_ call: CAPPluginCall) {
        #if canImport(FamilyControls)
        call.resolve(["supported": true])
        #else
        call.resolve(["supported": false])
        #endif
    }

    @objc func getStatus(_ call: CAPPluginCall) {
        #if canImport(FamilyControls)
        let status: String
        switch AuthorizationCenter.shared.authorizationStatus {
        case .approved: status = "approved"
        case .denied: status = "denied"
        default: status = "notDetermined"
        }
        let selection = loadSelection()
        call.resolve([
            "supported": true,
            "authorization": status,
            "selectionCount": selection.map { selectionCount($0) } ?? 0,
            "blocking": isMainShielded(),
            "tasksBlocking": TaskLockShared.isShielding(.tasks),
            "scheduleBlocking": TaskLockShared.isShielding(.schedule),
            "focusBlocking": TaskLockShared.isShielding(.focus),
        ])
        #else
        call.resolve([
            "supported": false, "authorization": "unavailable", "selectionCount": 0, "blocking": false,
            "tasksBlocking": false, "scheduleBlocking": false, "focusBlocking": false,
        ])
        #endif
    }

    @objc func requestAuthorization(_ call: CAPPluginCall) {
        #if canImport(FamilyControls)
        Task {
            do {
                try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
                call.resolve(["authorization": "approved"])
            } catch {
                // The code lets the web layer tell "the user tapped Don't
                // Allow" apart from a device that can't grant access at all
                // (no passcode, restrictions, another app in control): each
                // needs different guidance, and a different funnel event.
                call.reject(
                    "Screen Time permission was not granted. Enable it in Settings › Screen Time. (\(error.localizedDescription))",
                    ScreenTimePlugin.authorizationErrorCode(error)
                )
            }
        }
        #else
        call.reject("Screen Time is unavailable on this platform.")
        #endif
    }

    @objc func selectApps(_ call: CAPPluginCall) {
        #if canImport(FamilyControls)
        // "focus" saves into a separate selection used only by focus sessions;
        // everything else edits the main (tasks/scheduled-block) selection.
        let key = (call.getString("type") == "focus")
            ? TaskLockShared.focusSelectionKey
            : TaskLockShared.selectionKey
        DispatchQueue.main.async {
            ScreenTimeAccess.presentPicker(key: key, from: self.bridge?.viewController) { count in
                call.resolve(["count": count])
            }
        }
        #else
        call.reject("Screen Time is unavailable on this platform.")
        #endif
    }

    /// Puts each shield store in the state the web layer computed (see
    /// src/lib/shieldSync.ts): `tasks` and `schedule` shield the main
    /// selection, `focus` the focus selection. A store whose selection is
    /// empty is cleared. Each store is set independently, so lifting one
    /// never touches another.
    @objc func setShields(_ call: CAPPluginCall) {
        #if canImport(FamilyControls)
        let main = loadSelection().flatMap { selectionCount($0) > 0 ? $0 : nil }
        TaskLockShared.setShield(.tasks, on: call.getBool("tasks") ?? false, selection: main)
        TaskLockShared.setShield(.schedule, on: call.getBool("schedule") ?? false, selection: main)
        if let focusOn = call.getBool("focus") {
            let focus = TaskLockShared.loadSelection(key: TaskLockShared.focusSelectionKey)
                .flatMap { selectionCount($0) > 0 ? $0 : nil }
            TaskLockShared.setShield(.focus, on: focusOn, selection: focus)
        }
        ScreenTimePlugin.shieldsChanged()
        call.resolve(["blocking": isMainShielded()])
        #else
        call.reject("Screen Time is unavailable on this platform.")
        #endif
    }

    /// "Lock until tasks done" was switched off: lift the task lock and
    /// scheduled blocks (both off with it). A running focus session keeps
    /// its shield; it works without the switch.
    @objc func stopBlocking(_ call: CAPPluginCall) {
        #if canImport(FamilyControls)
        TaskLockShared.clearShield(.tasks)
        TaskLockShared.clearShield(.schedule)
        ScreenTimePlugin.shieldsChanged()
        call.resolve(["blocking": false])
        #else
        call.reject("Screen Time is unavailable on this platform.")
        #endif
    }

    /// Syncs the native re-arm schedules. The web layer calls this whenever
    /// the set of dates with pending locking to-dos/all-day dailies, or the
    /// per-time pending dates for timed locking dailies, changes.
    ///
    /// Two kinds of DeviceActivity schedule keep TaskMonitor woken up without
    /// the app running: one repeating midnight schedule for all-day items,
    /// and one repeating schedule per distinct daily start time (e.g. 21:00
    /// for "Brush teeth") so a timed locking daily re-locks apps right on
    /// time even if TaskLock was never opened that day.
    @objc func updateSchedule(_ call: CAPPluginCall) {
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        let dates = call.getArray("dates", String.self) ?? []
        let enabled = call.getBool("enabled") ?? false

        var timedDates: [String: [String]] = [:]
        for (key, value) in call.getObject("timedDates") ?? [:] {
            if let arr = value as? [String] {
                timedDates[key] = arr
            } else if let arr = value as? [Any] {
                timedDates[key] = arr.compactMap { $0 as? String }
            }
        }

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
            call.resolve(["monitoring": registered])
            return
        }

        let armed = enabled
            && authorization == .approved
            && (loadSelection().map { selectionCount($0) > 0 } ?? false)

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
                    call.reject("Could not schedule the midnight re-lock. (\(error.localizedDescription))")
                    return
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

        call.resolve(["monitoring": shouldMonitorMidnight || !desiredTimes.isEmpty])
        #else
        call.resolve(["monitoring": false])
        #endif
    }

    /// Stores today's lock-state snapshot for the home screen widget and asks
    /// WidgetKit to redraw. Called by the web layer whenever the state changes.
    @objc func updateWidgetState(_ call: CAPPluginCall) {
        let state = TaskLockWidgetState(
            date: call.getString("date") ?? TaskLockShared.localDateString(),
            lockingLeft: call.getInt("lockingLeft") ?? 0,
            allLockingDone: call.getBool("allLockingDone") ?? true,
            hasLockingToday: call.getBool("hasLockingToday") ?? false
        )
        TaskLockShared.saveWidgetState(state)
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
        call.resolve()
    }

    /// Start a focus session: shield the focus app selection immediately, and
    /// register a one-shot DeviceActivity interval so the monitor lifts it at
    /// `endsAt` even if the app is killed. (DeviceActivity intervals must be
    /// ≥15 min; the 25/50/90-minute presets satisfy that.)
    @objc func startFocus(_ call: CAPPluginCall) {
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        guard let id = call.getString("id"), let endsAt = call.getString("endsAt") else {
            call.reject("Missing focus session id or endsAt.")
            return
        }
        // The first run's "try it now" lock (P1-14) passes `seedFromMain`: a
        // new user has chosen apps once, for the task lock, and has no focus
        // selection yet. Copy the main selection into the focus selection so
        // the shield, the monitor's focus start and later sessions all read
        // the same one. Only when no focus apps were chosen: a user's own
        // focus selection is never replaced.
        if call.getBool("seedFromMain") ?? false {
            let focus = TaskLockShared.loadSelection(key: TaskLockShared.focusSelectionKey)
            if focus.map({ selectionCount($0) == 0 }) ?? true,
               let main = loadSelection(), selectionCount(main) > 0 {
                TaskLockShared.saveSelection(main, key: TaskLockShared.focusSelectionKey)
            }
        }
        guard let selection = TaskLockShared.loadSelection(key: TaskLockShared.focusSelectionKey),
              selectionCount(selection) > 0 else {
            call.reject("Pick at least one app for focus sessions first.")
            return
        }
        TaskLockShared.setShield(.focus, on: true, selection: selection)

        let activity = DeviceActivityName(TaskLockShared.focusActivityName(for: id))
        if let endDate = ScreenTimePlugin.dateFromJS(endsAt) {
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
        ScreenTimePlugin.shieldsChanged()
        call.resolve(["success": true])
        #else
        call.resolve(["success": false])
        #endif
    }

    /// Parses a timestamp from the web layer. JS `Date.prototype.toISOString()`
    /// always writes milliseconds ("2026-12-04T05:00:00.000Z"), which a
    /// default ISO8601DateFormatter rejects: startFocus used to get nil, so
    /// the focus session's end was never scheduled natively and, with the app
    /// killed mid-session, the focus apps stayed shielded until it was opened.
    /// Accepts the string with or without fractional seconds.
    /// focusSessions.test.ts pins the format the web layer sends.
    static func dateFromJS(_ string: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return withFraction.date(from: string) ?? ISO8601DateFormatter().date(from: string)
    }

    /// Cancel a running focus session (or hand back the shield of one that
    /// just ran out with the app open): stop its schedule and lift the focus
    /// shield. The task lock and scheduled blocks have their own stores, so
    /// there is nothing to restore.
    @objc func cancelFocus(_ call: CAPPluginCall) {
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        // Every focus schedule, not just this session's: only one session
        // can run, so any other is a leftover.
        TaskLockShared.stopFocusActivities()
        TaskLockShared.clearShield(.focus)
        ScreenTimePlugin.shieldsChanged()
        call.resolve(["success": true])
        #else
        call.resolve(["success": false])
        #endif
    }

    /// Sync scheduled blocks to native. Each enabled block registers one
    /// weekly-repeating DeviceActivity schedule per selected weekday; the
    /// monitor extension shields the main selection in the schedule store for
    /// the window and lifts it at the end, unless another block is still in
    /// its window. These schedules are also what
    /// TaskLockShared.scheduledBlockActive reads.
    @objc func updateScheduledBlocks(_ call: CAPPluginCall) {
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        let enabled = call.getBool("enabled") ?? true
        let blocks = call.getArray("blocks", [String: Any].self) ?? []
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
        call.resolve(["success": true])
        #else
        call.resolve(["success": false])
        #endif
    }

    /// Emergency pass: pause the task lock and scheduled blocks now, and
    /// schedule a native re-lock. A running focus session keeps its shield:
    /// the user started it and can cancel it.
    /// DeviceActivity intervals have a 15-minute floor; the pass is 15 min, so
    /// the re-lock enforces even if the app is force-quit. (Shorter passes,
    /// were they ever configured, would fall back to the app timer +
    /// "pass ended" notification.)
    @objc func startEmergencyPass(_ call: CAPPluginCall) {
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        let minutes = call.getInt("durationMinutes") ?? 5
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
        ScreenTimePlugin.shieldsChanged()
        call.resolve(["success": true])
        #else
        call.resolve(["success": false])
        #endif
    }
}

extension Notification.Name {
    /// This process changed a shield store (the `ScreenTime` plugin, on the web layer's ask). Posted on the main thread, after the change. The native first-unlock watch (P3-02b) reads the shields again on it.
    static let tasklockShieldsChanged = Notification.Name("tasklock.shieldsChanged")
}

extension ScreenTimePlugin {
    /// Tells this process that a shield store changed. Plugin calls arrive on the bridge's queue; the readers are on the main thread.
    static func shieldsChanged() {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .tasklockShieldsChanged, object: nil)
        }
    }
}

#if canImport(FamilyControls)
/// What the web layer's plugin and the native onboarding (P2-04b3) share:
/// the authorization status, the saved selection's size, and the app picker.
enum ScreenTimeAccess {
    /// Keeps the open app picker's sheet delegate alive (UIKit holds it weakly).
    private static var pickerSheetDelegate: PickerSheetDelegate?

    static func selectionCount(_ selection: FamilyActivitySelection) -> Int {
        selection.applicationTokens.count + selection.categoryTokens.count + selection.webDomainTokens.count
    }

    /// `approved`, `denied` or `notDetermined`, as `getStatus` reports it.
    static var authorization: String {
        switch AuthorizationCenter.shared.authorizationStatus {
        case .approved: return "approved"
        case .denied: return "denied"
        default: return "notDetermined"
        }
    }

    /// How many apps, categories and sites the main selection holds.
    static var mainSelectionCount: Int {
        TaskLockShared.loadSelection().map(selectionCount) ?? 0
    }

    /// Presents the picker for the selection saved under `key`. Only Done
    /// with a change saves; `completion` gets the selection's size afterwards
    /// (the unchanged one after Cancel or a swipe down). Main thread only.
    static func presentPicker(key: String, from presenter: UIViewController?, completion: @escaping (Int) -> Void) {
        let initial = TaskLockShared.loadSelection(key: key) ?? FamilyActivitySelection()
        // Called once, by Done (the edited selection), or by Cancel or a
        // swipe down (nil). Cancel used to save the selection again: the
        // old host only knew that the system sheet had closed, not how.
        var finished = false
        weak var sheet: UIViewController?
        let finish: (FamilyActivitySelection?) -> Void = { result in
            guard !finished else { return }
            finished = true
            // Still on screen after Cancel or Done; already gone after a swipe.
            if let sheet = sheet, sheet.presentingViewController != nil, !sheet.isBeingDismissed {
                sheet.dismiss(animated: true)
            }
            pickerSheetDelegate = nil
            if let result = result, result != initial {
                TaskLockShared.saveSelection(result, key: key)
                // A new main selection replaces the one the task lock or a
                // scheduled block is shielding right now. (Focus apps can't
                // be changed during a session.)
                if key == TaskLockShared.selectionKey {
                    for context in [ShieldContext.tasks, .schedule] where TaskLockShared.isShielding(context) {
                        TaskLockShared.setShield(context, on: true, selection: result)
                    }
                }
                completion(selectionCount(result))
            } else {
                // Cancelled, or Done without a change: nothing to save.
                completion(selectionCount(initial))
            }
        }
        let host = UIHostingController(rootView: FamilyActivityPickerHost(selection: initial, onFinish: finish))
        host.modalPresentationStyle = .formSheet
        sheet = host
        // A swipe down closes the sheet without Cancel or Done: discard.
        let sheetDelegate = PickerSheetDelegate { finish(nil) }
        pickerSheetDelegate = sheetDelegate
        host.presentationController?.delegate = sheetDelegate
        guard let presenter else {
            finish(nil)
            return
        }
        presenter.present(host, animated: true)
    }
}

/// Apple's app picker with our own Cancel and Done, editing a draft of the
/// selection so that only Done keeps changes.
///
/// It used to present the picker with `.familyActivityPicker(isPresented:)`,
/// which only reports that the system sheet closed, not whether the user
/// tapped Cancel or Done, so every close saved the selection again (Cancel
/// included). Embedding `FamilyActivityPicker` in our own sheet removes the
/// guesswork: the picker writes into `draft` as the user taps, and Cancel
/// simply drops it. It also avoids presenting the system sheet on top of a
/// sheet of ours, which iOS 18.4 and later dismiss together.
private struct FamilyActivityPickerHost: View {
    @State private var draft: FamilyActivitySelection
    let onFinish: (FamilyActivitySelection?) -> Void

    init(selection: FamilyActivitySelection, onFinish: @escaping (FamilyActivitySelection?) -> Void) {
        _draft = State(initialValue: selection)
        self.onFinish = onFinish
    }

    var body: some View {
        NavigationStack {
            FamilyActivityPicker(selection: $draft)
                .navigationTitle("Choose Apps")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { onFinish(nil) }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { onFinish(draft) }
                    }
                }
        }
    }
}
#endif

/// Reports a swipe-down dismissal of the app picker sheet, which closes it
/// without Cancel or Done; the picker treats it as Cancel.
private final class PickerSheetDelegate: NSObject, UIAdaptivePresentationControllerDelegate {
    private let onDismiss: () -> Void

    init(onDismiss: @escaping () -> Void) {
        self.onDismiss = onDismiss
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        onDismiss()
    }
}
