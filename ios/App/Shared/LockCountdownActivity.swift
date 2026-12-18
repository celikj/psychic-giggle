#if canImport(ActivityKit)
import ActivityKit
import Foundation

/// The Live Activity of a countdown the app runs: a focus session, or an
/// emergency pass, on the Lock Screen and in the Dynamic Island until it ends.
///
/// Shared by the App target, which starts, updates and ends it
/// (`LockCountdownDriver`), and the widget extension, which draws it
/// (`LockCountdownLiveActivity`). Only those two targets compile this file:
/// the Screen Time extensions have no Live Activity.
///
/// The content is the kind and the end, nothing the user typed (no task
/// title, no app name), so the Lock Screen shows nothing private.
struct LockCountdownAttributes: ActivityAttributes {
    enum Kind: String, Codable, Hashable {
        /// A focus session: the focus apps stay blocked until `endsAt`.
        case focus
        /// An emergency pass: the apps lock again at `endsAt`.
        case emergencyPass
    }

    struct ContentState: Codable, Hashable {
        var kind: Kind
        var endsAt: Date
    }
}
#endif
