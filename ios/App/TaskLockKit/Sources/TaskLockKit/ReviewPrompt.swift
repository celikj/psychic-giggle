import Foundation

// The App Store review prompt (roadmap P1-17), natively since P3-08: the
// rules of src/lib/reviewPrompt.ts and the wiring of src/hooks/
// useReviewPrompt.ts, ported one to one. The web layer decided when to ask
// and called the Screen Time plugin's `requestReview`, which ran
// `AppStore.requestReview(in: scene)`; the plugin is gone with Capacitor, so
// the App target's `ReviewPrompter` makes the call and feeds this watch its
// live readings.
//
// Since P3-20 the moment opens the rating sheet first (`PreRatingSheet`, at
// the owner's request, as his other app does): 4 or 5 stars lead on to the
// system request, 1 to 3 to a feedback step. Apple's guideline 5.6.1 asks for
// the system prompt and calls sending only happy users to it review gating;
// the owner chose the flow knowing that (see the PR of P3-20). Without a
// sheet presenter (the tests' watches, mostly) the request is made directly,
// as before. iOS decides whether the prompt is actually shown (at most three
// times a year per app) and never says, so `review_prompt_requested` counts
// requests, not prompts.
//
// The rules (unchanged from the web layer's):
// - Trigger: `unlock_day`, the "Apps Unlocked!" moment, all of the day's
//   locking items done, once the celebration (and a first-unlock offer, if
//   one is due) has had its turn.
// - Engagement: at least `minUnlockDays` distinct days with that unlock on
//   this install (counted from the build that added the key on).
// - At most once per app version, and `minGapDays` between requests.
// - Never right after the paywall, the dismiss-reason question, onboarding
//   or an app error: none open, and none within `quietSeconds`.
// - Never while a shield is on (the task lock, a scheduled block or a focus
//   session): the user may have just come from a block screen.

/// The review prompt's pure rules, held by XCTest (`ReviewPromptTests`) to
/// the same cases the web layer's Vitest suite held (`reviewPrompt.test.ts`).
public enum ReviewPromptRules {
    /// `REVIEW_MIN_UNLOCK_DAYS`: distinct days with an unlock before a request.
    public static let minUnlockDays = 3
    /// `REVIEW_MIN_GAP_DAYS` between requests.
    public static let minGapDays = 120
    /// `REVIEW_QUIET_MS` (10 minutes): how long after a paywall, the question, onboarding or an error a request stays quiet.
    public static let quietSeconds: TimeInterval = 10 * 60
    /// `REVIEW_AFTER_UNLOCK_MS` (`FIRST_UNLOCK_OFFER_DELAY_MS + 1500`): the wait after an unlock, so the celebration and a first-unlock offer have had their turn.
    public static let afterUnlockSeconds: TimeInterval = FirstUnlockRules.offerDelaySeconds + 1.5

    static let daySeconds: TimeInterval = 24 * 60 * 60

    /// `ReviewTrigger`. Kept an enum so another positive moment can be added without changing the event.
    public enum Trigger: String, Equatable, CaseIterable {
        case unlockDay = "unlock_day"
        /// The first run's rating ask (P3-22), right after its lock was seen working.
        case firstLock = "first_lock"
    }

    /// `ReviewBlock`: why not, in the order the rules ask.
    public enum Block: String, Equatable, CaseIterable {
        case tooFewDays = "too_few_days"
        case sameVersion = "same_version"
        case tooSoon = "too_soon"
        case paywall = "paywall"
        case onboarding = "onboarding"
        case error = "error"
        case shield = "shield"
    }

    /// `ReviewMoment`: one reading of everything the rules look at. Times are epoch milliseconds, as the stored record keeps them.
    /// The fields are `var` so a caller (the tests, mostly) can build one reading
    /// up from the defaults by tweaking single fields.
    public struct Moment: Equatable {
        public var trigger: Trigger
        public var state: ReviewPromptState
        /// The app version with three parts (`AppVersion.current`: `CFBundleShortVersionString` made `1.1.0` of `1.1`), as the web layer read `package.json`: a request the web build stored as `1.1.0` is on the same version as the native `1.1`.
        public var version: String
        public var nowMs: Double
        /// A paywall or the dismiss-reason question is on screen.
        public var paywallOpen: Bool
        /// When a paywall or the dismiss-reason question last closed this session.
        public var paywallClosedAtMs: Double?
        /// The intro, the routine builder or the native onboarding is on screen.
        public var onboardingVisible: Bool
        /// When onboarding last closed this session.
        public var onboardingClosedAtMs: Double?
        /// The last app error this session.
        public var errorAtMs: Double?
        /// Any shield is on: locking items left, a scheduled block or a focus session.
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

