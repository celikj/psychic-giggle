import Foundation
import Capacitor

/// Facts about the running build that every analytics event carries
/// (src/lib/telemetry.ts, roadmap P1-11). The web layer can't get them
/// reliably on its own:
/// - the iOS version: WKWebView's user agent reports a frozen 18.x on iOS 26
/// - the distribution channel: only the bundle can tell a TestFlight build
///   from an App Store one
///
/// Nothing here identifies the user or the device.
@objc(BuildInfoPlugin)
public class BuildInfoPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "BuildInfoPlugin"
    public let jsName = "BuildInfo"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "getInfo", returnType: CAPPluginReturnPromise)
    ]

    @objc func getInfo(_ call: CAPPluginCall) {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        call.resolve([
            "build": build,
            "osMajor": ProcessInfo.processInfo.operatingSystemVersion.majorVersion,
            "distribution": BuildInfoPlugin.distribution()
        ])
    }

    /// `testflight`, `sandbox` (Xcode, Ad Hoc and simulator builds) or `appstore`.
    ///
    /// - Development and Ad Hoc builds carry their provisioning profile
    ///   (embedded.mobileprovision); App Store Connect strips it from
    ///   TestFlight and App Store builds.
    /// - Of those two, TestFlight builds get a sandbox receipt URL
    ///   ("sandboxReceipt"), App Store builds a production one ("receipt").
    ///   The URL's name is set by the install even before the file exists.
    ///
    /// `appStoreReceiptURL` is deprecated from iOS 18 in favour of StoreKit 2's
    /// AppTransaction, but AppTransaction is async, may go to the network and
    /// reports TestFlight as plain "sandbox" anyway, so it wouldn't remove the
    /// provisioning-profile check. The URL is still populated on iOS 26.
    static func distribution() -> String {
        #if targetEnvironment(simulator)
        return "sandbox"
        #else
        if Bundle.main.path(forResource: "embedded", ofType: "mobileprovision") != nil {
            return "sandbox"
        }
        if Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" {
            return "testflight"
        }
        return "appstore"
        #endif
    }
}
