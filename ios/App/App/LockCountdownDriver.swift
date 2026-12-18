import ActivityKit
import Foundation
import TaskLockKit

/// Keeps the one Live Activity (`LockCountdownAttributes`) in step with the
/// store: a running emergency pass shows its countdown, else a running focus
/// session shows its own, else there is none. `ShieldCoordinator` calls
/// `sync()` wherever it arms its deadline timer: at its start, at the
/// foreground, when `tl_focus` or `tl_emergency_pass` changes, at a day change
/// and when a countdown ends, so the activity follows every change the
/// coordinator acts on.
///
/// An activity can only be started while the app is in the foreground, which
/// is where a session or a pass is started. One that ends while the app is
/// in the background stops at zero by itself (its timer is the system's) and
/// turns stale at its end; the next `sync()` ends it.
@MainActor
enum LockCountdownDriver {
    /// What the activity should show for what is stored: nil for none.
    static func wanted(focus: FocusSession?, pass: EmergencyPass?, now: Date) -> LockCountdownAttributes.ContentState? {
        let nowMs = now.timeIntervalSince1970 * 1000
        if let pass, BlockerRules.emergencyActive(pass, nowMs: nowMs) {
            return .init(kind: .emergencyPass, endsAt: Date(timeIntervalSince1970: pass.expiresAt / 1000))
        }
        if let focus, BlockerRules.isFocusActive(focus, now: now), let end = BlockerRules.date(fromISO: focus.endsAt) {
            return .init(kind: .focus, endsAt: end)
        }
        return nil
    }

    static func sync(store: PersistedStore = .shared, now: Date = Date()) {
        let state = wanted(
            focus: store.value(FocusSession.self, for: .focus),
            pass: store.value(EmergencyPass.self, for: .emergencyPass),
            now: now
        )
        let running = Activity<LockCountdownAttributes>.activities
        guard let state, ActivityAuthorizationInfo().areActivitiesEnabled else {
            for activity in running { end(activity) }
            return
        }
        let content = ActivityContent(state: state, staleDate: state.endsAt)
        if let current = running.first {
            if current.content.state != state {
                Task { await current.update(content) }
            }
            for extra in running.dropFirst() { end(extra) }
        } else {
            _ = try? Activity.request(attributes: LockCountdownAttributes(), content: content, pushType: nil)
        }
    }

    private static func end(_ activity: Activity<LockCountdownAttributes>) {
        Task { await activity.end(nil, dismissalPolicy: .immediate) }
    }
}
