import Foundation

/// Which id PostHog's events go out under (P1-18), ported from
/// `src/lib/analyticsIdentity.ts` so both layers apply the same rules.
///
/// The only identifier the app ever gives PostHog is RevenueCat's anonymous
/// app user ID, `$RCAnonymousID:` followed by 32 lowercase letters or digits.
/// The app never logs in to RevenueCat with an id of its own, so that is the
/// only shape RevenueCat can report; anything else is ignored rather than
/// sent, so no other identifier can reach PostHog by accident.
public enum TelemetryIdentity {
    /// True for RevenueCat's anonymous app user ID and nothing else.
    public static func isRevenueCatAnonymousId(_ id: String?) -> Bool {
        guard let id, id.hasPrefix("$RCAnonymousID:") else { return false }
        let body = id.dropFirst("$RCAnonymousID:".count)
        return body.count == 32 && body.allSatisfy { char in
            char.isASCII && (char.isLowercase || char.isNumber)
        }
    }

    public enum Action: Equatable, Sendable {
        /// Nothing to do: not a RevenueCat anonymous id, or the one already in use.
        case none
        /// The first RevenueCat id on this install: attribute the anonymous
        /// events so far to the person.
        case identify(id: String)
        /// A different RevenueCat id after one was already used (RevenueCat
        /// reset its anonymous id, or a restore moved the app to another app
        /// user ID): start a new person under it. The two are deliberately
        /// never merged, because merging two identified persons can't be
        /// undone in PostHog and a wrong one would mix two people's funnels.
        case switchPerson(id: String)
    }

    /// What a RevenueCat app user ID means for the current identity.
    public static func action(currentDistinctId: String, identified: Bool, revenueCatId: String?) -> Action {
        guard let revenueCatId, isRevenueCatAnonymousId(revenueCatId) else { return .none }
        if currentDistinctId == revenueCatId { return .none }
        return identified ? .switchPerson(id: revenueCatId) : .identify(id: revenueCatId)
    }
}

/// The person properties PostHog may receive, and their allowed values
/// (`PERSON_PROPERTY_VALUES` in `src/lib/telemetryPostHog.ts`). All coarse,
/// all labels the RevenueCat attributes carry as well.
public enum PostHogPersonProperties {
    public static let allowedValues: [String: [String]] = [
        "plan": ["free", "trial", "premium"],
        "onboarding": ["completed", "skipped"],
        "first_item": ["typed", "suggestion", "none"],
        "try_now": ["started", "declined", "locked_by_item", "unavailable"],
        "first_shield": ["tasks", "schedule", "focus"],
        "paywall_dismiss": ["too_expensive", "maybe_later", "not_needed", "other", "skipped"],
        // The onboarding's "where did you hear about us" (P3-12): `OnboardingAttribution`'s raw values.
        "acquisition_channel": ["app_store", "social", "video", "friend", "search", "article", "other"],
    ]

    /// Keeps only allowed keys and values. `install_week`: an ISO week or `pre` (never `unknown`).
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

    /// `^\d{4}-W\d{2}$`
    static func isISOWeek(_ value: String) -> Bool {
        let parts = value.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0].count == 4, parts[1].count == 3, parts[1].hasPrefix("W") else { return false }
        return parts[0].allSatisfy { $0.isASCII && $0.isNumber }
            && parts[1].dropFirst().allSatisfy { $0.isASCII && $0.isNumber }
    }
}
