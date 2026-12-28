import Foundation

public enum ShieldSync {
    public struct Targets: Equatable {
        public var tasks: Bool
        public var schedule: Bool
        public var focus: Bool

        public init(tasks: Bool, schedule: Bool, focus: Bool) {
            self.tasks = tasks
            self.schedule = schedule
            self.focus = focus
        }
    }

    public struct Inputs: Equatable {
        public var enabled: Bool
        public var tasksPending: Bool
        public var scheduleActive: Bool
        public var focusActive: Bool
        public var emergencyActive: Bool

        public init(enabled: Bool, tasksPending: Bool, scheduleActive: Bool, focusActive: Bool, emergencyActive: Bool) {
            self.enabled = enabled
            self.tasksPending = tasksPending
            self.scheduleActive = scheduleActive
            self.focusActive = focusActive
            self.emergencyActive = emergencyActive
        }
    }

    public struct Status: Equatable {
        public var authorization: ScreenTimeAuthorization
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

        public static let unavailable = Status(authorization: .unavailable, selectionCount: 0, tasksBlocking: false, scheduleBlocking: false, focusBlocking: false)
    }

    public static func desiredShields(_ i: Inputs) -> Targets {
        Targets(
            tasks: i.enabled && i.tasksPending && !i.emergencyActive,
            schedule: i.enabled && i.scheduleActive && !i.emergencyActive,
            focus: i.focusActive
        )
    }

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

    public static func appliesMainShield(_ plan: Targets, status: Status) -> Bool {
        (plan.tasks && !status.tasksBlocking) || (plan.schedule && !status.scheduleBlocking)
    }

    public static func shouldSyncNativeSchedules(storeReady: Bool, enabledReady: Bool, enabled: Bool, authorization: ScreenTimeAuthorization) -> Bool {
        guard storeReady, enabledReady else { return false }
        if !enabled { return true }
        return authorization == .approved || authorization == .denied
    }
}

public struct ShieldTickMemory: Equatable {
    public private(set) var allLockingDone: Bool?

    public init() {}

    public mutating func remember(allLockingDone: Bool) {
        self.allLockingDone = allLockingDone
    }

    public mutating func readsShields(allLockingDone now: Bool, blockStored: Bool, sessionStored: Bool, passStored: Bool) -> Bool {
        let turned = allLockingDone.map { $0 != now } ?? false
        allLockingDone = now
        return turned || blockStored || sessionStored || passStored
    }
}
