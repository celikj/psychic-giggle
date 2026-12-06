import Capacitor
import Foundation
import TaskLockKit

// The web layer's end of the native store (roadmap P2-05b, plan section 7.3):
// `src/native/monetization.ts` and the device path of `useMonetization`. From
// P2-05b on the web layer never calls RevenueCat: it hands the key over once
// per page load, reads the state, listens for its changes, and forwards what
// `revenueAttributes` asks it to write. Nothing on the web buys any more; the
// cover is native. In the browser build this plugin does not exist and the
// web layer runs as before.
//
// Calls arrive on Capacitor's serial bridge queue and are carried out on the
// main thread, in the order they arrived.

/// What `getState()` and `monetizationChanged` carry: the web layer's `MonetizationState` minus its functions.
struct MonetizationBridgeState: Encodable {
    let configured: Bool
    let answered: Bool
    let isPremium: Bool
    let tier: String
    let plan: String
    /// In the package shape the web layer reads (the Capacitor plugin's `PurchasesPackage`).
    let packages: [PaywallPackage]
    let offeringsFailed: Bool
    let offeringsLoading: Bool
    /// Per store product identifier: `eligible`, `ineligible` or `unknown`.
    let introEligibility: [String: String]
    /// The store's own sentence for the last failed plan.
    let offeringsError: String?

    @MainActor
    init(_ service: PurchaseService) {
        configured = service.configured
        answered = service.answered
        isPremium = service.isPremium
        tier = service.tier
        plan = service.plan
        packages = service.packages
        offeringsFailed = service.offeringsFailed
        offeringsLoading = service.offeringsLoading
        introEligibility = service.introEligibility.mapValues { $0.rawValue }
        offeringsError = service.offeringsError
    }
}

@objc(MonetizationPlugin)
public class MonetizationPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "MonetizationPlugin"
    public let jsName = "Monetization"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "configure", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getState", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "fetchOfferings", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "refreshIntroEligibility", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "purchase", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "restore", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "setAttributes", returnType: CAPPluginReturnPromise),
    ]

    static let stateEvent = "monetizationChanged"
    private var listener: PurchaseService.Listener?

    override public func load() {
        super.load()
        Task { @MainActor in self.observe() }
    }

    /// Every customer info update and offerings change reaches the web layer as `monetizationChanged`.
    @MainActor
    private func observe() {
        listener = PurchaseService.shared.listen { [weak self] in
            guard let self else { return }
            self.notifyListeners(Self.stateEvent, data: Self.state)
        }
    }

    @MainActor
    static var state: [String: Any] { object(MonetizationBridgeState(PurchaseService.shared)) }

    /// `{ apiKey }` → `{ configured }`. Configures RevenueCat once per process; see `PurchaseService.configure`.
    @objc func configure(_ call: CAPPluginCall) {
        let apiKey = call.getString("apiKey")
        Task { @MainActor in
            call.resolve(["configured": PurchaseService.shared.configure(apiKey: apiKey)])
        }
    }

    @objc func getState(_ call: CAPPluginCall) {
        Task { @MainActor in call.resolve(Self.state) }
    }

    @objc func fetchOfferings(_ call: CAPPluginCall) {
        Task { @MainActor in
            await PurchaseService.shared.fetchOfferings()
            call.resolve(Self.state)
        }
    }

    @objc func refreshIntroEligibility(_ call: CAPPluginCall) {
        Task { @MainActor in
            await PurchaseService.shared.refreshIntroEligibility()
            call.resolve(Self.state)
        }
    }

    /// `{ identifier }` → `{ outcome, code?, message? }`, as the web layer's `PurchaseResult`. A passthrough: the cover buys natively, and the web layer never calls this.
    @objc func purchase(_ call: CAPPluginCall) {
        guard let identifier = call.getString("identifier") else {
            call.reject("Must provide identifier")
            return
        }
        Task { @MainActor in
            let result = await PurchaseService.shared.purchase(identifier: identifier)
            var answer: [String: Any] = ["outcome": result.outcome.rawValue]
            if let code = result.code { answer["code"] = code }
            if let message = result.message { answer["message"] = PaywallText.message(message) }
            call.resolve(answer)
        }
    }

    @objc func restore(_ call: CAPPluginCall) {
        Task { @MainActor in
            let result = await PurchaseService.shared.restore()
            var answer: [String: Any] = ["outcome": result.outcome.rawValue]
            if let code = result.code { answer["code"] = code }
            if let message = result.message { answer["message"] = PaywallText.message(message) }
            call.resolve(answer)
        }
    }

    /// `{ attributes }` for `revenueAttributes.connect`: the SDK call behind the web layer's single writer of the record. Rejected when purchases are off or RevenueCat refused, so the web layer keeps the value as not confirmed.
    @objc func setAttributes(_ call: CAPPluginCall) {
        let attributes = (call.getObject("attributes") ?? [:]).compactMapValues { $0 as? String }
        Task { @MainActor in
            let service = PurchaseService.shared
            guard service.configured else {
                call.reject("RevenueCat is not configured in this build")
                return
            }
            do {
                try await service.setAttributes(attributes)
                call.resolve()
            } catch {
                call.reject("RevenueCat did not accept the attributes", nil, error)
            }
        }
    }

    // MARK: Helpers

    /// An encodable value as the object the bridge hands to JavaScript. Not a string: a number stays a number and a boolean a boolean.
    static func object<T: Encodable>(_ value: T) -> [String: Any] {
        guard let data = try? JSONEncoder().encode(value),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return object
    }
}
