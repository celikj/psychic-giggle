import Foundation

public enum ScheduleSnooze: Equatable, Hashable {
    case until(Date)
    case forever

    public static let foreverText = "forever"

    public var storedText: String {
        switch self {
        case .forever: return ScheduleSnooze.foreverText
        case let .until(date): return BlockerRules.isoString(date)
        }
    }

    public init?(storedText: String) {
        if storedText == ScheduleSnooze.foreverText {
            self = .forever
        } else if let date = BlockerRules.date(fromISO: storedText) {
            self = .until(date)
        } else {
            return nil
        }
    }

    public func holds(at now: Date) -> Bool {
        switch self {
        case .forever: return true
        case let .until(date): return now < date
        }
    }
}

public enum SnoozeDuration: Equatable, Hashable {
    case days(Int)
    case forever

    public static let dayChoices = Array(1...14)
    public static let standard = SnoozeDuration.days(3)

    public func snooze(from now: Date) -> ScheduleSnooze {
        switch self {
        case .forever:
            return .forever
        case let .days(count):
            let days = min(max(count, 1), SnoozeDuration.dayChoices.last ?? 14)
            let end = now.addingTimeInterval(TimeInterval(days) * 24 * 60 * 60)
            let minute = (end.timeIntervalSince1970 / 60).rounded(.down) * 60
            return .until(Date(timeIntervalSince1970: minute))
        }
    }
}

extension ScheduledBlock {
    public var snooze: ScheduleSnooze? {
        snoozedUntil.flatMap(ScheduleSnooze.init(storedText:))
    }

    public func isSnoozed(at now: Date) -> Bool {
        snooze?.holds(at: now) ?? false
    }
}

public enum ScheduleSnoozeRules {
    public static func awake(_ blocks: [ScheduledBlock], now: Date) -> [ScheduledBlock] {
        blocks.filter { !$0.isSnoozed(at: now) }
    }

    public static func registers(_ block: ScheduledBlock) -> Bool {
        block.enabled && block.snooze != .forever
    }

    public static func monitorSnoozes(_ blocks: [ScheduledBlock], now: Date) -> [String: Double] {
        var out: [String: Double] = [:]
        for block in blocks {
            guard case let .until(end)? = block.snooze, now < end else { continue }
            out[block.id] = end.timeIntervalSince1970
        }
        return out
    }

    public static func resumeWindows(_ blocks: [ScheduledBlock], now: Date, timeZone: TimeZone = .current) -> [CalendarWindow] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return blocks.compactMap { block in
            guard block.enabled, case let .until(resume)? = block.snooze, now < resume,
                  let startMinutes = TaskRules.minutes(block.startTime), let endMinutes = TaskRules.minutes(block.endTime) else { return nil }
            let resumeDay = calendar.startOfDay(for: resume)
            for back in 0...1 {
                guard let day = calendar.date(byAdding: .day, value: -back, to: resumeDay),
                      block.days.contains(TasksFormat.weekday(day, timeZone: timeZone)),
                      let start = calendar.date(bySettingHour: Int(startMinutes) / 60, minute: Int(startMinutes) % 60, second: 0, of: day),
                      let endDay = calendar.date(byAdding: .day, value: endMinutes > startMinutes ? 0 : 1, to: day),
                      let end = calendar.date(bySettingHour: Int(endMinutes) / 60, minute: Int(endMinutes) % 60, second: 0, of: endDay),
                      start < resume, resume < end,
                      end.timeIntervalSince(resume) >= CalendarRules.minimumMinutes * 60 else { continue }
                return CalendarWindow(
                    id: "resume." + CalendarRules.windowId(block.id, resume, end),
                    start: BlockerRules.isoString(resume),
                    end: BlockerRules.isoString(end)
                )
            }
            return nil
        }
    }

    public static func snoozed(_ block: ScheduledBlock, _ snooze: ScheduleSnooze?) -> ScheduledBlock {
        var copy = block
        copy.snoozedUntil = snooze?.storedText
        copy.unknownFields.removeValue(forKey: "snoozedUntil")
        return copy
    }

    public static func eventAction(_ snooze: ScheduleSnooze?) -> String {
        snooze == nil ? "unsnoozed" : "snoozed"
    }
}
