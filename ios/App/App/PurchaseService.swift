import Foundation
import os
import RevenueCat
import TaskLockKit

// The one driver of RevenueCat from P2-05b on (plan sections 4.4, 5 and 7.2):
// configure, the customer info listener, offerings with their retries, intro
// eligibility, purchase and restore, and the events that come with them. The
// paywall's model (the kit's `PaywallModel`) reads all of it through the
// `PaywallStore` protocol; until P3-08 the web layer did through the
// `Monetization` plugin, and nothing else calls RevenueCat.
//
// Rules that decide most of what is here:
// - RevenueCat is configured once per process, with no app user ID, so the
//   anonymous ID an install already has does not change (ADR 0001, section 3).
//   The app target hands the key over at launch (`AppDelegate`); a second
//   call is a no-op.
// - A build without a usable key (empty, or still the placeholder) leaves
//   purchases off and the app on the free tier, as on the web today.
// - RevenueCat's customer info listener is the only driver of `isPremium` and
//   `plan`. It is read at launch, when the app comes to the foreground, and a
//   purchase or a restore brings its own.
// - The app user ID is handed to telemetry after the configure, after a
//   restore and on each update (P1-18), here and no longer on the web.
//
// Nothing is awaited on the path of a launch except what the caller chooses
// to: AdServices attribution is started and left alone.

/// The native store of the paywall: RevenueCat behind `PaywallStore`.
@MainActor
@Observable
final class PurchaseService: PaywallStore {
    static let shared = PurchaseService()

    /// Whether RevenueCat was configured with a usable key. False leaves purchases off.
    private(set) var configured = false
    /// Whether RevenueCat has answered since the configure (or at once, in a build that cannot ask).
    private(set) var answered = false
    /// Premium, or nil until RevenueCat has answered: `isPremium` alone reads false then, for a subscriber too.
    ///
    /// A read that failed is no answer here, though it is for `answered`: a subscriber would lose the uninstall lock over a bad connection.
    var premiumIfAnswered: Bool? { isPremium ? true : (infoKnown ? false : nil) }
    /// Whether a customer info was read, or this build has no store to ask.
    private var infoKnown = false
    private(set) var isPremium = false
    /// `free` or `premium`, the gate checks' mirror of `isPremium`.
    private(set) var tier = "free"
    /// `free`, `trial` or `premium`, on every telemetry event.
    private(set) var plan = "free"
    private(set) var packages: [PaywallPackage] = []
    private(set) var offeringsFailed = false
    private(set) var offeringsLoading = false
    /// The store's own sentence for the last failed plan. Without it an empty paywall looks the same whatever the cause, on a device with no console.
    private(set) var offeringsError: String?
    private(set) var introEligibility: [String: IntroOfferEligibility] = [:]
    private(set) var subscription: TrialReminder.Subscription?
    /// A renewal payment that failed, from the `premium` entitlement (`BillingIssueRules`): Settings' banner.
    private(set) var billingIssue: BillingIssueState = .none

    /// The day-5 reminder's scheduler. Every customer info update runs its decision.
    let reminders: TrialReminderScheduler

