import Foundation

public enum ScreenTimeAuthClassifier {
    public static func failureMessage(_ code: String?, appName: String) -> String {
        switch code {
        case "noPasscode":
            return "Apple requires a device passcode before granting Screen Time access. Set one in Settings › Face ID & Passcode, then try again."
        case "unauthorized":
            return "Screen Time hasn't authorized \(appName) on this device. Tap “Try again”, or check Settings › Screen Time."
        case "restricted":
            return "Screen Time access is restricted on this device, for example by a parent or a device management profile."
        case "conflict":
            return "Screen Time is already being managed by another app or by Family Sharing on this device."
        case "invalidAccountType":
            return "Screen Time access needs you to be signed in to iCloud. Check Settings › [your name], then try again."
        case "network":
            return "Couldn't reach Apple to confirm Screen Time access. Check your connection and try again."
        case "unavailable":
            return "Screen Time isn't available on this device right now. Please try again later."
        default:
            return "Something went wrong while asking for Screen Time access. Please try again."
        }
    }

    public static func failureMessageKey(_ code: String?) -> String {
        switch code {
        case "noPasscode": return "apple.requires.a.device.passcode.before.granting"
        case "unauthorized": return "screen.time.hasn.t.authorized.on.this"
        case "restricted": return "screen.time.access.is.restricted.on.this"
        case "conflict": return "screen.time.is.already.being.managed.by"
        case "invalidAccountType": return "screen.time.access.needs.you.to.be"
        case "network": return "couldn.t.reach.apple.to.confirm.screen"
        case "unavailable": return "screen.time.isn.t.available.on.this"
        default: return "something.went.wrong.while.asking.for.screen"
        }
    }

    public static let deniedMessageKey = "screen.time.access.wasn.t.allowed.so"

    public static func messageKey(for result: ScreenTimeAuthResult) -> String? {
        switch result.outcome {
        case .granted: return nil
        case .denied: return deniedMessageKey
        case .unavailable: return failureMessageKey("unavailable")
        case .failed: return failureMessageKey(result.code)
        }
    }

    public static func deniedMessage(appName: String) -> String {
        "Screen Time access wasn't allowed, so \(appName) can't block apps yet. Tap “Try again” to allow it. If no prompt appears, check Settings › Screen Time."
    }

    public static func deniedResult(appName: String) -> ScreenTimeAuthResult {
        ScreenTimeAuthResult(outcome: .denied, code: "none", message: deniedMessage(appName: appName))
    }

    public static func classify(approved: Bool, errorCode: String?, statusAfter: ScreenTimeAuthorization?, appName: String) -> ScreenTimeAuthResult {
        if approved || statusAfter == .approved { return ScreenTimeAuthResult(outcome: .granted) }
        if errorCode == "canceled" {
            return ScreenTimeAuthResult(outcome: .denied, code: errorCode, message: deniedMessage(appName: appName))
        }
        if errorCode == nil || errorCode == "unknown", statusAfter == .denied {
            return ScreenTimeAuthResult(outcome: .denied, code: errorCode ?? "none", message: deniedMessage(appName: appName))
        }
        if statusAfter == .unavailable {
            return ScreenTimeAuthResult(outcome: .unavailable, code: errorCode, message: failureMessage("unavailable", appName: appName))
        }
        return ScreenTimeAuthResult(outcome: .failed, code: errorCode ?? "unknown", message: failureMessage(errorCode, appName: appName))
    }
}
