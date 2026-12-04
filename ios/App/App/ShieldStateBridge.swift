import Foundation
import Capacitor

/// The block screen's half of the ScreenTime plugin (roadmap P1-03), kept out
/// of ScreenTimePlugin.swift so shield work and blocking work don't collide.
/// Registered in ScreenTimePlugin.pluginMethods as "updateShieldState".
extension ScreenTimePlugin {
    /// Stores the shield snapshot built by src/lib/shieldSnapshot.ts in the
    /// App Group, where the ShieldConfig extension reads it. Rejects JSON this
    /// build can't decode and keeps the previous snapshot in that case.
    /// Nothing to reload: the system asks the shield extension for a fresh
    /// configuration each time it draws the shield.
    @objc func updateShieldState(_ call: CAPPluginCall) {
        guard let json = call.getString("json") else {
            call.reject("Missing shield snapshot.")
            return
        }
        if TaskLockShared.saveShieldSnapshot(json: json) {
            call.resolve()
        } else {
            call.reject("Shield snapshot could not be read or stored.")
        }
    }
}
