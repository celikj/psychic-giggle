import Capacitor
import UIKit
import WebKit

/// Capacitor only auto-registers plugins shipped as npm packages (via
/// capacitor.config.json). Our local plugins live in the app target, so we
/// register them by hand once the bridge is ready.
///
/// The web view reload detection (roadmap P1-13) lives in this file as well:
/// it is about this controller's web view, and keeping it here avoids adding
/// a file to project.pbxproj.
class MainViewController: CAPBridgeViewController {
    /// WKWebView holds its navigation delegate weakly; this keeps ours alive.
    private var terminationObserver: WebContentTerminationObserver?

    override func capacitorDidLoad() {
        bridge?.registerPluginInstance(ScreenTimePlugin())
        bridge?.registerPluginInstance(WebViewLifecyclePlugin())
        // The persisted tl_* keys (P2-02b): the web layer reads and writes them through PersistedStore.
        bridge?.registerPluginInstance(StorePlugin())
        // Native telemetry (P2-08a): the web layer hands over the keys and forwards what it tracks (P2-08b).
        bridge?.registerPluginInstance(TelemetryPlugin())
        // The native onboarding's messages (P2-04b2): the web layer carries out every write it asks for.
        bridge?.registerPluginInstance(OnboardingPlugin())
        // The native paywall and its store (P2-05b): the web layer reads RevenueCat's state through `Monetization`
        // and shows the cover through `Shell`; it never calls RevenueCat itself from then on.
        bridge?.registerPluginInstance(MonetizationPlugin())
        bridge?.registerPluginInstance(ShellPlugin())
        // The to-do list's one writer on iOS (P3-01b): the web layer's task actions go through `Tasks.apply`.
        bridge?.registerPluginInstance(TasksPlugin())
        // The dailies, habits and emergency pass have one writer on iOS (P3-02): the web layer's requests go through `Items.apply`.
        bridge?.registerPluginInstance(ItemsPlugin())
        // The Blocker keys' writer on iOS (P3-04b): the onboarding channel's three requests go through `Blocker.apply`, and the web layer takes the first shield's context from it.
        bridge?.registerPluginInstance(BlockerPlugin())
        observeWebContentTerminations()
    }

    /// Puts a thin wrapper in front of Capacitor's navigation delegate so a
    /// web content process termination is recorded before Capacitor reloads
    /// the page. Capacitor creates its delegate inside a `final` loadView(),
    /// so it can't be subclassed in; wrapping is the only way to see the
    /// callback. Everything else still reaches Capacitor's delegate as before.
    private func observeWebContentTerminations() {
        WebViewLifecycle.shared.setAppState(Self.stateName(UIApplication.shared.applicationState))
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(appDidBecomeActive), name: UIApplication.didBecomeActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(appWillResignActive), name: UIApplication.willResignActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(appDidEnterBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)

        guard let webView = webView, let capacitorDelegate = webView.navigationDelegate else { return }
        let observer = WebContentTerminationObserver(wrapping: capacitorDelegate)
        terminationObserver = observer
        webView.navigationDelegate = observer
    }

    @objc private func appDidBecomeActive() { WebViewLifecycle.shared.setAppState("active") }
    @objc private func appWillResignActive() { WebViewLifecycle.shared.setAppState("inactive") }
    @objc private func appDidEnterBackground() { WebViewLifecycle.shared.setAppState("background") }

    private static func stateName(_ state: UIApplication.State) -> String {
        switch state {
        case .active: return "active"
        case .inactive: return "inactive"
        case .background: return "background"
        @unknown default: return "unknown"
        }
    }
}

/// Sits between the web view and Capacitor's `WebViewDelegationHandler`.
/// It implements only `webViewWebContentProcessDidTerminate`, recording it
/// and then calling Capacitor's own handler, which reloads the page exactly as
/// before. Every other navigation delegate method, including any that a future
/// Capacitor adds, reaches Capacitor's delegate through the Objective-C runtime:
/// WebKit asks `responds(to:)` when the delegate is set, and calls that aren't
/// implemented here are sent on by `forwardingTarget(for:)`.
final class WebContentTerminationObserver: NSObject {
    private let capacitorDelegate: WKNavigationDelegate

    init(wrapping capacitorDelegate: WKNavigationDelegate) {
        self.capacitorDelegate = capacitorDelegate
        super.init()
    }

    override func responds(to aSelector: Selector!) -> Bool {
        super.responds(to: aSelector) || capacitorDelegate.responds(to: aSelector)
    }

    override func forwardingTarget(for aSelector: Selector!) -> Any? {
        capacitorDelegate.responds(to: aSelector) ? capacitorDelegate : super.forwardingTarget(for: aSelector)
    }
}

extension WebContentTerminationObserver: WKNavigationDelegate {
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        WebViewLifecycle.shared.recordTermination()
        capacitorDelegate.webViewWebContentProcessDidTerminate?(webView)
    }
}

/// What the web layer needs to tell a web view reload from a cold start, and
/// in what state the app was when the web content process died. Plugin calls
/// arrive on Capacitor's bridge queue and the termination on the main thread,
/// so all state is behind a lock.
final class WebViewLifecycle: @unchecked Sendable {
    static let shared = WebViewLifecycle()

    /// A termination not yet handed to the web layer. Also saved, so one
    /// recorded just before the whole app is killed is still reported on the
    /// next launch (as `sameProcess: false`).
    private static let pendingTerminationKey = "tasklock.webview.pendingTermination"

    private let lock = NSLock()
    private var appState = "active"
    private var pageLoads = 0
    private var terminations = 0
    private var pendingTermination: [String: Any]?

    func setAppState(_ state: String) {
        lock.withLock { appState = state }
    }

    func recordTermination() {
        lock.withLock {
            terminations += 1
            let record: [String: Any] = [
                "at": Date().timeIntervalSince1970 * 1000,
                "appState": appState,
                "count": terminations,
            ]
            pendingTermination = record
            UserDefaults.standard.set(record, forKey: Self.pendingTerminationKey)
        }
    }

    /// Called once per page load by the web layer: counts the load and hands
    /// over (and clears) the pending termination, if any.
    func takeLoadInfo() -> [String: Any] {
        lock.withLock {
            pageLoads += 1
            var info: [String: Any] = ["pageLoad": pageLoads, "terminations": terminations]
            let saved = UserDefaults.standard.dictionary(forKey: Self.pendingTerminationKey)
            if var termination = pendingTermination ?? saved {
                termination["sameProcess"] = pendingTermination != nil
                info["termination"] = termination
            }
            pendingTermination = nil
            UserDefaults.standard.removeObject(forKey: Self.pendingTerminationKey)
            return info
        }
    }
}

/// Hands `WebViewLifecycle` to the web layer (src/native/webViewLifecycle.ts).
@objc(WebViewLifecyclePlugin)
public class WebViewLifecyclePlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "WebViewLifecyclePlugin"
    public let jsName = "WebViewLifecycle"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "getLoadInfo", returnType: CAPPluginReturnPromise),
    ]

    @objc func getLoadInfo(_ call: CAPPluginCall) {
        call.resolve(WebViewLifecycle.shared.takeLoadInfo())
    }
}
