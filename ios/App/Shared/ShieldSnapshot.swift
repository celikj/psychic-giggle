import Foundation

/// The block screen's view of the app, as the web layer last wrote it
/// (src/lib/shieldSnapshot.ts builds it; ScreenTimePlugin.updateShieldState
/// stores it in the App Group). The ShieldConfig extension reads it to say why
/// apps are locked, what's left, when it ends, and how the shield should look.
///
/// Compiled into the app and the ShieldConfig extension only. Foundation-only
/// on purpose, like TaskLockShared.swift: no Screen Time import here.
///
/// Format rules, shared with src/lib/shieldSnapshot.ts (whose tests check the
/// property names below against the JSON the app writes):
/// - Every property is optional. The app and its extensions ship together, so
///   the one mismatch that happens in the field is an OLDER snapshot (or none,
///   right after an update) read by this NEWER code. Missing fields mean "not
///   known", never an error.
/// - New fields are added as optionals without bumping `v`.
/// - A breaking change bumps `v`; this reader must then keep reading every
///   older version. A snapshot newer than `supportedVersion` is ignored.
struct ShieldSnapshot: Decodable {
    static let storageKey = "tasklock.shieldState"
    static let supportedVersion = 1

    struct Item: Decodable {
        /// The user's own text: shown on the shield, never logged.
        let title: String?
        /// "HH:MM" a timed locking daily starts locking at; nil = all day.
        let from: String?
    }

    struct Day: Decodable {
        let items: [Item]?
        let streak: Int?
    }

    struct Schedule: Decodable {
        let label: String?
        let start: String?
        let end: String?
        /// Weekdays the block starts on, 0 = Sunday (JS convention).
        let days: [Int]?
    }

    struct Style: Decodable {
        let theme: String?
        let message: String?
    }

    let v: Int?
    let writtenAt: String?
    /// Keyed by local YYYY-MM-DD.
    let days: [String: Day]?
    /// Epoch milliseconds.
    let focusEndsAt: Double?
    let schedules: [Schedule]?
    let strict: Bool?
    /// Premium look (decision D4), already gated by the app: nil = default.
    let style: Style?

    /// Decodes `data`, or nil if it isn't a snapshot this code can read.
    static func decode(_ data: Data) -> ShieldSnapshot? {
        guard let snapshot = try? JSONDecoder().decode(ShieldSnapshot.self, from: data) else { return nil }
        guard let version = snapshot.v, version >= 1, version <= supportedVersion else { return nil }
        return snapshot
    }
}

extension TaskLockShared {
    static func loadShieldSnapshot() -> ShieldSnapshot? {
        guard let data = defaults?.data(forKey: ShieldSnapshot.storageKey) else { return nil }
        return ShieldSnapshot.decode(data)
    }

    /// Stores the app's JSON as-is, but only if it decodes, so a bad write can
    /// never replace a good snapshot. Returns whether it was stored.
    @discardableResult
    static func saveShieldSnapshot(json: String) -> Bool {
        let data = Data(json.utf8)
        guard ShieldSnapshot.decode(data) != nil, let defaults = defaults else { return false }
        defaults.set(data, forKey: ShieldSnapshot.storageKey)
        return true
    }
}
