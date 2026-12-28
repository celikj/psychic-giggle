import Foundation

public enum LockHealth {
    public static let grace: TimeInterval = 5 * 60

    public struct Reading: Equatable, Sendable {
        public var context: String
        public var shielding: Bool
        public var wanted: Bool
        public var wantedBefore: Bool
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
        case missing
        case stuck
    }

    public static func state(_ reading: Reading) -> State? {
        guard reading.wanted == reading.wantedBefore else { return nil }
        if reading.wanted, !reading.shielding, reading.hasSelection { return .missing }
        if !reading.wanted, reading.shielding { return .stuck }
        return nil
    }

    public static func judges(at now: Date, calendar: Calendar = .current) -> Bool {
        let time = calendar.dateComponents([.hour, .minute], from: now)
        return !(time.hour == 23 && time.minute == 59)
    }

    public static func passRecent(_ pass: EmergencyPass?, now: Date) -> Bool {
        BlockerRules.emergencyActive(pass, nowMs: now.addingTimeInterval(-grace).timeIntervalSince1970 * 1000)
    }

    public struct Reported: Equatable {
        private var keys = Set<String>()

        public init() {}

        public mutating func isNew(_ parts: String...) -> Bool {
            keys.insert(parts.joined(separator: "|")).inserted
        }
    }
}