    private var storePackages: [Package] = []
    private var configureAsked = false
    private var actionInFlight = false
    private var eligibilityRequest = 0
    private var listeners: [Int: @MainActor () -> Void] = [:]
    private var nextListener = 1
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "app", category: "purchases")

    private init() {
        reminders = TrialReminderScheduler(store: .shared, center: NotificationReminderCenter(), telemetry: .shared)
        reminders.content = { [weak self] subscription, timeline in
            let product = self?.packages.first { $0.product.identifier == subscription.productIdentifier }?.product
            return TrialReminderContent.make(timeline: timeline, premiumName: Self.premiumName, product: product, resolve: PaywallText.message)
        }
    }

    static var premiumName: String { AppBrand.displayName + " Premium" }

    /// A handle on a listener: `cancel()` stops the calls. Releasing the handle does not (the class has no `deinit` that could reach the main-actor service), so a holder that is not the process's own cancels in its settle step, as the paywall's cover and the weekly report's do; the app's singletons keep theirs for the life of the process.
    @MainActor
    final class Listener {
        private weak var service: PurchaseService?
        let id: Int

        fileprivate init(service: PurchaseService, id: Int) {
            self.service = service
            self.id = id
        }

        func cancel() {
            service?.removeListener(id)
            service = nil
        }
    }

    /// Calls `handler` after every customer info update and offerings change, on the main thread.
    func listen(_ handler: @escaping @MainActor () -> Void) -> Listener {
        nextListener += 1
        listeners[nextListener] = handler
        return Listener(service: self, id: nextListener)
    }

    private func removeListener(_ id: Int) {
        listeners.removeValue(forKey: id)
    }

    private func notify() {
        for handler in Array(listeners.values) { handler() }
    }

    // MARK: Configure

    /// Configures RevenueCat, once per process. The app target calls it at launch (`AppDelegate`), with the `RevenueCatAPIKey` entry of `Info.plist`: a literal entry that ships empty and is filled when a build is made.
    /// - Returns: Whether purchases are on. A second call is a no-op and answers the same; a different key is refused and logged.
    @discardableResult
    func configure(apiKey: String?) -> Bool {
        if configureAsked {
            if configured, let apiKey, apiKey != self.apiKey {
                logger.error("A later configure carried another RevenueCat key; it was refused.")
            }
            return configured
        }
        configureAsked = true
        guard let key = apiKey, PaywallConfiguration.isUsableKey(key) else {
            // As on the web today: no store, the free tier, and nothing to wait for.
            answered = true
            infoKnown = true
            Telemetry.shared.setPlan(.free)
            notify()
            return false
        }
        self.apiKey = key
        configured = true
        #if DEBUG
        Purchases.logLevel = .debug
        #else
        Purchases.logLevel = .warn
        #endif
        // No app user ID: RevenueCat keeps the anonymous ID the install already has.
        Purchases.configure(withAPIKey: key)
        Telemetry.shared.setPlan(.unknown)
        // The anonymous app user ID, for the device checklist (plan section 9): compared with the one the previous build used.
        logger.notice("RevenueCat configured natively. appUserID: \(Purchases.shared.appUserID, privacy: .private(mask: .none))")
        // D15: lets RevenueCat attribute installs to Apple Search Ads campaigns. No tracking permission is needed. Never awaited.
        Purchases.shared.attribution.enableAdServicesAttributionTokenCollection()
        // Keeps Premium in step with renewals, expirations, refunds and Ask to Buy approvals while the app is open.
        // The stream yields the cached customer info first, so an offline launch still knows a subscriber.
        Task { [weak self] in
            for await info in Purchases.shared.customerInfoStream {
                await MainActor.run { self?.apply(info) }
            }
        }
        identify()
        notify()
        Task { await self.refresh() }
        return true
    }

    private var apiKey: String?

    /// Asks for the customer info at launch and whenever the app comes to the foreground, and reads the offerings.
    func refresh() async {
        guard configured else { return }
        await fetchCustomerInfo()
        await fetchOfferings()
    }

    /// The app came back: an approval or a cancellation that happened meanwhile shows at the next of these reads.
    func appEnteredForeground() async {
        guard configured else { return }
        await fetchCustomerInfo()
        // A permission granted in iOS Settings is noticed without a relaunch.
        await reminders.refreshPermission()
    }

    private func fetchCustomerInfo() async {
        do {
            // The SDK's default: the cached info while it is fresh, so an offline launch still knows a subscriber.
            apply(try await Purchases.shared.customerInfo())
        } catch {
            logger.error("Could not read RevenueCat customer info: \(error.localizedDescription, privacy: .public)")
        }
        if !answered {
            answered = true
            notify()
        }
    }

    // MARK: Customer info

    private func apply(_ info: CustomerInfo) {
        let entitlement = info.entitlements.active[PurchaseRules.entitlementId]
        infoKnown = true
        isPremium = entitlement != nil
        tier = isPremium ? "premium" : "free"
        plan = PurchaseRules.plan(entitlement.map { PurchaseRules.Entitlement(periodType: PurchaseService.periodTypeName($0.periodType)) })
        subscription = entitlement.map(PurchaseService.subscription(from:))
        // `all`, not `active`: a lapsed entitlement (Apple still retrying the payment) is no longer active.
        billingIssue = BillingIssueRules.state(info.entitlements.all[PurchaseRules.entitlementId].map(PurchaseService.billingEntitlement(from:)), now: Date())
        Telemetry.shared.setPlan(TelemetryPlan(rawValue: plan) ?? .unknown)
        // An app user ID change would surface here (P1-18).
        identify()
        notify()
        Task { @MainActor [reminders, subscription] in await reminders.reconcile(subscription: subscription) }
    }

    /// The `premium` entitlement as the trial reminder reads it. `startedAt` is its latest purchase date and `endsAt` its expiration date, both epoch milliseconds.
    private static func subscription(from entitlement: EntitlementInfo) -> TrialReminder.Subscription {
        TrialReminder.Subscription(
            active: true,
            trial: entitlement.periodType == .trial,
            willRenew: entitlement.willRenew,
            startedAt: entitlement.latestPurchaseDate.map { $0.timeIntervalSince1970 * 1000 },
            endsAt: entitlement.expirationDate.map { $0.timeIntervalSince1970 * 1000 },
            ownership: PurchaseService.ownership(entitlement.ownershipType),
            productIdentifier: entitlement.productIdentifier
        )
    }

    private static func billingEntitlement(from entitlement: EntitlementInfo) -> BillingIssueRules.Entitlement {
        BillingIssueRules.Entitlement(
            isActive: entitlement.isActive,
            billingIssueDetectedAt: entitlement.billingIssueDetectedAt,
            unsubscribeDetectedAt: entitlement.unsubscribeDetectedAt,
            expirationDate: entitlement.expirationDate
        )
    }

    private static func activeEntitlement(_ info: CustomerInfo) -> PurchaseRules.Entitlement? {
        info.entitlements.active[PurchaseRules.entitlementId].map { PurchaseRules.Entitlement(periodType: PurchaseService.periodTypeName($0.periodType)) }
    }

    // MARK: RevenueCat's enums as the rules and the web layer spell them

    /// NORMAL, INTRO, TRIAL or PREPAID: what the Capacitor plugin passed as `periodType`.
    static func periodTypeName(_ type: PeriodType) -> String {
        switch type {
        case .trial: return "TRIAL"
        case .intro: return "INTRO"
        case .prepaid: return "PREPAID"
        default: return "NORMAL"
        }
    }

    static func ownership(_ type: PurchaseOwnershipType) -> TrialReminder.Subscription.Ownership {
        switch type {
        case .purchased: return .purchased
        case .familyShared: return .familyShared
        default: return .unknown
        }
    }

    /// RevenueCat's package type in upper case, as the plugin passed it: ANNUAL, MONTHLY, and so on.
    static func packageTypeName(_ type: PackageType) -> String {
        switch type {
        case .annual: return "ANNUAL"
        case .monthly: return "MONTHLY"
        case .weekly: return "WEEKLY"
        case .sixMonth: return "SIX_MONTH"
        case .threeMonth: return "THREE_MONTH"
        case .twoMonth: return "TWO_MONTH"
        case .lifetime: return "LIFETIME"
        case .custom: return "CUSTOM"
        default: return "UNKNOWN"
        }
    }

    /// DAY, WEEK, MONTH or YEAR.
    static func unitName(_ unit: SubscriptionPeriod.Unit) -> String {
        switch unit {
        case .day: return "DAY"
        case .week: return "WEEK"
        case .month: return "MONTH"
        case .year: return "YEAR"
        default: return "DAY"
        }
    }

    private func identify() {
        Telemetry.shared.identify(revenueCatAppUserId: Purchases.shared.appUserID)
    }

    // MARK: Offerings and eligibility

    func fetchOfferings() async {
        guard configured, !offeringsLoading else { return }
        offeringsLoading = true
        notify()
        defer {
            offeringsLoading = false
            notify()
        }
        // StoreKit product loading is racy right after a launch: one attempt used to leave a permanently empty paywall.
        var failed = false
        var hasCurrentOffering = false
        var sentence: String?
        var errorCode: String?
        for attempt in 1...PaywallActions.offeringsAttempts {
            do {
                let offerings = try await Purchases.shared.offerings()
                let lifetime = offerings.offering(identifier: PaywallActions.lifetimeOfferingId)?.availablePackages ?? []
                let available = PaywallActions.withLifetime(offerings.current?.availablePackages ?? [], lifetime) { $0.storeProduct.productIdentifier }
                if !available.isEmpty {
                    storePackages = available
                    packages = available.map(PurchaseService.paywallPackage)
                    offeringsFailed = false
                    offeringsError = nil
                    // In the background: until it answers, the paywall shows plain prices.
                    Task { await self.refreshIntroEligibility() }
                    return
                }
                // The difference between "fix the dashboard" and "fix App Store Connect".
                hasCurrentOffering = offerings.current != nil
                failed = false
                sentence = hasCurrentOffering
                    ? PaywallText.message(PaywallMessage("offering.is.configured.but.returned.no.purchasable", ["identifier": offerings.current?.identifier ?? ""]))
                    : PaywallText.message(PaywallMessage("revenuecat.has.no.current.offering.configured.for"))
            } catch {
                failed = true
                hasCurrentOffering = false
                sentence = error.localizedDescription
                // The SDK's code, to tell a network failure from a configuration one (App Review saw an empty paywall twice, 2026-12-21/22).
                let ns = error as NSError
                errorCode = "\(ns.domain):\(ns.code)"
            }
            let delay = PaywallActions.offeringsRetryDelayMs(attempt)
            if delay > 0 { try? await Task.sleep(for: .milliseconds(delay)) }
        }
        let reason = PaywallActions.offeringsUnavailableReason(failed: failed, hasCurrentOffering: hasCurrentOffering)
        logger.error("RevenueCat offerings unavailable: \(reason, privacy: .public). \(sentence ?? "", privacy: .public)")
        Telemetry.shared.track(.offeringsUnavailable, ["reason": .string(reason), "code": errorCode.map(TelemetryProp.string)])
        offeringsFailed = true
        offeringsError = sentence
    }

    func refreshIntroEligibility() async {
        guard configured else { return }
        let productIds = IntroOfferEligibility.productIdsToCheck(packages.map { $0.product.identifier })
        guard !productIds.isEmpty else { return }
        // Checks can overlap (launch, then the paywall opening) and finish out of order; only the newest answer is applied.
        eligibilityRequest += 1
        let request = eligibilityRequest
        // The SDK answers `unknown` for anything it could not check (offline, StoreKit error): no trial copy then.
        let result = await Purchases.shared.checkTrialOrIntroDiscountEligibility(productIdentifiers: productIds)
        let next = IntroOfferEligibility.map(productIds: productIds, statuses: result.mapValues { $0.status.rawValue })
        guard request == eligibilityRequest else { return }
        introEligibility = next
        notify()
    }

    // MARK: Purchase and restore

    private static func paywallPackage(_ package: Package) -> PaywallPackage {
        PaywallPackage(identifier: package.identifier, packageType: packageTypeName(package.packageType), product: paywallProduct(package.storeProduct))
    }

    private static func paywallProduct(_ product: StoreProduct) -> PaywallProduct {
        PaywallProduct(
            identifier: product.productIdentifier,
            title: product.localizedTitle,
            priceString: product.localizedPriceString,
            price: NSDecimalNumber(decimal: product.price).doubleValue,
            subscriptionPeriod: product.subscriptionPeriod.flatMap { PaywallProduct.isoPeriod(unit: unitName($0.unit), value: $0.value) },
            introPrice: product.introductoryDiscount.map { (intro: StoreProductDiscount) -> PaywallIntroPrice in
                PaywallIntroPrice(
                    price: NSDecimalNumber(decimal: intro.price).doubleValue,
                    priceString: intro.localizedPriceString,
                    cycles: intro.numberOfPeriods,
                    periodUnit: unitName(intro.subscriptionPeriod.unit),
                    periodNumberOfUnits: intro.subscriptionPeriod.value
                )
            },
            currencyCode: product.currencyCode,
            oneTime: product.productCategory == .nonSubscription ? true : nil
        )
    }

    func purchase(identifier: String) async -> PurchaseRules.PurchaseResult {
        let type = packages.first { $0.identifier == identifier }?.telemetryPackage ?? "unknown"
        guard configured else {
            Telemetry.shared.track(.purchaseFailed, ["package": .string(type), "code": "not_configured"])
            return PurchaseRules.PurchaseResult(outcome: .failed, code: "not_configured", message: PaywallMessage("the.app.store.isn.t.reachable.right"))
        }
        // The screen's gate admits one action at a time; this guards the bridge's passthrough too.
        guard !actionInFlight else {
            return PurchaseRules.PurchaseResult(outcome: .failed, code: PurchaseRules.Code.inProgress, message: PaywallMessage("a.purchase.is.already.in.progress.please"))
        }
        guard let package = storePackages.first(where: { $0.identifier == identifier }) else {
            Telemetry.shared.track(.purchaseFailed, ["package": .string(type), "code": "product_unavailable"])
            return PurchaseRules.PurchaseResult(outcome: .failed, code: "product_unavailable", message: PaywallMessage("this.plan.isn.t.available.right.now"))
        }
        actionInFlight = true
        defer { actionInFlight = false }
        // `purchase_started` is the screen's, at the gate that admitted the action (PaywallModel).
        do {
            let result = try await Purchases.shared.purchase(package: package)
            apply(result.customerInfo)
            // A sheet closed without buying can come back as a result rather than an error: it is a cancel, not "the App Store finished but Premium didn't unlock" (PostHog, 2026-12: `not_entitled` seconds after `purchase_started`, then a purchase that worked).
            if result.userCancelled {
                Telemetry.shared.track(.purchaseCancelled, ["package": .string(type)])
                return PurchaseRules.PurchaseResult(outcome: .cancelled, code: PurchaseRules.Code.cancelled)
            }
            let outcome = PurchaseRules.outcome(after: PurchaseService.activeEntitlement(result.customerInfo))
            switch outcome.outcome {
            case .trial:
                Telemetry.shared.track(.trialStarted, ["package": .string(type)])
            case .purchased:
                Telemetry.shared.track(.purchaseCompleted, ["package": .string(type)])
            case .failed:
                Telemetry.shared.track(.purchaseFailed, ["package": .string(type), "code": outcome.code.map(TelemetryProp.string)])
            case .cancelled, .pending:
                break
            }
            return outcome
        } catch {
            let result = PurchaseService.classify(error)
            switch result.outcome {
            case .cancelled:
                // Silent for the user; counted here.
                Telemetry.shared.track(.purchaseCancelled, ["package": .string(type)])
            case .pending:
                Telemetry.shared.track(.purchasePending, ["package": .string(type)])
            case .failed:
                Telemetry.shared.track(.purchaseFailed, ["package": .string(type), "code": result.code.map(TelemetryProp.string)])
            case .trial, .purchased:
                break
            }
            return result
        }
    }

    /// A rejected purchase: cancelled (also by the SDK's own flag), waiting for approval, or a real failure. The code is the SDK's error code as a decimal string, as the plugin passed it to the web layer.
    static func classify(_ error: Error) -> PurchaseRules.PurchaseResult {
        let code = (error as? ErrorCode)?.rawValue
        return PurchaseRules.classifyPurchaseError(code: code.map(String.init), userCancelled: code == ErrorCode.purchaseCancelledError.rawValue)
    }

    func restore() async -> PurchaseRules.RestoreResult {
        guard configured else {
            Telemetry.shared.track(.restoreFailed, ["code": "not_configured"])
            return PurchaseRules.RestoreResult(outcome: .failed, code: "not_configured", message: PaywallMessage("the.app.store.isn.t.reachable.right"))
        }
        guard !actionInFlight else {
            return PurchaseRules.RestoreResult(outcome: .failed, code: PurchaseRules.Code.inProgress, message: PaywallMessage("a.purchase.is.already.in.progress.please"))
        }
        actionInFlight = true
        defer { actionInFlight = false }
        do {
            let info = try await Purchases.shared.restorePurchases()
            // A restore can move the app to another app user ID (P1-18): `apply` identifies telemetry again.
            apply(info)
            let result = PurchaseRules.restoreResult(after: PurchaseService.activeEntitlement(info))
            Telemetry.shared.track(.restoreCompleted, ["premium": .bool(result.outcome == .restored)])
            return result
        } catch {
            let result = PurchaseRules.classifyRestoreError(code: (error as? ErrorCode).map { String($0.rawValue) })
            Telemetry.shared.track(.restoreFailed, ["code": result.code.map(TelemetryProp.string)])
            return result
        }
    }

    // MARK: Subscriber attributes

    /// `revenueAttributes` in the web layer stays the single writer of the record; only the SDK call happens here.
    func setAttributes(_ attributes: [String: String]) async throws {
        guard configured else { return }
        Purchases.shared.attribution.setAttributes(attributes)
    }
}
