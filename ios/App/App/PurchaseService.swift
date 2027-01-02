import Foundation
import os
import RevenueCat
import TaskLockKit

@MainActor
@Observable
final class PurchaseService: PaywallStore {
    static let shared = PurchaseService()

    private(set) var configured = false
    private(set) var answered = false
    var premiumIfAnswered: Bool? { isPremium ? true : (infoKnown ? false : nil) }
    private var infoKnown = false
    private(set) var infoConfirmed = false
    private(set) var cancelledEnd: Date?
    private(set) var isPremium = false
    private(set) var tier = "free"
    private(set) var plan = "free"
    private(set) var packages: [PaywallPackage] = []
    private(set) var missesCurrentPlans = false
    private(set) var offeringsFailed = false
    private(set) var offeringsLoading = false
    private(set) var offeringsError: String?
    private(set) var introEligibility: [String: IntroOfferEligibility] = [:]
    private(set) var subscription: TrialReminder.Subscription?
    private(set) var billingIssue: BillingIssueState = .none
    private(set) var premiumSource: PremiumSource = .subscription

    let reminders: TrialReminderScheduler

    private var storePackages: [Package] = []
    private(set) var configureAsked = false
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
            answered = true
            infoKnown = true
            Telemetry.shared.setPlan(.free)
            AccessGate.shared.refresh()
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
        Purchases.configure(withAPIKey: key)
        Telemetry.shared.setPlan(.unknown)
        logger.notice("RevenueCat configured natively. appUserID: \(Purchases.shared.appUserID, privacy: .private(mask: .none))")
        Purchases.shared.attribution.enableAdServicesAttributionTokenCollection()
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

    func refresh() async {
        guard configured else { return }
        await fetchCustomerInfo()
        await fetchOfferings()
    }

    func appEnteredForeground() async {
        guard configured else { return }
        await fetchCustomerInfo()
        await reminders.refreshPermission()
        if AccessGate.shared.group == nil || AccessGate.shared.group == .hard { await fetchOfferings() }
    }

    private func fetchCustomerInfo() async {
        do {
            let fresh = AccessGate.shared.needsFreshInfo
            let info = try await Purchases.shared.customerInfo(fetchPolicy: fresh ? .fetchCurrent : .cachedOrFetched)
            if fresh { infoConfirmed = true }
            apply(info)
        } catch {
            logger.error("Could not read RevenueCat customer info: \(error.localizedDescription, privacy: .public)")
        }
        if !answered {
            answered = true
            notify()
        }
    }

    private func apply(_ info: CustomerInfo) {
        let entitlement = info.entitlements.active[PurchaseRules.entitlementId]
        infoKnown = true
        isPremium = entitlement != nil
        tier = isPremium ? "premium" : "free"
        plan = PurchaseRules.plan(entitlement.map { PurchaseRules.Entitlement(periodType: PurchaseService.periodTypeName($0.periodType)) })
        subscription = entitlement.map(PurchaseService.subscription(from:))
        premiumSource = PremiumSource.of(
            productIdentifier: entitlement?.productIdentifier,
            oneTimeProducts: Set(info.nonSubscriptions.map(\.productIdentifier)),
            purchasedProducts: info.allPurchasedProductIdentifiers,
            granted: entitlement?.store == .promotional,
            expires: entitlement?.expirationDate
        )
        billingIssue = BillingIssueRules.state(info.entitlements.all[PurchaseRules.entitlementId].map(PurchaseService.billingEntitlement(from:)), now: Date())
        cancelledEnd = entitlement.flatMap { $0.unsubscribeDetectedAt != nil && $0.billingIssueDetectedAt == nil ? $0.expirationDate : nil }
        Telemetry.shared.setPlan(TelemetryPlan(rawValue: plan) ?? .unknown)
        if plan == "premium" { AdAttribution.shared.trialBecamePaid() }
        identify()
        AccessGate.shared.refresh()
        notify()
        Task { @MainActor [reminders, subscription] in await reminders.reconcile(subscription: subscription) }
    }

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

    func fetchOfferings() async {
        guard configured, !offeringsLoading else { return }
        offeringsLoading = true
        notify()
        defer {
            offeringsLoading = false
            notify()
        }
        var failed = false
        var hasCurrentOffering = false
        var sentence: String?
        var errorCode: String?
        var storeCode: String?
        for attempt in 1...PaywallActions.offeringsAttempts {
            do {
                let offerings = try await Purchases.shared.offerings()
                if take(offerings) {
                    if missesCurrentPlans { await refreshCurrentPlans() }
                    Task { await self.refreshIntroEligibility() }
                    return
                }
                hasCurrentOffering = offerings.current != nil
                failed = false
                storeCode = nil
                sentence = hasCurrentOffering
                    ? PaywallText.message(PaywallMessage("offering.is.configured.but.returned.no.purchasable", ["identifier": offerings.current?.identifier ?? ""]))
                    : PaywallText.message(PaywallMessage("revenuecat.has.no.current.offering.configured.for"))
            } catch {
                failed = true
                hasCurrentOffering = false
                sentence = error.localizedDescription
                let ns = error as NSError
                errorCode = "\(ns.domain):\(ns.code)"
                storeCode = (error as? ErrorCode).map { String($0.rawValue) }
            }
            let delay = PaywallActions.offeringsRetryDelayMs(attempt)
            if delay > 0 { try? await Task.sleep(for: .milliseconds(delay)) }
        }
        guard packages.isEmpty else { return }
        let reason = PaywallActions.offeringsUnavailableReason(failed: failed, hasCurrentOffering: hasCurrentOffering)
        logger.error("RevenueCat offerings unavailable: \(reason, privacy: .public). \(sentence ?? "", privacy: .public)")
        Telemetry.shared.track(.offeringsUnavailable, ["reason": .string(reason), "code": errorCode.map(TelemetryProp.string)])
        offeringsFailed = true
        switch PaywallActions.offeringsNote(diagnostic: sentence, code: storeCode, showsDiagnostics: AppDelegate.distribution() != "appstore") {
        case .nothing: offeringsError = nil
        case .plain(let message): offeringsError = PaywallText.message(message)
        case .diagnostic(let text): offeringsError = text
        }
    }

