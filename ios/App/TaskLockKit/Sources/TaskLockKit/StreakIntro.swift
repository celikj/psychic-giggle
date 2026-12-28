import Foundation
import Observation

public enum StreakIntroState: String, CaseIterable, Sendable {
    case noStreak = "no_streak"
    case firstStreakUnlocked = "first_streak_unlocked"
    case finished
}

public enum StreakIntroTrigger: Equatable, Sendable {
    case firstCheckOff
    case existingStreak
}

public struct HoldRun: Equatable {
    public let from: Double
    public let since: Date
    public let filling: Bool

    public init(from: Double, since: Date, filling: Bool) {
        self.from = from
        self.since = since
        self.filling = filling
    }

    public func progress(at date: Date) -> Double {
        StreakIntroRules.progress(from: from, elapsed: max(0, date.timeIntervalSince(since)), filling: filling)
    }

    public var seconds: TimeInterval {
        filling ? (1 - from) * StreakIntroRules.holdSeconds : from * StreakIntroRules.drainSeconds
    }

    public var ticksAfter: [TimeInterval] {
        guard filling else { return [] }
        let first = StreakIntroRules.tick(from) + 1
        return (first..<max(first, StreakIntroRules.tickSteps)).map {
            (Double($0) / Double(StreakIntroRules.tickSteps) - from) * StreakIntroRules.holdSeconds
        }
    }
}

public enum StreakIntroRules {
    public static func bestStreak(dailies: [Daily], today: String) -> Int {
        dailies.map { ItemRules.dailyStreak($0, today: today) }.max() ?? 0
    }

    public static func state(streak: Int) -> StreakIntroState {
        switch streak {
        case ..<1: return .noStreak
        case 1: return .firstStreakUnlocked
        default: return .finished
        }
    }

    public static func trigger(previousBest: Int?, best: Int, onboarded: Bool, shown: Bool) -> StreakIntroTrigger? {
        guard onboarded, !shown, best >= 1 else { return nil }
        guard let previousBest else { return .existingStreak }
        return previousBest == 0 ? .firstCheckOff : nil
    }

    public static var milestoneTargets: [Int] {
        MilestoneKind.allCases.filter { $0.family == .streak }.map(\.target).sorted()
    }

    public static func nextMilestone(after streak: Int) -> Int? {
        milestoneTargets.first { $0 > streak }
    }

    public static let holdSeconds: TimeInterval = 1.6
    public static let drainSeconds: TimeInterval = 0.6
    public static let tickSteps = 10

    public static func tick(_ progress: Double) -> Int {
        Int((min(max(progress, 0), 1) * Double(tickSteps)).rounded(.down))
    }

    public static func progress(from start: Double, elapsed: TimeInterval, filling: Bool) -> Double {
        let next = filling ? start + elapsed / holdSeconds : start - elapsed / drainSeconds
        return min(max(next, 0), 1)
    }
}

public enum StreakIntroShown {
    public static let written = "true"

    public static func isShown(in store: PersistedStore) -> Bool {
        store.value(Bool.self, for: .streakIntroShown) == true
    }

    public static func markShown(in store: PersistedStore) throws {
        try store.write(true, for: .streakIntroShown)
    }
}

@MainActor
@Observable
public final class StreakIntroModel {
    public private(set) var presented: StreakIntroState?
    public private(set) var streak = 0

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

    public static let settleSeconds: TimeInterval = 1.2
    public static let foregroundSeconds: TimeInterval = 0.8
    public static let retrySeconds: TimeInterval = 1.5
    public static let maxRetries = 40

    private static let keysRead: Set<String> = [StoredKey.dailies.rawKey, StoredKey.onboarded.rawKey, StoredKey.streakIntroShown.rawKey]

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
        try? StreakIntroShown.markShown(in: store)
        streak = currentBest()
        let state = StreakIntroRules.state(streak: streak)
        presented = state
        pending = nil
        telemetry.track(.streakIntroViewed, ["state": .string(state.rawValue)])
    }

    public func finish(held: Bool) {
        guard presented != nil else { return }
        presented = nil
        telemetry.track(.streakIntroCompleted, ["held": .bool(held)])
    }
}
