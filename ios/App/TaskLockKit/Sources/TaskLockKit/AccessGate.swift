import Foundation
import Observation

@MainActor
@Observable
public final class AccessGate {
    public private(set) var record: AccessRecord
    public private(set) var closed: Bool

    @ObservationIgnored private let store: PersistedStore
    @ObservationIgnored private let telemetry: Telemetry
    @ObservationIgnored private let facts: @MainActor () -> AccessRules.Facts
    @ObservationIgnored private let readOrigin: @Sendable () async -> AccessRules.Origin
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private var origin: AccessRules.Origin?
    @ObservationIgnored private var setting: AccessRules.Setting?
    @ObservationIgnored private var askingOrigin = false
    @ObservationIgnored private var toldGroup: PaywallGroup?
    @ObservationIgnored private var observation: PersistedStore.Observation?
    @ObservationIgnored public var onChange: @MainActor () -> Void = {}
    @ObservationIgnored public var onGroup: @MainActor (PaywallGroup) -> Void = { _ in }

    public init(
        store: PersistedStore = .shared,
        telemetry: Telemetry = .shared,
        facts: @escaping @MainActor () -> AccessRules.Facts,
        origin: @escaping @Sendable () async -> AccessRules.Origin,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.store = store
        self.telemetry = telemetry
        self.facts = facts
        readOrigin = origin
        self.now = now
        let key = StoredKey.paywallGroup.rawKey
        let text = (try? store.text(forKey: key)) ?? nil
        let record = AccessRules.starting(stored: text, otherKeys: store.keys().filter { $0 != key })
        self.record = record
        closed = record.group == .hard && record.closed && !record.off
        if text == nil { save(record) }
        observation = store.observe { [weak self] change in
            guard change.key == key, change.text == nil else { return }
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.keepAfterReset() }
            } else {
                Task { @MainActor in self?.keepAfterReset() }
            }
        }
    }

    public var group: PaywallGroup? { record.group }

    public var isHard: Bool { record.group == .hard && !record.off }

    public var needsFreshInfo: Bool { isHard }

    public func start() {
        tellGroup()
        refresh()
        askOrigin()
    }

    public func appBecameActive() {
        refresh()
        askOrigin()
    }

    public func offeringsArrived(current: String?, all: [String?]) {
        setting = AccessRules.setting(current: current, all: all)
        refresh()
    }

    public func refresh() {
        let nowMs = now().timeIntervalSince1970 * 1000
        let facts = facts()
        var next = AccessRules.decided(record, origin: origin, setting: setting, setUp: facts.setUp, nowMs: nowMs)
        next.closed = AccessRules.isClosed(next, facts, nowMs: nowMs)
        if facts.premium { next.openUntil = nil }
        apply(next)
    }

    public func continueForNow() {
        guard closed else { return }
        var next = record
        next.openUntil = now().timeIntervalSince1970 * 1000 + AccessRules.continuesForMs
        next.closed = false
        apply(next)
    }

    public func chooseForTesting(_ group: PaywallGroup) {
        guard origin == .sandbox else { return }
        var next = record
        next.group = group
        next.sandbox = true
        next.closed = false
        next.openUntil = nil
        apply(next)
        refresh()
    }

    public func offersTesting() async -> Bool {
        if origin == nil { origin = await readOrigin() }
        return origin == .sandbox
    }

    private func askOrigin() {
        guard !askingOrigin, origin == nil || origin == .unknown, AccessRules.asksOrigin(record) else { return }
        askingOrigin = true
        Task { [weak self, readOrigin] in
            let answer = await readOrigin()
            guard let self else { return }
            self.askingOrigin = false
            self.origin = answer
            self.refresh()
        }
    }

    private func apply(_ next: AccessRecord) {
        guard next != record else { return }
        let was = closed
        record = next
        closed = next.closed
        save(next)
        tellGroup()
        if was != closed { onChange() }
    }

    private func save(_ record: AccessRecord) {
        guard let text = try? StoredJSON.encode(record) else { return }
        try? store.setText(text, forKey: StoredKey.paywallGroup.rawKey, origin: .native)
    }

    private func keepAfterReset() {
        var next = record
        next.setUpAt = nil
        next.closed = false
        let was = closed
        record = next
        closed = false
        save(next)
        if was { onChange() }
    }

    private func tellGroup() {
        guard let group = record.group, group != toldGroup else { return }
        toldGroup = group
        telemetry.setPaywallGroup(group)
        onGroup(group)
    }
}
