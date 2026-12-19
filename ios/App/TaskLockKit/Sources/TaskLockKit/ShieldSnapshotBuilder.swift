import Foundation

/// The block screen's view of the app, built natively (roadmap P3-04b; plan
/// section 4): `src/lib/shieldSnapshot.ts` ported, with the two style
/// functions of `src/lib/shieldThemes.ts` it is fed by. The bytes
/// `serialize` writes are what the web layer wrote through its Screen Time
/// plugin; the App target's coordinator (P3-04b) hands them over as they are:
/// the same fields in the same order,
/// as `JSON.stringify` writes them, so the ShieldConfig extension
/// (`ios/App/Shared/ShieldSnapshot.swift`) reads the native snapshot exactly
/// as it read the web layer's, and a snapshot written by one side compares
/// equal to the other's.
///
/// Held with XCTest to `src/lib/__fixtures__/blocker-rules.json` (`snapshot`)
/// and to the golden `shield-snapshot.v1.json`: frozen snapshots of what the
/// web build answered, in America/New_York, which the XCTest suite alone reads.
/// Titles are the user's own text: they go to the App Group and nowhere else,
/// never into telemetry.
public enum ShieldSnapshotBuilder {
    /// `SHIELD_SNAPSHOT_VERSION`. The reader keeps reading every older version; a field is never renamed or retyped without a bump.
    public static let version = 1
    /// `SHIELD_AGENDA_DAYS`: today plus the next 7 days, so the shield stays right for a week without the app being opened.
    public static let agendaDays = 8
    /// `SHIELD_STREAK_DAYS`: streaks are only written for today and tomorrow. Past that the app can't know (auto-freezes are applied when it next opens), and a wrong streak is worse than none.
    public static let streakDays = 2
    /// `SHIELD_TITLE_MAX`: per item; the shield only ever shows one title, on a single line.
    public static let titleMax = 60
    /// `SHIELD_LABEL_MAX`: per scheduled block label.
    public static let labelMax = 40
    /// `SHIELD_ITEMS_MAX`: per day, to keep the snapshot small; counts above this are capped.
    public static let itemsMax = 30
    /// `SHIELD_MESSAGE_MAX`: longest custom shield message, in characters (code points). The shield has little room.
    public static let messageMax = 100
    /// `DEFAULT_SHIELD_THEME_ID`. Never rename it.
    public static let defaultThemeId = "ember"

    // MARK: The look (shieldThemes.ts)

    /// `ShieldPrefs`: the user's saved block-screen choices, as `useShieldSettings` holds them.
    public struct Prefs: Equatable {
        public var theme: String
        public var message: String?

        public init(theme: String, message: String? = nil) {
            self.theme = theme
            self.message = message
        }
    }

    /// `ShieldStyle`: what the shield should actually use.
    public struct Style: Equatable, Codable, Hashable {
        /// One of `ShieldThemeId.knownIds`.
        public var theme: String
        /// Empty: show the daily rotating line instead.
        public var message: String

        public init(theme: String, message: String) {
            self.theme = theme
            self.message = message
        }
    }

    /// `PREMIUM_EXTRAS_REQUIRE_PREMIUM` (src/lib/premiumExtras.ts): the custom message and the themes are Premium extras.
    public static let premiumExtrasRequirePremium = true

    /// `hasPremiumExtras`.
    public static func hasPremiumExtras(isPremium: Bool) -> Bool {
        isPremium || !premiumExtrasRequirePremium
    }

    /// `effectiveShieldStyle`: applies the D4 gate. Free users (including a lapsed subscriber, whose choices stay saved for when they come back) get nil, which the shield draws as the default theme with the rotating line. Unknown theme ids fall back to the default.
    public static func effectiveShieldStyle(prefs: Prefs, isPremium: Bool) -> Style? {
        guard hasPremiumExtras(isPremium: isPremium) else { return nil }
        let theme = ShieldThemeId.knownIds.contains(prefs.theme) ? prefs.theme : defaultThemeId
        let message = normalizeShieldMessage(prefs.message ?? "")
        if theme == defaultThemeId && message.isEmpty { return nil }
        return Style(theme: theme, message: message)
    }

