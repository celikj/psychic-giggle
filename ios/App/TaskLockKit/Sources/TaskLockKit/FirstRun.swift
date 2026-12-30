import Foundation

public enum FirstRunFlags {
    public static let written: [StoredKey] = [.onboarded, .starterDone, .firstUnlockPaywallShown]

    public static func set(_ key: StoredKey, in store: PersistedStore) throws {
        guard written.contains(key) else { throw PersistedStore.StoreError.notOwnedKey(key.rawKey) }
        try store.update(Bool.self, for: key, replacingUnreadable: true) { $0 = true }
    }

    public static func read(_ key: StoredKey, in store: PersistedStore) -> Bool? {
        guard let text = try? store.text(forKey: key.rawKey), text != "null" else { return false }
        return StoredJSON.decode(Bool.self, text)
    }
}

public enum FirstRunCompletion {
    public struct Result: Equatable {
        public let firstItem: String
        public let firstItemKind: String?
        public let tryNow: String

        public init(firstItem: String, firstItemKind: String?, tryNow: String) {
            self.firstItem = firstItem
            self.firstItemKind = firstItem == "none" ? nil : firstItemKind
            self.tryNow = tryNow
        }
    }

    public struct Status: Equatable {
        public let screenTime: String
        public let appsSelected: Bool
        public let blockingOn: Bool

        public init(screenTime: String, appsSelected: Bool, blockingOn: Bool) {
            self.screenTime = screenTime
            self.appsSelected = appsSelected
            self.blockingOn = blockingOn
        }
    }

    public enum Next: Equatable {
        case land(TodaySection)
        case starter
        case stay
        case alreadyDone
    }

    public static func eventProps(_ result: Result, _ status: Status) -> [String: TelemetryProp?] {
        [
            "screen_time": .string(status.screenTime),
            "apps_selected": .bool(status.appsSelected),
            "blocking_on": .bool(status.blockingOn),
            "first_item": .string(result.firstItem),
            "user_set": result.firstItem == "none" ? nil : .bool(true),
            "try_now": .string(result.tryNow),
        ]
    }

    @MainActor
    @discardableResult
    public static func complete(_ result: Result, status: Status, store: PersistedStore = .shared, telemetry: Telemetry = .shared) -> Next {
        if FirstRunFlags.read(.onboarded, in: store) == true { return .alreadyDone }
        telemetry.track(.onboardingCompleted, eventProps(result, status))
        try? FirstRunFlags.set(.onboarded, in: store)
        if let kind = result.firstItemKind {
            try? FirstRunFlags.set(.starterDone, in: store)
            return .land(kind == "daily" ? .dailies : .tasks)
        }
        let starterDone = FirstRunFlags.read(.starterDone, in: store) ?? false
        let dailies = store.list(Daily.self, for: .dailies).map { $0.items.count + $0.unreadableCount } ?? 0
        return !starterDone && dailies == 0 ? .starter : .stay
    }

    @MainActor
    @discardableResult
    public static func finishStarter(store: PersistedStore = .shared, now: Date = Date(), timeZone: TimeZone = .current) -> TodaySection? {
        try? FirstRunFlags.set(.starterDone, in: store)
        return starterLanding(store: store, now: now, timeZone: timeZone)
    }

    public static func starterLanding(store: PersistedStore, now: Date, timeZone: TimeZone = .current) -> TodaySection? {
        let today = TasksFormat.localDay(now, timeZone: timeZone)
        let weekday = TasksFormat.weekday(now, timeZone: timeZone)
        let tasks = store.list(ToDo.self, for: .tasks)?.items ?? []
        let dailies = store.list(Daily.self, for: .dailies)?.items ?? []
        let due = dailies.contains { $0.targetDays.contains(weekday) }
        let todayTasks = tasks.contains { $0.date == today }
        return due && !todayTasks ? .dailies : nil
    }
}

public enum FirstUnlockRules {
    public struct Observation: Equatable {
        public let lockingPending: Bool
        public let completedLocking: Int
        public let taskShield: Bool
        public let otherShield: Bool

        public init(lockingPending: Bool, completedLocking: Int, taskShield: Bool, otherShield: Bool) {
            self.lockingPending = lockingPending
            self.completedLocking = completedLocking
            self.taskShield = taskShield
            self.otherShield = otherShield
        }
    }

    public enum Watch: Equatable {
        case disarmed
        case armed(completedAtArm: Int)
    }

    public static func step(_ previous: Watch, _ observation: Observation) -> (next: Watch, unlocked: Bool) {
        if observation.lockingPending {
            return (observation.taskShield ? .armed(completedAtArm: observation.completedLocking) : .disarmed, false)
        }
        guard case let .armed(completedAtArm) = previous else { return (.disarmed, false) }
        if observation.taskShield { return (previous, false) }
        return (.disarmed, observation.completedLocking > completedAtArm && !observation.otherShield)
    }

