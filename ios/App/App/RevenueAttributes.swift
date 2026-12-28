import Foundation
import TaskLockKit

@MainActor
enum RevenueAttributes {
    private static var connectAsked = false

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

    static func set(_ attributes: [String: String]) {
        let clean = RevenueAttributesRules.sanitize(attributes)
        mirrorAsked(clean, once: false)
        run(clean, once: false)
    }

    static func setOnce(_ attributes: [String: String]) {
        let clean = RevenueAttributesRules.sanitize(attributes)
        mirrorAsked(clean, once: true)
        run(clean, once: true)
    }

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
            }
        }
    }

    private static func recordText(_ state: RevenueAttributesState) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(state) else { return "{}" }
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    private static func mirrorAsked(_ asked: [String: String], once: Bool) {
        let props = RevenueAttributesRules.personProperties(from: asked)
        guard !props.isEmpty else { return }
        Telemetry.shared.setPersonProperties(props, once: once)
    }

    private static func mirrorConfirmed(_ confirmed: [String: String]) {
        mirrorAsked(confirmed, once: true)
    }
}