    /// `normalizeShieldMessage`: the message as the shield will show it: one line, trimmed, at most `messageMax` characters (counted in code points, so an emoji is never cut in half).
    public static func normalizeShieldMessage(_ raw: String) -> String {
        let oneLine = oneLine(of: raw)
        let chars = Array(oneLine.unicodeScalars)
        return chars.count <= messageMax ? oneLine : trimEnd(join(chars.prefix(messageMax)))
    }

    // MARK: The snapshot (shieldSnapshot.ts)

    /// `ShieldAgendaItem`.
    public struct AgendaItem: Equatable, Codable, Hashable {
        /// What the user sees as the next item; dailies get their emoji in front.
        public var title: String
        /// `HH:MM` for a timed locking daily: it only locks from then on. Nil: locks all day.
        public var from: String?
        /// The to-do's or daily's id (P1-05): the widget's "mark done" button hands it back to the app. Never sent anywhere.
        public var id: String?
        /// True for a daily that needs a barcode scan: the widget opens the app instead of completing it.
        public var proof: Bool?

        public init(title: String, from: String? = nil, id: String? = nil, proof: Bool? = nil) {
            self.title = title
            self.from = from
            self.id = id
            self.proof = proof
        }
    }

    /// `ShieldDay`.
    public struct Day: Equatable, Codable, Hashable {
        /// Locking items still open that day, in the order the shield should name them.
        public var items: [AgendaItem]
        /// Best current streak across dailies and habits as of that day (only when > 0).
        public var streak: Int?

        public init(items: [AgendaItem], streak: Int? = nil) {
            self.items = items
            self.streak = streak
        }
    }

    /// `ShieldSchedule`.
    public struct Schedule: Equatable, Codable, Hashable {
        public var label: String
        /// `HH:MM`.
        public var start: String
        /// `HH:MM`; at or before `start` means it ends the next day.
        public var end: String
        /// Weekdays the block starts on, 0 = Sunday, each once, in order.
        public var days: [Int]

        public init(label: String, start: String, end: String, days: [Int]) {
            self.label = label
            self.start = start
            self.end = end
            self.days = days
        }
    }

    /// `ShieldSnapshot`. `days` is keyed by local `YYYY-MM-DD`; days with nothing to say are left out.
    public struct Snapshot: Equatable, Codable, Hashable {
        public var v: Int
        /// When the app wrote this (ISO 8601). Diagnostic only.
        public var writtenAt: String
        public var days: [String: Day]
        /// Epoch milliseconds the running focus session ends, or nil.
        public var focusEndsAt: Double?
        /// Enabled scheduled blocks.
        public var schedules: [Schedule]
        /// Strict Mode switched on (it only bites while locking items are open).
        public var strict: Bool
        /// Premium look (D4), already gated: nil means the default shield.
        public var style: Style?

        public init(v: Int, writtenAt: String, days: [String: Day], focusEndsAt: Double?, schedules: [Schedule], strict: Bool, style: Style?) {
            self.v = v
            self.writtenAt = writtenAt
            self.days = days
            self.focusEndsAt = focusEndsAt
            self.schedules = schedules
            self.strict = strict
            self.style = style
        }
    }

    /// `ShieldSnapshotInput`. Every field but `now` and `timeZone` is the store as it was read.
    public struct Input {
        public var tasks: [ToDo]
        public var dailies: [Daily]
        public var habits: [Habit]
        public var focusSession: FocusSession?
        public var scheduledBlocks: [ScheduledBlock]
        public var strictEnabled: Bool
        /// From `effectiveShieldStyle`, so free users always get nil.
        public var style: Style?
        public var now: Date
        public var timeZone: TimeZone

