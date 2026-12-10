import Foundation

// The task reminders' rules (roadmap P3-06): a port of `src/hooks/useNotifications.ts`
// over the lead and quiet-hours arithmetic of `src/lib/notificationTimes.ts`
// and the id hash of `src/lib/reminderHash.ts`. The React hook was the only
// scheduler until P3-06, through Capacitor's Local Notifications plugin;
// `ReminderScheduler` (ReminderScheduler.swift) now makes the device match
// what these rules plan, over a protocol in front of `UNUserNotificationCenter`
// that the App target answers. Nothing the user sees changes: the same
// notifications, with the same identifiers, the same text keys and the same
// times.
//
// `src/lib/__fixtures__/settings.json` is a frozen snapshot of what the web
// build answered, which the XCTest suite alone reads: `TrialReminderTests`
// holds this port to it. Change a rule and its cases in the fixture together.

/// What a reminder says, before the catalog: fixed when the request is planned, so the scheduler can be tested without the app's strings.
public enum ReminderMessage: Equatable {
    /// The heads-up before a timed locking daily: the title names the real lead, the body the lock time.
    case lead(emoji: String, title: String, leadMinutes: Int, time: String)
    /// Tonight's nudge while locking items are still open.
    case eveningNudge
    /// The emergency pass ran out and the apps lock again.
    case emergencyPassEnded
}

/// A notification's text.
public struct ReminderContent: Equatable, Sendable {
    public let title: String
    public let body: String

    public init(title: String, body: String) {
        self.title = title
        self.body = body
    }
}

/// When a reminder fires.
public enum ReminderTrigger: Equatable {
    /// Every week: `weekday` is 1 for Sunday to 7 for Saturday, as `DateComponents.weekday` counts it (the web's weekday 0 is Sunday, so Sunday is 1).
    case weekly(weekday: Int, hour: Int, minute: Int)
    /// Once, at a date.
    case at(Date)
}

/// One reminder to schedule: its identifier, what it says and when it fires.
public struct ReminderRequest: Equatable {
    /// The identifier as text, the web layer's scheme: `String(hashId(id) * 10 + shifted)`, or one of the two fixed ones.
    public let identifier: String
    public let message: ReminderMessage
    public let trigger: ReminderTrigger

    public init(identifier: String, message: ReminderMessage, trigger: ReminderTrigger) {
        self.identifier = identifier
        self.message = message
        self.trigger = trigger
    }
}

public enum ReminderRules {
    // MARK: Constants

    /// `REMINDER_LEAD_MINUTES`: the heads-up fires this long before the lock.
    public static let leadMinutes = 15
    /// `QUIET_HOURS_START`: no reminder is scheduled from minute 0 ...
    public static let quietHoursStart = 0
    /// ... `QUIET_HOURS_END` ... to minute 29 of the day, local time.
    public static let quietHoursEnd = 30
    private static let dayMinutes = 24 * 60

    /// `EVENING_NUDGE_ID`: the fixed identifier of tonight's "still locked" nudge, at most one ever pending.
    public static let eveningNudgeId = "2000000000"
    /// `EMERGENCY_END_ID`: the fixed identifier of the "emergency pass ended" note.
    public static let emergencyEndId = "2000000001"
    /// The nudge's hour: 20:00, so never inside the quiet hours.
    public static let eveningNudgeHour = 20

    // MARK: The id hash

    /// `hashId`: a deterministic 0...99,999,999 id from a daily's uuid, so re-syncing reschedules the same slot instead of piling up duplicates. The web's FNV-1a over the UTF-16 code units, exactly: the basis is read as an int32 at the first step, every multiply wraps at 32 bits (`Math.imul`), and the id is the absolute value modulo 100,000,000.
    public static func hashId(_ id: String) -> Int {
        let units = Array(id.utf16)
        guard !units.isEmpty else { return Int(2_166_136_261 % 100_000_000) }
        var h = Int32(truncatingIfNeeded: 2_166_136_261)
        for unit in units {
            h ^= Int32(unit)
            h = Int32(truncatingIfNeeded: Int64(h) * 16_777_619)
        }
        return Int(abs(Int(h))) % 100_000_000
    }

