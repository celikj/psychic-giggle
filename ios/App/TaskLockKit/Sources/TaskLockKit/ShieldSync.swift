import Foundation

/// Which native shield stores should be on (roadmap P3-04b; plan section 4):
/// `src/lib/shieldSync.ts` ported verbatim, as ADR 0001 section 7 asks, so the
/// coordinator of P3-04b decides exactly what the web layer's effect decided.
/// The same three questions in the same order, and nil where the web layer
/// returns `null` for "nothing to send". Held with XCTest to
/// `src/lib/__fixtures__/blocker-rules.json`: every target combination against
/// every status the plugin can report, and every schedule gate.
///
/// Nothing here talks to Screen Time: `Status` is what `ScreenTime.getStatus`
/// reports, as a value, and the App target's coordinator reads the stores.
public enum ShieldSync {
    /// What each store should do (`ShieldTargets`). Each feature has its own store (`ShieldContext` in TaskLockShield.swift) and iOS blocks an app while any store shields it, so the three are decided independently: a focus session ending no longer lifts a scheduled block's shield, and finishing the day's tasks no longer lifts a focus session's.
    public struct Targets: Equatable {
        /// Locking to-dos/dailies pending: the main selection, until they're done.
        public var tasks: Bool
        /// Inside a scheduled block's window: the main selection.
        public var schedule: Bool
        /// A focus session is running: the focus selection.
        public var focus: Bool

        public init(tasks: Bool, schedule: Bool, focus: Bool) {
            self.tasks = tasks
            self.schedule = schedule
            self.focus = focus
        }
    }

    /// What the stores are decided from (`ShieldInputs`), the lock state over today's items, a block in its window, a session still running and a pass still running.
    public struct Inputs: Equatable {
        /// "Lock until tasks done" is on (`tl_screentime_enabled`). It also governs scheduled blocks.
        public var enabled: Bool
        /// Some locking item is still gating apps (`!allLockingDone`).
        public var tasksPending: Bool
        /// A scheduled block is in its window right now.
        public var scheduleActive: Bool
        /// A focus session is running. Focus works with the switch off too.
        public var focusActive: Bool
        /// An emergency pass pauses the task lock and scheduled blocks.
        public var emergencyActive: Bool

        public init(enabled: Bool, tasksPending: Bool, scheduleActive: Bool, focusActive: Bool, emergencyActive: Bool) {
            self.enabled = enabled
            self.tasksPending = tasksPending
            self.scheduleActive = scheduleActive
            self.focusActive = focusActive
            self.emergencyActive = emergencyActive
        }
    }

    /// What `getStatus` reports about the shields (`authorization`, `selectionCount` and the three stores), as the web layer's `useScreenTime` holds it.
    public struct Status: Equatable {
        public var authorization: ScreenTimeAuthorization
        /// How many apps, categories and sites the main selection holds.
        public var selectionCount: Int
        public var tasksBlocking: Bool
        public var scheduleBlocking: Bool
        public var focusBlocking: Bool

        public init(authorization: ScreenTimeAuthorization, selectionCount: Int, tasksBlocking: Bool, scheduleBlocking: Bool, focusBlocking: Bool) {
            self.authorization = authorization
            self.selectionCount = selectionCount
            self.tasksBlocking = tasksBlocking
            self.scheduleBlocking = scheduleBlocking
            self.focusBlocking = focusBlocking
        }

        /// The status before the first read on a device without the frameworks, as the web hook's default: `blocking` is false throughout.
        public static let unavailable = Status(authorization: .unavailable, selectionCount: 0, tasksBlocking: false, scheduleBlocking: false, focusBlocking: false)
    }

    /// `desiredShields`.
    public static func desiredShields(_ i: Inputs) -> Targets {
        Targets(
            tasks: i.enabled && i.tasksPending && !i.emergencyActive,
            schedule: i.enabled && i.scheduleActive && !i.emergencyActive,
            focus: i.focusActive
        )
    }

    /// `planShieldSync`: what to apply to the three stores, or nil when nothing should change.
    ///
    /// Nothing changes unless Screen Time access reads "approved". Right after launch `AuthorizationCenter` can briefly report "notDetermined", and lifting shields on that reading unlocked the task lock, a running block and a focus session until a later status arrived; if the user left the app first, they stayed unlocked. "denied" is left alone too: when access is really revoked, iOS voids the tokens the shields were set with, so they no longer block anything, and doing nothing can never unlock apps by mistake.
    ///
    /// With access, a shield on the main selection is lifted when there are no apps to block (a selection count of 0).
    public static func plan(_ want: Targets, status: Status) -> Targets? {
        guard status.authorization == .approved else { return nil }
        let target = Targets(
            tasks: want.tasks && status.selectionCount > 0,
            schedule: want.schedule && status.selectionCount > 0,
            focus: want.focus
        )
        let unchanged = target.tasks == status.tasksBlocking && target.schedule == status.scheduleBlocking && target.focus == status.focusBlocking
        return unchanged ? nil : target
    }

    /// `appliesMainShield`: the plan shields the main selection where it wasn't shielded.
    public static func appliesMainShield(_ plan: Targets, status: Status) -> Bool {
        (plan.tasks && !status.tasksBlocking) || (plan.schedule && !status.scheduleBlocking)
    }

    /// `shouldSyncNativeSchedules`: whether the midnight and timed-daily schedules may be registered or stopped now. The plugin unregisters them unless access is approved, so a launch-time "notDetermined" reading (or "unavailable" before the first status) must not reach it, or the next midnight and timed re-locks stay unscheduled until the app runs again. Only a definite answer goes through: "approved" (arm) or "denied" (nothing to arm; dropping the schedules is right). Switching blocking off always goes through, since that only ever disarms. And nothing goes before the stored items and the switch have loaded.
    public static func shouldSyncNativeSchedules(storeReady: Bool, enabledReady: Bool, enabled: Bool, authorization: ScreenTimeAuthorization) -> Bool {
        guard storeReady, enabledReady else { return false }
        if !enabled { return true }
        return authorization == .approved || authorization == .denied
    }
}

/// What the coordinator remembers between two of its clock ticks (the final audit's F3). The web layer's shield sync re-ran whenever `allLockingDone` changed, which its store re-judged on its own tick; natively the thirty-second tick is what re-judges the lock, so the shields are read again when the reading turned with no key having changed: a timed locking routine that reaches its start time while the app is open.
public struct ShieldTickMemory: Equatable {
    /// Whether every locking item was done at the last reading; nil until one was remembered.
    public private(set) var allLockingDone: Bool?

    public init() {}

    /// Remembers the lock as read at a moment the shields were read anyway (the start), so that the next tick compares with it.
    public mutating func remember(allLockingDone: Bool) {
        self.allLockingDone = allLockingDone
    }

    /// One tick's reading, remembered: the shields are read again when the lock turned since the last reading, or when a block, a session or a pass is stored, as it could turn between ticks. A first reading that nothing preceded turns nothing.
    public mutating func readsShields(allLockingDone now: Bool, blockStored: Bool, sessionStored: Bool, passStored: Bool) -> Bool {
        let turned = allLockingDone.map { $0 != now } ?? false
        allLockingDone = now
        return turned || blockStored || sessionStored || passStored
    }
}
