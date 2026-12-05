import Foundation
import Capacitor

#if canImport(WidgetKit)
import WidgetKit
#endif

/// The block screen's half of the ScreenTime plugin (roadmap P1-03), kept out
/// of ScreenTimePlugin.swift so shield work and blocking work don't collide.
/// Registered in ScreenTimePlugin.pluginMethods as "updateShieldState".
extension ScreenTimePlugin {
    /// Stores the shield snapshot built by src/lib/shieldSnapshot.ts in the
    /// App Group, where the ShieldConfig extension reads it. Rejects JSON this
    /// build can't decode and keeps the previous snapshot in that case.
    /// The shield needs no reload: the system asks the shield extension for a
    /// fresh configuration each time it draws the shield. The widgets do
    /// (P1-05): they name the next item and its start time from this
    /// snapshot, so completing, adding, renaming or deleting a routine that
    /// hasn't started yet must redraw them even though the counts in the
    /// widget state stay the same. The web layer only writes a snapshot whose
    /// content changed, and reloads asked for by the app in the foreground
    /// don't count against the widgets' refresh budget.
    @objc func updateShieldState(_ call: CAPPluginCall) {
        guard let json = call.getString("json") else {
            call.reject("Missing shield snapshot.")
            return
        }
        if TaskLockShared.saveShieldSnapshot(json: json) {
            #if canImport(WidgetKit)
            WidgetCenter.shared.reloadAllTimelines()
            #endif
            call.resolve()
        } else {
            call.reject("Shield snapshot could not be read or stored.")
        }
    }

    /// Approximate count of times the block screen was shown (roadmap P1-04),
    /// for the weekly report (P2-06). One entry per local day that has a
    /// count, oldest first, for at most the last fourteen days:
    /// `{ "days": [{ "date": "2026-12-04", "count": 3 }], "rawDays": [...] }`.
    /// `days` merges configuration requests that arrived within the merge
    /// window; `rawDays` counts every request, so the two can be compared.
    /// The lists are empty until the shield has recorded something.
    @objc func getBlockedAttempts(_ call: CAPPluginCall) {
        let record = TaskLockShared.loadBlockedAttempts()
        call.resolve([
            "days": ScreenTimePlugin.blockedAttemptDays(record?.days),
            "rawDays": ScreenTimePlugin.blockedAttemptDays(record?.rawDays),
        ])
    }

    /// Day buckets as plugin payloads, oldest first.
    static func blockedAttemptDays(_ days: [String: Int]?) -> [[String: Any]] {
        (days ?? [:]).sorted { $0.key < $1.key }.map { ["date": $0.key, "count": $0.value] }
    }

    /// The "mark done" taps queued by the widgets (P1-05), oldest first, and
    /// clears the queue, so each tap is handed over exactly once:
    /// `{ "items": [{ "itemId": "…", "at": 1762300000000 }] }`. Only the web
    /// layer applies a tap, through the same actions as a tap in the app.
    @objc func takePendingCompletions(_ call: CAPPluginCall) {
        call.resolve(["items": ScreenTimePlugin.completionPayloads(TaskLockShared.takeWidgetCompletions())])
    }

    /// MarkLockingItemDoneIntent queued a tap while the web layer was loaded.
    @objc func widgetMarkDoneReceived() {
        notifyListeners(ScreenTimePlugin.widgetCompletionEvent, data: nil)
    }

    /// Queued taps as plugin payloads.
    static func completionPayloads(_ items: [WidgetCompletion]) -> [[String: Any]] {
        items.map { ["itemId": $0.itemId, "at": $0.at] }
    }
}
