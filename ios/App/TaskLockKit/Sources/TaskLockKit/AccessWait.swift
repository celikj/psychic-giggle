import Foundation

public enum AccessWait {
    public enum Stage: Equatable, Sendable {
        case opening
        case preparing
        case long
        case answered
    }

    public static let preparingAfter: TimeInterval = 3
    public static let longAfter: TimeInterval = 12
    public static let pointSeconds: TimeInterval = 4

    static let cycle: TimeInterval = 2.4
    static let turnStart: TimeInterval = 1.2
    static let turnSeconds: TimeInterval = 0.6
    static let partLag = 0.7

    public static func stage(after seconds: TimeInterval, returned: Bool) -> Stage {
        if returned { return .answered }
        if seconds < preparingAfter { return .opening }
        return seconds < longAfter ? .preparing : .long
    }

    public static func glow(at seconds: TimeInterval, part: Int) -> Double {
        guard seconds > 0 else { return 0 }
        let wave = sin(2 * .pi * seconds / cycle - Double(part) * partLag)
        return wave > 0 ? wave * wave : 0
    }

    public static func turn(at seconds: TimeInterval) -> Double {
        guard seconds > 0 else { return 0 }
        let phase = seconds.truncatingRemainder(dividingBy: cycle)
        let share = min(1, max(0, (phase - turnStart) / turnSeconds))
        return 180 * share * share * (3 - 2 * share)
    }

    public static func point(at seconds: TimeInterval, of count: Int) -> Int {
        guard count > 0, seconds > 0 else { return 0 }
        return Int(seconds / pointSeconds) % count
    }
}
