import Foundation

public enum BillingIssueState: Equatable, Sendable {
    case none
    case inGracePeriod
    case lapsed

    public var telemetryValue: String? {
        switch self {
        case .none: nil
        case .inGracePeriod: "grace"
        case .lapsed: "lapsed"
        }
    }
}

public enum BillingIssueRules {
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

    public static let retryWindow: TimeInterval = 60 * 24 * 60 * 60

    public static func state(_ entitlement: Entitlement?, now: Date) -> BillingIssueState {
        guard let entitlement, entitlement.billingIssueDetectedAt != nil, entitlement.unsubscribeDetectedAt == nil else { return .none }
        if entitlement.isActive { return .inGracePeriod }
        guard let expiration = entitlement.expirationDate, now.timeIntervalSince(expiration) <= retryWindow else { return .none }
        return .lapsed
    }
}
