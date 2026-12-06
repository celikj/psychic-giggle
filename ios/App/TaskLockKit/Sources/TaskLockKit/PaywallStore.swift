import Foundation

// What the native paywall reads (roadmap P2-05b): the store behind a protocol,
// the limits its header states, and the week's count from the App Group.
// `PurchaseService` in the App target is the one implementation of
// `PaywallStore`; `PaywallModelTests` stands one in, so the screen's states are
// tested without StoreKit or RevenueCat.

/// A plan the paywall shows: RevenueCat's package with the product fields the copy reads.
/// Encoded, it is the package's shape as the web layer reads it (RevenueCat's `PurchasesPackage`), which is what `getState()` hands over the bridge.
public struct PaywallPackage: Equatable, Identifiable, Sendable, Encodable {
    /// The package identifier, e.g. the annual plan's. What `purchase(identifier:)` takes.
    public let identifier: String
    /// RevenueCat's `packageType` in upper case: ANNUAL, MONTHLY, and anything else the offering has.
    public let packageType: String?
    public let product: PaywallProduct

    public var id: String { identifier }

    public init(identifier: String, packageType: String?, product: PaywallProduct) {
        self.identifier = identifier
        self.packageType = packageType
        self.product = product
    }

    /// `package` on every telemetry event (P1-17): the type in upper case, `unknown` when missing.
    public var telemetryPackage: String {
        guard let packageType, !packageType.uppercased().isEmpty else { return "unknown" }
        return packageType.uppercased()
    }
}

/// The store as the native paywall reads it. All of it is main thread only, like the screen.
@MainActor
public protocol PaywallStore: AnyObject {
    /// Whether a usable RevenueCat key was configured. False leaves purchases off and the app on the free tier, as on the web today.
    var configured: Bool { get }
    /// Whether RevenueCat has answered since the configure.
    var answered: Bool { get }
    var isPremium: Bool { get }
    /// `free`, `trial` or `premium` (`PurchaseRules.plan`).
    var plan: String { get }
    /// The offering's packages, in the store's order.
    var packages: [PaywallPackage] { get }
    /// A plan of `PaywallActions.offeringsAttempts` reads ended with no package.
    var offeringsFailed: Bool { get }
    /// The store's own sentence for the last failed plan, in the screen's language. Shown small and dim under the unavailable state.
    var offeringsError: String? { get }
    var offeringsLoading: Bool { get }
    /// Per store product identifier: whether this Apple ID can still get its introductory offer. A product missing here is not checked yet.
    var introEligibility: [String: IntroOfferEligibility] { get }
    /// The active `premium` entitlement as the trial reminder reads it; nil when it is not active.
    var subscription: TrialReminder.Subscription? { get }

    /// Buys the package with that identifier. Never throws: every outcome is a result.
    func purchase(identifier: String) async -> PurchaseRules.PurchaseResult
    func restore() async -> PurchaseRules.RestoreResult
    /// Reads the offerings again, with the retries of plan section 4.6.
    func fetchOfferings() async
    /// Checks the loaded products' eligibility again; an earlier answer stands until this one lands.
    func refreshIntroEligibility() async
}

/// The free tier's limits and the Premium totals the paywall states (`LIMITS` in src/lib/monetization.ts and `computeFreezeInventory`'s totals).
public enum PaywallLimits {
    /// Open (not yet completed) locking to-dos per day on the free tier.
    public static let freeLockingTasksPerDay = TaskRules.freeLockingTasksPerDay
    /// Locking dailies in total on the free tier.
    public static let freeLockingDailies = 1
    /// Streak freezes a month.
    public static let premiumFreezes = 3
    public static let freeFreezes = 1
}

/// The RevenueCat key the web layer hands to native (plan section 7.3).
public enum PaywallConfiguration {
    /// Whether a key is one a build may configure RevenueCat with. An empty key, or one still holding the placeholder, leaves purchases off and the app on the free tier, as on the web today (`RC_APPLE_API_KEY.includes('YOUR')` there).
    public static func isUsableKey(_ apiKey: String?) -> Bool {
        guard let apiKey, !apiKey.isEmpty else { return false }
        return !apiKey.contains("YOUR")
    }
}

/// The header line's count (plan section 1): the block screens the shield
/// counted over the last seven local days, today included, as
/// `blockedAttemptTotals().week` sums them in src/lib/blockedAttempts.ts. The
/// count is approximate in both directions, so the copy says "about"; zero or
/// nothing stored shows no line, which the caller makes of a zero.
public enum PaywallWeekCount {
    public static let days = 7
    /// The native ceiling for one stored count (BlockedAttempts.maxCount).
    public static let maxCount = 1_000_000

    /// `days`: local `YYYY-MM-DD` -> counted block screens; nil or empty reads as none.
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
