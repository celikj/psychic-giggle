import Foundation

public enum TelemetryIdentity {
    public static func isRevenueCatAnonymousId(_ id: String?) -> Bool {
        guard let id, id.hasPrefix("$RCAnonymousID:") else { return false }
        let body = id.dropFirst("$RCAnonymousID:".count)
        return body.count == 32 && body.allSatisfy { char in
            char.isASCII && (char.isLowercase || char.isNumber)
        }
    }

    public enum Action: Equatable, Sendable {
        case none
        case identify(id: String)
        case switchPerson(id: String)
    }

    public static func action(currentDistinctId: String, identified: Bool, revenueCatId: String?) -> Action {
        guard let revenueCatId, isRevenueCatAnonymousId(revenueCatId) else { return .none }
        if currentDistinctId == revenueCatId { return .none }
        return identified ? .switchPerson(id: revenueCatId) : .identify(id: revenueCatId)
    }
}

public enum PostHogPersonProperties {
    public static let allowedValues: [String: [String]] = [
        "plan": ["free", "trial", "premium"],
        "paywall_group": ["existing", "free", "hard", "unassigned"],
        "onboarding": ["completed", "skipped"],
        "first_item": ["typed", "suggestion", "none"],
        "try_now": ["started", "declined", "locked_by_item", "unavailable"],
        "first_shield": ["tasks", "schedule", "focus"],
        "paywall_dismiss": ["too_expensive", "maybe_later", "not_needed", "other", "skipped"],
        "acquisition_channel": ["app_store", "social", "video", "friend", "search", "article", "other"],
    ]

    public static func sanitize(_ props: [String: String]) -> [String: String] {
        var out: [String: String] = [:]
        for (key, value) in props {
            if key == "install_week" {
                if value == TelemetryUsage.preInstall || isISOWeek(value) { out[key] = value }
            } else if allowedValues[key]?.contains(value) == true {
                out[key] = value
            }
        }
        return out
    }

    static func isISOWeek(_ value: String) -> Bool {
        let parts = value.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0].count == 4, parts[1].count == 3, parts[1].hasPrefix("W") else { return false }
        return parts[0].allSatisfy { $0.isASCII && $0.isNumber }
            && parts[1].dropFirst().allSatisfy { $0.isASCII && $0.isNumber }
    }
}
