import Capacitor
import Foundation
import TaskLockKit

/// The web layer's end of the native onboarding bridge (roadmap P2-04b2):
/// `src/native/onboarding.ts` and `src/hooks/useOnboardingBridge.ts`.
///
/// - `ready()` is called once per page load, after the web layer listens for
///   `message`: it returns every message still unanswered, oldest first, and
///   from then on new messages arrive as `message` events.
/// - `reply({ seq, ok, started?, state?, error? })` answers one message.
///
/// The messages and their replies are described in `src/lib/onboardingBridge.ts`.
/// - `present({ mode })` and `isPresented()` show the native onboarding
///   and tell whether it is on screen (P2-04b4).
@objc(OnboardingPlugin)
public class OnboardingPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "OnboardingPlugin"
    public let jsName = "Onboarding"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "ready", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "reply", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "present", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "isPresented", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "complete", returnType: CAPPluginReturnPromise),
    ]

    static let messageEvent = "message"

    private var channel: OnboardingChannel { OnboardingChannel.shared }

    @objc func ready(_ call: CAPPluginCall) {
        let pending = channel.pageReady { [weak self] message in
            self?.notifyListeners(OnboardingPlugin.messageEvent, data: Self.object(message.json))
        }
        call.resolve(["messages": pending.map { Self.object($0.json) }])
    }

    /// `present({ mode })` shows the native onboarding (P2-04b4), once the web
    /// layer's backup check says a first run may start, or from Settings as a
    /// replay. Resolves `{ presented }`; one already on screen (a web view
    /// reload) stays and counts as presented.
    @objc func present(_ call: CAPPluginCall) {
        guard let mode = OnboardingMode(rawValue: call.getString("mode") ?? "") else {
            call.reject("mode must be first_run or replay")
            return
        }
        Task { @MainActor in
            if NativeOnboardingPresenter.isPresented {
                call.resolve(["presented": true])
                return
            }
            // Over the shell's root when it is up (P3-01), else over the web view as before.
            guard let presenter = NativeRouter.presenter(over: self.bridge?.viewController) else {
                call.resolve(["presented": false])
                return
            }
            NativeOnboardingPresenter.present(mode: mode, from: presenter) { shown in
                // Refused (nothing on screen): the web layer opens the React intro.
                call.resolve(["presented": shown])
            }
        }
    }

    /// Whether the native onboarding is on screen: after a web view reload the
    /// new page asks before its backup check, and holds its prompts back.
    @objc func isPresented(_ call: CAPPluginCall) {
        Task { @MainActor in
            // The routine builder that follows a first run counts too (P3-02b): the new page holds its prompts back for it.
            call.resolve(["presented": NativeOnboardingPresenter.isPresented || StarterPresenter.isPresented])
        }
    }

    /// `complete({ firstItem, firstItemKind?, tryNow })`: the React intro's first-run end, on iOS only the fallback when the native onboarding could not present (P3-02b). Carried out as the native onboarding's (`FirstRunFinish`); the web layer records the milestones itself. Resolves once `tl_onboarded` is written.
    @objc func complete(_ call: CAPPluginCall) {
        guard let firstItem = call.getString("firstItem"), ["typed", "suggestion", "none"].contains(firstItem),
              let tryNow = call.getString("tryNow"), ["started", "declined", "locked_by_item", "unavailable"].contains(tryNow) else {
            call.reject("firstItem and tryNow must be known values")
            return
        }
        let kind = call.getString("firstItemKind").flatMap { ["task", "daily"].contains($0) ? $0 : nil }
        Task { @MainActor in
            let next = FirstRunFinish.complete(.init(firstItem: firstItem, firstItemKind: kind, tryNow: tryNow))
            call.resolve()
            FirstRunFinish.follow(next)
        }
    }

    @objc func reply(_ call: CAPPluginCall) {
        guard let seq = call.getInt("seq"), let ok = call.getBool("ok") else {
            call.reject("Must provide seq and ok")
            return
        }
        let reply = OnboardingChannel.Reply(
            ok: ok, started: call.getBool("started"), state: call.getString("state"),
            endsAt: call.getDouble("endsAt"), error: call.getString("error")
        )
        call.resolve()
        // The onboarding screens act on replies on the main thread.
        DispatchQueue.main.async {
            self.channel.reply(seq: seq, reply)
        }
    }

    /// A message as the bridge hands it to JavaScript.
    static func object(_ members: [String: JSONValue]) -> [String: Any] {
        members.mapValues(value)
    }

    private static func value(_ json: JSONValue) -> Any {
        switch json {
        case .null: return NSNull()
        case .bool(let flag): return flag
        case .number(let number): return number
        case .string(let text): return text
        case .array(let values): return values.map(value)
        case .object(let members): return members.mapValues(value)
        }
    }
}
