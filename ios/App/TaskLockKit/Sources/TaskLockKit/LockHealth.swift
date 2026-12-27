import Foundation

/// Whether the lock did what the app last told iOS to do (roadmap P3-29). While
/// the app is closed the monitor extension puts shields on and lifts them; when
/// iOS never wakes it, apps stay open that should be locked, or stay locked
/// with nothing left to lift them, and nobody hears of it. The coordinator
/// reads both sides when the app comes to the front, before its own sync
/// repairs the shields, and reports the difference.
///
/// Nothing here talks to Screen Time: the coordinator passes in what it read.
public enum LockHealth {
    /// How long a change of the lock may take before it counts: a lock that was due to turn within this time is not judged.
    public static let grace: TimeInterval = 5 * 60

    /// One shield store against what it should be.
    public struct Reading: Equatable, Sendable {
        /// The store: `tasks`, `schedule` or `focus`.
        public var context: String
        public var shielding: Bool
        /// Whether the store should shield now, and whether it should have `grace` ago.
        public var wanted: Bool
        public var wantedBefore: Bool
        /// Apps are chosen for it. Without any, a lock that is not on is right.
        public var hasSelection: Bool

        public init(context: String, shielding: Bool, wanted: Bool, wantedBefore: Bool, hasSelection: Bool) {
            self.context = context
            self.shielding = shielding
            self.wanted = wanted
            self.wantedBefore = wantedBefore
            self.hasSelection = hasSelection
        }
    }

    public enum State: String, Equatable, Sendable {
        /// The apps should be locked and are not.
        case missing
        /// The apps are locked and nothing asks for it any more.
        case stuck
    }

    /// What is wrong with the store, or nil: it is right, or the lock turned too recently to say.
    public static func state(_ reading: Reading) -> State? {
        guard reading.wanted == reading.wantedBefore else { return nil }
        if reading.wanted, !reading.shielding, reading.hasSelection { return .missing }
        if !reading.wanted, reading.shielding { return .stuck }
        return nil
    }

    /// Whether the lock can be judged at `now`: not in the day's last minute, when the monitor already follows the next day.
    public static func judges(at now: Date, calendar: Calendar = .current) -> Bool {
        let time = calendar.dateComponents([.hour, .minute], from: now)
        return !(time.hour == 23 && time.minute == 59)
    }

    /// Whether a pass is running, or ended within `grace`: it pauses the task lock and the blocks, so neither is judged.
    public static func passRecent(_ pass: EmergencyPass?, now: Date) -> Bool {
        BlockerRules.emergencyActive(pass, nowMs: now.addingTimeInterval(-grace).timeIntervalSince1970 * 1000)
    }

    /// Which reports went out already, so a problem that is read again and again is counted once.
    public struct Reported: Equatable {
        private var keys = Set<String>()

        public init() {}

        /// True the first time these parts are asked about.
        public mutating func isNew(_ parts: String...) -> Bool {
            keys.insert(parts.joined(separator: "|")).inserted
        }
    }
}