    /// Why not, or nil when the prompt may be requested now. The checks in the web layer's order; a clock set back counts as `too_soon`.
    public static func blockedBy(_ m: Moment) -> Block? {
        func recent(_ atMs: Double?) -> Bool {
            guard let atMs else { return false }
            let since = m.nowMs - atMs
            return since >= 0 && since < quietSeconds * 1000
        }
        if m.state.unlockDays < minUnlockDays { return .tooFewDays }
        // The rating sheet (P3-20) is paced as the request is: once per version, `minGapDays` apart, whichever of the two came last.
        if m.state.lastRequestedVersion == m.version || m.state.lastSheetVersion == m.version { return .sameVersion }
        for at in [m.state.lastRequestedAt, m.state.lastSheetAt].compactMap({ $0 }) {
            let since = m.nowMs - at
            // A clock set back can't prove the gap: wait.
            if since < 0 || since < Double(minGapDays) * daySeconds * 1000 { return .tooSoon }
        }
        if m.paywallOpen || recent(m.paywallClosedAtMs) { return .paywall }
        if m.onboardingVisible || recent(m.onboardingClosedAtMs) { return .onboarding }
        if recent(m.errorAtMs) { return .error }
        if m.shieldOn { return .shield }
        return nil
    }

    /// The outcome of `requestIfAllowed`.
    public struct Outcome: Equatable {
        /// Why not, when the rules said no; iOS wasn't asked.
        public let blocked: Block?
        /// iOS was asked (native reported the request as made).
        public let requested: Bool
        /// The state to store: changed only when the request was made.
        public let state: ReviewPromptState

        public init(blocked: Block?, requested: Bool, state: ReviewPromptState) {
            self.blocked = blocked
            self.requested = requested
            self.state = state
        }
    }

    /// Applies the rules and, when they allow it, asks iOS (`ask`). The once-per-version and gap bookkeeping is recorded only when native reports the request as made: a request that couldn't be made (no foreground window scene, say, because the app went to the background meanwhile) uses up nothing.
    public static func requestIfAllowed(_ m: Moment, ask: () -> Bool) -> Outcome {
        if let blocked = blockedBy(m) {
            return Outcome(blocked: blocked, requested: false, state: m.state)
        }
        let requested = ask()
        let state = requested ? recordRequest(m.state, atMs: m.nowMs, version: m.version) : m.state
        return Outcome(blocked: nil, requested: requested, state: state)
    }

    /// Counts an unlock on local day `today`, once per day. Pure.
    public static func recordUnlockDay(_ state: ReviewPromptState, today: String) -> ReviewPromptState {
        if state.lastUnlockDay == today { return state }
        var next = state
        next.unlockDays += 1
        next.lastUnlockDay = today
        return next
    }

    /// Records the rating sheet shown (P3-20). Pure. The request's own fields are left alone: only a request iOS was handed fills them.
    public static func recordSheet(_ state: ReviewPromptState, atMs: Double, version: String) -> ReviewPromptState {
        var next = state
        next.lastSheetAt = atMs
        next.lastSheetVersion = version
        return next
    }

    /// Records a request. Pure.
    public static func recordRequest(_ state: ReviewPromptState, atMs: Double, version: String) -> ReviewPromptState {
        var next = state
        next.lastRequestedAt = atMs
        next.lastRequestedVersion = version
        return next
    }

    /// The stored text: every field written, a missing one as `null`, the way `JSON.stringify` writes the web layer's record and `ReviewPromptState`'s encoder does.
    public static func storedText(_ state: ReviewPromptState) -> String {
        let encoder = JSONEncoder()
        guard let data = try? encoder.encode(state) else { return "{}" }
        return String(data: data, encoding: .utf8) ?? "{}"
    }
}

/// The review prompt's wiring (`useReviewPrompt`), over the store and the
/// live readings the app supplies. The unlock moment counts the day and
/// schedules `consider`; the close times of the moments that rule a request
/// out for a while are stamped when the app reports a cover or onboarding
/// gone; the readings themselves are pulled fresh at each `consider`, so an
/// unlock undone meanwhile is seen (the web's `liveRef`). Nothing cancels a
/// pending wait: the web's timers were cleared only on unmount, which never
/// happened in the shipped app, so they fired late on resume, after a
/// suspension, and the rules were considered then. The app keeps to that (the
/// final audit's F4): the work fires whenever the device lets it, the rules
/// read everything again at that moment, and a request is made only through
/// a foreground-active scene.
///
/// Main actor only. Injectable clock, version, error time, ask and scheduler,
/// so the tests drive it by hand.
@MainActor
public final class ReviewPromptWatch {
    /// One reading of the app around the watch (`Live` in `useReviewPrompt`).
    public struct Live: Equatable {
        /// A paywall or the dismiss-reason question is on screen.
        public var paywallOpen: Bool
        /// The intro, the routine builder or the native onboarding is on screen.
        public var onboardingVisible: Bool
        /// Any shield is on, or locking items are left.
        public var shieldOn: Bool
        /// All of today's locking items are still done (an unlock wasn't undone).
        public var allLockingDone: Bool
        /// Today, local `YYYY-MM-DD`.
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