    /// The identifier of the lead reminder of a daily on a day `shifted` (0 is Sunday): `hashId(id) * 10 + shifted`, below 1,000,000,000.
    public static func leadIdentifier(dailyId: String, shifted: Int) -> String {
        String(hashId(dailyId) * 10 + shifted)
    }

    // MARK: The lead reminder

    /// `LeadReminder`: when the heads-up for a locking daily fires.
    public struct Lead: Equatable {
        /// Local minute of the day (0...1439).
        public let minuteOfDay: Int
        /// -1 when it fires the day before the daily's own: the evening before a lock just after midnight.
        public let dayOffset: Int
        /// Minutes from the reminder to the lock: `leadMinutes`, or more when the reminder was moved out of the quiet hours; the title states it.
        public let leadMinutes: Int
    }

    /// `computeLeadReminder`. Nil for a time that does not read as whole minutes (`timeToMinutes` is NaN there, and the web layer then planned a request no center could add); a daily with such a time gets no reminder.
    public static func leadReminder(for time: String) -> Lead? {
        guard let lock = TaskRules.minutes(time), let lockMinutes = Int(exactly: lock) else { return nil }
        let nominal = lockMinutes - leadMinutes
        if !isQuietHour(minuteOfDay: nominal) {
            return Lead(minuteOfDay: nominal < 0 ? nominal + dayMinutes : nominal, dayOffset: nominal < 0 ? -1 : 0, leadMinutes: leadMinutes)
        }
        // The quiet hours start at midnight, so a nominal lead inside them is on the lock's own day, and the moved one is always the evening before.
        let moved = quietHoursStart - leadMinutes
        return Lead(minuteOfDay: moved < 0 ? moved + dayMinutes : moved, dayOffset: moved < 0 ? -1 : 0, leadMinutes: lockMinutes - moved)
    }

    // MARK: The quiet hours

    /// `isQuietHour`: minute 0 to 29 of the day.
    public static func isQuietHour(minuteOfDay: Int) -> Bool {
        minuteOfDay >= quietHoursStart && minuteOfDay < quietHoursEnd
    }

    /// `deferOutOfQuietHours`: a time inside the quiet hours is moved to their end (00:30 the same local day), any other time is returned as it is.
    public static func deferOutOfQuietHours(_ at: Date, timeZone: TimeZone = .current) -> Date {
        guard isQuietHour(minuteOfDay: TasksFormat.minutesOfDay(at, timeZone: timeZone)) else { return at }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        var parts = calendar.dateComponents([.year, .month, .day], from: at)
        parts.hour = quietHoursEnd / 60
        parts.minute = quietHoursEnd % 60
        parts.second = 0
        return calendar.date(from: parts) ?? at
    }

    // MARK: The cancel rule

    /// The pending identifiers the sync cancels: the web layer's own scheme, an integer from 0 up to but not including 2,100,000,000 as text (`TrialReminder.isWebReminderId`). Native's, the day-5 reminder (`"3000000000"`) among them, stay.
    public static func webOwnedIdentifiers(_ pending: [String]) -> [String] {
        pending.filter { text in
            guard let id = Double(text) else { return false }
            return TrialReminder.isWebReminderId(id)
        }
    }

    // MARK: The plan

    /// What the plan is made of, all read at one moment.
    public struct Input {
        public var dailies: [Daily]
        /// Some locking item still gates apps today (`!allLockingDone`), as `TaskRules.lockState` says it.
        public var hasOpenLockTonight: Bool
        /// `tl_emergency_pass`'s `expiresAt`, epoch milliseconds, when a pass was used.
        public var emergencyPassExpiresAt: Double?
        public var now: Date
        public var timeZone: TimeZone

        public init(dailies: [Daily], hasOpenLockTonight: Bool, emergencyPassExpiresAt: Double?, now: Date, timeZone: TimeZone = .current) {
            self.dailies = dailies
            self.hasOpenLockTonight = hasOpenLockTonight
            self.emergencyPassExpiresAt = emergencyPassExpiresAt
            self.now = now
            self.timeZone = timeZone
        }
    }

