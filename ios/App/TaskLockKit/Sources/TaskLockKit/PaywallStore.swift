import Foundation

public struct PaywallPackage: Equatable, Identifiable, Sendable, Encodable {
    public let identifier: String
    public let packageType: String?
    public let product: PaywallProduct

    public var id: String { identifier }

    public init(identifier: String, packageType: String?, product: PaywallProduct) {
        self.identifier = identifier
        self.packageType = packageType
        self.product = product
    }

    public var telemetryPackage: String {
        guard let packageType, !packageType.uppercased().isEmpty else { return "unknown" }
        return packageType.uppercased()
    }
}

@MainActor
public protocol PaywallStore: AnyObject {
    var configured: Bool { get }
    var answered: Bool { get }
    var isPremium: Bool { get }
    var plan: String { get }
    var packages: [PaywallPackage] { get }
    var missesCurrentPlans: Bool { get }
    var offeringsFailed: Bool { get }
    var offeringsError: String? { get }
    var offeringsLoading: Bool { get }
    var introEligibility: [String: IntroOfferEligibility] { get }
    var subscription: TrialReminder.Subscription? { get }

    func purchase(identifier: String) async -> PurchaseRules.PurchaseResult
    func restore() async -> PurchaseRules.RestoreResult
    func fetchOfferings() async
    func refreshIntroEligibility() async
}

public enum PaywallLimits {
    public static let freeLockingTasksPerDay = TaskRules.freeLockingTasksPerDay
    public static let freeLockingDailies = 1
    public static let premiumFreezes = 3
    public static let freeFreezes = 1
}

public enum PaywallConfiguration {
    public static func isUsableKey(_ apiKey: String?) -> Bool {
        guard let apiKey, !apiKey.isEmpty else { return false }
        return !apiKey.contains("YOUR")
    }
}

public enum PaywallWeekCount {
    public static let days = 7
    public static let maxCount = 1_000_000

    public static func total(days: [String: Int]?, today: String) -> Int {
        guard let days else { return 0 }
        var total = 0
        for (day, count) in days {
            guard let back = TelemetryBuckets.daysBetween(from: day, to: today), (0..<PaywallWeekCount.days).contains(back) else { continue }
            total += min(max(count, 0), maxCount)
        }
        return total
    }
}
