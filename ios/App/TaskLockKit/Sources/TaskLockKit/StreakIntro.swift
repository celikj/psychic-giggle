import Foundation
import Observation

// The streak introduction (roadmap P3-21): shown once per install, the first
// time a check-off starts a streak, or for a user who already has one, at the
// next foreground after the update. Two steps: the user holds to light a
// flame, then an end screen in one of three states. The decisions are the
// pure `StreakIntroRules`; `StreakIntroModel` reads the store, waits for a
// moment when nothing else is on screen, and writes the flag
// (`tl_streak_intro_shown`). The screen is StreakIntroScreen.swift.

// MARK: - The rules

/// The end screen's three states. The raw value is the `state` of `streak_intro_viewed`.
public enum StreakIntroState: String, CaseIterable, Sendable {
    /// No streak running (a check-off undone before the introduction got its turn).
    case noStreak = "no_streak"
    /// A one-day streak: the first day of a run.
    case firstStreakUnlocked = "first_streak_unlocked"
    /// A streak of two days or more, typically a user from before this build.
    case finished
}

/// Why the introduction is waiting to be shown.
public enum StreakIntroTrigger: Equatable, Sendable {
    /// A check-off took the best streak from 0 to 1 or more.
    case firstCheckOff
    /// The app came to the foreground with a streak already running.
    case existingStreak
}

public enum StreakIntroRules {
    /// The longest streak running today among the dailies (`ItemRules.dailyStreak`), 0 with none.
    public static func bestStreak(dailies: [Daily], today: String) -> Int {
        dailies.map { ItemRules.dailyStreak($0, today: today) }.max() ?? 0
    }

    /// The end screen's state for the streak running when it is shown.
    public static func state(streak: Int) -> StreakIntroState {
        switch streak {
        case ..<1: return .noStreak
        case 1: return .firstStreakUnlocked
        default: return .finished
        }
    }

    /// Whether the introduction should now wait for its turn, and why. Never once shown, never before the onboarding is finished.
    /// - Parameters:
    ///   - previousBest: The best streak at the last reading; nil at a foreground, where only a running streak counts.
    ///   - best: The best streak now.
    public static func trigger(previousBest: Int?, best: Int, onboarded: Bool, shown: Bool) -> StreakIntroTrigger? {
        guard onboarded, !shown, best >= 1 else { return nil }
        guard let previousBest else { return .existingStreak }
        return previousBest == 0 ? .firstCheckOff : nil
    }

    /// The streak milestones (P3-14), shortest first.
    public static var milestoneTargets: [Int] {
        MilestoneKind.allCases.filter { $0.family == .streak }.map(\.target).sorted()
    }

    /// The next streak milestone above `streak`; nil past the last one.
    public static func nextMilestone(after streak: Int) -> Int? {
        milestoneTargets.first { $0 > streak }
    }

    // MARK: The hold

    /// How long a hold takes to fill the ring.
    public static let holdSeconds: TimeInterval = 1.6
    /// How long a full ring takes to drain after an early release.
    public static let drainSeconds: TimeInterval = 0.6
    /// The ring's ticks: one selection haptic per tenth.
    public static let tickSteps = 10

    /// The tick a fill level has reached: 0 to `tickSteps`.
    public static func tick(_ progress: Double) -> Int {
        Int((min(max(progress, 0), 1) * Double(tickSteps)).rounded(.down))
    }

    /// The fill after `elapsed` seconds of holding (`filling`) or of letting go.
    public static func progress(from start: Double, elapsed: TimeInterval, filling: Bool) -> Double {
        let next = filling ? start + elapsed / holdSeconds : start - elapsed / drainSeconds
        return min(max(next, 0), 1)
    }
}

// MARK: - The flag

/// `tl_streak_intro_shown` (P3-21): the introduction was shown on this install. Native alone writes it, as JSON `true`, the moment before the cover is presented, and alone reads it. Absent, `false`, `null` or unreadable all read as not shown; absent on every install before P3-21.
public enum StreakIntroShown {
    /// The text native writes.
    public static let written = "true"

    public static func isShown(in store: PersistedStore) -> Bool {
        store.value(Bool.self, for: .streakIntroShown) == true
    }

    /// Throws when the store refused, and then nothing was written.
    public static func markShown(in store: PersistedStore) throws {
        try store.write(true, for: .streakIntroShown)
    }
}

// MARK: - The model

@MainActor
@Observable
public final class StreakIntroModel {
    /// The introduction on screen, in its end screen's state; nil when it is not shown.
    public private(set) var presented: StreakIntroState?
    /// The best streak when it was shown: the number the flame counts up to.
    public private(set) var streak = 0

    /// What is waiting to be shown.
    public private(set) var pending: StreakIntroTrigger?

