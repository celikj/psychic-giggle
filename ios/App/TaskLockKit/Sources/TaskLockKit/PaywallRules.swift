import Foundation

// The paywall's pure rules for the native screen (roadmap P2-05b2): ports of
// src/lib/purchases.ts, src/lib/introEligibility.ts and src/lib/paywallActions.ts,
// held by PaywallRulesTests.swift to the same cases as their Vitest files.
// Nothing here imports RevenueCat or StoreKit: PurchaseService (P2-05b) maps
// the SDK's values into these types.
//
// User-facing text is carried as the message catalog key the web layer passes
// to `msg()` (src/lib/messages/en.ts), with its placeholder values, so the
// native screen shows the same sentence from the String Catalog (P2-07). The
// screen fills `{appName}` and `{premiumName}` itself, from `AppBrand`; the
// only value carried here is `{code}`. The types are named PurchaseRules and
// IntroOfferEligibility, not Purchases and IntroEligibility, so they never
// shadow RevenueCat's classes in the App target, which imports both.

/// A message for the paywall: the catalog key and its placeholder values.
public struct PaywallMessage: Equatable {
    public let key: String
    public let values: [String: String]

    public init(_ key: String, _ values: [String: String] = [:]) {
        self.key = key
        self.values = values
    }
}

// MARK: - purchases.ts

public enum PurchaseRules {
    /// RevenueCat entitlement that unlocks Premium. Must match the dashboard (never changed here).
    public static let entitlementId = "premium"

    /// The `premium` entitlement as the rules need it; nil when it is not active.
    public struct Entitlement: Equatable {
        /// RevenueCat's period type: NORMAL, INTRO, TRIAL or PREPAID.
        public let periodType: String

        public init(periodType: String) {
            self.periodType = periodType
        }

        var isTrial: Bool { periodType.uppercased() == "TRIAL" }
    }

    /// `plan` on every telemetry event (P1-17): `trial`, `premium` or `free`.
    public static func plan(_ active: Entitlement?) -> String {
        guard let active else { return "free" }
        return active.isTrial ? "trial" : "premium"
    }

    public enum PurchaseOutcome: String, Equatable {
        case trial, purchased, cancelled, pending, failed
    }

    public struct PurchaseResult: Equatable {
        public let outcome: PurchaseOutcome
        /// RevenueCat's error code as a string, or a local code like `not_entitled`.
        public let code: String?
        public let message: PaywallMessage?

        public init(outcome: PurchaseOutcome, code: String? = nil, message: PaywallMessage? = nil) {
            self.outcome = outcome
            self.code = code
            self.message = message
        }
    }

    /// After a purchase call returned: did it unlock Premium, and was it a free trial?
    public static func outcome(after active: Entitlement?) -> PurchaseResult {
        guard let active else {
            return PurchaseResult(outcome: .failed, code: "not_entitled", message: PaywallMessage("the.app.store.finished.but.premium.didn"))
        }
        return PurchaseResult(outcome: active.isTrial ? .trial : .purchased)
    }

    /// RevenueCat `PURCHASES_ERROR_CODE` values, as strings.
    public enum Code {
        public static let cancelled = "1"
        public static let storeProblem = "2"
        public static let notAllowed = "3"
        public static let productUnavailable = "5"
        public static let alreadyPurchased = "6"
        public static let network = "10"
        public static let inProgress = "15"
        public static let paymentPending = "20"
        public static let offline = "35"
    }

    static func message(for code: String) -> PaywallMessage {
        switch code {
        case Code.network, Code.offline: return PaywallMessage("you.appear.to.be.offline.check.your")
        case Code.notAllowed: return PaywallMessage("purchases.are.turned.off.on.this.device")
        case Code.productUnavailable: return PaywallMessage("this.plan.isn.t.available.right.now")
        case Code.alreadyPurchased: return PaywallMessage("this.apple.account.already.has.tap.restore")
        case Code.inProgress: return PaywallMessage("a.purchase.is.already.in.progress.please")
        case Code.storeProblem: return PaywallMessage("the.app.store.ran.into.a.problem")
        default: return PaywallMessage("the.purchase.couldn.t.be.completed.please", ["code": code])
        }
    }

    /// A purchase that threw: cancelled, waiting for approval (Ask to Buy), or a real failure.
    /// `code` is nil when the error carried none (the web layer's `unknown`).
    public static func classifyPurchaseError(code: String?, userCancelled: Bool) -> PurchaseResult {
        let code = code ?? "unknown"
        if code == Code.cancelled || userCancelled { return PurchaseResult(outcome: .cancelled, code: Code.cancelled) }
        if code == Code.paymentPending {
            return PurchaseResult(outcome: .pending, code: code, message: PaywallMessage("your.purchase.is.waiting.for.approval.for"))
        }
        return PurchaseResult(outcome: .failed, code: code, message: message(for: code))
    }

    public enum RestoreOutcome: String, Equatable {
        case restored
        case nothingToRestore = "nothing_to_restore"
        case failed
    }

    public struct RestoreResult: Equatable {
        public let outcome: RestoreOutcome
        public let code: String?
        public let message: PaywallMessage?