    private static func paywallSetting(_ offering: Offering) -> String? {
        offering.metadata[AccessRules.metadataKey] as? String
    }

    private func take(_ offerings: Offerings) -> Bool {
        defer {
            if let current = offerings.current {
                AccessGate.shared.offeringsArrived(current: Self.paywallSetting(current), all: offerings.all.values.map(Self.paywallSetting))
            }
        }
        let current = offerings.current?.availablePackages ?? []
        let lifetime = offerings.offering(identifier: PaywallActions.lifetimeOfferingId)?.availablePackages ?? []
        let available = PaywallActions.withLifetime(current, lifetime) { $0.storeProduct.productIdentifier }
        guard !available.isEmpty else { return false }
        storePackages = available
        packages = available.map(PurchaseService.paywallPackage)
        missesCurrentPlans = PaywallActions.missesCurrentPlans(current, lifetime)
        offeringsFailed = false
        offeringsError = nil
        return true
    }

    private func refreshCurrentPlans() async {
        do {
            guard let fresh = try await Purchases.shared.syncAttributesAndOfferingsIfNeeded(),
                  let current = fresh.current, !current.availablePackages.isEmpty else { return }
            _ = take(fresh)
        } catch {
            logger.error("Could not refresh the current offering: \(error.localizedDescription, privacy: .public)")
        }
    }

    func refreshIntroEligibility() async {
        guard configured else { return }
        let productIds = IntroOfferEligibility.productIdsToCheck(packages.map { $0.product.identifier })
        guard !productIds.isEmpty else { return }
        eligibilityRequest += 1
        let request = eligibilityRequest
        let result = await Purchases.shared.checkTrialOrIntroDiscountEligibility(productIdentifiers: productIds)
        let next = IntroOfferEligibility.map(productIds: productIds, statuses: result.mapValues { $0.status.rawValue })
        guard request == eligibilityRequest else { return }
        introEligibility = next
        notify()
    }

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
        guard !actionInFlight else {
            return PurchaseRules.PurchaseResult(outcome: .failed, code: PurchaseRules.Code.inProgress, message: PaywallMessage("a.purchase.is.already.in.progress.please"))
        }
        guard let package = storePackages.first(where: { $0.identifier == identifier }) else {
            Telemetry.shared.track(.purchaseFailed, ["package": .string(type), "code": "product_unavailable"])
            return PurchaseRules.PurchaseResult(outcome: .failed, code: "product_unavailable", message: PaywallMessage("this.plan.isn.t.available.right.now"))
        }
        actionInFlight = true
        defer { actionInFlight = false }
        do {
            let result = try await Purchases.shared.purchase(package: package)
            infoConfirmed = true
            apply(result.customerInfo)
            if result.userCancelled {
                Telemetry.shared.track(.purchaseCancelled, ["package": .string(type)])
                return PurchaseRules.PurchaseResult(outcome: .cancelled, code: PurchaseRules.Code.cancelled)
            }
            let outcome = PurchaseRules.outcome(after: PurchaseService.activeEntitlement(result.customerInfo))
            switch outcome.outcome {
            case .trial:
                Telemetry.shared.track(.trialStarted, ["package": .string(type)])
                AdAttribution.shared.reached(.trialStarted, buying: PurchaseService.adPurchase(package.storeProduct, result.customerInfo))
            case .purchased:
                Telemetry.shared.track(.purchaseCompleted, ["package": .string(type)])
                AdAttribution.shared.reached(.purchase, buying: PurchaseService.adPurchase(package.storeProduct, result.customerInfo))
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

    private static func adPurchase(_ product: StoreProduct, _ info: CustomerInfo) -> AdPurchase? {
        AdPurchase(
            productId: product.productIdentifier,
            price: product.price,
            currency: product.currencyCode,
            sandbox: info.entitlements.active[PurchaseRules.entitlementId]?.isSandbox ?? true
        )
    }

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
            infoConfirmed = true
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

    func setAttributes(_ attributes: [String: String]) async throws {
        guard configured else { return }
        Purchases.shared.attribution.setAttributes(attributes)
    }
}
