import Foundation

// The pure half of the RevenueCat subscriber attributes' bookkeeping
// (roadmap P1-17, natively P3-08): what the web layer's
// src/lib/revenueAttributes.ts computed before it wrote — the sanitizing,
// the write-only-what-changed diff, and `setOnce`'s first value wins. The
// App target's `RevenueAttributes` holds the stateful half (the store
// record, the SDK write, the mirror) over these. Held by XCTest
// (`ReviewPromptTests`' store, and `StoredValueLeniencyTests` for the
// record's lenient reading) to the cases the web layer's Vitest suite held
// (revenueAttributes.test.ts).

public enum RevenueAttributesRules {
    /// `sanitizeAttributes`: keeps only the listed keys with their allowed values (`RevenueAttributesState.isAllowed` decides; an unknown install week is left out). Whatever a caller sends, nothing personal or free-text can pass.
    public static func sanitize(_ attributes: [String: String]) -> [String: String] {
        attributes.filter { RevenueAttributesState.isAllowed(key: $0.key, value: $0.value) }
    }

    /// `attributeUpdate`: what still has to be written — the asked values that differ from what RevenueCat confirmed. Nil when nothing differs, so a caller writes nothing.
    public static func update(wanted: [String: String], sent: [String: String]) -> [String: String]? {
        let out = wanted.filter { sent[$0.key] != $0.value }
        return out.isEmpty ? nil : out
    }

    /// `setOnce`'s first value wins: of the asked values, only the keys the record does not know yet (nothing confirmed and nothing pending). A milestone asked once is never asked again with another value.
    public static func freshOnce(_ asked: [String: String], known: [String: String]) -> [String: String] {
        asked.filter { known[$0.key] == nil }
    }

    /// What the record knows: what RevenueCat confirmed, and what was asked for and not confirmed yet (a pending value blocks a second ask, so a value asked offline is not overwritten when the app relaunches before the write lands).
    public static func known(in state: RevenueAttributesState) -> [String: String] {
        state.sent.merging(state.pending) { _, new in new }
    }

    /// `personPropertiesFromAttributes`: the same values as PostHog's person properties (P1-18), without the `tl_` prefix (`tl_first_item` → `first_item`). A key without the prefix is not an attribute and is left out.
    public static func personProperties(from attributes: [String: String]) -> [String: String] {
        var out: [String: String] = [:]
        for (key, value) in attributes where key.hasPrefix("tl_") {
            out[String(key.dropFirst(3))] = value
        }
        return out
    }
}