    /// `resync`'s list, in its order: a weekly reminder before each timed locking daily on each of its days (never inside the quiet hours: a lead that would land there is moved to the evening before, and says the real lead), tonight's nudge at 20:00 while that is still ahead, and the "pass ended" note for a pass that is still running, deferred out of the quiet hours. A date that is no longer ahead is left out, where the plugin used to refuse the whole batch.
    public static func plan(_ input: Input) -> [ReminderRequest] {
        var out: [ReminderRequest] = []
        for daily in input.dailies where daily.isLocking {
            guard let time = daily.time, !time.isEmpty, let lead = leadReminder(for: time) else { continue }
            for jsWeekday in daily.targetDays {
                let shifted = ((jsWeekday + lead.dayOffset) % 7 + 7) % 7
                out.append(ReminderRequest(
                    identifier: leadIdentifier(dailyId: daily.id, shifted: shifted),
                    message: .lead(emoji: daily.emoji, title: daily.title, leadMinutes: lead.leadMinutes, time: time),
                    trigger: .weekly(weekday: shifted + 1, hour: lead.minuteOfDay / 60, minute: lead.minuteOfDay % 60)
                ))
            }
        }
        if input.hasOpenLockTonight, let at = eightTonight(input.now, timeZone: input.timeZone), at > input.now {
            out.append(ReminderRequest(identifier: eveningNudgeId, message: .eveningNudge, trigger: .at(at)))
        }
        let nowMs = input.now.timeIntervalSince1970 * 1000
        if let expiresAt = input.emergencyPassExpiresAt, expiresAt > nowMs {
            let end = Date(timeIntervalSince1970: expiresAt / 1000)
            out.append(ReminderRequest(identifier: emergencyEndId, message: .emergencyPassEnded, trigger: .at(deferOutOfQuietHours(end, timeZone: input.timeZone))))
        }
        return out
    }

    /// Tonight at 20:00 local time (`at.setHours(20, 0, 0, 0)`).
    private static func eightTonight(_ now: Date, timeZone: TimeZone) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        var parts = calendar.dateComponents([.year, .month, .day], from: now)
        parts.hour = eveningNudgeHour
        parts.minute = 0
        parts.second = 0
        return calendar.date(from: parts)
    }
}

// MARK: - The text

/// The reminders' copy, by catalog key: the web layer's own messages (`in.min`, `apps.lock.at.until.it.s.done`, `still.locked`, `you.ve.got.locking.items.open.tonight`, `emergency.pass.ended`, `your.apps.are.locked.again.finish.your`), so a reminder reads as before in every language (`scripts/native-strings/settings.json`).
public enum ReminderText {
    /// `msg('in.min', { emoji, title, leadMinutes })`.
    public static func leadTitle(emoji: String, title: String, leadMinutes: Int) -> String {
        String(localized: "in.min", defaultValue: "\(emoji) \(title) in \(leadMinutes) min")
    }

    /// `msg('apps.lock.at.until.it.s.done', { value: formatTime(time) })`.
    public static func leadBody(time: String, locale: Locale = .current) -> String {
        let value = ItemsFormat.time(time, locale: locale)
        return String(localized: "apps.lock.at.until.it.s.done", defaultValue: "Apps lock at \(value) until it's done.")
    }

    /// `msg('still.locked')`.
    public static let eveningTitle = String(localized: "still.locked", defaultValue: "Still locked")
    /// `msg('you.ve.got.locking.items.open.tonight')`.
    public static let eveningBody = String(localized: "you.ve.got.locking.items.open.tonight", defaultValue: "You've got locking items open tonight — finish them to unlock your apps.")
    /// `msg('emergency.pass.ended')`.
    public static let emergencyTitle = String(localized: "emergency.pass.ended", defaultValue: "Emergency pass ended")
    /// `msg('your.apps.are.locked.again.finish.your')`.
    public static let emergencyBody = String(localized: "your.apps.are.locked.again.finish.your", defaultValue: "Your apps are locked again — finish your locking items to unlock.")

    /// The text of a reminder.
    public static func content(_ message: ReminderMessage, locale: Locale = .current) -> ReminderContent {
        switch message {
        case .lead(let emoji, let title, let leadMinutes, let time):
            return ReminderContent(title: leadTitle(emoji: emoji, title: title, leadMinutes: leadMinutes), body: leadBody(time: time, locale: locale))
        case .eveningNudge:
            return ReminderContent(title: eveningTitle, body: eveningBody)
        case .emergencyPassEnded:
            return ReminderContent(title: emergencyTitle, body: emergencyBody)
        }
    }
}
