import Foundation

public final class Telemetry: @unchecked Sendable {
    public struct Config: Equatable, Sendable {
        public var aptabaseKey: String
        public var isDebug: Bool
        public var appVersion: String
        public var postHogKey: String
        public var postHogHost: String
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

        public var hasAptabaseKey: Bool {
            !aptabaseKey.isEmpty && !aptabaseKey.contains("YOUR")
        }
    }

    public static let shared = Telemetry(
        store: PersistedStore.shared,
        identityDefaults: UserDefaults.standard,
        makeTransport: { CaptureURLTransport() }
    )

    public static let maxQueued = 50

    public var device = TelemetryDevice.thisProcess

    private let store: PersistedStore
    private let identityDefaults: UserDefaults?
    private let makeTransport: () -> CaptureTransport
    private let now: @Sendable () -> Date

    private var attachedSinks: [TelemetrySink] = []
    private var sinks: [TelemetrySink] = []
    private var configured = false
    private var launched = false
    private var context = TelemetryContext.nothingKnown
    private var installDate = TelemetryUsage.unknownInstall
    private var plan = TelemetryPlan.unknown
    private var paywallGroup: PaywallGroup?
    private var inForeground = false
    private var foregroundSince: Date?
    private var queued: [(event: TelemetryEvent, props: [String: TelemetryProp?])] = []
    private var pendingPerson: [(props: [String: String], once: Bool)] = []
    private var pendingIdentity: String?
    private var firstLocking: FirstLockingMarker?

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

    public func attach(_ sink: TelemetrySink) {
        assertMainThread()
        attachedSinks.append(sink)
    }

    public var postHogPersonId: String? {
        assertMainThread()
        return sinks.lazy.compactMap { ($0 as? PostHogClient)?.identifiedId }.first
    }

    @discardableResult
    public func configure(_ config: Config) -> Bool {
        assertMainThread()
        guard !configured else { return !sinks.isEmpty }
        configured = true
        context = config.context
        sinks = attachedSinks.filter { $0.start(config) }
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
        for sink in sinks {
            for item in pendingPerson { sink.setPersonProperties(item.props, once: item.once) }
            if let pendingIdentity { sink.identify(id: pendingIdentity) }
        }
        pendingPerson = []
        pendingIdentity = nil
        if launched { sendQueued() }
        return !sinks.isEmpty
    }

    public func track(_ event: TelemetryEvent, _ props: [String: TelemetryProp?] = [:]) {
        assertMainThread()
        guard configured, launched else {
            if queued.count < Self.maxQueued { queued.append((event, props)) }
            return
        }
        send(event, props)
    }

    @discardableResult
    public func trackOnce(_ event: TelemetryEvent, _ props: [String: TelemetryProp?] = [:]) -> Bool {
        assertMainThread()
        let name = event.rawValue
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
            try? store.setText(StoredJSON.encode([JSONValue.string(name)]), forKey: StoredKey.telemetryOnce.rawKey, origin: .native)
            added = true
        }
        if added { track(event, props) }
        return added
    }

    public private(set) var lastErrorAtMs: Double?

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
            ["plan": .string(plan.rawValue), "paywall_group": .string(paywallGroup?.rawValue ?? "undecided")],
            context.props,
        ])
        for sink in sinks { sink.track(event: event.rawValue, props: clean) }
    }

    private func sendQueued() {
        let waiting = queued
        queued = []
        for item in waiting { send(item.event, item.props) }
    }

    private func cohortProps() -> [String: TelemetryProp] {
        let props = TelemetryUsage.installProps(installDate: installDate, today: TelemetryBuckets.localDay(now()))
        return ["install_week": .string(props.installWeek), "days_since_install": .string(props.daysSinceInstall)]
    }

    public func setPlan(_ next: TelemetryPlan) {
        assertMainThread()
        plan = next
        setPersonProperties(["plan": next.rawValue], once: false)
    }

    public func setPaywallGroup(_ next: PaywallGroup) {
        assertMainThread()
        paywallGroup = next
        setPersonProperties(["paywall_group": next.rawValue], once: false)
    }

    public var installWeek: String {
        TelemetryUsage.installProps(installDate: installDate, today: TelemetryBuckets.localDay(now())).installWeek
    }

    public func identify(revenueCatAppUserId: String?) {
        assertMainThread()
        guard let id = revenueCatAppUserId, TelemetryIdentity.isRevenueCatAnonymousId(id) else { return }
        guard configured else {
            pendingIdentity = id
            return
        }
        for sink in sinks { sink.identify(id: id) }
    }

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
        let activeDays = open?.activeDays ?? (store.value(UsageState.self, for: .usageStats) ?? .empty).activeDays
        var launch: [String: TelemetryProp?] = cohortProps()
        if let open { launch["session_index"] = open.props["session_index"] }
        launch["active_days_total"] = .string(TelemetryBuckets.activeDays(Double(activeDays)))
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

    public func processEnteredBackground() {
        assertMainThread()
        guard launched, inForeground else { return }
        inForeground = false
        let since = foregroundSince ?? now()
        let ms = now().timeIntervalSince(since) * 1000
        track(.appBackground, ["foreground": .string(TelemetryBuckets.foregroundTime(ms))])
    }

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

    private func settleInstallDate(today: String) -> String {
        let stored = (try? store.text(forKey: StoredKey.installDate.rawKey)) ?? nil
        let resolved = TelemetryUsage.resolveInstallDate(storedText: stored, keys: store.keys(), today: today)
        if resolved.write {
            try? store.setText(StoredJSON.encode(resolved.installDate), forKey: StoredKey.installDate.rawKey, origin: .native)
        }
        return resolved.installDate
    }

    private func countOpen(at date: Date, today: String) -> TelemetryUsage.Open? {
        let nowMs = (date.timeIntervalSince1970 * 1000).rounded(.down)
        var counted: TelemetryUsage.Open?
        do {
            try store.update(UsageState.self, for: .usageStats) { current in
                counted = TelemetryUsage.recordOpen(prev: current ?? .empty, nowMs: nowMs, today: today)
                current = counted?.next
            }
        } catch {
            let record = TelemetryUsage.recordOpen(prev: .empty, nowMs: nowMs, today: today)
            try? store.setText(StoredJSON.encode(record.next), forKey: StoredKey.usageStats.rawKey, origin: .native)
            counted = record
        }
        return counted
    }

    public func rememberFirstLocking(userSet: Bool) {
        assertMainThread()
        guard firstLocking == nil else { return }
        if let stored = store.value(FirstLockingMarker.self, for: .firstLocking) {
            firstLocking = stored
            return
        }
        firstLocking = FirstLockingMarker(userSet: userSet)
        try? store.write(firstLocking, for: .firstLocking)
    }

    public func firstShieldProps(context: String, tryNow: Bool) -> [String: TelemetryProp?] {
        assertMainThread()
        let first = firstLocking ?? store.value(FirstLockingMarker.self, for: .firstLocking)
        var props: [String: TelemetryProp?] = ["context": .string(context), "try_now": .bool(tryNow)]
        if let first { props["user_set"] = .bool(first.userSet) }
        return props
    }

    public func trackFirstShield(context: String, tryNow: Bool) -> [String: String]? {
        guard trackOnce(.firstShieldApplied, firstShieldProps(context: context, tryNow: tryNow)) else { return nil }
        return ["tl_first_shield": context]
    }
}
