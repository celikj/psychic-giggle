import Foundation

public enum ReminderMessage: Equatable {
    case lead(emoji: String, title: String, leadMinutes: Int, time: String)
    case eveningNudge
    case nextEvening
    case emergencyPassEnded
    case scheduleSoon(label: String?, minutes: Int)
    case scheduleStarted(label: String?)
    case scheduleEnded(label: String?)
    case focusEnded
    case passEndingSoon(minutes: Int)
    case streakAtRisk(days: Int)
    case planTomorrow
}

public struct ReminderContent: Equatable, Sendable {
    public let title: String
    public let body: String

    public init(title: String, body: String) {
        self.title = title
        self.body = body
    }
}

public enum ReminderTrigger: Equatable {
    case weekly(weekday: Int, hour: Int, minute: Int)
    case at(Date)
}

public struct ReminderRequest: Equatable {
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
    public static let leadMinutes = 15
    public static let quietHoursStart = 0
    public static let quietHoursEnd = 30
    private static let dayMinutes = 24 * 60

    public static let eveningNudgeId = "2000000000"
    public static let emergencyEndId = "2000000001"
    public static let nextEveningId = "2000000006"
    public static let eveningNudgeHour = 20

    public static let scheduleLeadMinutes = 10
    public static let passWarningMinutes = 2
    public static let streakHour = 21
    public static let planHour = 21
    public static let planMinute = 30
    public static let focusEndId = "2000000002"
    public static let passSoonId = "2000000003"
    public static let streakAtRiskId = "2000000004"
    public static let planTomorrowId = "2000000005"
    public static let scheduleIdBase = 1_000_000_000
    public static let scheduleHashSpace = 45_000_000

    public enum ScheduleNote: Int, CaseIterable {
        case soon, started, ended
    }

    public static func scheduleIdentifier(blockId: String, note: ScheduleNote, weekday: Int) -> String {
        String(scheduleIdBase + (hashId(blockId) % scheduleHashSpace) * 21 + note.rawValue * 7 + weekday)
    }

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

    public static func leadIdentifier(dailyId: String, shifted: Int) -> String {
        String(hashId(dailyId) * 10 + shifted)
    }

    public struct Lead: Equatable {
        public let minuteOfDay: Int
        public let dayOffset: Int
        public let leadMinutes: Int
    }

    public static func leadReminder(for time: String) -> Lead? {
        guard let lock = TaskRules.minutes(time), let lockMinutes = Int(exactly: lock) else { return nil }
        let nominal = lockMinutes - leadMinutes
        if !isQuietHour(minuteOfDay: nominal) {
            return Lead(minuteOfDay: nominal < 0 ? nominal + dayMinutes : nominal, dayOffset: nominal < 0 ? -1 : 0, leadMinutes: leadMinutes)
        }
        let moved = quietHoursStart - leadMinutes
        return Lead(minuteOfDay: moved < 0 ? moved + dayMinutes : moved, dayOffset: moved < 0 ? -1 : 0, leadMinutes: lockMinutes - moved)
    }

    public static func isQuietHour(minuteOfDay: Int) -> Bool {
        minuteOfDay >= quietHoursStart && minuteOfDay < quietHoursEnd
    }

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

    public static func webOwnedIdentifiers(_ pending: [String]) -> [String] {
        pending.filter { text in
            guard let id = Double(text) else { return false }
            return TrialReminder.isWebReminderId(id)
        }
    }

    public struct Input {
        public var dailies: [Daily]
        public var hasOpenLockTonight: Bool
        public var emergencyPassExpiresAt: Double?
        public var now: Date
        public var timeZone: TimeZone
        public var preferences: NotificationPreferences?
        public var schedules: [ScheduledBlock]
        public var focus: FocusSession?
        public var habits: [Habit]
        public var tasks: [ToDo]
        public var hasOpenLockNextEvening: Bool

        public init(
            dailies: [Daily], hasOpenLockTonight: Bool, emergencyPassExpiresAt: Double?, now: Date, timeZone: TimeZone = .current,
            preferences: NotificationPreferences? = nil, schedules: [ScheduledBlock] = [], focus: FocusSession? = nil, habits: [Habit] = [], tasks: [ToDo] = [],
            hasOpenLockNextEvening: Bool = false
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
            self.hasOpenLockNextEvening = hasOpenLockNextEvening
        }
    }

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
        if on(.routines), input.hasOpenLockNextEvening, let at = nextEvening(input.now, timeZone: input.timeZone) {
            out.append(ReminderRequest(identifier: nextEveningId, message: .nextEvening, trigger: .at(at)))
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

    public static func plannedTomorrow(tasks: [ToDo], dailies: [Daily], now: Date, timeZone: TimeZone) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) else { return true }
        let day = TasksFormat.localDay(tomorrow, timeZone: timeZone)
        let weekday = TasksFormat.weekday(tomorrow, timeZone: timeZone)
        return tasks.contains { $0.date == day && !$0.completed } || dailies.contains { $0.targetDays.contains(weekday) }
    }

    public static func hasOpenLockNextEvening(tasks: [ToDo], dailies: [Daily], today: String, weekday: Int) -> Bool {
        if tasks.contains(where: { $0.date == today && $0.isLocking && !$0.completed }) { return true }
        guard let tomorrow = TasksFormat.day(today, offsetBy: 1) else { return false }
        let evening = TaskRules.lockState(tasks: tasks, dailies: dailies, today: tomorrow, weekday: (weekday + 1) % 7, nowMinutes: eveningNudgeHour * 60)
        return !evening.allLockingDone
    }

    private static func nextEvening(_ now: Date, timeZone: TimeZone) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) else { return nil }
        return tonight(tomorrow, hour: eveningNudgeHour, timeZone: timeZone)
    }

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

public enum ReminderText {
    public static func leadTitle(emoji: String, title: String, leadMinutes: Int) -> String {
        String(localized: "in.min", defaultValue: "\(emoji) \(title) in \(leadMinutes) min")
    }

    public static func leadBody(time: String, locale: Locale = .current) -> String {
        let value = ItemsFormat.time(time, locale: locale)
        return String(localized: "apps.lock.at.until.it.s.done", defaultValue: "Apps lock at \(value) until it's done.")
    }

    public static let eveningTitle = String(localized: "still.locked", defaultValue: "Still locked")
    public static let eveningBody = String(localized: "you.ve.got.locking.items.open.tonight", defaultValue: "You've got locking items open tonight. Finish them to unlock your apps.")
    public static let nextEveningTitle = String(localized: "reminder.next_evening.title", defaultValue: "Anything left for today?")
    public static let nextEveningBody = String(localized: "reminder.next_evening.body", defaultValue: "Check off what's done, or add the next thing that unlocks your apps.")
    public static let emergencyTitle = String(localized: "emergency.pass.ended", defaultValue: "Emergency pass ended")
    public static let emergencyBody = String(localized: "your.apps.are.locked.again.finish.your", defaultValue: "Your apps are locked again. Finish your locking items to unlock.")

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

    public static func content(_ message: ReminderMessage, locale: Locale = .current) -> ReminderContent {
        switch message {
        case .lead(let emoji, let title, let leadMinutes, let time):
            return ReminderContent(title: leadTitle(emoji: emoji, title: title, leadMinutes: leadMinutes), body: leadBody(time: time, locale: locale))
        case .eveningNudge:
            return ReminderContent(title: eveningTitle, body: eveningBody)
        case .nextEvening:
            return ReminderContent(title: nextEveningTitle, body: nextEveningBody)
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
