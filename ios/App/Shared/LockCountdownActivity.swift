#if canImport(ActivityKit)
import ActivityKit
import Foundation

struct LockCountdownAttributes: ActivityAttributes {
    enum Kind: String, Codable, Hashable {
        case focus
        case emergencyPass
    }

    struct ContentState: Codable, Hashable {
        var kind: Kind
        var endsAt: Date
    }
}
#endif
