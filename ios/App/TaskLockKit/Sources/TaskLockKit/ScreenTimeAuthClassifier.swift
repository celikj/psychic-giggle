import Foundation

/// Turning a Screen Time authorization attempt into what the native
/// onboarding shows and reports (roadmap P2-04b3): a port of
/// `classifyAuthResult` and `authFailureMessage` in `src/lib/screenTimeAuth.ts`
/// (#27). `src/lib/__fixtures__/screen-time-auth.json`, generated from the
/// TypeScript module by `scripts/gen-onboarding-fixture.mjs`, holds both to the
/// same answers and the same English text.
///
/// The codes are `ScreenTimePlugin.authorizationErrorCode`'s, which are also
/// the `code` of `screen_time_auth_denied` / `_failed`: add codes, never rename.
public enum ScreenTimeAuthClassifier {
    /// The English recovery text for a failed request. `{appName}` comes from `AppBrand.displayName`.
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

    public static func deniedMessage(appName: String) -> String {
        "Screen Time access wasn't allowed, so \(appName) can't block apps yet. Tap “Try again” to allow it — if no prompt appears, check Settings › Screen Time."
    }

    /// - Parameters:
    ///   - approved: the request resolved (no error).
    ///   - errorCode: the code of a rejected request.
    ///   - statusAfter: the authorization status read right after the attempt.
    public static func classify(approved: Bool, errorCode: String?, statusAfter: ScreenTimeAuthorization?, appName: String) -> ScreenTimeAuthResult {
        if approved || statusAfter == .approved { return ScreenTimeAuthResult(outcome: .granted) }
        if errorCode == "canceled" {
            return ScreenTimeAuthResult(outcome: .denied, code: errorCode, message: deniedMessage(appName: appName))
        }
        // A rejection without a usable code and a denied status means the user said no.
        if errorCode == nil || errorCode == "unknown", statusAfter == .denied {
            return ScreenTimeAuthResult(outcome: .denied, code: errorCode ?? "none", message: deniedMessage(appName: appName))
        }
        if statusAfter == .unavailable {
            return ScreenTimeAuthResult(outcome: .unavailable, code: errorCode, message: failureMessage("unavailable", appName: appName))
        }
        return ScreenTimeAuthResult(outcome: .failed, code: errorCode ?? "unknown", message: failureMessage(errorCode, appName: appName))
    }
}
