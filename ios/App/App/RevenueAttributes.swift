import Foundation
import TaskLockKit

// RevenueCat subscriber attributes for a few funnel milestones (P1-17), so a
// customer's revenue in RevenueCat can be joined to how their first days
// went, on RevenueCat's own anonymous app user ID. Ported to native in P3-08:
// the web layer's `revenueAttributes.ts` was the only writer of the record
// (`tl_rc_attributes`) and of the RevenueCat calls, and it went with the web
// layer. The same values (without `tl_`) also become PostHog person
// properties (P1-18) through `Telemetry`, on the same id.
//
// Every value is a fixed enum or the coarse install week: no personal data,
// no typed text, no app names, no dates. Writes never block the UI and never
// throw: they wait until RevenueCat is configured (`connect`), and a failed
// write is simply tried again with the next update or launch. Each value is
// written once, and again only when it changes: `tl_rc_attributes`
// (`RevenueAttributesState` in `TaskLockKit`, JSON
// `{ "v": 1, "sent": { "<key>": "<value>" }, "pending": { … } }`) remembers
// what RevenueCat has confirmed and what was asked for but not confirmed yet,
// so a value set offline survives the app being closed. A missing or
// unreadable record means "nothing confirmed yet" and the values are written
// again, which is harmless (RevenueCat keeps the latest).
//
// The record's format and its lenient reading are held by XCTest in the kit
// (`RevenueAttributesState`: StoredValueLeniencyTests.swift and
// LegacyPreferencesTests.swift). This enum's own rules — `setOnce`'s first
// value wins, a value equal to what RevenueCat confirmed is not written
// again, a failed write stays pending — mirror the web layer's, ported as-is.

/// The app's one writer of the RevenueCat attributes and of the record.
@MainActor
enum RevenueAttributes {
    /// What was asked for but not confirmed yet, so it is tried again.
    private static var connectAsked = false

    /// RevenueCat is configured (the app calls it at launch, after the
    /// configure): start writing, and write what was asked for so far. Also
    /// keeps `tl_install_week` current — the coarse ISO week of the install,
    /// or `pre` for an install that predates the key (P1-17).
    static func connect() {
        guard !connectAsked else { return }
        connectAsked = true
        var wanted: [String: String] = [:]
        let week = Telemetry.shared.installWeek
        if week == "pre" || week.range(of: #"^\d{4}-W\d{2}$"#, options: .regularExpression) != nil {
            wanted[RevenueAttributesState.installWeekKey] = week
        }
        run(wanted, once: false)
    }

    /// Ask for these values; written once RevenueCat is configured. Never throws, never waits.
    static func set(_ attributes: [String: String]) {
        run(sanitize(attributes), once: false)
    }

    /// A milestone: the first value asked for wins, so e.g. skipping the
    /// intro's slides isn't overwritten by finishing the intro afterwards.
    static func setOnce(_ attributes: [String: String]) {
        run(sanitize(attributes), once: true)
    }

    /// Keeps only known keys with allowed values (`unknown` install weeks are left out), as `RevenueAttributesState.isAllowed` decides.
    private static func sanitize(_ input: [String: String]) -> [String: String] {
        input.filter { RevenueAttributesState.isAllowed(key: $0.key, value: $0.value) }
    }

    /// What still has to be written: values that differ from what RevenueCat confirmed. Empty when nothing differs.
    private static func update(wanted: [String: String], sent: [String: String]) -> [String: String] {
        wanted.filter { sent[$0.key] != $0.value }
    }

    /// Records what was asked for, then writes what changed; one step at a time, never surfaces an error. Main actor: the store is main-actor, and so is `PurchaseService`.
    private static func run(_ asked: [String: String], once: Bool) {
        let store = PersistedStore.shared
        let stored = try? store.text(forKey: StoredKey.revenueAttributes.rawValue)
        var state = RevenueAttributesState.reading(stored)
        let known = state.sent.merging(state.pending) { _, new in new }
        var wanted = asked
        if once { wanted = wanted.filter { known[$0.key] == nil } }
        let fresh = update(wanted: wanted, sent: known)
        if !fresh.isEmpty {
            state.pending = state.pending.merging(fresh) { _, new in new }
            try? store.setText(recordText(state), forKey: StoredKey.revenueAttributes.rawValue, origin: .native)
        }
        // Only confirmed values are mirrored (P1-18), as the web layer mirrored what it wrote.
        mirror(state.sent)
        let write = update(wanted: state.pending, sent: state.sent)
        guard !write.isEmpty else {
            if !state.pending.isEmpty {
                state.pending = [:]
                try? store.setText(recordText(state), forKey: StoredKey.revenueAttributes.rawValue, origin: .native)
            }
            return
        }
        guard PurchaseService.shared.configured else { return }
        Task { [write] in
            do {
                try await PurchaseService.shared.setAttributes(write)
                await MainActor.run {
                    let stored = try? store.text(forKey: StoredKey.revenueAttributes.rawValue)
                    var state = RevenueAttributesState.reading(stored)
                    state.sent = state.sent.merging(write) { _, new in new }
                    state.pending = state.pending.filter { write[$0.key] == nil }
                    try? store.setText(recordText(state), forKey: StoredKey.revenueAttributes.rawValue, origin: .native)
                    mirror(state.sent)
                }
            } catch {
                // Not confirmed: tried again with the next update or launch.
            }
        }
    }

    /// The record as the store's text, sorted keys for stable bytes.
    private static func recordText(_ state: RevenueAttributesState) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(state) else { return "{}" }
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    /// The same values as PostHog person properties (P1-18), without the `tl_` prefix: `tl_first_item` → `first_item`.
    static func personProperties(from attributes: [String: String]) -> [String: String] {
        var out: [String: String] = [:]
        for (key, value) in attributes where key.hasPrefix("tl_") {
            out[String(key.dropFirst(3))] = value
        }
        return out
    }

    private static func mirror(_ attributes: [String: String]) {
        let props = personProperties(from: attributes)
        guard !props.isEmpty else { return }
        Telemetry.shared.setPersonProperties(props, once: true)
    }
}