        public init(tasks: [ToDo], dailies: [Daily], habits: [Habit], focusSession: FocusSession?, scheduledBlocks: [ScheduledBlock], strictEnabled: Bool, style: Style?, now: Date, timeZone: TimeZone = .current) {
            self.tasks = tasks
            self.dailies = dailies
            self.habits = habits
            self.focusSession = focusSession
            self.scheduledBlocks = scheduledBlocks
            self.strictEnabled = strictEnabled
            self.style = style
            self.now = now
            self.timeZone = timeZone
        }
    }

    /// `buildShieldSnapshot`.
    public static func build(_ input: Input) -> Snapshot {
        let now = input.now
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = input.timeZone

        var days: [String: Day] = [:]
        // Noon, so a clock change can never land the date on the wrong day (`new Date(y, m, d + i, 12)`):
        // the calendar's own day arithmetic, which rolls the day over a month's end itself.
        if let noon = calendar.date(byAdding: .hour, value: 12, to: calendar.startOfDay(for: now)) {
            for offset in 0..<agendaDays {
                guard let date = calendar.date(byAdding: .day, value: offset, to: noon) else { continue }
                let items = items(forDate: date, tasks: input.tasks, dailies: input.dailies, timeZone: input.timeZone)
                let streak = offset < streakDays ? bestCurrentStreak(input.dailies, habits: input.habits, now: date, timeZone: input.timeZone) : 0
                if items.isEmpty && streak == 0 { continue }
                days[TasksFormat.localDay(date, timeZone: input.timeZone)] = streak > 0 ? Day(items: items, streak: streak) : Day(items: items)
            }
        }

        var focusEndsAt: Double?
        if let session = input.focusSession, BlockerRules.isFocusActive(session, now: now) {
            focusEndsAt = BlockerRules.date(fromISO: session.endsAt).map { BlockerRules.milliseconds($0) }
        }

        let schedules = input.scheduledBlocks
            .filter { $0.enabled && !$0.isSnoozed(at: now) && isClockTime($0.startTime) && isClockTime($0.endTime) && !$0.days.isEmpty }
            .map { block in
                Schedule(
                    label: clip(block.label ?? "", max: labelMax),
                    start: block.startTime,
                    end: block.endTime,
                    days: Array(Set(block.days)).filter { (0...6).contains($0) }.sorted()
                )
            }

        return Snapshot(
            v: version,
            writtenAt: BlockerRules.isoString(now),
            days: days,
            focusEndsAt: focusEndsAt.flatMap { $0.isFinite ? $0 : nil },
            schedules: schedules,
            strict: input.strictEnabled,
            style: input.style
        )
    }

    /// `bestCurrentStreak`: the highest current streak across all dailies and habits, as "Best streak" in Settings counts it.
    public static func bestCurrentStreak(_ dailies: [Daily], habits: [Habit], now: Date, timeZone: TimeZone = .current) -> Int {
        let today = TasksFormat.localDay(now, timeZone: timeZone)
        var best = 0
        for daily in dailies { best = max(best, ItemRules.dailyStreak(daily, today: today)) }
        for habit in habits { best = max(best, ItemRules.habitStreak(habit, today: today)) }
        return best
    }