        public init(outcome: RestoreOutcome, code: String? = nil, message: PaywallMessage? = nil) {
            self.outcome = outcome
            self.code = code
            self.message = message
        }
    }

    public static func restoreResult(after active: Entitlement?) -> RestoreResult {
        active != nil
            ? RestoreResult(outcome: .restored, message: PaywallMessage("premium.restored"))
            : RestoreResult(outcome: .nothingToRestore, message: PaywallMessage("no.active.subscription.was.found.for.this"))
    }

    public static func classifyRestoreError(code: String?) -> RestoreResult {
        let code = code ?? "unknown"
        let message = code == Code.network || code == Code.offline
            ? PurchaseRules.message(for: code)
            : PaywallMessage("purchases.couldn.t.be.restored.please.try", ["code": code])
        return RestoreResult(outcome: .failed, code: code, message: message)
    }
}

// MARK: - introEligibility.ts

/// Whether this Apple ID can still get a product's introductory offer.
public enum IntroOfferEligibility: String, Equatable {
    case eligible, ineligible, unknown

    /// RevenueCat's `IntroEligibilityStatus` raw values: unknown 0, ineligible 1, eligible 2, no offer 3.
    public static func from(status: Int?) -> IntroOfferEligibility {
        switch status {
        case 2: return .eligible
        // No offer on the product means there's nothing to promise either.
        case 1, 3: return .ineligible
        // RevenueCat's own guidance for unknown: show the non-intro price.
        default: return .unknown
        }
    }

    /// One entry per requested product: a product missing from the answer is unknown.
    public static func map(productIds: [String], statuses: [String: Int]) -> [String: IntroOfferEligibility] {
        Dictionary(uniqueKeysWithValues: productIds.map { ($0, from(status: statuses[$0])) })
    }

    /// The check failed: nothing is confirmed.
    public static func afterError(productIds: [String]) -> [String: IntroOfferEligibility] {
        Dictionary(uniqueKeysWithValues: productIds.map { ($0, IntroOfferEligibility.unknown) })
    }

    /// Store product identifiers to check, without blanks or repeats, in their first order.
    public static func productIdsToCheck(_ ids: [String?]) -> [String] {
        var seen = Set<String>()
        return ids.compactMap { $0 }.filter { !$0.isEmpty && seen.insert($0).inserted }
    }
}

// MARK: - paywallActions.ts

public enum PaywallActions {
    public enum Step: Equatable {
        /// Premium is active: show the confirmation, then close as converted.
        case converted(started: String, message: PaywallMessage?)
        /// Stay open and show the text: Ask to Buy (info), nothing to restore (info) or a failure (error).
        case notice(tone: Tone, message: PaywallMessage, pending: Bool)
        /// Stay open and say nothing: the user cancelled the App Store sheet.
        case silent(pending: Bool)
    }

    public enum Tone: String, Equatable { case info, error }

    public enum Action: String, Equatable { case purchase, restore }

    private static func withMessage(_ message: PaywallMessage?, tone: Tone, pending: Bool) -> Step {
        message.map { .notice(tone: tone, message: $0, pending: pending) } ?? .silent(pending: pending)
    }

    public static func step(after result: PurchaseRules.PurchaseResult) -> Step {
        switch result.outcome {
        case .trial, .purchased: return .converted(started: result.outcome.rawValue, message: result.message)
        case .pending: return withMessage(result.message, tone: .info, pending: true)
        case .cancelled, .failed: return withMessage(result.message, tone: .error, pending: false)
        }
    }

    public static func step(after result: PurchaseRules.RestoreResult) -> Step {
        switch result.outcome {
        case .restored: return .converted(started: result.outcome.rawValue, message: result.message)
        case .nothingToRestore: return withMessage(result.message, tone: .info, pending: false)
        case .failed: return withMessage(result.message, tone: .error, pending: false)
        }
    }

    /// The double-tap guard: one store action at a time. Main thread only, as the screen is.
    public final class Gate {
        public private(set) var current: Action?
        public var busy: Bool { current != nil }

        public init() {}

        /// Admits `action` when none is running.
        public func tryBegin(_ action: Action) -> Bool {
            guard current == nil else { return false }
            current = action
            return true
        }

        /// Releases the gate after any outcome.
        public func end() {
            current = nil
        }
    }

    /// Annual first, monthly second (D5); anything else keeps the store's order after them.
    public static func order<T>(_ packages: [T], type: (T) -> String?) -> [T] {
        func rank(_ t: String?) -> Int {
            switch (t ?? "").uppercased() {
            case "ANNUAL": return 0
            case "MONTHLY": return 1
            default: return 2
            }
        }
        return packages.enumerated()
            .sorted { a, b in
                let ra = rank(type(a.element)), rb = rank(type(b.element))
                return ra != rb ? ra < rb : a.offset < b.offset
            }
            .map(\.element)
    }

    public static func defaultPackage<T>(_ packages: [T], type: (T) -> String?) -> T? {
        order(packages, type: type).first
    }

