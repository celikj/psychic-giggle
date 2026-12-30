import Foundation

public enum BlockerRules {
    public struct Event: Equatable {
        public let event: TelemetryEvent
        public let props: [String: TelemetryProp]

        public init(event: TelemetryEvent, props: [String: TelemetryProp]) {
            self.event = event
            self.props = props
        }
    }

    public enum ScheduleAction: Equatable {
        case add(block: ScheduledBlock)
        case edit(id: String, updates: ScheduleUpdates)
        case delete(id: String)
        case toggle(id: String)
        case snooze(id: String, snooze: ScheduleSnooze?)
    }

    public struct ScheduleUpdates: Equatable {
        public var label: String?
        public var startTime: String?
        public var endTime: String?
        public var days: [Int]?
        public var enabled: Bool?

        public init(label: String? = nil, startTime: String? = nil, endTime: String? = nil, days: [Int]? = nil, enabled: Bool? = nil) {
            self.label = label
            self.startTime = startTime
            self.endTime = endTime
            self.days = days
            self.enabled = enabled
        }
    }

    public struct ScheduleResult: Equatable {
        public let blocks: [ScheduledBlock]
        public let event: Event?

        public init(blocks: [ScheduledBlock], event: Event? = nil) {
            self.blocks = blocks
            self.event = event
        }
    }

    private static func scheduleChange(_ kind: String, after: Int) -> Event {
        Event(event: .scheduledBlockChanged, props: ["action": .string(kind), "blocks": .string(TelemetryBuckets.smallCount(Double(after)))])
    }

    public static func apply(_ blocks: [ScheduledBlock], _ action: ScheduleAction) -> ScheduleResult {
        let same = ScheduleResult(blocks: blocks)
        switch action {
        case let .add(block):
            return ScheduleResult(blocks: blocks + [block], event: scheduleChange("added", after: blocks.count + 1))
        case let .edit(id, updates):
            guard blocks.contains(where: { $0.id == id }) else { return same }
            return ScheduleResult(
                blocks: blocks.map { block in
                    guard block.id == id else { return block }
                    return merged(block, updates)
                },
                event: scheduleChange("edited", after: blocks.count)
            )
        case let .delete(id):
            guard blocks.contains(where: { $0.id == id }) else { return same }
            return ScheduleResult(blocks: blocks.filter { $0.id != id }, event: scheduleChange("deleted", after: blocks.count - 1))
        case let .toggle(id):
            guard let before = blocks.first(where: { $0.id == id }) else { return same }
            return ScheduleResult(
                blocks: blocks.map { block in block.id == id ? with(block) { $0.enabled.toggle() } : block },
                event: scheduleChange(before.enabled ? "disabled" : "enabled", after: blocks.count)
            )
        case let .snooze(id, snooze):
            guard blocks.contains(where: { $0.id == id }) else { return same }
            return ScheduleResult(
                blocks: blocks.map { block in block.id == id ? ScheduleSnoozeRules.snoozed(block, snooze) : block },
                event: scheduleChange(ScheduleSnoozeRules.eventAction(snooze), after: blocks.count)
            )
        }
    }

    private static func merged(_ block: ScheduledBlock, _ updates: ScheduleUpdates) -> ScheduledBlock {
        with(block) { copy in
            if let label = updates.label { copy.label = label }
            if let startTime = updates.startTime { copy.startTime = startTime }
            if let endTime = updates.endTime { copy.endTime = endTime }
            if let days = updates.days { copy.days = days }
            if let enabled = updates.enabled { copy.enabled = enabled }
        }
    }

    private static func with(_ block: ScheduledBlock, _ change: (inout ScheduledBlock) -> Void) -> ScheduledBlock {
        var copy = block
        change(&copy)
        return copy
    }

    public static func strictModeEvent(before: Bool, value: Bool) -> Event? {
        value == before ? nil : Event(event: .strictModeChanged, props: ["enabled": .bool(value)])
    }

    public static func blockingSwitchEvent(_ value: Bool, source: String?) -> Event? {
        guard let source else { return nil }
        return Event(event: value ? .blockingEnabled : .blockingDisabled, props: ["source": .string(source)])
    }

    public enum PickerType: String, Equatable {
        case tasks
        case focus
    }

