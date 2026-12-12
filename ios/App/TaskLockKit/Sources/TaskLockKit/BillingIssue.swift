import Foundation

// A renewal payment that failed (Apple's billing retry), read from the
// `premium` entitlement RevenueCat reports. The App target hands the
// entitlement's dates over (PurchaseService); the rule is here so it is
// tested without the SDK. Settings shows a banner for either state below,
// with a button to Apple's payment page.

/// Where a subscriber stands after a renewal payment failed.
public enum BillingIssueState: Equatable, Sendable {
    /// Nothing to tell the user.
    case none
    /// The payment failed but the entitlement is still active: Apple is retrying (billing grace period), so the user keeps Premium for now.
    case inGracePeriod
    /// The payment failed and the entitlement has expired, recently enough that Apple may still be retrying (billing retry). Premium comes back once the payment goes through.
    case lapsed

    /// The `state` property of `billing_issue_viewed` and `billing_issue_fix_tapped`; nil for `none`, which sends nothing.
    public var telemetryValue: String? {
        switch self {
        case .none: nil
        case .inGracePeriod: "grace"
        case .lapsed: "lapsed"
        }
    }
}

public enum BillingIssueRules {
    /// The `premium` entitlement as the rule reads it (RevenueCat's `EntitlementInfo`).
    public struct Entitlement: Equatable, Sendable {
        public var isActive: Bool
        public var billingIssueDetectedAt: Date?
        public var unsubscribeDetectedAt: Date?
        public var expirationDate: Date?

        public init(isActive: Bool, billingIssueDetectedAt: Date?, unsubscribeDetectedAt: Date?, expirationDate: Date?) {
            self.isActive = isActive
            self.billingIssueDetectedAt = billingIssueDetectedAt
            self.unsubscribeDetectedAt = unsubscribeDetectedAt
            self.expirationDate = expirationDate
        }
    }

    /// How long after the expiration a lapsed subscription still counts: Apple retries a failed renewal for up to 60 days.
    public static let retryWindow: TimeInterval = 60 * 24 * 60 * 60

    /// The state for the `premium` entitlement (`entitlements.all["premium"]`), at `now`.
    /// - A user who turned renewal off (`unsubscribeDetectedAt`) is told nothing: an update of the payment method would renew what they cancelled.
    /// - Lapsed needs an expiration within `retryWindow` of `now`; an older one, or none, is no billing issue any more.
    public static func state(_ entitlement: Entitlement?, now: Date) -> BillingIssueState {
        guard let entitlement, entitlement.billingIssueDetectedAt != nil, entitlement.unsubscribeDetectedAt == nil else { return .none }
        if entitlement.isActive { return .inGracePeriod }
        guard let expiration = entitlement.expirationDate, now.timeIntervalSince(expiration) <= retryWindow else { return .none }
        return .lapsed
    }
}
