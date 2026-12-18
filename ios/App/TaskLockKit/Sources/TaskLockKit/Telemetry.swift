import Foundation

/// The app's single analytics entry point on the native side (roadmap P2-08):
/// what `telemetry` in `src/lib/telemetry.ts` is on the web side. Screens and
/// services call `track` and nothing else; no analytics SDK is imported anywhere,
/// both providers being small clients in this package.
///
/// One event, one path. This class owns what used to be the web layer's: the
/// launch events, the once-set (`tl_telemetry_once`), the install date and
/// the usage counters (`tl_install_date`, `tl_usage_stats`) and the first
/// locking item's marker (`tl_first_locking`).
///
/// The privacy rules of `src/lib/telemetry.ts` hold for every event: no
/// personal data, no text the user typed, no app names, no identifiers, and
/// counts, durations and dates only as coarse buckets. Every event carries
/// the cohort (`install_week`, `days_since_install`), `plan` and the build
/// context (`build`, `ios_major`, `distribution`), merged last so an event
/// can't overwrite them.
///
/// Main thread only, like the app's lifecycle: the events of a launch go out
/// in the order they happened. Nothing here waits on the network.
public final class Telemetry: @unchecked Sendable {
    /// What the caller knows and this class doesn't. The app target passes
    /// all of it in when it configures telemetry at launch
    /// (`AppDelegate.telemetryConfig()`): the keys are `Info.plist` entries,
    /// and the context is read from the bundle.
    public struct Config: Equatable, Sendable {
        /// The Aptabase app key. Empty, or still a placeholder, leaves Aptabase off.
        public var aptabaseKey: String
        /// Whether these are debug events. Aptabase hides them from the dashboard's default view, so it must say what the build is and never guess: Capacitor serves the app from `capacitor://localhost`, which once made every production event look like a debug one.
        public var isDebug: Bool
        /// The app version as the web bundle's `package.json` spells it (`1.1.0`), so Aptabase's `appVersion` means the same as before.
        public var appVersion: String
        /// PostHog's public client key. Empty leaves PostHog off.
        public var postHogKey: String
        public var postHogHost: String
        /// `build`, `ios_major` and `distribution`.
        public var context: TelemetryContext

        public init(
            aptabaseKey: String,
            isDebug: Bool,
            appVersion: String,
            postHogKey: String,
            postHogHost: String = PostHogClient.defaultHost,
            context: TelemetryContext
        ) {
            self.aptabaseKey = aptabaseKey
            self.isDebug = isDebug
            self.appVersion = appVersion
            self.postHogKey = postHogKey
            self.postHogHost = postHogHost
            self.context = context
        }

        /// Whether the key is one a build can send with. The same test as the web provider's.
        public var hasAptabaseKey: Bool {
            !aptabaseKey.isEmpty && !aptabaseKey.contains("YOUR")
        }
    }

    /// The app's telemetry.
    public static let shared = Telemetry(
        store: PersistedStore.shared,
        identityDefaults: UserDefaults.standard,
        makeTransport: { CaptureURLTransport() }
    )

    /// Events tracked before the launch is configured wait here. Past this, a new one is dropped.
    public static let maxQueued = 50

    /// The device the app runs on. The app target sets it at launch from UIKit, the only one that tells a tablet from a phone.
    public var device = TelemetryDevice.thisProcess

    private let store: PersistedStore
    private let identityDefaults: UserDefaults?
    private let makeTransport: () -> CaptureTransport
    private let now: @Sendable () -> Date

    /// Sinks added before `configure`. The app target adds none today; the tests stand in for a provider with one.
    private var attachedSinks: [TelemetrySink] = []
    /// The sinks events go to; empty until `configure`, and empty for good in a build with no key.
    private var sinks: [TelemetrySink] = []
    private var configured = false
    private var launched = false
    private var context = TelemetryContext.nothingKnown
    /// The install date the launch settled on (`YYYY-MM-DD`, `pre` or `unknown`).
    private var installDate = TelemetryUsage.unknownInstall
    private var plan = TelemetryPlan.unknown
    private var inForeground = false
    private var foregroundSince: Date?
    private var queued: [(event: TelemetryEvent, props: [String: TelemetryProp?])] = []
    private var pendingPerson: [(props: [String: String], once: Bool)] = []
    private var pendingIdentity: String?
    /// The first locking item's marker, noted in this process before or after it was stored.
    private var firstLocking: FirstLockingMarker?

