import Foundation

public enum ShieldSnapshotBuilder {
    public static let version = 1
    public static let agendaDays = 8
    public static let streakDays = 2
    public static let titleMax = 60
    public static let labelMax = 40
    public static let itemsMax = 30
    public static let messageMax = 100
    public static let defaultThemeId = "ember"

    public struct Prefs: Equatable {
        public var theme: String
        public var message: String?

        public init(theme: String, message: String? = nil) {
            self.theme = theme
            self.message = message
        }
    }

    public struct Style: Equatable, Codable, Hashable {
        public var theme: String
        public var message: String

        public init(theme: String, message: String) {
            self.theme = theme
            self.message = message
        }
    }

    public static let premiumExtrasRequirePremium = true

    public static func hasPremiumExtras(isPremium: Bool) -> Bool {
        isPremium || !premiumExtrasRequirePremium
    }

    public static func effectiveShieldStyle(prefs: Prefs, isPremium: Bool) -> Style? {
        guard hasPremiumExtras(isPremium: isPremium) else { return nil }
        let theme = ShieldThemeId.knownIds.contains(prefs.theme) ? prefs.theme : defaultThemeId
        let message = normalizeShieldMessage(prefs.message ?? "")
        if theme == defaultThemeId && message.isEmpty { return nil }
        return Style(theme: theme, message: message)
    }

    public static func normalizeShieldMessage(_ raw: String) -> String {
        let oneLine = oneLine(of: raw)
        let chars = Array(oneLine.unicodeScalars)
        return chars.count <= messageMax ? oneLine : trimEnd(join(chars.prefix(messageMax)))
    }

    public struct AgendaItem: Equatable, Codable, Hashable {
        public var title: String
        public var from: String?
        public var id: String?
        public var proof: Bool?

        public init(title: String, from: String? = nil, id: String? = nil, proof: Bool? = nil) {
            self.title = title
            self.from = from
            self.id = id
            self.proof = proof
        }
    }

    public struct Day: Equatable, Codable, Hashable {
        public var items: [AgendaItem]
        public var streak: Int?

        public init(items: [AgendaItem], streak: Int? = nil) {
            self.items = items
            self.streak = streak
        }
    }

    public struct Schedule: Equatable, Codable, Hashable {
        public var label: String
        public var start: String
        public var end: String
        public var days: [Int]

        public init(label: String, start: String, end: String, days: [Int]) {
            self.label = label
            self.start = start
            self.end = end
            self.days = days
        }
    }

    public struct Window: Equatable, Codable, Hashable {
        public var from: Double
        public var to: Double

        public init(from: Double, to: Double) {
            self.from = from
            self.to = to
        }
    }

    public struct Snapshot: Equatable, Codable, Hashable {
        public var v: Int
        public var writtenAt: String
        public var days: [String: Day]
        public var focusEndsAt: Double?
        public var schedules: [Schedule]
        public var events: [Window]?
        public var strict: Bool
        public var style: Style?
        public var hat: String?

        public init(v: Int, writtenAt: String, days: [String: Day], focusEndsAt: Double?, schedules: [Schedule], events: [Window]? = nil, strict: Bool, style: Style?, hat: String? = nil) {
            self.v = v
            self.writtenAt = writtenAt
            self.days = days
            self.focusEndsAt = focusEndsAt
            self.schedules = schedules
            self.events = events
            self.strict = strict
            self.style = style
            self.hat = hat
        }
    }

    public struct Input {
        public var tasks: [ToDo]
        public var dailies: [Daily]
        public var habits: [Habit]
        public var focusSession: FocusSession?
        public var scheduledBlocks: [ScheduledBlock]
        public var calendarWindows: [CalendarWindow]
        public var strictEnabled: Bool
        public var style: Style?
        public var hat: PeekHat?
        public var now: Date
        public var timeZone: TimeZone

        public init(tasks: [ToDo], dailies: [Daily], habits: [Habit], focusSession: FocusSession?, scheduledBlocks: [ScheduledBlock], calendarWindows: [CalendarWindow] = [], strictEnabled: Bool, style: Style?, hat: PeekHat? = nil, now: Date, timeZone: TimeZone = .current) {
            self.tasks = tasks
            self.dailies = dailies
            self.habits = habits
            self.focusSession = focusSession
            self.scheduledBlocks = scheduledBlocks
            self.calendarWindows = calendarWindows
            self.strictEnabled = strictEnabled
            self.style = style
            self.hat = hat
            self.now = now
            self.timeZone = timeZone
        }
    }

