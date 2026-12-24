import Foundation

// A scheduled block's break (roadmap P3-20, "vacation mode"): a block can be
// paused for a number of days, or until the user turns it back on. While it
// is on a break the block is not in its window for anything that reads one:
// the shield sync (`computeActiveSchedules`), the block screen's snapshot,
// the reminders and the DeviceActivity monitor (through the App Group's
// copy, `TaskLockShared.snoozedBlocksKey`). Deleting a block offers the break
// first; a block on a break shows until when, with a way to end it.
//
// Stored on the block itself, as `snoozedUntil` (an ISO 8601 instant, or
// `"forever"`), so a backup, a sync and an older build all carry it as they
// carry the block's other fields. An older build ignores it, and keeps it.

/// How long a block's break lasts, as stored in `ScheduledBlock.snoozedUntil`.
public enum ScheduleSnooze: Equatable, Hashable {
    /// The block resumes at this instant.
    case until(Date)
    /// The block stays paused until the user turns it back on.
    case forever

    /// The stored text of a break with no end.
    public static let foreverText = "forever"

    /// The stored text: `"forever"`, or the instant as `Date.toISOString()` writes it.
    public var storedText: String {
        switch self {
        case .forever: return ScheduleSnooze.foreverText
        case let .until(date): return BlockerRules.isoString(date)
        }
    }

    /// The break a stored text names; nil for text that is neither `"forever"` nor an instant (which is then no break at all).
    public init?(storedText: String) {
        if storedText == ScheduleSnooze.foreverText {
            self = .forever
        } else if let date = BlockerRules.date(fromISO: storedText) {
            self = .until(date)
        } else {
            return nil
        }
    }

    /// Whether the break still holds at `now`: a break with no end always does; a dated one until its instant.
    public func holds(at now: Date) -> Bool {
        switch self {
        case .forever: return true
        case let .until(date): return now < date
        }
    }
}

/// What the duration picker answers (`.days(n)` or `.forever`).
public enum SnoozeDuration: Equatable, Hashable {
    case days(Int)
    case forever

    /// The picker's day counts, one to fourteen.
    public static let dayChoices = Array(1...14)
    /// What the picker starts on.
    public static let standard = SnoozeDuration.days(3)

    /// The break this duration starts at `now`: `days` whole days of 24 hours from now, to the minute (so the row's "until" reads as a time the user saw), or one with no end.
    public func snooze(from now: Date) -> ScheduleSnooze {
        switch self {
        case .forever:
            return .forever
        case let .days(count):
            let days = min(max(count, 1), SnoozeDuration.dayChoices.last ?? 14)
            let end = now.addingTimeInterval(TimeInterval(days) * 24 * 60 * 60)
            // Down to the whole minute: the seconds of the tap are not part of what the user chose.
            let minute = (end.timeIntervalSince1970 / 60).rounded(.down) * 60
            return .until(Date(timeIntervalSince1970: minute))
        }
    }
}

extension ScheduledBlock {
    /// The block's break as it reads: nil when it has none, or when what is stored is not one.
    public var snooze: ScheduleSnooze? {
        snoozedUntil.flatMap(ScheduleSnooze.init(storedText:))
    }

    /// Whether the block is on a break at `now`.
    public func isSnoozed(at now: Date) -> Bool {
        snooze?.holds(at: now) ?? false
    }
}

/// The break's rules over the list of blocks.
public enum ScheduleSnoozeRules {
    /// The blocks that may be in their window at `now`: every block not on a break.
    public static func awake(_ blocks: [ScheduledBlock], now: Date) -> [ScheduledBlock] {
        blocks.filter { !$0.isSnoozed(at: now) }
    }

    /// Whether a block's DeviceActivity schedules are registered at all: an enabled block whose break, if any, has an end. A break with no end is as a switched-off block, so it holds none of the app's activity slots; a dated one stays registered and the monitor holds it back until its end (`monitorSnoozes`), so the block resumes on time without the app being opened.
    public static func registers(_ block: ScheduledBlock) -> Bool {
        block.enabled && block.snooze != .forever
    }

    /// What the monitor reads from the App Group (`TaskLockShared.snoozedBlocksKey`): per block id, the epoch seconds its break ends at. Only dated breaks still holding at `now`: a block with no break, a break that is over and a break with no end (whose block is not registered) are left out.
    public static func monitorSnoozes(_ blocks: [ScheduledBlock], now: Date) -> [String: Double] {
        var out: [String: Double] = [:]
        for block in blocks {
            guard case let .until(end)? = block.snooze, now < end else { continue }
            out[block.id] = end.timeIntervalSince1970
        }
        return out
    }

    /// One-shot windows for the breaks that end inside their block's window: from the break's end to the window's end. The window's own start came while the break held and shielded nothing, and nothing else fires before the next day's, so without these the rest of that window stays open unless the app is opened. Armed with the calendar's windows, which the monitor treats alike; a rest shorter than iOS's 15 minutes cannot be.
    public static func resumeWindows(_ blocks: [ScheduledBlock], now: Date, timeZone: TimeZone = .current) -> [CalendarWindow] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return blocks.compactMap { block in
            guard block.enabled, case let .until(resume)? = block.snooze, now < resume,
                  let startMinutes = TaskRules.minutes(block.startTime), let endMinutes = TaskRules.minutes(block.endTime) else { return nil }
            let resumeDay = calendar.startOfDay(for: resume)
            // The window of the day the break ends on, or the day before's when it crosses midnight.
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

    /// The block with `snooze` as its break, or with none (nil): the stored text written, and any value of the field this build could not read dropped, since the user's choice replaces it.
    public static func snoozed(_ block: ScheduledBlock, _ snooze: ScheduleSnooze?) -> ScheduledBlock {
        var copy = block
        copy.snoozedUntil = snooze?.storedText
        copy.unknownFields.removeValue(forKey: "snoozedUntil")
        return copy
    }

    /// The `action` of `scheduled_block_changed` for a break started or ended.
    public static func eventAction(_ snooze: ScheduleSnooze?) -> String {
        snooze == nil ? "unsnoozed" : "snoozed"
    }
}
