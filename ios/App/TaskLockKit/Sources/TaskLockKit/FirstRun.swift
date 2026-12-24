import Foundation

// The first run's end and the offer after the first unlock (roadmap P3-02b;
// docs/research/native-dailies-habits-plan.md, section 6). Ports of what the
// web layer did in App.tsx (`completeFirstRun`, `finishStarter`),
// src/lib/paywallTiming.ts and src/hooks/useFirstUnlockOffer.ts, with the one
// native writer of each of the first run's flags. The App target wires them:
// the onboarding's finish, the routine builder's cover, and the watch's
// shields and paywall.

// MARK: - The flags

/// The one native writer of the first run's flags (P3-02b): `tl_onboarded`, `tl_starter_done` and `tl_first_unlock_paywall_shown`. `tl_onboarding_paywall_shown` is only ever read. Each write is one locked step on `PersistedStore` (`update`), as the item writers are.
///
/// A stored value that does not read as a boolean is replaced by the write (`replacingUnreadable`), as the emergency pass record is (#93): the three are app state with nothing of the user's in them, and refusing would bring the onboarding back at every launch, or keep the builder or the offer from ever being recorded. Decided for P3-02b; only these three keys.
///
/// The format does not change: the web layer stores each as the JSON text `true` or `false` (`usePersisted`), and so does this.
public enum FirstRunFlags {
    /// The keys this type writes.
    public static let written: [StoredKey] = [.onboarded, .starterDone, .firstUnlockPaywallShown]

    /// Sets the flag to `true`, read and written under the store's lock. A stored value that is not a boolean is replaced. Writing a flag that is already `true` stores the same text again. Throws only for a key this type does not write.
    public static func set(_ key: StoredKey, in store: PersistedStore) throws {
        guard written.contains(key) else { throw PersistedStore.StoreError.notOwnedKey(key.rawKey) }
        try store.update(Bool.self, for: key, replacingUnreadable: true) { $0 = true }
    }

    /// The flag as stored: false when absent or `null`, nil when it is there and is not a boolean.
    public static func read(_ key: StoredKey, in store: PersistedStore) -> Bool? {
        guard let text = try? store.text(forKey: key.rawKey), text != "null" else { return false }
        return StoredJSON.decode(Bool.self, text)
    }
}

// MARK: - The first run's end

/// `completeFirstRun` in App.tsx, carried out natively (P3-02b): `onboarding_completed`, `tl_onboarded`, and what comes next, the landing tab of a first item or the routine builder. The RevenueCat milestones are not here: `tl_rc_attributes` has one writer, the web layer's `revenueAttributes`, which the onboarding channel asks (`milestones`).
public enum FirstRunCompletion {
    /// How the onboarding ended (`IntroResult`).
    public struct Result: Equatable {
        /// `typed`, `suggestion` or `none`.
        public let firstItem: String
        /// `task` or `daily`, when a first item was saved.
        public let firstItemKind: String?
        /// `started`, `declined`, `locked_by_item` or `unavailable`.
        public let tryNow: String

        public init(firstItem: String, firstItemKind: String?, tryNow: String) {
            self.firstItem = firstItem
            self.firstItemKind = firstItem == "none" ? nil : firstItemKind
            self.tryNow = tryNow
        }
    }

    /// The live readings `onboarding_completed` carries, read at the end as the web layer read them.
    public struct Status: Equatable {
        /// `screen_time`: `approved`, `denied`, `notDetermined` (or `unavailable` off device).
        public let screenTime: String
        public let appsSelected: Bool
        /// `blocking_on`: `tl_screentime_enabled`.
        public let blockingOn: Bool

        public init(screenTime: String, appsSelected: Bool, blockingOn: Bool) {
            self.screenTime = screenTime
            self.appsSelected = appsSelected
            self.blockingOn = blockingOn
        }
    }

    /// What follows the first run.
    public enum Next: Equatable {
        /// A first item of the user's own: land on its list (P1-14), one of the Today tab's (P3-19).
        case land(TodaySection)
        /// No first item, the builder not done and no dailies yet: the routine builder.
        case starter
        /// Nothing more (dailies already there, a builder done before).
        case stay
        /// The install was already onboarded: a finish carried out once is not carried out again.
        case alreadyDone
    }

    /// `onboarding_completed`'s props (`onboardingCompletedProps` plus the live readings).
    public static func eventProps(_ result: Result, _ status: Status) -> [String: TelemetryProp?] {
        [
            "screen_time": .string(status.screenTime),
            "apps_selected": .bool(status.appsSelected),
            "blocking_on": .bool(status.blockingOn),
            "first_item": .string(result.firstItem),
            // P1-11's `user_set`: the first item is always the user's own; absent when none was made.
            "user_set": result.firstItem == "none" ? nil : .bool(true),
            "try_now": .string(result.tryNow),
        ]
    }