    public static func build(_ input: Input) -> Snapshot {
        let now = input.now
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = input.timeZone

        var days: [String: Day] = [:]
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

        let events = input.calendarWindows.compactMap { window -> Window? in
            guard let start = BlockerRules.date(fromISO: window.start), let end = BlockerRules.date(fromISO: window.end), end > now else { return nil }
            return Window(from: BlockerRules.milliseconds(start), to: BlockerRules.milliseconds(end))
        }

        return Snapshot(
            v: version,
            writtenAt: BlockerRules.isoString(now),
            days: days,
            focusEndsAt: focusEndsAt.flatMap { $0.isFinite ? $0 : nil },
            schedules: schedules,
            events: events.isEmpty ? nil : events,
            strict: input.strictEnabled,
            style: input.style,
            hat: input.hat?.rawValue
        )
    }

    public static func bestCurrentStreak(_ dailies: [Daily], habits: [Habit], now: Date, timeZone: TimeZone = .current) -> Int {
        let today = TasksFormat.localDay(now, timeZone: timeZone)
        var best = 0
        for daily in dailies { best = max(best, ItemRules.dailyStreak(daily, today: today)) }
        for habit in habits { best = max(best, ItemRules.habitStreak(habit, today: today)) }
        return best
    }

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
        let sortedDailies = fromDailies.enumerated()
            .sorted { $0.element.order != $1.element.order ? $0.element.order < $1.element.order : $0.offset < $1.offset }
            .map(\.element.item)

        return Array((fromTasks + sortedDailies).prefix(itemsMax))
    }

    public static func serialize(_ snapshot: Snapshot) -> String {
        var out = "{\"v\":\(snapshot.v),\"writtenAt\":\(jsonString(snapshot.writtenAt)),\"days\":{"
        var first = true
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
        out += "]"
        if let events = snapshot.events {
            let spans = events.map { "{\"from\":\(BlockerRules.jsNumber($0.from)),\"to\":\(BlockerRules.jsNumber($0.to))}" }
            out += ",\"events\":[\(spans.joined(separator: ","))]"
        }
        out += ",\"strict\":\(snapshot.strict),\"style\":"
        if let style = snapshot.style {
            out += "{\"theme\":\(jsonString(style.theme)),\"message\":\(jsonString(style.message))}"
        } else {
            out += "null"
        }
        if let hat = snapshot.hat { out += ",\"hat\":\(jsonString(hat))" }
        return out + "}"
    }

    public static func contentKey(_ snapshot: Snapshot) -> String {
        var bare = snapshot
        bare.writtenAt = ""
        return serialize(bare)
    }

    public struct WidgetState: Equatable {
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

    public static func widgetState(tasks: [ToDo], dailies: [Daily], now: Date, timeZone: TimeZone = .current) -> WidgetState {
        let today = TasksFormat.localDay(now, timeZone: timeZone)
        let lock = TaskRules.lockState(
            tasks: tasks, dailies: dailies, today: today,
            weekday: TasksFormat.weekday(now, timeZone: timeZone), nowMinutes: TasksFormat.minutesOfDay(now, timeZone: timeZone)
        )
        return WidgetState(date: today, lockingLeft: lock.lockingLeft, allLockingDone: lock.allLockingDone, hasLockingToday: lock.hasLockingToday)
    }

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

    static func clip(_ text: String, max: Int) -> String {
        let oneLine = oneLine(of: text)
        let chars = Array(oneLine.unicodeScalars)
        return chars.count <= max ? oneLine : trimEnd(join(chars.prefix(max - 1))) + "\u{2026}"
    }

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

    static func isWhitespace(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x09...0x0D, 0x20, 0xA0, 0xFEFF, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000:
            return true
        default:
            return false
        }
    }

    static func isClockTime(_ text: String) -> Bool {
        let bytes = Array(text.utf8)
        guard bytes.count == 5, bytes[2] == 0x3A, (0x30...0x39).contains(bytes[1]), (0x30...0x39).contains(bytes[4]), (0x30...0x35).contains(bytes[3]) else { return false }
        return bytes[0] == 0x30 || bytes[0] == 0x31 || (bytes[0] == 0x32 && bytes[1] <= 0x33)
    }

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
