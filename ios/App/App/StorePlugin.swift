import Foundation
import Capacitor
import TaskLockKit

/// The web layer's way to the persisted `tl_*` keys (roadmap P2-02b, ADR 0001
/// section 2), used by `src/lib/store.ts` in place of `@capacitor/preferences`.
///
/// Its methods take and return what Preferences' did (`get`, `set`, `remove`,
/// `keys`), so the web layer's contract is unchanged; `clear` is the error
/// screen's "Clear data". All of them go to `PersistedStore`, which writes the same
/// `CapacitorStorage.tl_*` defaults with the same text, synchronously, on
/// Capacitor's serial bridge queue, as Preferences did: calls are carried out
/// in the order the web layer made them.
///
/// A change made by native code (not by the web layer itself) is sent to the
/// web layer as a `change` event `{ key, value }` (`value` null: removed).
@objc(StorePlugin)
public class StorePlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "StorePlugin"
    public let jsName = "Store"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "get", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "set", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "remove", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "keys", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "clear", returnType: CAPPluginReturnPromise),
    ]

    static let changeEvent = "change"

    private let store = PersistedStore.shared
    private var observation: PersistedStore.Observation?

    override public func load() {
        observation = store.observe { [weak self] change in
            guard change.origin == .native else { return }
            self?.notifyListeners(StorePlugin.changeEvent, data: [
                "key": change.key,
                "value": change.text as Any,
            ])
        }
    }

    @objc func get(_ call: CAPPluginCall) {
        guard let key = ownedKey(call) else { return }
        do {
            let value = try store.text(forKey: key)
            call.resolve(["value": value as Any])
        } catch {
            reject(call, error)
        }
    }

    /// As Preferences did: a missing value is stored as empty text.
    @objc func set(_ call: CAPPluginCall) {
        guard let key = ownedKey(call) else { return }
        do {
            try store.setText(call.getString("value", ""), forKey: key, origin: .web)
            call.resolve()
        } catch {
            reject(call, error)
        }
    }

    @objc func remove(_ call: CAPPluginCall) {
        guard let key = ownedKey(call) else { return }
        do {
            try store.removeValue(forKey: key, origin: .web)
            call.resolve()
        } catch {
            reject(call, error)
        }
    }

    @objc func keys(_ call: CAPPluginCall) {
        call.resolve(["keys": store.keys()])
    }

    @objc func clear(_ call: CAPPluginCall) {
        call.resolve(["removed": store.reset(origin: .web)])
    }

    private func ownedKey(_ call: CAPPluginCall) -> String? {
        guard let key = call.getString("key") else {
            call.reject("Must provide a key")
            return nil
        }
        return key
    }

    private func reject(_ call: CAPPluginCall, _ error: Error) {
        if case PersistedStore.StoreError.notOwnedKey(let key) = error {
            call.reject("Not a tl_ key: \(key)", "NOT_OWNED_KEY")
        } else {
            call.reject("Store failed", "STORE_FAILED", error)
        }
    }
}