    public static let offeringsAttempts = 3
    /// The offering that holds the lifetime plan. Kept apart from the current offering on purpose: builds before 1.2 list every package of the current one as a subscription, so they must never see a one-time purchase there. This build adds this offering's packages after the current one's.
    public static let lifetimeOfferingId = "lifetime"

    /// The current offering's packages, then those of the lifetime offering whose product is not already listed.
    public static func withLifetime<T>(_ current: [T], _ lifetime: [T], product: (T) -> String) -> [T] {
        var seen = Set(current.map(product))
        return current + lifetime.filter { seen.insert(product($0)).inserted }
    }
    public static let offeringsRetryStepMs = 1500

    /// The wait after attempt `attempt` (1-based): 1.5 s, 3 s, then nothing.
    public static func offeringsRetryDelayMs(_ attempt: Int) -> Int {
        guard attempt >= 1, attempt < offeringsAttempts else { return 0 }
        return attempt * offeringsRetryStepMs
    }

    /// `offerings_unavailable.reason`: the SDK threw, no current offering, or an empty one.
    public static func offeringsUnavailableReason(failed: Bool, hasCurrentOffering: Bool) -> String {
        if failed { return "error" }
        return hasCurrentOffering ? "empty_offering" : "no_offering"
    }

    public enum Via: String, Equatable {
        case close
        case withoutLocking = "without_locking"
    }

    public struct Resolution: Equatable {
        public enum Outcome: String, Equatable { case dismissed, converted, failed }
        public let outcome: Outcome
        public let via: Via?
        public let purchaseInFlight: Bool?
        public let purchasePending: Bool?

        public init(outcome: Outcome, via: Via? = nil, purchaseInFlight: Bool? = nil, purchasePending: Bool? = nil) {
            self.outcome = outcome
            self.via = via
            self.purchaseInFlight = purchaseInFlight
            self.purchasePending = purchasePending
        }
    }

    /// Whether a request opens the cover: one at a time, never for a subscriber.
    public static func present(open: Bool, isPremium: Bool) -> (presented: Bool, resolution: Resolution?) {
        if open { return (false, nil) }
        if isPremium { return (false, Resolution(outcome: .converted)) }
        return (true, nil)
    }

    public struct Settled: Equatable {
        public let outcome: Resolution.Outcome
        public let via: Via?
        public let purchaseInFlight: Bool
        public let purchasePending: Bool

        public init(outcome: Resolution.Outcome, via: Via?, purchaseInFlight: Bool, purchasePending: Bool) {
            self.outcome = outcome
            self.via = via
            self.purchaseInFlight = purchaseInFlight
            self.purchasePending = purchasePending
        }
    }

    /// Nil when the cover never appeared: nothing is recorded, no reason is asked.
    public static func settle(_ resolution: Resolution) -> Settled? {
        guard resolution.outcome != .failed else { return nil }
        return Settled(
            outcome: resolution.outcome,
            via: resolution.via,
            purchaseInFlight: resolution.purchaseInFlight == true,
            purchasePending: resolution.purchasePending == true
        )
    }
}

/// The contrast the plan rows show: how much the annual plan saves against twelve months of the monthly one.
public enum PaywallSavings {
    /// The whole percent the annual price saves against twelve monthly payments, rounded down so it never says
    /// more than the prices do. Nil when either price is missing or zero, or when the annual plan saves nothing.
    public static func annualPercent(annual: Double, monthly: Double) -> Int? {
        guard annual > 0, monthly > 0 else { return nil }
        let yearOfMonths = monthly * 12
        guard annual < yearOfMonths else { return nil }
        let percent = Int(((1 - annual / yearOfMonths) * 100).rounded(.down))
        return percent >= 1 ? percent : nil
    }

    /// Days a billing period stands for when its price is spread over days (P3-23): a day, seven a week, thirty a month, 365 a year, times the period's count. Nil for any other unit or a count under one.
    public static func days(in period: BillingPeriod?) -> Int? {
        guard let period, period.count >= 1 else { return nil }
        let perUnit = ["DAY": 1, "WEEK": 7, "MONTH": 30, "YEAR": 365][period.unit.uppercased()]
        return perUnit.map { $0 * period.count }
    }

    /// The price spread over the days of its period, rounded to the cent: the plan card's and the sheet's per-day price. Nil without a period, for a zero price, and when it would round to zero.
    public static func perDay(price: Double, period: BillingPeriod?) -> Double? {
        guard price > 0, let days = days(in: period) else { return nil }
        let value = (price / Double(days) * 100).rounded() / 100
        return value > 0 ? value : nil
    }

    /// The per-day price written in the product's own currency, e.g. "$0.08". Nil when `perDay` is, or when the store gave no currency: a number without its currency is never shown.
    public static func perDayString(_ product: PaywallProduct, locale: Locale = .current) -> String? {
        guard let code = product.currencyCode, !code.isEmpty,
              let value = perDay(price: product.price, period: SubscriptionCopy.parsePeriod(product.subscriptionPeriod))
        else { return nil }
        return value.formatted(.currency(code: code).locale(locale))
    }
}
