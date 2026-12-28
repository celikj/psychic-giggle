import Foundation

public enum RevenueAttributesRules {
    public static func sanitize(_ attributes: [String: String]) -> [String: String] {
        attributes.filter { RevenueAttributesState.isAllowed(key: $0.key, value: $0.value) }
    }

    public static func update(wanted: [String: String], sent: [String: String]) -> [String: String]? {
        let out = wanted.filter { sent[$0.key] != $0.value }
        return out.isEmpty ? nil : out
    }

    public static func freshOnce(_ asked: [String: String], known: [String: String]) -> [String: String] {
        asked.filter { known[$0.key] == nil }
    }

    public static func known(in state: RevenueAttributesState) -> [String: String] {
        state.sent.merging(state.pending) { _, new in new }
    }

    public static func personProperties(from attributes: [String: String]) -> [String: String] {
        var out: [String: String] = [:]
        for (key, value) in attributes where key.hasPrefix("tl_") {
            out[String(key.dropFirst(3))] = value
        }
        return out
    }
}