    /// - Parameters:
    ///   - identityDefaults: Where PostHog's identity outlives the process. The app passes `.standard`.
    public init(
        store: PersistedStore,
        identityDefaults: UserDefaults? = nil,
        makeTransport: @escaping () -> CaptureTransport,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.store = store
        self.identityDefaults = identityDefaults
        self.makeTransport = makeTransport
        self.now = now
    }

    private func assertMainThread() {
        assert(Thread.isMainThread, "Telemetry is used from the main thread only.")
    }

    // MARK: Starting

    /// Adds a sink before `configure`. The app target adds none today (both providers are
    /// clients in this package); the tests use it to stand in for one.
    public func attach(_ sink: TelemetrySink) {
        assertMainThread()
        attachedSinks.append(sink)
    }

    /// Hands over the keys and the context, starts the sinks with them and
    /// sends what was tracked before. Once per process: the web view can load
    /// again (P1-13), and that is not a new session. Returns false when no
    /// sink is running, which is the off switch: a build without the Aptabase
    /// key sends nothing to either provider, as on the web side.
    @discardableResult
    public func configure(_ config: Config) -> Bool {
        assertMainThread()
        guard !configured else { return !sinks.isEmpty }
        configured = true
        context = config.context
        sinks = attachedSinks.filter { $0.start(config) }
        // As on the web side (`postHogGate`): both providers run in exactly the builds that
        // have the Aptabase key, so that key is the one off switch for both. PostHog, as there,
        // never runs in a debug build: Aptabase can flag those events, PostHog would file them
        // under the person like any other.
        if config.hasAptabaseKey {
            if let aptabase = AptabaseClient(
                config: AptabaseClient.Config(
                    appKey: config.aptabaseKey, isDebug: config.isDebug, appVersion: config.appVersion,
                    locale: AptabaseClient.preferredLocale(), device: device
                ),
                transport: makeTransport()
            ) {
                sinks.append(aptabase)
            }
            if !config.postHogKey.isEmpty, !config.isDebug {
                sinks.append(PostHogClient(
                    config: PostHogClient.Config(
                        apiKey: config.postHogKey, host: config.postHogHost, osVersion: config.context.iosMajor, device: device,
                        country: PostHogClient.deviceCountry()),
                    defaults: identityDefaults,
                    transport: makeTransport(),
                    now: now
                ))
            }
        }
        // The identity and person properties set before this moment.
        for sink in sinks {
            for item in pendingPerson { sink.setPersonProperties(item.props, once: item.once) }
            if let pendingIdentity { sink.identify(id: pendingIdentity) }
        }
        pendingPerson = []
        pendingIdentity = nil
        // Only once the launch is on record: its own events go first (`processLaunched`).
        if launched { sendQueued() }
        return !sinks.isEmpty
    }

    // MARK: Events

    /// Tracks an event. The properties are the event's own (`docs/telemetry.md`); the cohort, the plan and the context are added here.
    public func track(_ event: TelemetryEvent, _ props: [String: TelemetryProp?] = [:]) {
        assertMainThread()
        // Nothing is sent before the keys are known and the launch is on record:
        // `appLaunched` is the first event of a process.
        guard configured, launched else {
            if queued.count < Self.maxQueued { queued.append((event, props)) }
            return
        }
        send(event, props)
    }

    /// Tracks an event at most once per install, for funnel milestones such
    /// as the first locking item, so a user who repeats a step counts once.
    /// True when the event was sent now, false when it had been already.
    @discardableResult
    public func trackOnce(_ event: TelemetryEvent, _ props: [String: TelemetryProp?] = [:]) -> Bool {
        assertMainThread()
        let name = event.rawValue
        // Read first: an event that is in the set already is left untouched, so the
        // web layer gets no change event for it. The write below stays one locked step.
        if let stored = store.value([JSONValue].self, for: .telemetryOnce), stored.contains(.string(name)) {
            return false
        }
        var added = false
        do {
            try store.update([JSONValue].self, for: .telemetryOnce) { current in
                var elements = current ?? []
                guard !elements.contains(.string(name)) else { return }
                elements.append(.string(name))
                current = elements
                added = true
            }
        } catch {
            // Not stored as a list at all. The set starts over, as it did when the web layer found it unreadable.
            try? store.setText(StoredJSON.encode([JSONValue.string(name)]), forKey: StoredKey.telemetryOnce.rawKey, origin: .native)
            added = true
        }
        if added { track(event, props) }
        return added
    }

    /// Epoch milliseconds of the last app error reported this session, or nil
    /// (P1-17: no review prompt right after an error). Session-scoped: a
    /// launch starts over, as the web layer's `lastErrorAt` did.
    public private(set) var lastErrorAtMs: Double?

