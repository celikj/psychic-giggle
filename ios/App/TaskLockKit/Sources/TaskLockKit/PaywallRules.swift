import Foundation

public struct PaywallMessage: Equatable {
    public let key: String
    public let values: [String: String]

    public init(_ key: String, _ values: [String: String] = [:]) {
        self.key = key
        self.values = values
    }
}

public enum PurchaseRules {
    public static let entitlementId = "premium"

    public struct Entitlement: Equatable {
        public let periodType: String

        public init(periodType: String) {
            self.periodType = periodType
        }

        var isTrial: Bool { periodType.uppercased() == "TRIAL" }
    }

    public static func plan(_ active: Entitlement?) -> String {
        guard let active else { return "free" }
        return active.isTrial ? "trial" : "premium"
    }

    public enum PurchaseOutcome: String, Equatable {
        case trial, purchased, cancelled, pending, failed
    }

    public struct PurchaseResult: Equatable {
        public let outcome: PurchaseOutcome
        public let code: String?
        public let message: PaywallMessage?

        public init(outcome: PurchaseOutcome, code: String? = nil, message: PaywallMessage? = nil) {
            self.outcome = outcome
            self.code = code
            self.message = message
        }
    }

    public static func outcome(after active: Entitlement?) -> PurchaseResult {
        guard let active else {
            return PurchaseResult(outcome: .failed, code: "not_entitled", message: PaywallMessage("the.app.store.finished.but.premium.didn"))
        }
        return PurchaseResult(outcome: active.isTrial ? .trial : .purchased)
    }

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

public enum PremiumSource: Equatable, Sendable {
    case subscription
    case lifetime(mayHaveSubscription: Bool)

    public static func of(productIdentifier: String?, oneTimeProducts: Set<String>, purchasedProducts: Set<String>) -> PremiumSource {
        guard let productIdentifier, oneTimeProducts.contains(productIdentifier) else { return .subscription }
        return .lifetime(mayHaveSubscription: !purchasedProducts.subtracting(oneTimeProducts).isEmpty)
    }

    public var offersManagement: Bool { self != .lifetime(mayHaveSubscription: false) }
}

public enum IntroOfferEligibility: String, Equatable {
    case eligible, ineligible, unknown

    public static func from(status: Int?) -> IntroOfferEligibility {
        switch status {
        case 2: return .eligible
        case 1, 3: return .ineligible
        default: return .unknown
        }
    }

    public static func map(productIds: [String], statuses: [String: Int]) -> [String: IntroOfferEligibility] {
        Dictionary(uniqueKeysWithValues: productIds.map { ($0, from(status: statuses[$0])) })
    }

    public static func afterError(productIds: [String]) -> [String: IntroOfferEligibility] {
        Dictionary(uniqueKeysWithValues: productIds.map { ($0, IntroOfferEligibility.unknown) })
    }

    public static func productIdsToCheck(_ ids: [String?]) -> [String] {
        var seen = Set<String>()
        return ids.compactMap { $0 }.filter { !$0.isEmpty && seen.insert($0).inserted }
    }
}

public enum PaywallActions {
    public enum Step: Equatable {
        case converted(started: String, message: PaywallMessage?)
        case notice(tone: Tone, message: PaywallMessage, pending: Bool)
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

    public final class Gate {
        public private(set) var current: Action?
        public var busy: Bool { current != nil }

        public init() {}

        public func tryBegin(_ action: Action) -> Bool {
            guard current == nil else { return false }
            current = action
            return true
        }

        public func end() {
            current = nil
        }
    }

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
    public static let lifetimeOfferingId = "lifetime"

    public static func withLifetime<T>(_ current: [T], _ lifetime: [T], product: (T) -> String) -> [T] {
        var seen = Set(current.map(product))
        return current + lifetime.filter { seen.insert(product($0)).inserted }
    }

    public static func missesCurrentPlans<T>(_ current: [T], _ lifetime: [T]) -> Bool {
        current.isEmpty && !lifetime.isEmpty
    }

    public enum OfferingsNote: Equatable {
        case nothing
        case plain(PaywallMessage)
        case diagnostic(String)
    }

    public static func offeringsNote(diagnostic: String?, code: String?, showsDiagnostics: Bool) -> OfferingsNote {
        if showsDiagnostics, let diagnostic, !diagnostic.isEmpty { return .diagnostic(diagnostic) }
        guard let code, code == PurchaseRules.Code.network || code == PurchaseRules.Code.offline else { return .nothing }
        return .plain(PurchaseRules.message(for: code))
    }

    public static let offeringsRetryStepMs = 1500

    public static func offeringsRetryDelayMs(_ attempt: Int) -> Int {
        guard attempt >= 1, attempt < offeringsAttempts else { return 0 }
        return attempt * offeringsRetryStepMs
    }

    public static func offeringsUnavailableReason(failed: Bool, hasCurrentOffering: Bool) -> String {
        if failed { return "error" }
        return hasCurrentOffering ? "empty_offering" : "no_offering"
    }

    public enum Via: String, Equatable {
        case close
        case withoutLocking = "without_locking"
        case continueForNow = "continue"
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

public enum PaywallSavings {
    public static func annualPercent(annual: Double, monthly: Double) -> Int? {
        guard annual > 0, monthly > 0 else { return nil }
        let yearOfMonths = monthly * 12
        guard annual < yearOfMonths else { return nil }
        let percent = Int(((1 - annual / yearOfMonths) * 100).rounded(.down))
        return percent >= 1 ? percent : nil
    }

    public static func days(in period: BillingPeriod?) -> Int? {
        guard let period, period.count >= 1 else { return nil }
        let perUnit = ["DAY": 1, "WEEK": 7, "MONTH": 30, "YEAR": 365][period.unit.uppercased()]
        return perUnit.map { $0 * period.count }
    }

    public static func perDay(price: Double, period: BillingPeriod?) -> Double? {
        guard price > 0, let days = days(in: period) else { return nil }
        let value = (price / Double(days) * 100).rounded() / 100
        return value > 0 ? value : nil
    }

    public static func perDayString(_ product: PaywallProduct, locale: Locale = .current) -> String? {
        guard let code = product.currencyCode, !code.isEmpty,
              let value = perDay(price: product.price, period: SubscriptionCopy.parsePeriod(product.subscriptionPeriod))
        else { return nil }
        return value.formatted(.currency(code: code).locale(locale))
    }
}
