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
        let clean = RevenueAttributesRules.sanitize(attributes)
        mirrorAsked(clean, once: false)
        run(clean, once: false)
    }

    /// A milestone: the first value asked for wins, so e.g. skipping the
    /// intro's slides isn't overwritten by finishing the intro afterwards.
    static func setOnce(_ attributes: [String: String]) {
        let clean = RevenueAttributesRules.sanitize(attributes)
        mirrorAsked(clean, once: true)
        run(clean, once: true)
    }

    /// Records what was asked for, then writes what changed; one step at a time, never surfaces an error. Main actor: the store is main-actor, and so is `PurchaseService`. The pure decisions are the kit's `RevenueAttributesRules`.
    private static func run(_ asked: [String: String], once: Bool) {
        let store = PersistedStore.shared
        let stored = try? store.text(forKey: StoredKey.revenueAttributes.rawValue)
        var state = RevenueAttributesState.reading(stored)
        let known = RevenueAttributesRules.known(in: state)
        var wanted = asked
        if once { wanted = RevenueAttributesRules.freshOnce(wanted, known: known) }
        let fresh = RevenueAttributesRules.update(wanted: wanted, sent: known) ?? [:]
        if !fresh.isEmpty {
            state.pending = state.pending.merging(fresh) { _, new in new }
            try? store.setText(recordText(state), forKey: StoredKey.revenueAttributes.rawValue, origin: .native)
        }
        // What RevenueCat confirmed is mirrored again, once per key (`$set_once`): a value that a build before the final audit's F11 asked for without mirroring it (those mirrored only what RevenueCat accepted) reaches PostHog when it is confirmed here.
        mirrorConfirmed(state.sent)
        guard let write = RevenueAttributesRules.update(wanted: state.pending, sent: state.sent) else {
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
                    mirrorConfirmed(state.sent)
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

    /// PostHog's person properties (P1-18) are told what was asked for as soon as it is asked, as the web build's `set` and `setOnce` told them: the label is not delayed by RevenueCat's answer, and it goes out in a build where RevenueCat is off. Milestones (`once`) keep the first value.
    private static func mirrorAsked(_ asked: [String: String], once: Bool) {
        let props = RevenueAttributesRules.personProperties(from: asked)
        guard !props.isEmpty else { return }
        Telemetry.shared.setPersonProperties(props, once: once)
    }

    private static func mirrorConfirmed(_ confirmed: [String: String]) {
        mirrorAsked(confirmed, once: true)
    }
}