    public static func shouldOffer(shown: Bool, legacyOnboardingOfferShown: Bool, isPremium: Bool, onboardingVisible: Bool) -> Bool {
        !shown && !legacyOnboardingOfferShown && !isPremium && !onboardingVisible
    }

    public static func countCompletedLocking(tasks: [ToDo], dailies: [Daily], today: String) -> Int {
        let weekday = ItemsFormat.weekday(of: today)
        let doneTasks = tasks.filter { $0.date == today && $0.isLocking && $0.completed }.count
        let doneDailies = dailies.filter { daily in
            guard let weekday, daily.isLocking, daily.targetDays.contains(weekday) else { return false }
            return (daily.completedDates ?? []).contains(today)
        }.count
        return doneTasks + doneDailies
    }

    public static let celebrationSeconds: TimeInterval = 3
    public static let offerDelaySeconds: TimeInterval = celebrationSeconds + 0.4
}

@MainActor
public final class FirstUnlockWatch {
    public struct Shields: Equatable {
        public let task: Bool
        public let other: Bool

        public init(task: Bool, other: Bool) {
            self.task = task
            self.other = other
        }
    }

    public private(set) var watch: FirstUnlockRules.Watch = .disarmed
    public private(set) var pending = false

    private let store: PersistedStore
    private let shields: @MainActor () -> Shields
    private let isPremium: @MainActor () -> Bool
    private let onboardingVisible: @MainActor () -> Bool
    private let isActive: @MainActor () -> Bool
    private let offer: @MainActor (_ opened: @escaping @MainActor (Bool) -> Void) -> Void
    private let now: () -> Date
    private let after: @MainActor (TimeInterval, @escaping @MainActor () -> Void) -> Void
    private var observation: PersistedStore.Observation?
    private var missed = false

    public init(
        store: PersistedStore = .shared,
        shields: @escaping @MainActor () -> Shields,
        isPremium: @escaping @MainActor () -> Bool,
        onboardingVisible: @escaping @MainActor () -> Bool,
        isActive: @escaping @MainActor () -> Bool = { true },
        offer: @escaping @MainActor (_ opened: @escaping @MainActor (Bool) -> Void) -> Void,
        now: @escaping () -> Date = Date.init,
        after: @escaping @MainActor (TimeInterval, @escaping @MainActor () -> Void) -> Void = FirstUnlockWatch.mainActorDelay
    ) {
        self.store = store
        self.shields = shields
        self.isPremium = isPremium
        self.onboardingVisible = onboardingVisible
        self.isActive = isActive
        self.offer = offer
        self.now = now
        self.after = after
    }

    public static func mainActorDelay(_ delay: TimeInterval, _ work: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            work()
        }
    }

    public func start() {
        step()
        guard observation == nil else { return }
        observation = store.observe { [weak self] change in
            guard change.key == StoredKey.tasks.rawKey || change.key == StoredKey.dailies.rawKey else { return }
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.step() }
            } else {
                Task { @MainActor in self?.step() }
            }
        }
    }

    private func readLock() -> (lockingPending: Bool, completedLocking: Int) {
        let date = now()
        let today = TasksFormat.localDay(date)
        let tasks = store.list(ToDo.self, for: .tasks)?.items ?? []
        let dailies = store.list(Daily.self, for: .dailies)?.items ?? []
        let lock = TaskRules.lockState(tasks: tasks, dailies: dailies, today: today, weekday: TasksFormat.weekday(date), nowMinutes: TasksFormat.minutesOfDay(date))
        return (!lock.allLockingDone, FirstUnlockRules.countCompletedLocking(tasks: tasks, dailies: dailies, today: today))
    }

    public func step() {
        let lock = readLock()
        let shields = shields()
        let result = FirstUnlockRules.step(watch, .init(lockingPending: lock.lockingPending, completedLocking: lock.completedLocking, taskShield: shields.task, otherShield: shields.other))
        watch = result.next
        guard result.unlocked || (missed && isActive()), !pending else { return }
        missed = false
        pending = true
        after(FirstUnlockRules.offerDelaySeconds) { [weak self] in self?.check() }
    }

    private func check() {
        pending = false
        guard !readLock().lockingPending else { return }
        guard isActive() else {
            missed = true
            return
        }
        let shown = FirstRunFlags.read(.firstUnlockPaywallShown, in: store) ?? false
        let legacy = FirstRunFlags.read(.onboardingPaywallShown, in: store) ?? true
        guard FirstUnlockRules.shouldOffer(shown: shown, legacyOnboardingOfferShown: legacy, isPremium: isPremium(), onboardingVisible: onboardingVisible()) else { return }
        offer { [store] opened in
            guard opened else { return }
            try? FirstRunFlags.set(.firstUnlockPaywallShown, in: store)
        }
    }
}