    public static func firstSelectionEnablesBlocking(count: Int, hadSelection: Bool, enabled: Bool, type: PickerType) -> Bool {
        type == .tasks && count > 0 && !hadSelection && !enabled
    }

    public static func appsPickerEvent(count: Int, source: String, type: PickerType) -> Event {
        count > 0
            ? Event(event: .screenTimeAppsSelected, props: ["source": .string(source), "type": .string(type.rawValue), "count": .number(Double(count))])
            : Event(event: .screenTimeAppsPickerDismissed, props: ["source": .string(source), "type": .string(type.rawValue)])
    }

    public enum FocusEndReason: String, Equatable {
        case cancelled
        case startFailed = "start_failed"
        case completed
    }

    public static func focusStartedEvent(durationMinutes: Double, source: String?) -> Event {
        var props: [String: TelemetryProp] = ["duration_min": .string(jsNumber(durationMinutes))]
        if let source { props["source"] = .string(source) }
        return Event(event: .focusStarted, props: props)
    }

    public static func focusEndedEarlyEvent(_ session: FocusSession, reason: FocusEndReason, nowMs: Double) -> Event? {
        guard !session.completed else { return nil }
        let startedMs = date(fromISO: session.startedAt).map { milliseconds($0) } ?? .nan
        return Event(
            event: .focusEnded,
            props: [
                "reason": .string(reason.rawValue),
                "duration_min": .string(jsNumber(session.duration)),
                "elapsed": .string(TelemetryBuckets.foregroundTime(nowMs - startedMs)),
            ]
        )
    }

    public static func focusEndedCompletedEvent(_ session: FocusSession) -> Event {
        Event(event: .focusEnded, props: ["reason": .string(FocusEndReason.completed.rawValue), "duration_min": .string(jsNumber(session.duration))])
    }

    public static func shouldReportFocusEnd(marker: FocusTelemetryMarker?, session: FocusSession?) -> Bool {
        guard let session, !session.completed, let marker, !marker.ended else { return false }
        return marker.id == session.id
    }

    public struct Input {
        public var tasks: [ToDo]
        public var dailies: [Daily]
        public var scheduledBlocks: [ScheduledBlock]
        public var focusSession: FocusSession?
        public var emergencyPass: EmergencyPass?
        public var enabled: Bool
        public var today: String
        public var now: Date
        public var timeZone: TimeZone
        public var calendarActive: Bool

        public init(tasks: [ToDo], dailies: [Daily], scheduledBlocks: [ScheduledBlock], focusSession: FocusSession?, emergencyPass: EmergencyPass?, enabled: Bool, today: String, now: Date, timeZone: TimeZone = .current, calendarActive: Bool = false) {
            self.tasks = tasks
            self.dailies = dailies
            self.scheduledBlocks = scheduledBlocks
            self.focusSession = focusSession
            self.emergencyPass = emergencyPass
            self.enabled = enabled
            self.today = today
            self.now = now
            self.timeZone = timeZone
            self.calendarActive = calendarActive
        }
    }

    public static func emergencyActive(_ pass: EmergencyPass?, nowMs: Double) -> Bool {
        pass.map { $0.expiresAt > nowMs } ?? false
    }

    public static func blockerInputs(_ i: Input) -> ShieldSync.Inputs {
        let lock = TaskRules.lockState(
            tasks: i.tasks, dailies: i.dailies, today: i.today,
            weekday: TasksFormat.weekday(i.now, timeZone: i.timeZone), nowMinutes: TasksFormat.minutesOfDay(i.now, timeZone: i.timeZone)
        )
        return ShieldSync.Inputs(
            enabled: i.enabled,
            tasksPending: !lock.allLockingDone,
            scheduleActive: i.calendarActive || !computeActiveSchedules(i.scheduledBlocks, now: i.now, timeZone: i.timeZone).isEmpty,
            focusActive: isFocusActive(i.focusSession, now: i.now),
            emergencyActive: emergencyActive(i.emergencyPass, nowMs: milliseconds(i.now))
        )
    }

    public static func mainShieldContext(_ plan: ShieldSync.Targets, status: ShieldSync.Status) -> String? {
        if plan.tasks && !status.tasksBlocking { return "tasks" }
        if plan.schedule && !status.scheduleBlocking { return "schedule" }
        return nil
    }

