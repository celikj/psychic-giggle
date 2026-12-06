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
/// Nothing sends any until the native onboarding screens land (P2-04b3).
@objc(OnboardingPlugin)
public class OnboardingPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "OnboardingPlugin"
    public let jsName = "Onboarding"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "ready", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "reply", returnType: CAPPluginReturnPromise),
    ]

    static let messageEvent = "message"

    private var channel: OnboardingChannel { OnboardingChannel.shared }

    @objc func ready(_ call: CAPPluginCall) {
        let pending = channel.pageReady { [weak self] message in
            self?.notifyListeners(OnboardingPlugin.messageEvent, data: Self.object(message.json))
        }
        call.resolve(["messages": pending.map { Self.object($0.json) }])
    }

    @objc func reply(_ call: CAPPluginCall) {
        guard let seq = call.getInt("seq"), let ok = call.getBool("ok") else {
            call.reject("Must provide seq and ok")
            return
        }
        let reply = OnboardingChannel.Reply(ok: ok, started: call.getBool("started"), state: call.getString("state"), error: call.getString("error"))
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