    /// Carries a first run's end out. Never for a replay (the caller's check). `tl_onboarded` is written before anything follows; a write the store refuses is not retried (the next launch shows the onboarding again, as the web layer's would with nothing stored).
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
        // `!starterDone && store.dailies.length === 0`. A flag that does not read counts as not done (the builder's end replaces it); a daily this build cannot read still counts as a daily.
        let starterDone = FirstRunFlags.read(.starterDone, in: store) ?? false
        let dailies = store.list(Daily.self, for: .dailies).map { $0.items.count + $0.unreadableCount } ?? 0
        return !starterDone && dailies == 0 ? .starter : .stay
    }

    /// `finishStarter`: the builder is done (added or skipped), so `tl_starter_done` is written, and the app lands on Dailies when the builder filled it while today's to-dos are empty. Nil: stay where the app is.
    @MainActor
    @discardableResult
    public static func finishStarter(store: PersistedStore = .shared, now: Date = Date(), timeZone: TimeZone = .current) -> TodaySection? {
        try? FirstRunFlags.set(.starterDone, in: store)
        return starterLanding(store: store, now: now, timeZone: timeZone)
    }

    /// Where `finishStarter` lands: Dailies when a daily is due today and no to-do is on today's list.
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

// MARK: - The first unlock (D11)

/// Ports of the first-unlock rules in src/lib/paywallTiming.ts, held to `src/lib/__fixtures__/first-unlock.json`.
public enum FirstUnlockRules {
    /// One reading of the lock and shield state (`UnlockObservation`).
    public struct Observation: Equatable {
        /// Some locking item is still gating apps (`!allLockingDone`).
        public let lockingPending: Bool
        /// `countCompletedLocking` for today.
        public let completedLocking: Int
        /// The task lock's shield is on.
        public let taskShield: Bool
        /// A scheduled block or focus session is shielding apps too.
        public let otherShield: Bool

        public init(lockingPending: Bool, completedLocking: Int, taskShield: Bool, otherShield: Bool) {
            self.lockingPending = lockingPending
            self.completedLocking = completedLocking
            self.taskShield = taskShield
            self.otherShield = otherShield
        }
    }

    /// `UnlockWatch`: armed while the task shield has been seen on with locking items pending.
    public enum Watch: Equatable {
        case disarmed
        case armed(completedAtArm: Int)
    }

    /// `stepUnlockWatch`: `unlocked` is true exactly when completing a locking item lifted the task shield and left nothing else shielded.
    public static func step(_ previous: Watch, _ observation: Observation) -> (next: Watch, unlocked: Bool) {
        if observation.lockingPending {
            return (observation.taskShield ? .armed(completedAtArm: observation.completedLocking) : .disarmed, false)
        }
        guard case let .armed(completedAtArm) = previous else { return (.disarmed, false) }
        if observation.taskShield { return (previous, false) }
        return (.disarmed, observation.completedLocking > completedAtArm && !observation.otherShield)
    }

    /// `shouldOfferAfterUnlock`: once per install, never after the old end-of-setup offer, never to subscribers, never while the onboarding or the routine builder is up.
    public static func shouldOffer(shown: Bool, legacyOnboardingOfferShown: Bool, isPremium: Bool, onboardingVisible: Bool) -> Bool {
        !shown && !legacyOnboardingOfferShown && !isPremium && !onboardingVisible
    }

    /// `countCompletedLocking`: locking to-dos and locking dailies due and done on `today`.
    public static func countCompletedLocking(tasks: [ToDo], dailies: [Daily], today: String) -> Int {
        let weekday = ItemsFormat.weekday(of: today)
        let doneTasks = tasks.filter { $0.date == today && $0.isLocking && $0.completed }.count
        let doneDailies = dailies.filter { daily in
            guard let weekday, daily.isLocking, daily.targetDays.contains(weekday) else { return false }
            return (daily.completedDates ?? []).contains(today)
        }.count
        return doneTasks + doneDailies
    }

    /// `UNLOCK_CELEBRATION_MS`.
    public static let celebrationSeconds: TimeInterval = 3
    /// `FIRST_UNLOCK_OFFER_DELAY_MS`: the offer waits for the celebration to finish.
    public static let offerDelaySeconds: TimeInterval = celebrationSeconds + 0.4
}

