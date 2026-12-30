import Foundation

public enum ReviewPromptRules {
    public static let minUnlockDays = 3
    public static let minGapDays = 120
    public static let quietSeconds: TimeInterval = 10 * 60
    public static let afterUnlockSeconds: TimeInterval = FirstUnlockRules.offerDelaySeconds + 1.5

    static let daySeconds: TimeInterval = 24 * 60 * 60

    public enum Trigger: String, Equatable, CaseIterable {
        case unlockDay = "unlock_day"
        case firstLock = "first_lock"
    }

    public enum Block: String, Equatable, CaseIterable {
        case tooFewDays = "too_few_days"
        case sameVersion = "same_version"
        case tooSoon = "too_soon"
        case paywall = "paywall"
        case onboarding = "onboarding"
        case error = "error"
        case shield = "shield"
    }

    public struct Moment: Equatable {
        public var trigger: Trigger
        public var state: ReviewPromptState
        public var version: String
        public var nowMs: Double
        public var paywallOpen: Bool
        public var paywallClosedAtMs: Double?
        public var onboardingVisible: Bool
        public var onboardingClosedAtMs: Double?
        public var errorAtMs: Double?
        public var shieldOn: Bool

        public init(trigger: Trigger, state: ReviewPromptState, version: String, nowMs: Double, paywallOpen: Bool, paywallClosedAtMs: Double?, onboardingVisible: Bool, onboardingClosedAtMs: Double?, errorAtMs: Double?, shieldOn: Bool) {
            self.trigger = trigger
            self.state = state
            self.version = version
            self.nowMs = nowMs
            self.paywallOpen = paywallOpen
            self.paywallClosedAtMs = paywallClosedAtMs
            self.onboardingVisible = onboardingVisible
            self.onboardingClosedAtMs = onboardingClosedAtMs
            self.errorAtMs = errorAtMs
            self.shieldOn = shieldOn
        }
    }

    public static func blockedBy(_ m: Moment) -> Block? {
        func recent(_ atMs: Double?) -> Bool {
            guard let atMs else { return false }
            let since = m.nowMs - atMs
            return since >= 0 && since < quietSeconds * 1000
        }
        if m.state.unlockDays < minUnlockDays { return .tooFewDays }
        if m.state.lastRequestedVersion == m.version || m.state.lastSheetVersion == m.version { return .sameVersion }
        for at in [m.state.lastRequestedAt, m.state.lastSheetAt].compactMap({ $0 }) {
            let since = m.nowMs - at
            if since < 0 || since < Double(minGapDays) * daySeconds * 1000 { return .tooSoon }
        }
        if m.paywallOpen || recent(m.paywallClosedAtMs) { return .paywall }
        if m.onboardingVisible || recent(m.onboardingClosedAtMs) { return .onboarding }
        if recent(m.errorAtMs) { return .error }
        if m.shieldOn { return .shield }
        return nil
    }

    public struct Outcome: Equatable {
        public let blocked: Block?
        public let requested: Bool
        public let state: ReviewPromptState

        public init(blocked: Block?, requested: Bool, state: ReviewPromptState) {
            self.blocked = blocked
            self.requested = requested
            self.state = state
        }
    }

    public static func requestIfAllowed(_ m: Moment, ask: () -> Bool) -> Outcome {
        if let blocked = blockedBy(m) {
            return Outcome(blocked: blocked, requested: false, state: m.state)
        }
        let requested = ask()
        let state = requested ? recordRequest(m.state, atMs: m.nowMs, version: m.version) : m.state
        return Outcome(blocked: nil, requested: requested, state: state)
    }

    public static func recordUnlockDay(_ state: ReviewPromptState, today: String) -> ReviewPromptState {
        if state.lastUnlockDay == today { return state }
        var next = state
        next.unlockDays += 1
        next.lastUnlockDay = today
        return next
    }

    public static func recordSheet(_ state: ReviewPromptState, atMs: Double, version: String) -> ReviewPromptState {
        var next = state
        next.lastSheetAt = atMs
        next.lastSheetVersion = version
        return next
    }

    public static func recordRequest(_ state: ReviewPromptState, atMs: Double, version: String) -> ReviewPromptState {
        var next = state
        next.lastRequestedAt = atMs
        next.lastRequestedVersion = version
        return next
    }

    public static func storedText(_ state: ReviewPromptState) -> String {
        let encoder = JSONEncoder()
        guard let data = try? encoder.encode(state) else { return "{}" }
        return String(data: data, encoding: .utf8) ?? "{}"
    }
}

@MainActor
public final class ReviewPromptWatch {
    public struct Live: Equatable {
        public var paywallOpen: Bool
        public var onboardingVisible: Bool
        public var shieldOn: Bool
        public var allLockingDone: Bool
        public var today: String

        public init(paywallOpen: Bool, onboardingVisible: Bool, shieldOn: Bool, allLockingDone: Bool, today: String) {
            self.paywallOpen = paywallOpen
            self.onboardingVisible = onboardingVisible
            self.shieldOn = shieldOn
            self.allLockingDone = allLockingDone
            self.today = today
        }

