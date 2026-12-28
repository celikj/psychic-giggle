import ActivityKit
import Foundation
import TaskLockKit

@MainActor
enum LockCountdownDriver {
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