    /// The stored state, loaded once at init and kept current (the web's `state` ref).
    public private(set) var state: ReviewPromptState
    /// When a paywall or the question last closed this session, stamped at the change.
    public private(set) var paywallClosedAtMs: Double?
    /// When onboarding last closed this session, stamped at the change.
    public private(set) var onboardingClosedAtMs: Double?
    /// Whether a wait for a moment is scheduled and has not fired yet.
    public private(set) var waiting = false

    /// A generation counter: a wait that fires after a newer one was scheduled finds its generation stale (a second unlock before the wait fires replaces the first wait).
    private var generation = 0
    private let store: PersistedStore
    private let telemetry: Telemetry
    private let now: () -> Date
    private let version: () -> String
    private let errorAt: () -> Double?
    private let readLive: @MainActor () -> Live
    private let ask: @MainActor () -> Bool
    /// Presents the rating sheet (P3-20) and answers whether it is up; nil asks iOS directly, as before P3-20.
    private let presentSheet: (@MainActor () -> Bool)?
    /// The moment the sheet on screen was opened for, for its request's `trigger`.
    private var sheetTrigger: ReviewPromptRules.Trigger?
    private let after: @MainActor (TimeInterval, @escaping @MainActor () -> Void) -> Void

    /// `readLive` reads the app now (the web's `liveRef.current`); `ask` hands
    /// the request to iOS and answers whether it was made; `after` runs work
    /// after a delay (the app: a main-actor sleep; tests run it by hand).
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

    /// Runs `work` on the main actor after `delay` seconds.
    public static func mainActorDelay(_ delay: TimeInterval, _ work: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            work()
        }
    }

    /// A paywall or the dismiss-reason question closed: stamp it now, as the web's `sheetClosedAt` effect did.
    public func notePaywallClosed() {
        paywallClosedAtMs = nowMs()
    }

    /// Onboarding closed: stamp it now, as the web's `onboardingClosedAt` effect did.
    public func noteOnboardingClosed() {
        onboardingClosedAtMs = nowMs()
    }

    /// The day's locking items are all done and the apps unlocked (the celebration): the day is counted and a request is considered `afterUnlockSeconds` later.
    public func noteUnlock() {
        state = ReviewPromptRules.recordUnlockDay(state, today: readLive().today)
        save(state)
        schedule(.unlockDay)
    }

    /// (Re)starts the wait before a request is considered.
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

    /// Applies the rules now, with the readings as they are now. An undone unlock (`allLockingDone` false) returns early, as the web's `consider` did.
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
            // The rating sheet first (P3-20): shown, it uses up this version and starts the gap; the request is the sheet's to make (`requestFromSheet`).
            guard ReviewPromptRules.blockedBy(moment) == nil, presentSheet() else { return }
            sheetTrigger = trigger
            state = ReviewPromptRules.recordSheet(state, atMs: moment.nowMs, version: moment.version)
            save(state)
            return
        }
        let outcome = ReviewPromptRules.requestIfAllowed(moment) { [ask] in ask() }
        // Recorded and reported only when native says the request was made.
        guard outcome.requested else { return }
        state = outcome.state
        save(state)
        telemetry.track(.reviewPromptRequested, ["trigger": .string(trigger.rawValue)])
    }

    /// The rating sheet's "Rate on the App Store" (P3-20): iOS is asked now, and the request recorded and reported as a direct one is, only when native says it was made. Answers whether it was.
    @discardableResult
    public func requestFromSheet() -> Bool {
        guard ask() else { return false }
        state = ReviewPromptRules.recordRequest(state, atMs: nowMs(), version: version())
        save(state)
        telemetry.track(.reviewPromptRequested, ["trigger": .string((sheetTrigger ?? .unlockDay).rawValue)])
        return true
    }

    /// The first run's rating ask (P3-22): iOS is asked now, as from the sheet, and the request is recorded and reported with its own trigger. Not asked, and nothing used up, when this version already made a request: the once-per-version rule holds for the first run too.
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

    /// The state as the store's text.
    private func save(_ state: ReviewPromptState) {
        try? store.setText(ReviewPromptRules.storedText(state), forKey: StoredKey.reviewPrompt.rawValue, origin: .native)
    }
}