        public static let empty = Live(paywallOpen: false, onboardingVisible: false, shieldOn: false, allLockingDone: false, today: "")
    }

    public private(set) var state: ReviewPromptState
    public private(set) var paywallClosedAtMs: Double?
    public private(set) var onboardingClosedAtMs: Double?
    public private(set) var waiting = false

    private var generation = 0
    private let store: PersistedStore
    private let telemetry: Telemetry
    private let now: () -> Date
    private let version: () -> String
    private let errorAt: () -> Double?
    private let readLive: @MainActor () -> Live
    private let ask: @MainActor () -> Bool
    private let presentSheet: (@MainActor () -> Bool)?
    private var sheetTrigger: ReviewPromptRules.Trigger?
    private let after: @MainActor (TimeInterval, @escaping @MainActor () -> Void) -> Void

    public init(
        store: PersistedStore = .shared,
        telemetry: Telemetry = .shared,
        now: @escaping () -> Date = { Date() },
        version: @escaping () -> String,
        errorAt: @escaping () -> Double?,
        readLive: @escaping @MainActor () -> Live,
        ask: @escaping @MainActor () -> Bool,
        presentSheet: (@MainActor () -> Bool)? = nil,
        after: @escaping @MainActor (TimeInterval, @escaping @MainActor () -> Void) -> Void = ReviewPromptWatch.mainActorDelay
    ) {
        self.store = store
        self.telemetry = telemetry
        self.now = now
        self.version = version
        self.errorAt = errorAt
        self.readLive = readLive
        self.ask = ask
        self.presentSheet = presentSheet
        self.after = after
        state = ReviewPromptState.reading(try? store.text(forKey: StoredKey.reviewPrompt.rawValue))
    }

    public static func mainActorDelay(_ delay: TimeInterval, _ work: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            work()
        }
    }

    public func notePaywallClosed() {
        paywallClosedAtMs = nowMs()
    }

    public func noteOnboardingClosed() {
        onboardingClosedAtMs = nowMs()
    }

    public func appDataReset() {
        generation += 1
        waiting = false
        sheetTrigger = nil
        paywallClosedAtMs = nil
        onboardingClosedAtMs = nil
        state = ReviewPromptState.reading(try? store.text(forKey: StoredKey.reviewPrompt.rawValue))
    }

    public func noteUnlock() {
        state = ReviewPromptRules.recordUnlockDay(state, today: readLive().today)
        save(state)
        schedule(.unlockDay)
    }

    public func schedule(_ trigger: ReviewPromptRules.Trigger) {
        generation += 1
        let mine = generation
        waiting = true
        after(ReviewPromptRules.afterUnlockSeconds) { [weak self] in
            guard let self, mine == self.generation else { return }
            self.waiting = false
            self.consider(trigger)
        }
    }

    public func consider(_ trigger: ReviewPromptRules.Trigger) {
        let live = readLive()
        if trigger == .unlockDay, !live.allLockingDone { return }
        let moment = ReviewPromptRules.Moment(
            trigger: trigger,
            state: state,
            version: version(),
            nowMs: nowMs(),
            paywallOpen: live.paywallOpen,
            paywallClosedAtMs: paywallClosedAtMs,
            onboardingVisible: live.onboardingVisible,
            onboardingClosedAtMs: onboardingClosedAtMs,
            errorAtMs: errorAt(),
            shieldOn: live.shieldOn
        )
        if let presentSheet {
            guard ReviewPromptRules.blockedBy(moment) == nil, presentSheet() else { return }
            sheetTrigger = trigger
            state = ReviewPromptRules.recordSheet(state, atMs: moment.nowMs, version: moment.version)
            save(state)
            return
        }
        let outcome = ReviewPromptRules.requestIfAllowed(moment) { [ask] in ask() }
        guard outcome.requested else { return }
        state = outcome.state
        save(state)
        telemetry.track(.reviewPromptRequested, ["trigger": .string(trigger.rawValue)])
    }

    @discardableResult
    public func requestFromSheet() -> Bool {
        guard ask() else { return false }
        state = ReviewPromptRules.recordRequest(state, atMs: nowMs(), version: version())
        save(state)
        telemetry.track(.reviewPromptRequested, ["trigger": .string((sheetTrigger ?? .unlockDay).rawValue)])
        return true
    }

    @discardableResult
    public func requestFromOnboarding() -> Bool {
        guard state.lastRequestedVersion != version() else { return false }
        guard ask() else { return false }
        state = ReviewPromptRules.recordRequest(state, atMs: nowMs(), version: version())
        save(state)
        telemetry.track(.reviewPromptRequested, ["trigger": .string(ReviewPromptRules.Trigger.firstLock.rawValue)])
        return true
    }

    private func nowMs() -> Double {
        now().timeIntervalSince1970 * 1000
    }

    private func save(_ state: ReviewPromptState) {
        try? store.setText(ReviewPromptRules.storedText(state), forKey: StoredKey.reviewPrompt.rawValue, origin: .native)
    }
}