    private let store: PersistedStore
    private let telemetry: Telemetry
    private let canPresent: @MainActor () -> Bool
    private let now: @Sendable () -> Date
    private let timeZone: @Sendable () -> TimeZone
    private let after: @MainActor (TimeInterval, @escaping @MainActor () -> Void) -> Void
    @ObservationIgnored private var observation: PersistedStore.Observation?
    @ObservationIgnored private var lastBest = 0
    @ObservationIgnored private var attemptScheduled = false
    @ObservationIgnored private var retries = 0

    /// After a check-off: the row's own animation settles first.
    public static let settleSeconds: TimeInterval = 1.2
    /// After a foreground: the shell is on screen first.
    public static let foregroundSeconds: TimeInterval = 0.8
    /// While something else is on screen (the unlock celebration, a paywall): asked again this often, this many times; then at the next foreground.
    public static let retrySeconds: TimeInterval = 1.5
    public static let maxRetries = 40

    private static let keysRead: Set<String> = [StoredKey.dailies.rawKey, StoredKey.onboarded.rawKey, StoredKey.streakIntroShown.rawKey]

    /// - Parameters:
    ///   - canPresent: Whether a cover may appear now: no onboarding, no other cover or sheet, no celebration, no offer on its way.
    ///   - after: Runs work after a delay (the app: a main-actor sleep; tests run it by hand).
    public init(
        store: PersistedStore = .shared,
        telemetry: Telemetry = .shared,
        canPresent: @escaping @MainActor () -> Bool = { true },
        now: @escaping @Sendable () -> Date = { Date() },
        timeZone: @escaping @Sendable () -> TimeZone = { .current },
        after: @escaping @MainActor (TimeInterval, @escaping @MainActor () -> Void) -> Void = FirstUnlockWatch.mainActorDelay
    ) {
        self.store = store
        self.telemetry = telemetry
        self.canPresent = canPresent
        self.now = now
        self.timeZone = timeZone
        self.after = after
        lastBest = currentBest()
        observation = store.observe { [weak self] change in
            guard Self.keysRead.contains(change.key) else { return }
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.storeChanged() }
            } else {
                Task { @MainActor in self?.storeChanged() }
            }
        }
    }

    private func currentBest() -> Int {
        let dailies = store.list(Daily.self, for: .dailies)?.items ?? []
        return StreakIntroRules.bestStreak(dailies: dailies, today: TasksFormat.localDay(now(), timeZone: timeZone()))
    }

    private var onboarded: Bool { FirstRunFlags.read(.onboarded, in: store) == true }

    /// The dailies changed: a check-off that starts the first streak queues the introduction.
    func storeChanged() {
        let best = currentBest()
        defer { lastBest = best }
        if StreakIntroShown.isShown(in: store), presented == nil {
            pending = nil
            return
        }
        guard pending == nil, presented == nil else { return }
        if let trigger = StreakIntroRules.trigger(previousBest: lastBest, best: best, onboarded: onboarded, shown: false) {
            pending = trigger
            schedule(Self.settleSeconds)
        }
    }

    /// The app came to the foreground: a user who already has a streak gets the introduction now, and one that waited gets another chance.
    public func foreground() {
        let best = currentBest()
        lastBest = best
        guard presented == nil else { return }
        if pending == nil {
            pending = StreakIntroRules.trigger(previousBest: nil, best: best, onboarded: onboarded, shown: StreakIntroShown.isShown(in: store))
        }
        guard pending != nil else { return }
        retries = 0
        schedule(Self.foregroundSeconds)
    }

    private func schedule(_ delay: TimeInterval) {
        guard !attemptScheduled else { return }
        attemptScheduled = true
        after(delay) { [weak self] in
            self?.attemptScheduled = false
            self?.attempt()
        }
    }

    /// Shows the introduction if it is still due and nothing else is on screen; otherwise asks again shortly.
    func attempt() {
        guard pending != nil, presented == nil else { return }
        guard onboarded, !StreakIntroShown.isShown(in: store) else {
            pending = nil
            return
        }
        guard canPresent() else {
            if retries < Self.maxRetries {
                retries += 1
                schedule(Self.retrySeconds)
            }
            return
        }
        retries = 0
        // Written before the cover appears: a write the store refused may show it once more, never hide it.
        try? StreakIntroShown.markShown(in: store)
        streak = currentBest()
        let state = StreakIntroRules.state(streak: streak)
        presented = state
        pending = nil
        telemetry.track(.streakIntroViewed, ["state": .string(state.rawValue)])
    }

    /// The end screen's Done (or the cover closed): `held` says whether the hold was completed rather than skipped.
    public func finish(held: Bool) {
        guard presented != nil else { return }
        presented = nil
        telemetry.track(.streakIntroCompleted, ["held": .bool(held)])
    }
}
