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
    /// P3-13: a scheduled block starts in `minutes`. `label` is the block's own name, nil when it has none.
    case scheduleSoon(label: String?, minutes: Int)
    /// P3-13: a scheduled block has started.
    case scheduleStarted(label: String?)
    /// P3-13: a scheduled block has ended.
    case scheduleEnded(label: String?)
    /// P3-13: the running focus session has ended.
    case focusEnded
    /// P3-13: the emergency pass ends in `minutes`.
    case passEndingSoon(minutes: Int)
    /// P3-13: a streak of `days` ends tonight unless today's routines or habits are done.
    case streakAtRisk(days: Int)
    /// P3-13: nothing is planned for tomorrow yet.
    case planTomorrow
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

    // MARK: P3-13's kinds

    /// How long before a scheduled block starts its heads-up fires.
    public static let scheduleLeadMinutes = 10
    /// How long before the emergency pass ends its warning fires.
    public static let passWarningMinutes = 2
    /// Tonight's "streak at risk" note: 21:00.
    public static let streakHour = 21
    /// Tonight's "plan tomorrow" note: 21:30.
    public static let planHour = 21
    public static let planMinute = 30
    /// Fixed identifiers of the one-off notes, next to the nudge's and the pass's, all of the web layer's scheme so every sync replaces them.
    public static let focusEndId = "2000000002"
    public static let passSoonId = "2000000003"
    public static let streakAtRiskId = "2000000004"
    public static let planTomorrowId = "2000000005"
    /// The scheduled blocks' weekly notes take identifiers from 1,000,000,000 up, above every lead's and below the fixed ones: `scheduleIdBase + (hashId(id) % scheduleHashSpace) * 21 + kind * 7 + weekday`.
    public static let scheduleIdBase = 1_000_000_000
    public static let scheduleHashSpace = 45_000_000

    /// A scheduled block's note: 0 starting soon, 1 started, 2 ended.
    public enum ScheduleNote: Int, CaseIterable {
        case soon, started, ended
    }

    /// The identifier of a scheduled block's note on a weekday (0 is Sunday).
    public static func scheduleIdentifier(blockId: String, note: ScheduleNote, weekday: Int) -> String {
        String(scheduleIdBase + (hashId(blockId) % scheduleHashSpace) * 21 + note.rawValue * 7 + weekday)
    }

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
        /// P3-13: which kinds are on. Nil plans what P3-06 planned and nothing more, whatever the fields below hold.
        public var preferences: NotificationPreferences?
        public var schedules: [ScheduledBlock]
        public var focus: FocusSession?
        public var habits: [Habit]
        public var tasks: [ToDo]

        public init(
            dailies: [Daily], hasOpenLockTonight: Bool, emergencyPassExpiresAt: Double?, now: Date, timeZone: TimeZone = .current,
            preferences: NotificationPreferences? = nil, schedules: [ScheduledBlock] = [], focus: FocusSession? = nil, habits: [Habit] = [], tasks: [ToDo] = []
        ) {
            self.dailies = dailies
            self.hasOpenLockTonight = hasOpenLockTonight
            self.emergencyPassExpiresAt = emergencyPassExpiresAt
            self.now = now
            self.timeZone = timeZone
            self.preferences = preferences
            self.schedules = schedules
            self.focus = focus
            self.habits = habits
            self.tasks = tasks
        }
    }

    /// `resync`'s list, in its order: a weekly reminder before each timed locking daily on each of its days (never inside the quiet hours: a lead that would land there is moved to the evening before, and says the real lead), tonight's nudge at 20:00 while that is still ahead, and the "pass ended" note for a pass that is still running, deferred out of the quiet hours. A date that is no longer ahead is left out, where the plugin used to refuse the whole batch.
    ///
    /// P3-13: with `preferences` set, each kind is planned only while it is on, and the new kinds follow: the scheduled blocks' weekly notes, the focus session's end, the pass's warning, tonight's streak and planning notes.
    public static func plan(_ input: Input) -> [ReminderRequest] {
        let on: (NotificationCategory) -> Bool = { input.preferences?.isOn($0) ?? true }
        var out: [ReminderRequest] = []
        for daily in input.dailies where daily.isLocking && on(.routines) {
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
        if on(.routines), input.hasOpenLockTonight, let at = tonight(input.now, hour: eveningNudgeHour, timeZone: input.timeZone), at > input.now {
            out.append(ReminderRequest(identifier: eveningNudgeId, message: .eveningNudge, trigger: .at(at)))
        }
        let nowMs = input.now.timeIntervalSince1970 * 1000
        if on(.breaks), let expiresAt = input.emergencyPassExpiresAt, expiresAt > nowMs {
            let end = Date(timeIntervalSince1970: expiresAt / 1000)
            out.append(ReminderRequest(identifier: emergencyEndId, message: .emergencyPassEnded, trigger: .at(deferOutOfQuietHours(end, timeZone: input.timeZone))))
        }
        guard let preferences = input.preferences else { return out }
        if preferences.isOn(.breaks), let expiresAt = input.emergencyPassExpiresAt {
            let warning = Date(timeIntervalSince1970: expiresAt / 1000).addingTimeInterval(-Double(passWarningMinutes * 60))
            if warning > input.now, !isQuietHour(minuteOfDay: TasksFormat.minutesOfDay(warning, timeZone: input.timeZone)) {
                out.append(ReminderRequest(identifier: passSoonId, message: .passEndingSoon(minutes: passWarningMinutes), trigger: .at(warning)))
            }
        }
        if preferences.isOn(.schedules) {
            // A block on a break (P3-20) has no notes while the break holds: they come back at the first plan after it ends.
            out += scheduleNotes(ScheduleSnoozeRules.awake(input.schedules, now: input.now))
        }
        if preferences.isOn(.focus), let session = input.focus, !session.completed,
           let end = BlockerRules.date(fromISO: session.endsAt), end > input.now {
            out.append(ReminderRequest(identifier: focusEndId, message: .focusEnded, trigger: .at(deferOutOfQuietHours(end, timeZone: input.timeZone))))
        }
        if preferences.isOn(.streaks), let days = streakAtRisk(dailies: input.dailies, habits: input.habits, now: input.now, timeZone: input.timeZone),
           let at = tonight(input.now, hour: streakHour, timeZone: input.timeZone), at > input.now {
            out.append(ReminderRequest(identifier: streakAtRiskId, message: .streakAtRisk(days: days), trigger: .at(at)))
        }
        if preferences.isOn(.planning), !plannedTomorrow(tasks: input.tasks, dailies: input.dailies, now: input.now, timeZone: input.timeZone),
           let at = tonight(input.now, hour: planHour, minute: planMinute, timeZone: input.timeZone), at > input.now {
            out.append(ReminderRequest(identifier: planTomorrowId, message: .planTomorrow, trigger: .at(at)))
        }
        return out
    }

    /// The scheduled blocks' weekly notes: for every enabled block, on each of its days, a heads-up `scheduleLeadMinutes` before it starts, one when it starts and one when it ends (on the next day for a block that runs past midnight). A note that would fire inside the quiet hours is left out, as is every note of a block whose times do not read as `HH:MM`.
    public static func scheduleNotes(_ blocks: [ScheduledBlock]) -> [ReminderRequest] {
        var out: [ReminderRequest] = []
        for block in blocks where block.enabled {
            guard let startValue = TaskRules.minutes(block.startTime), let start = Int(exactly: startValue),
                  let endValue = TaskRules.minutes(block.endTime), let end = Int(exactly: endValue) else { continue }
            let label = block.label.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
            for day in Set(block.days).sorted() where (0...6).contains(day) {
                let notes: [(ScheduleNote, Int, ReminderMessage)] = [
                    (.soon, start - scheduleLeadMinutes, .scheduleSoon(label: label, minutes: scheduleLeadMinutes)),
                    (.started, start, .scheduleStarted(label: label)),
                    (.ended, end <= start ? end + dayMinutes : end, .scheduleEnded(label: label)),
                ]
                for (note, minute, message) in notes {
                    let dayShift = minute < 0 ? -1 : minute >= dayMinutes ? 1 : 0
                    let minuteOfDay = minute - dayShift * dayMinutes
                    guard !isQuietHour(minuteOfDay: minuteOfDay) else { continue }
                    let weekday = ((day + dayShift) % 7 + 7) % 7
                    out.append(ReminderRequest(
                        identifier: scheduleIdentifier(blockId: block.id, note: note, weekday: weekday),
                        message: message,
                        trigger: .weekly(weekday: weekday + 1, hour: minuteOfDay / 60, minute: minuteOfDay % 60)
                    ))
                }
            }
        }
        return out
    }

    /// The longest streak that ends tonight: a routine due today, or a habit, not yet done or frozen today, whose streak up to yesterday is at least two days. Nil when none is at risk.
    public static func streakAtRisk(dailies: [Daily], habits: [Habit], now: Date, timeZone: TimeZone) -> Int? {
        let today = TasksFormat.localDay(now, timeZone: timeZone)
        let weekday = TasksFormat.weekday(now, timeZone: timeZone)
        func keptToday(_ done: [String]?, _ frozen: [String]?) -> Bool {
            (done ?? []).contains(today) || (frozen ?? []).contains(today)
        }
        var best = 0
        for daily in dailies where daily.targetDays.contains(weekday) && !keptToday(daily.completedDates, daily.frozenDates) {
            best = max(best, ItemRules.dailyStreak(daily, today: today))
        }
        for habit in habits where !keptToday(habit.completedDates, habit.frozenDates) {
            best = max(best, ItemRules.habitStreak(habit, today: today))
        }
        return best >= 2 ? best : nil
    }

    /// Whether tomorrow has something to finish: an open to-do dated tomorrow, or a routine due on tomorrow's weekday.
    public static func plannedTomorrow(tasks: [ToDo], dailies: [Daily], now: Date, timeZone: TimeZone) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) else { return true }
        let day = TasksFormat.localDay(tomorrow, timeZone: timeZone)
        let weekday = TasksFormat.weekday(tomorrow, timeZone: timeZone)
        return tasks.contains { $0.date == day && !$0.completed } || dailies.contains { $0.targetDays.contains(weekday) }
    }

    /// Today at `hour`:`minute` local time (the nudge's `at.setHours(20, 0, 0, 0)`).
    private static func tonight(_ now: Date, hour: Int, minute: Int = 0, timeZone: TimeZone) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        var parts = calendar.dateComponents([.year, .month, .day], from: now)
        parts.hour = hour
        parts.minute = minute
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
    public static let eveningBody = String(localized: "you.ve.got.locking.items.open.tonight", defaultValue: "You've got locking items open tonight. Finish them to unlock your apps.")
    /// `msg('emergency.pass.ended')`.
    public static let emergencyTitle = String(localized: "emergency.pass.ended", defaultValue: "Emergency pass ended")
    /// `msg('your.apps.are.locked.again.finish.your')`.
    public static let emergencyBody = String(localized: "your.apps.are.locked.again.finish.your", defaultValue: "Your apps are locked again. Finish your locking items to unlock.")

    // P3-13's kinds: native copy (scripts/native-strings/settings.json).
    public static let scheduleDefaultLabel = String(localized: "reminder.schedule.default_label", defaultValue: "Scheduled block")
    public static func scheduleSoonTitle(_ label: String, minutes: Int) -> String {
        String(localized: "reminder.schedule.soon_title", defaultValue: "\(label) starts in \(minutes) min")
    }
    public static let scheduleSoonBody = String(localized: "reminder.schedule.soon_body", defaultValue: "Your chosen apps lock until it ends.")
    public static func scheduleStartedTitle(_ label: String) -> String {
        String(localized: "reminder.schedule.started_title", defaultValue: "\(label) started")
    }
    public static let scheduleStartedBody = String(localized: "reminder.schedule.started_body", defaultValue: "Your chosen apps are locked for now. Time to focus.")
    public static func scheduleEndedTitle(_ label: String) -> String {
        String(localized: "reminder.schedule.ended_title", defaultValue: "\(label) ended")
    }
    public static let scheduleEndedBody = String(localized: "reminder.schedule.ended_body", defaultValue: "Your apps are open again.")
    public static let focusEndedTitle = String(localized: "reminder.focus.ended_title", defaultValue: "Focus session done")
    public static let focusEndedBody = String(localized: "reminder.focus.ended_body", defaultValue: "Nice work. Your apps are open again.")
    public static func passSoonTitle(minutes: Int) -> String {
        String(localized: "reminder.pass.soon_title", defaultValue: "Emergency pass ends in \(minutes) min")
    }
    public static let passSoonBody = String(localized: "reminder.pass.soon_body", defaultValue: "Your apps lock again after that, until your locking items are done.")
    public static func streakTitle(_ count: Int) -> String {
        String(localized: "reminder.streak.title", defaultValue: "Streak at risk: \(count) days")
    }
    public static let streakBody = String(localized: "reminder.streak.body", defaultValue: "Finish today's routines before midnight to keep it going.")
    public static let planTitle = String(localized: "reminder.plan.title", defaultValue: "Plan tomorrow")
    public static let planBody = String(localized: "reminder.plan.body", defaultValue: "Add the first thing you'll finish tomorrow. Your apps wait until it's done.")

    /// The text of a reminder.
    public static func content(_ message: ReminderMessage, locale: Locale = .current) -> ReminderContent {
        switch message {
        case .lead(let emoji, let title, let leadMinutes, let time):
            return ReminderContent(title: leadTitle(emoji: emoji, title: title, leadMinutes: leadMinutes), body: leadBody(time: time, locale: locale))
        case .eveningNudge:
            return ReminderContent(title: eveningTitle, body: eveningBody)
        case .emergencyPassEnded:
            return ReminderContent(title: emergencyTitle, body: emergencyBody)
        case .scheduleSoon(let label, let minutes):
            return ReminderContent(title: scheduleSoonTitle(label ?? scheduleDefaultLabel, minutes: minutes), body: scheduleSoonBody)
        case .scheduleStarted(let label):
            return ReminderContent(title: scheduleStartedTitle(label ?? scheduleDefaultLabel), body: scheduleStartedBody)
        case .scheduleEnded(let label):
            return ReminderContent(title: scheduleEndedTitle(label ?? scheduleDefaultLabel), body: scheduleEndedBody)
        case .focusEnded:
            return ReminderContent(title: focusEndedTitle, body: focusEndedBody)
        case .passEndingSoon(let minutes):
            return ReminderContent(title: passSoonTitle(minutes: minutes), body: passSoonBody)
        case .streakAtRisk(let days):
            return ReminderContent(title: streakTitle(days), body: streakBody)
        case .planTomorrow:
            return ReminderContent(title: planTitle, body: planBody)
        }
    }
}