    /// `shieldItemsForDate`: the open locking items on one day: to-dos dated that day, then dailies due that weekday and not checked off, all-day ones first, then by start time. Mirrors `TaskRules.lockState`, which decides what actually locks.
    public static func items(forDate date: Date, tasks: [ToDo], dailies: [Daily], timeZone: TimeZone = .current) -> [AgendaItem] {
        let day = TasksFormat.localDay(date, timeZone: timeZone)
        let weekday = TasksFormat.weekday(date, timeZone: timeZone)

        let fromTasks = tasks
            .filter { $0.isLocking && !$0.completed && $0.date == day }
            .map { AgendaItem(title: clip($0.title, max: titleMax), id: $0.id) }

        let fromDailies = dailies
            .filter { $0.isLocking && $0.targetDays.contains(weekday) && !($0.completedDates ?? []).contains(day) }
            .map { daily -> (item: AgendaItem, order: Double) in
                let title = clip(daily.emoji.isEmpty ? daily.title : "\(daily.emoji) \(daily.title)", max: titleMax)
                let from = daily.time.flatMap { isClockTime($0) ? $0 : nil }
                let proof = (daily.barcode ?? "").isEmpty ? nil : true
                return (AgendaItem(title: title, from: from, id: daily.id, proof: proof), from.flatMap { TaskRules.minutes($0) } ?? -1)
            }
        // Stable: untimed dailies keep their order, ahead of timed ones.
        let sortedDailies = fromDailies.enumerated()
            .sorted { $0.element.order != $1.element.order ? $0.element.order < $1.element.order : $0.offset < $1.offset }
            .map(\.element.item)

        return Array((fromTasks + sortedDailies).prefix(itemsMax))
    }

    /// `serializeShieldSnapshot`: the bytes handed to the plugin, as `JSON.stringify` writes them (member order as the web layer's object literals have it, days oldest first).
    public static func serialize(_ snapshot: Snapshot) -> String {
        var out = "{\"v\":\(snapshot.v),\"writtenAt\":\(jsonString(snapshot.writtenAt)),\"days\":{"
        var first = true
        // The web layer inserts the days oldest first, and a date key sorts as it comes.
        for date in snapshot.days.keys.sorted() {
            if !first { out += "," }
            first = false
            out += "\(jsonString(date)):\(dayJSON(snapshot.days[date] ?? Day(items: [])))"
        }
        out += "},\"focusEndsAt\":"
        out += snapshot.focusEndsAt.map { BlockerRules.jsNumber($0) } ?? "null"
        out += ",\"schedules\":["
        for (index, schedule) in snapshot.schedules.enumerated() {
            if index > 0 { out += "," }
            out += "{\"label\":\(jsonString(schedule.label)),\"start\":\(jsonString(schedule.start)),\"end\":\(jsonString(schedule.end)),\"days\":["
            out += schedule.days.map { String($0) }.joined(separator: ",")
            out += "]}"
        }
        out += "],\"strict\":\(snapshot.strict),\"style\":"
        if let style = snapshot.style {
            out += "{\"theme\":\(jsonString(style.theme)),\"message\":\(jsonString(style.message))}"
        } else {
            out += "null"
        }
        return out + "}"
    }

    /// `shieldSnapshotContentKey`: the snapshot minus its timestamp, as text; equal keys mean there is nothing new to write.
    public static func contentKey(_ snapshot: Snapshot) -> String {
        var bare = snapshot
        bare.writtenAt = ""
        return serialize(bare)
    }

    // MARK: The widget's snapshot

    /// The home screen widget's four values (`TaskLockWidgetState` in ios/App/Shared/TaskLockShared.swift), as App.tsx's effect wrote them: today's date, and the lock state over today's items (`store.lockingLeft`, `store.allLockingDone`, `store.hasLockingToday`). The coordinator (P3-04b, step 3) builds it natively.
    public struct WidgetState: Equatable {
        /// The local day, `YYYY-MM-DD`.
        public var date: String
        public var lockingLeft: Int
        public var allLockingDone: Bool
        public var hasLockingToday: Bool

        public init(date: String, lockingLeft: Int, allLockingDone: Bool, hasLockingToday: Bool) {
            self.date = date
            self.lockingLeft = lockingLeft
            self.allLockingDone = allLockingDone
            self.hasLockingToday = hasLockingToday
        }
    }