    /// A privacy-safe error signal: the error's kind and its name only, once
    /// per kind and name per session (`trackError` in src/lib/telemetry.ts),
    /// and the review prompt's error reading. The kinds the web layer used
    /// were its JS surfaces (`boundary`, `unhandled_rejection`,
    /// `window_error`); a native caller names its own surface. No PII, no
    /// typed content: the name is an error type's name, never its message.
    public func trackError(kind: String, name: String) {
        lastErrorAtMs = now().timeIntervalSince1970 * 1000
        let key = "\(kind):\(name)"
        guard !reportedErrors.contains(key) else { return }
        reportedErrors.insert(key)
        track(.appError, ["kind": .string(kind), "name": .string(name)])
    }

    private var reportedErrors = Set<String>()

    private func send(_ event: TelemetryEvent, _ props: [String: TelemetryProp?]) {
        let clean = mergedTelemetryProps([
            props,
            cohortProps(),
            ["plan": .string(plan.rawValue)],
            context.props,
        ])
        for sink in sinks { sink.track(event: event.rawValue, props: clean) }
    }

    private func sendQueued() {
        let waiting = queued
        queued = []
        for item in waiting { send(item.event, item.props) }
    }

    // MARK: Properties of every event

    /// `install_week` and `days_since_install` for an event sent now, so a
    /// session that crosses midnight moves to the next day's bucket.
    private func cohortProps() -> [String: TelemetryProp] {
        let props = TelemetryUsage.installProps(installDate: installDate, today: TelemetryBuckets.localDay(now()))
        return ["install_week": .string(props.installWeek), "days_since_install": .string(props.daysSinceInstall)]
    }

    /// The subscription state that goes out as `plan` on every later event (P1-17).
    public func setPlan(_ next: TelemetryPlan) {
        assertMainThread()
        plan = next
        // PostHog's `plan` person property too; `unknown` is left out.
        setPersonProperties(["plan": next.rawValue], once: false)
    }

    /// The install week (`2026-W49`, `pre` or `unknown`), for RevenueCat's
    /// `tl_install_week`, so both layers use the same label. `unknown` until
    /// the launch has read the install date.
    public var installWeek: String {
        TelemetryUsage.installProps(installDate: installDate, today: TelemetryBuckets.localDay(now())).installWeek
    }

    // MARK: PostHog's person

    /// RevenueCat's anonymous app user ID, once RevenueCat is configured and
    /// whenever it may have changed (P1-18). Only PostHog uses it. Anything
    /// that is not a RevenueCat anonymous id is ignored.
    public func identify(revenueCatAppUserId: String?) {
        assertMainThread()
        guard let id = revenueCatAppUserId, TelemetryIdentity.isRevenueCatAnonymousId(id) else { return }
        guard configured else {
            pendingIdentity = id
            return
        }
        for sink in sinks { sink.identify(id: id) }
    }

    /// Coarse person properties for PostHog (P1-18): the labels in
    /// `PostHogPersonProperties.allowedValues` and the install week, nothing
    /// else. `once`: the first value wins (milestones).
    public func setPersonProperties(_ props: [String: String], once: Bool) {
        assertMainThread()
        let clean = PostHogPersonProperties.sanitize(props)
        guard !clean.isEmpty else { return }
        guard configured else {
            pendingPerson.append((clean, once))
            return
        }
        for sink in sinks { sink.setPersonProperties(clean, once: once) }
    }

    // MARK: Lifecycle

    /// The process started. Counts the launch and, when the app came up in
    /// front, the first open; sends `appLaunched` and the cold-start
    /// `app_open` once the sinks are configured. Runs even in a build that
    /// sends nothing, so the install date is on record from this build's first
    /// run. A launch into the background is no open: the next foregrounding is,
    /// reported as a resume.
    public func processLaunched(inForeground visible: Bool) {
        assertMainThread()
        guard !launched else { return }
        launched = true
        let at = now()
        let today = TelemetryBuckets.localDay(at)
        inForeground = visible
        foregroundSince = at
        installDate = settleInstallDate(today: today)
        let week = TelemetryUsage.installProps(installDate: installDate, today: today).installWeek
        setPersonProperties(["install_week": week], once: false)
        let open = visible ? countOpen(at: at, today: today) : nil
        // A launch into the background counts no open: the report is of the days on record so far.
        let activeDays = open?.activeDays ?? (store.value(UsageState.self, for: .usageStats) ?? .empty).activeDays
        var launch: [String: TelemetryProp?] = cohortProps()
        if let open { launch["session_index"] = open.props["session_index"] }
        launch["active_days_total"] = .string(TelemetryBuckets.activeDays(Double(activeDays)))
        // Whatever was tracked before the launch was recorded goes after its events.
        let earlier = queued
        queued = []
        track(.appLaunched, launch)
        if let open {
            var props: [String: TelemetryProp?] = open.props
            props["trigger"] = "cold_start"
            track(.appOpen, props)
        }
        queued.append(contentsOf: earlier)
        if configured { sendQueued() }
    }

