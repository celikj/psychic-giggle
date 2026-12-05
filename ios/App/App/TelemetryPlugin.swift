import Aptabase
import Capacitor
import Foundation
import TaskLockKit

/// The Aptabase SDK as a sink of `Telemetry` (roadmap P2-08a). It receives
/// events that already carry everything they go out with, so it adds nothing
/// but its own session id and the system properties Aptabase asks every SDK
/// for (locale, OS and device model, app version, a debug flag).
///
/// One SDK per process, started once by `Telemetry.configure` on the main
/// thread, as the SDK asks. The tracking mode is given explicitly: left to
/// the environment it would follow the Xcode configuration, and the web
/// layer's rule is that only a Vite dev build is debug.
///
/// The web SDK sent each event as it happened. This one batches on a timer,
/// 60 seconds in a release build by default; five keeps a kill from losing
/// much without a request per event. It also flushes when the app enters the
/// background.
final class AptabaseSink: TelemetrySink {
    private static let flushIntervalSeconds = 5.0

    let name = "aptabase"

    func start(_ config: Telemetry.Config) -> Bool {
        guard config.hasAptabaseKey else { return false }
        Aptabase.shared.initialize(
            appKey: config.aptabaseKey,
            with: InitOptions(
                flushInterval: NSNumber(value: Self.flushIntervalSeconds),
                trackingMode: config.isDebug ? .asDebug : .asRelease,
                appVersion: config.appVersion
            )
        )
        return true
    }

    func track(event: String, props: [String: TelemetryProp]) {
        Aptabase.shared.trackEvent(event, with: props.mapValues(\.anyValue))
    }
}

/// The web layer's way to native telemetry (`src/native/telemetry.ts`), for
/// as long as both layers exist: the web layer hands over the keys and the
/// build context once per page load, and forwards what it is asked to track.
///
/// Calls arrive on Capacitor's serial bridge queue and are carried out on the
/// main thread, in the order they arrived. An event name that is not in
/// `TelemetryEvent` is refused rather than passed on, so a typo can't create
/// a stray event in the dashboards.
@objc(TelemetryPlugin)
public class TelemetryPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "TelemetryPlugin"
    public let jsName = "Telemetry"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "configure", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "track", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "trackOnce", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "setPlan", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "identify", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "setPersonProperties", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getInstallWeek", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "rememberFirstLocking", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "firstShieldProps", returnType: CAPPluginReturnPromise),
    ]

    private var telemetry: Telemetry { Telemetry.shared }

    /// `{ aptabaseKey, isDebug, appVersion, postHogKey, postHogHost?, context }` → `{ enabled }`,
    /// false in a build that sends nothing.
    @objc func configure(_ call: CAPPluginCall) {
        guard let aptabaseKey = call.getString("aptabaseKey"),
              let isDebug = call.getBool("isDebug"),
              let appVersion = call.getString("appVersion"),
              let postHogKey = call.getString("postHogKey") else {
            call.reject("Must provide aptabaseKey, isDebug, appVersion and postHogKey")
            return
        }
        let context = call.getObject("context") ?? [:]
        let config = Telemetry.Config(
            aptabaseKey: aptabaseKey,
            isDebug: isDebug,
            appVersion: appVersion,
            postHogKey: postHogKey,
            postHogHost: call.getString("postHogHost") ?? PostHogClient.defaultHost,
            context: TelemetryContext(
                build: context["build"] as? String ?? "unknown",
                iosMajor: context["ios_major"] as? String ?? "unknown",
                distribution: TelemetryDistribution.named(context["distribution"] as? String ?? "unknown")
            )
        )
        onMainThread {
            call.resolve(["enabled": self.telemetry.configure(config)])
        }
    }

    /// `{ event, props? }`: the event's own properties.
    @objc func track(_ call: CAPPluginCall) {
        guard let event = event(of: call) else { return }
        let props = Self.props(call.getObject("props"))
        onMainThread {
            self.telemetry.track(event, props)
            call.resolve()
        }
    }

    /// `{ event, props? }` → `{ sent }`: false when the event had been sent on this install already.
    @objc func trackOnce(_ call: CAPPluginCall) {
        guard let event = event(of: call) else { return }
        let props = Self.props(call.getObject("props"))
        onMainThread {
            call.resolve(["sent": self.telemetry.trackOnce(event, props)])
        }
    }

    /// `{ plan }`: `free`, `trial`, `premium` or `unknown`.
    @objc func setPlan(_ call: CAPPluginCall) {
        guard let name = call.getString("plan"), let plan = TelemetryPlan(rawValue: name) else {
            call.reject("Must provide a plan of free, trial, premium or unknown")
            return
        }
        onMainThread {
            self.telemetry.setPlan(plan)
            call.resolve()
        }
    }

    /// `{ id }`: RevenueCat's anonymous app user ID. Anything else is ignored there too.
    @objc func identify(_ call: CAPPluginCall) {
        let id = call.getString("id")
        onMainThread {
            self.telemetry.identify(revenueCatAppUserId: id)
            call.resolve()
        }
    }

    /// `{ props, once }`.
    @objc func setPersonProperties(_ call: CAPPluginCall) {
        let once = call.getBool("once") ?? false
        let props = (call.getObject("props") ?? [:]).compactMapValues { $0 as? String }
        onMainThread {
            self.telemetry.setPersonProperties(props, once: once)
            call.resolve()
        }
    }

    /// → `{ week }`: `2026-W49`, `pre` or `unknown`, for RevenueCat's `tl_install_week`.
    @objc func getInstallWeek(_ call: CAPPluginCall) {
        onMainThread {
            call.resolve(["week": self.telemetry.installWeek])
        }
    }

    /// `{ userSet }`: records the install's first locking item, once.
    @objc func rememberFirstLocking(_ call: CAPPluginCall) {
        guard let userSet = call.getBool("userSet") else {
            call.reject("Must provide userSet")
            return
        }
        onMainThread {
            self.telemetry.rememberFirstLocking(userSet: userSet)
            call.resolve()
        }
    }

    /// `{ context, tryNow }` → `{ props }` for `first_shield_applied`; `user_set` is left out when it is not on record.
    @objc func firstShieldProps(_ call: CAPPluginCall) {
        guard let context = call.getString("context"), let tryNow = call.getBool("tryNow") else {
            call.reject("Must provide context and tryNow")
            return
        }
        onMainThread {
            var props: [String: Any] = [:]
            for (key, value) in self.telemetry.firstShieldProps(context: context, tryNow: tryNow) {
                if let value { props[key] = value.anyValue }
            }
            call.resolve(["props": props])
        }
    }

    // MARK: Helpers

    private func event(of call: CAPPluginCall) -> TelemetryEvent? {
        guard let name = call.getString("event") else {
            call.reject("Must provide an event")
            return nil
        }
        guard let event = TelemetryEvent(rawValue: name) else {
            call.reject("Unknown event: \(name)")
            return nil
        }
        return event
    }

    /// The properties of a call as `Telemetry` takes them: text, a number or a boolean; anything else is an absent value.
    private static func props(_ object: [String: Any]?) -> [String: TelemetryProp?] {
        (object ?? [:]).mapValues { value in
            switch value {
            case let number as NSNumber:
                if CFGetTypeID(number) == CFBooleanGetTypeID() { return .bool(number.boolValue) }
                return .number(number.doubleValue)
            case let text as String:
                return .string(text)
            default:
                return nil
            }
        }
    }

    private func onMainThread(_ work: @escaping () -> Void) {
        DispatchQueue.main.async(execute: work)
    }
}