    /// The widget state at `now`, from the same lock state the web's store showed.
    public static func widgetState(tasks: [ToDo], dailies: [Daily], now: Date, timeZone: TimeZone = .current) -> WidgetState {
        let today = TasksFormat.localDay(now, timeZone: timeZone)
        let lock = TaskRules.lockState(
            tasks: tasks, dailies: dailies, today: today,
            weekday: TasksFormat.weekday(now, timeZone: timeZone), nowMinutes: TasksFormat.minutesOfDay(now, timeZone: timeZone)
        )
        return WidgetState(date: today, lockingLeft: lock.lockingLeft, allLockingDone: lock.allLockingDone, hasLockingToday: lock.hasLockingToday)
    }

    // MARK: Text as JavaScript measures it

    private static func dayJSON(_ day: Day) -> String {
        var out = "{\"items\":["
        for (index, item) in day.items.enumerated() {
            if index > 0 { out += "," }
            out += "{"
            var members: [String] = []
            if let id = item.id { members.append("\"id\":\(jsonString(id))") }
            members.append("\"title\":\(jsonString(item.title))")
            if let from = item.from { members.append("\"from\":\(jsonString(from))") }
            if let proof = item.proof { members.append("\"proof\":\(proof)") }
            out += members.joined(separator: ",")
            out += "}"
        }
        out += "]"
        if let streak = day.streak { out += ",\"streak\":\(streak)" }
        return out + "}"
    }

    /// `clip`: one line, whitespace runs folded, trimmed, and at most `max` code points, the last of which is an ellipsis when something was cut.
    static func clip(_ text: String, max: Int) -> String {
        let oneLine = oneLine(of: text)
        let chars = Array(oneLine.unicodeScalars)
        return chars.count <= max ? oneLine : trimEnd(join(chars.prefix(max - 1))) + "\u{2026}"
    }

    /// `text.replace(/\s+/g, ' ').trim()` over JavaScript's `\s` set.
    static func oneLine(of text: String) -> String {
        var out = ""
        var space = false
        for scalar in text.unicodeScalars {
            if isWhitespace(scalar) {
                space = true
            } else {
                if space, !out.isEmpty { out += " " }
                space = false
                out.append(Character(scalar))
            }
        }
        return out
    }

    /// `trimEnd()`.
    static func trimEnd(_ text: String) -> String {
        var scalars = Array(text.unicodeScalars)
        while let last = scalars.last, isWhitespace(last) { scalars.removeLast() }
        return join(scalars)
    }

    private static func join<S: Sequence>(_ scalars: S) -> String where S.Element == Unicode.Scalar {
        var out = ""
        for scalar in scalars { out.append(Character(scalar)) }
        return out
    }

    /// JavaScript's `\s`: its WhiteSpace and LineTerminator sets, which `CharacterSet.whitespacesAndNewlines` does not match exactly.
    static func isWhitespace(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x09...0x0D, 0x20, 0xA0, 0xFEFF, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000:
            return true
        default:
            return false
        }
    }

    /// `/^([01]\d|2[0-3]):[0-5]\d$/` over the whole text.
    static func isClockTime(_ text: String) -> Bool {
        let bytes = Array(text.utf8)
        guard bytes.count == 5, bytes[2] == 0x3A, (0x30...0x39).contains(bytes[1]), (0x30...0x39).contains(bytes[4]), (0x30...0x35).contains(bytes[3]) else { return false }
        return bytes[0] == 0x30 || bytes[0] == 0x31 || (bytes[0] == 0x32 && bytes[1] <= 0x33)
    }

    /// A text as `JSON.stringify` writes it: quotes and backslashes escaped, control characters as `\b`, `\t`, `\n`, `\f`, `\r` or `\u00xx`, everything else as it is (slashes, non-ASCII text, U+2028 included).
    static func jsonString(_ text: String) -> String {
        var out = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\u{08}": out += "\\b"
            case "\u{09}": out += "\\t"
            case "\u{0A}": out += "\\n"
            case "\u{0C}": out += "\\f"
            case "\u{0D}": out += "\\r"
            default:
                if scalar.value < 0x20 {
                    out += String(format: "\\u%04x", scalar.value)
                } else {
                    out.append(Character(scalar))
                }
            }
        }
        return out + "\""
    }
}
