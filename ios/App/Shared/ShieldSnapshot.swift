import Foundation

/// The block screen's view of the app, as the app last wrote it (the kit's
/// `ShieldSnapshotBuilder`, the port of the web build's
/// src/lib/shieldSnapshot.ts, builds it; the App target's `ShieldCoordinator`
/// stores it in the App Group, P3-04b). The ShieldConfig extension reads it
/// to say why apps are locked, what's left, when it ends, and how the shield
/// should look. The widget reads the same items to offer the next one's
/// "mark done" button (P1-05), so both name the same item.
///
/// Compiled into the app, the ShieldConfig extension and the widget. It
/// deliberately imports nothing but Foundation: the widget must stay free of
/// Screen Time code (PR #18), and this file carries no logic, only data.
///
/// Format rules, shared with the kit's `ShieldSnapshotBuilder` (its port):
/// `ShieldSnapshotTests` decodes what the builder writes through the
/// property names below and holds it to the golden snapshot:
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
        /// The to-do's or daily's id, so the widget can say which item its
        /// "mark done" button was tapped for. Absent from a snapshot written
        /// before the button existed: the widget then shows no button.
        let id: String?
        /// True for a daily that needs a barcode scan to check off. The
        /// widget never completes those: its button opens the app's scanner.
        let proof: Bool?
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
        guard ShieldSnapshot.decode(data) != nil, let store = defaults else { return false }
        store.set(data, forKey: ShieldSnapshot.storageKey)
        return true
    }
}