    /// The app left the foreground: `app_background` with how long it was in front.
    public func processEnteredBackground() {
        assertMainThread()
        guard launched, inForeground else { return }
        inForeground = false
        let since = foregroundSince ?? now()
        let ms = now().timeIntervalSince(since) * 1000
        track(.appBackground, ["foreground": .string(TelemetryBuckets.foregroundTime(ms))])
    }

    /// The app came back: `app_open` with `trigger: resume`.
    public func processEnteredForeground() {
        assertMainThread()
        guard launched, !inForeground else { return }
        inForeground = true
        let at = now()
        foregroundSince = at
        guard let open = countOpen(at: at, today: TelemetryBuckets.localDay(at)) else { return }
        var props: [String: TelemetryProp?] = open.props
        props["trigger"] = "resume"
        track(.appOpen, props)
    }

    /// Decides the install date and stores it when it was decided now.
    private func settleInstallDate(today: String) -> String {
        let stored = (try? store.text(forKey: StoredKey.installDate.rawKey)) ?? nil
        let resolved = TelemetryUsage.resolveInstallDate(storedText: stored, keys: store.keys(), today: today)
        if resolved.write {
            try? store.setText(StoredJSON.encode(resolved.installDate), forKey: StoredKey.installDate.rawKey, origin: .native)
        }
        return resolved.installDate
    }

    /// Counts one open and stores the counters, read and written together so
    /// no other write lands in between. Returns nil when nothing was counted.
    private func countOpen(at date: Date, today: String) -> TelemetryUsage.Open? {
        let nowMs = (date.timeIntervalSince1970 * 1000).rounded(.down)
        var counted: TelemetryUsage.Open?
        do {
            try store.update(UsageState.self, for: .usageStats) { current in
                counted = TelemetryUsage.recordOpen(prev: current ?? .empty, nowMs: nowMs, today: today)
                current = counted?.next
            }
        } catch {
            // Not stored as a record of the version this build reads: the counters start over, as they did on the web side.
            let record = TelemetryUsage.recordOpen(prev: .empty, nowMs: nowMs, today: today)
            try? store.setText(StoredJSON.encode(record.next), forKey: StoredKey.usageStats.rawKey, origin: .native)
            counted = record
        }
        return counted
    }

    // MARK: The first locking item (P1-14)

    /// Records that the install's first locking item was the user's own (`userSet`) or not, once: later items never overwrite it. Call it when `trackOnce(.firstBlockCreated)` returned true, in the same place.
    public func rememberFirstLocking(userSet: Bool) {
        assertMainThread()
        guard firstLocking == nil else { return }
        // What the web layer stored wins, as it does there.
        if let stored = store.value(FirstLockingMarker.self, for: .firstLocking) {
            firstLocking = stored
            return
        }
        firstLocking = FirstLockingMarker(userSet: userSet)
        try? store.write(firstLocking, for: .firstLocking)
    }

    /// The properties of `first_shield_applied`: which shield, whether it was
    /// the try-it-now lock, and `user_set` (absent when the install's first
    /// locking item predates the marker, so it isn't counted either way).
    public func firstShieldProps(context: String, tryNow: Bool) -> [String: TelemetryProp?] {
        assertMainThread()
        let first = firstLocking ?? store.value(FirstLockingMarker.self, for: .firstLocking)
        var props: [String: TelemetryProp?] = ["context": .string(context), "try_now": .bool(tryNow)]
        if let first { props["user_set"] = .bool(first.userSet) }
        return props
    }

    /// `first_shield_applied` once per install, and the RevenueCat milestone it stands for (`tl_first_shield`), or nil when there is none to record. The milestone is named only when the event went out now, as the web build recorded it only on `sent`: an install whose first shield came on an older build has the event in the once-set already, and gets no milestone at all rather than a wrong, permanent one (the final audit's F10). The caller records what is returned with `setOnce`.
    public func trackFirstShield(context: String, tryNow: Bool) -> [String: String]? {
        guard trackOnce(.firstShieldApplied, firstShieldProps(context: context, tryNow: tryNow)) else { return nil }
        return ["tl_first_shield": context]
    }
}