    public static func shieldContextAfterSync(plan: ShieldSync.Targets?, status: ShieldSync.Status) -> String? {
        guard status.authorization == .approved else { return nil }
        if let plan, let context = mainShieldContext(plan, status: status) { return context }
        if plan?.tasks ?? status.tasksBlocking { return "tasks" }
        if plan?.schedule ?? status.scheduleBlocking { return "schedule" }
        return nil
    }

    private static let deadlineHorizon: TimeInterval = 24 * 60 * 60

    public static func nextDeadline(session: FocusSession?, emergencyPass: EmergencyPass?, now: Date) -> Date? {
        let nowMs = milliseconds(now)
        var next: Date?
        if let session, !session.completed, let end = date(fromISO: session.endsAt), milliseconds(end) > nowMs {
            next = end
        }
        if let pass = emergencyPass, pass.expiresAt > nowMs {
            let end = now.addingTimeInterval((pass.expiresAt - nowMs) / 1000)
            next = next.map { min($0, end) } ?? end
        }
        guard let next, next.timeIntervalSince(now) <= deadlineHorizon else { return nil }
        return next
    }

    public struct PendingSchedules: Equatable {
        public let dates: [String]
        public let timedDates: [String: [String]]

        public init(dates: [String], timedDates: [String: [String]]) {
            self.dates = dates
            self.timedDates = timedDates
        }
    }

    public static func pendingLockSchedules(tasks: [ToDo], dailies: [Daily], today: String, now: Date, timeZone: TimeZone = .current) -> PendingSchedules {
        PendingSchedules(
            dates: computePendingLockDates(tasks: tasks, dailies: dailies, today: today, now: now, timeZone: timeZone),
            timedDates: computePendingTimedLockDates(dailies: dailies, now: now, timeZone: timeZone)
        )
    }

    public struct ScheduleArming: Equatable {
        public let midnight: Bool
        public let times: Set<String>

        public init(midnight: Bool, times: Set<String>) {
            self.midnight = midnight
            self.times = times
        }
    }

    public static func scheduleArming(enabled: Bool, approved: Bool, hasSelection: Bool, dates: [String], timedDates: [String: [String]]) -> ScheduleArming {
        let armed = enabled && approved && hasSelection
        return ScheduleArming(midnight: armed && !dates.isEmpty, times: armed ? Set(timedDates.filter { !$0.value.isEmpty }.keys) : [])
    }

    public static let shortestBlockMinutes = 15

    public static func isTooShort(startTime: String, endTime: String) -> Bool {
        (1..<shortestBlockMinutes).contains(SleepRules.minutes(bedtime: startTime, wake: endTime))
    }

    public static func activeScheduleIds(_ blocks: [ScheduledBlock], now: Date, timeZone: TimeZone = .current) -> [String] {
        computeActiveSchedules(blocks, now: now, timeZone: timeZone).map(\.id)
    }

    public static func createFocusSession(durationMinutes: Double, now: Date, id: String) -> FocusSession {
        FocusSession(id: id, duration: durationMinutes, startedAt: isoString(now), endsAt: isoString(now.addingTimeInterval(durationMinutes * 60)), completed: false)
    }

    public static func isFocusActive(_ session: FocusSession?, now: Date) -> Bool {
        guard let session, !session.completed, let end = date(fromISO: session.endsAt) else { return false }
        return milliseconds(end) - milliseconds(now) > 0
    }

    public static func focusTimeRemaining(_ session: FocusSession?, now: Date) -> Int {
        guard let session, !session.completed, let end = date(fromISO: session.endsAt) else { return 0 }
        let ms = milliseconds(end) - milliseconds(now)
        guard ms.isFinite else { return 0 }
        return Int(max(0, (ms / 1000).rounded(.up)))
    }