/// The first-unlock offer's driver (`useFirstUnlockOffer`, D11), the only one on iOS from P3-02b: it steps the watch on every reading, and after an unlock waits for the celebration, then offers the paywall (`first_unlock`, `proactive`) if the rules still allow it. `tl_first_unlock_paywall_shown` is written only once the paywall is on screen, so an unlock that could not show it (another cover up, the onboarding replaying) leaves it for the next one.
@MainActor
public final class FirstUnlockWatch {
    /// The shields as the Screen Time store reads them now.
    public struct Shields: Equatable {
        public let task: Bool
        public let other: Bool

        public init(task: Bool, other: Bool) {
            self.task = task
            self.other = other
        }
    }

    public private(set) var watch: FirstUnlockRules.Watch = .disarmed
    /// An unlock is waiting for the celebration to end.
    public private(set) var pending = false

    private let store: PersistedStore
    private let shields: @MainActor () -> Shields
    private let isPremium: @MainActor () -> Bool
    private let onboardingVisible: @MainActor () -> Bool
    private let offer: @MainActor (_ opened: @escaping @MainActor (Bool) -> Void) -> Void
    private let now: () -> Date
    private let after: @MainActor (TimeInterval, @escaping @MainActor () -> Void) -> Void
    private var observation: PersistedStore.Observation?

    /// `offer` opens the paywall and calls `opened` once with whether it is on screen. `after` runs work after a delay (the app: a main-actor sleep; tests run it by hand).
    public init(
        store: PersistedStore = .shared,
        shields: @escaping @MainActor () -> Shields,
        isPremium: @escaping @MainActor () -> Bool,
        onboardingVisible: @escaping @MainActor () -> Bool,
        offer: @escaping @MainActor (_ opened: @escaping @MainActor (Bool) -> Void) -> Void,
        now: @escaping () -> Date = Date.init,
        after: @escaping @MainActor (TimeInterval, @escaping @MainActor () -> Void) -> Void = FirstUnlockWatch.mainActorDelay
    ) {
        self.store = store
        self.shields = shields
        self.isPremium = isPremium
        self.onboardingVisible = onboardingVisible
        self.offer = offer
        self.now = now
        self.after = after
    }

    /// Runs `work` on the main actor after `delay` seconds.
    public static func mainActorDelay(_ delay: TimeInterval, _ work: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            work()
        }
    }

    /// Steps once now, then at every change of the to-dos or the dailies, from whichever layer.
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

    /// The lock state now, from the store and the clock.
    private func readLock() -> (lockingPending: Bool, completedLocking: Int) {
        let date = now()
        let today = TasksFormat.localDay(date)
        let tasks = store.list(ToDo.self, for: .tasks)?.items ?? []
        let dailies = store.list(Daily.self, for: .dailies)?.items ?? []
        let lock = TaskRules.lockState(tasks: tasks, dailies: dailies, today: today, weekday: TasksFormat.weekday(date), nowMinutes: TasksFormat.minutesOfDay(date))
        return (!lock.allLockingDone, FirstUnlockRules.countCompletedLocking(tasks: tasks, dailies: dailies, today: today))
    }

    /// One reading: the shields are read now (a change the Screen Time plugin just made, a foreground, the clock's tick).
    public func step() {
        let lock = readLock()
        let shields = shields()
        let result = FirstUnlockRules.step(watch, .init(lockingPending: lock.lockingPending, completedLocking: lock.completedLocking, taskShield: shields.task, otherShield: shields.other))
        watch = result.next
        guard result.unlocked, !pending else { return }
        pending = true
        after(FirstUnlockRules.offerDelaySeconds) { [weak self] in self?.check() }
    }

    /// After the celebration: still unlocked, the flags read, and the rules allow it.
    private func check() {
        pending = false
        // Un-checked during the celebration: the apps are locked again.
        guard !readLock().lockingPending else { return }
        // A flag that does not read counts as not shown: the offer's write replaces it. The legacy flag is never written, so one that does not read counts as shown, as any truthy value did on the web.
        let shown = FirstRunFlags.read(.firstUnlockPaywallShown, in: store) ?? false
        let legacy = FirstRunFlags.read(.onboardingPaywallShown, in: store) ?? true
        guard FirstUnlockRules.shouldOffer(shown: shown, legacyOnboardingOfferShown: legacy, isPremium: isPremium(), onboardingVisible: onboardingVisible()) else { return }
        offer { [store] opened in
            guard opened else { return }
            try? FirstRunFlags.set(.firstUnlockPaywallShown, in: store)
        }
    }
}