    public static func computeActiveSchedules(_ blocks: [ScheduledBlock], now: Date, timeZone: TimeZone = .current) -> [ScheduledBlock] {
        let today = TasksFormat.weekday(now, timeZone: timeZone)
        let yesterday = (today + 6) % 7
        let currentMinutes = Double(TasksFormat.minutesOfDay(now, timeZone: timeZone))
        return blocks.filter { block in
            guard block.enabled, !block.isSnoozed(at: now), let startMins = TaskRules.minutes(block.startTime), let endMins = TaskRules.minutes(block.endTime) else { return false }
            if endMins > startMins {
                return block.days.contains(today) && currentMinutes >= startMins && currentMinutes < endMins
            }
            return (block.days.contains(today) && currentMinutes >= startMins) || (block.days.contains(yesterday) && currentMinutes < endMins)
        }
    }

    public static func computePendingLockDates(tasks: [ToDo], dailies: [Daily], today: String, now: Date, timeZone: TimeZone = .current) -> [String] {
        var dates = Set(tasks.filter { $0.isLocking && !$0.completed && $0.date >= today }.map(\.date))
        let allDayLocking = dailies.filter { $0.isLocking && ($0.time ?? "").isEmpty }
        for offset in 0..<14 {
            guard let instant = day(now, offsetBy: offset, timeZone: timeZone) else { continue }
            let day = TasksFormat.localDay(instant, timeZone: timeZone)
            let weekday = TasksFormat.weekday(instant, timeZone: timeZone)
            if allDayLocking.contains(where: { $0.targetDays.contains(weekday) && !($0.completedDates ?? []).contains(day) }) {
                dates.insert(day)
            }
        }
        return dates.sorted()
    }

    public static func computePendingTimedLockDates(dailies: [Daily], now: Date, timeZone: TimeZone = .current) -> [String: [String]] {
        var byTime: [String: [Daily]] = [:]
        for daily in dailies where daily.isLocking && !(daily.time ?? "").isEmpty {
            byTime[daily.time ?? "", default: []].append(daily)
        }
        var result: [String: [String]] = [:]
        for (time, due) in byTime {
            var dates: [String] = []
            for offset in 0..<14 {
                guard let instant = day(now, offsetBy: offset, timeZone: timeZone) else { continue }
                let day = TasksFormat.localDay(instant, timeZone: timeZone)
                let weekday = TasksFormat.weekday(instant, timeZone: timeZone)
                if due.contains(where: { $0.targetDays.contains(weekday) && !($0.completedDates ?? []).contains(day) }) {
                    dates.append(day)
                }
            }
            if !dates.isEmpty { result[time] = dates }
        }
        return result
    }

    static func day(_ date: Date, offsetBy days: Int, timeZone: TimeZone) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(byAdding: .day, value: days, to: date)
    }

    public static func date(fromISO text: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return withFraction.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }

    public static func isoString(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    static func milliseconds(_ date: Date) -> Double {
        (date.timeIntervalSince1970 * 1000).rounded()
    }

    static func jsNumber(_ value: Double) -> String {
        guard value.isFinite else { return value.isNaN ? "NaN" : (value < 0 ? "-Infinity" : "Infinity") }
        if value == 0 { return "0" }
        if value == value.rounded(), abs(value) < 1e15 { return String(format: "%.0f", value) }
        return String(value)
    }
}

extension BlockerRules.ScheduleAction: Decodable {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        guard let type = try c.optional("type", as: String.self) else {
            throw DecodingError.dataCorruptedError(forKey: AnyKey("type"), in: c, debugDescription: "a schedule action needs a type")
        }
        switch type {
        case "add":
            self = .add(block: try c.required("block"))
        case "edit":
            self = .edit(id: try c.required("id"), updates: try c.optional("updates") ?? BlockerRules.ScheduleUpdates())
        case "delete":
            self = .delete(id: try c.required("id"))
        case "toggle":
            self = .toggle(id: try c.required("id"))
        case "snooze":
            let text: String? = try c.optional("until")
            self = .snooze(id: try c.required("id"), snooze: text.flatMap(ScheduleSnooze.init(storedText:)))
        default:
            throw DecodingError.dataCorruptedError(forKey: AnyKey("type"), in: c, debugDescription: "not a schedule action this build knows")
        }
    }
}

extension BlockerRules.ScheduleUpdates: Decodable {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        self.init(
            label: try c.optional("label"),
            startTime: try c.optional("startTime"),
            endTime: try c.optional("endTime"),
            days: try c.optional("days"),
            enabled: try c.optional("enabled")
        )
    }
}
