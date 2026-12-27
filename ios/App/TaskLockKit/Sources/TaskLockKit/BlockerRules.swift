import Foundation

/// The Blocker tab's edits and the shield drivers' inputs as pure functions
/// (roadmap P3-04b; docs/research/native-blocker-plan.md, section 4): ports
/// of src/lib/blockerActions.ts (the scheduled-block reducer with its event,
/// Strict Mode's and the switch's events, the first-selection rule, the
/// picker's events, the focus session's events and the once-only end report,
/// what the sync is planned from, the dates the re-arm schedules are
/// registered for), of the three session and block-window functions of
/// src/lib/focusSessions.ts and of the two pending-date helpers of
/// src/lib/storeLogic.ts. They restate `useStore.ts`, `useScreenTime.ts` and
/// `BlockerView.tsx` action for action and prop for prop, so the native
/// Blocker tab and the coordinator of P3-04b change nothing a user, the OS or
/// a funnel sees.
///
/// Held with XCTest to `src/lib/__fixtures__/blocker-rules.json`, a frozen
/// snapshot of what the web build answered, in America/New_York, which the
/// XCTest suite alone reads: every function that reads a clock takes `now`,
/// and one that reads the calendar takes the time zone too, so a case reads
/// the same wherever it runs.
///
/// Nothing here talks to storage, telemetry or Screen Time: the writers
/// (`BlockerWriters.swift`) write the key and the callers send `events`.
public enum BlockerRules {
    /// One telemetry event with its properties, as `BlockerEvent`.
    public struct Event: Equatable {
        public let event: TelemetryEvent
        public let props: [String: TelemetryProp]

        public init(event: TelemetryEvent, props: [String: TelemetryProp]) {
            self.event = event
            self.props = props
        }
    }

    // MARK: The scheduled blocks (useStore's addSchedule, editSchedule, deleteSchedule, toggleSchedule)

    /// A change to `tl_schedules`, as `ScheduleAction`.
    public enum ScheduleAction: Equatable {
        case add(block: ScheduledBlock)
        case edit(id: String, updates: ScheduleUpdates)
        case delete(id: String)
        /// The row's switch: enabled, or disabled.
        case toggle(id: String)
        /// A break (P3-20): the block paused until `snooze` ends, or, with nil, back on now.
        case snooze(id: String, snooze: ScheduleSnooze?)
    }

    /// What an edit changes (`Partial<ScheduledBlock>`): a field left out (nil here) is left as it was.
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
        /// The new list; the same list when nothing changed.
        public let blocks: [ScheduledBlock]
        /// `scheduled_block_changed`, with the count after the change; nil when the id is unknown.
        public let event: Event?

        public init(blocks: [ScheduledBlock], event: Event? = nil) {
            self.blocks = blocks
            self.event = event
        }
    }

    private static func scheduleChange(_ kind: String, after: Int) -> Event {
        Event(event: .scheduledBlockChanged, props: ["action": .string(kind), "blocks": .string(TelemetryBuckets.smallCount(Double(after)))])
    }

    /// `applyScheduleAction`. An unknown id changes nothing and sends nothing; an add always appends.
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

    /// `{ ...block, ...updates }`: a field the update names takes its value, everything else (unknown fields included) stays.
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

    // MARK: Strict Mode and the blocking switch

    /// `strictModeEvent`: `strict_mode_changed` when the setting really changes; nothing for the value it already had.
    public static func strictModeEvent(before: Bool, value: Bool) -> Event? {
        value == before ? nil : Event(event: .strictModeChanged, props: ["enabled": .bool(value)])
    }

    /// `blockingSwitchEvent`: `blocking_enabled` / `blocking_disabled` for a deliberate toggle (`toggle`) or an automatic switch (`auto`). No source, no event: the hook only reports a change that says where it came from (`setEnabled(value)` with none writes the key silently).
    public static func blockingSwitchEvent(_ value: Bool, source: String?) -> Event? {
        guard let source else { return nil }
        return Event(event: value ? .blockingEnabled : .blockingDisabled, props: ["source": .string(source)])
    }

    /// Which selection a picker edits (`type` of `selectApps`): the main one, or the focus one.
    public enum PickerType: String, Equatable {
        case tasks
        case focus
    }

    /// `firstSelectionEnablesBlocking` (`useScreenTime.chooseApps`): choosing apps for the task lock for the first time *is* the decision to block them, so the switch turns on by itself; only then, so a deliberate "off" is never overridden later. The focus list and an empty pick never turn it on.
    public static func firstSelectionEnablesBlocking(count: Int, hadSelection: Bool, enabled: Bool, type: PickerType) -> Bool {
        type == .tasks && count > 0 && !hadSelection && !enabled
    }

    /// `appsPickerEvent`: what the picker's close reports (`chooseApps`): a selection made, or the picker dismissed with nothing new.
    public static func appsPickerEvent(count: Int, source: String, type: PickerType) -> Event {
        count > 0
            ? Event(event: .screenTimeAppsSelected, props: ["source": .string(source), "type": .string(type.rawValue), "count": .number(Double(count))])
            : Event(event: .screenTimeAppsPickerDismissed, props: ["source": .string(source), "type": .string(type.rawValue)])
    }

    // MARK: Focus sessions (useStore's startFocus, cancelFocus and the end report)

    /// Why a session ended: cancelled by the user, refused by native (no focus apps chosen, so nothing was ever blocked), or run out.
    public enum FocusEndReason: String, Equatable {
        case cancelled
        case startFailed = "start_failed"
        case completed
    }

    /// `focusStartedEvent`: `focus_started` with the preset as a label, and `try_now` for the first run's one-off lock (P1-14).
    public static func focusStartedEvent(durationMinutes: Double, source: String?) -> Event {
        var props: [String: TelemetryProp] = ["duration_min": .string(jsNumber(durationMinutes))]
        if let source { props["source"] = .string(source) }
        return Event(event: .focusStarted, props: props)
    }

    /// `focusEndedEarlyEvent`: `focus_ended` for a session ended before its time: cancelled by the user, or refused by native, with the time in foreground as a bucket. `nowMs` is epoch milliseconds. Nothing for a session already over.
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

    /// `focusEndedCompletedEvent`: `focus_ended` for a session that ran its full length. No `elapsed`: the duration says it.
    public static func focusEndedCompletedEvent(_ session: FocusSession) -> Event {
        Event(event: .focusEnded, props: ["reason": .string(FocusEndReason.completed.rawValue), "duration_min": .string(jsNumber(session.duration))])
    }

    /// `shouldReportFocusEnd`: whether the end of a session that ran its full length is this build's to report (`useStore`'s effect): only a session this build reported as started (`tl_focus_telemetry` names it) whose end was not reported yet. A session started by an older build has no marker and never reports an end.
    public static func shouldReportFocusEnd(marker: FocusTelemetryMarker?, session: FocusSession?) -> Bool {
        guard let session, !session.completed, let marker, !marker.ended else { return false }
        return marker.id == session.id
    }

    // MARK: The shield drivers' inputs (blockerInputs)

    /// `BlockerInput`: the store and the clock, as App.tsx hands them to the effects.
    public struct Input {
        public var tasks: [ToDo]
        public var dailies: [Daily]
        public var scheduledBlocks: [ScheduledBlock]
        public var focusSession: FocusSession?
        /// `tl_emergency_pass`: when the shield comes back.
        public var emergencyPass: EmergencyPass?
        /// `tl_screentime_enabled`.
        public var enabled: Bool
        /// The local day, `YYYY-MM-DD`.
        public var today: String
        public var now: Date
        public var timeZone: TimeZone
        /// A calendar window (P3-14) is running: it shields the schedule store as a block does.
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

    /// `emergencyActive` (`useStore`): when the pass pauses the task lock and the blocks.
    public static func emergencyActive(_ pass: EmergencyPass?, nowMs: Double) -> Bool {
        pass.map { $0.expiresAt > nowMs } ?? false
    }

    /// `blockerInputs`: what `App.tsx` hands the shield sync (`planShieldSync(desiredShields(inputs), status)`): the lock state over today's items, a block in its window, a session still running, a pass still running. Always today's items: the lock ignores the calendar's selected date.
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

    /// `mainShieldContext`: the context of the `first_shield_applied` a plan causes (`useScreenTime.sync`): the task lock when it newly shields the main selection, else a block when that does; nil when the plan changes neither (a focus shield is reported by the focus start, with its own `try_now`).
    public static func mainShieldContext(_ plan: ShieldSync.Targets, status: ShieldSync.Status) -> String? {
        if plan.tasks && !status.tasksBlocking { return "tasks" }
        if plan.schedule && !status.scheduleBlocking { return "schedule" }
        return nil
    }

    /// The context of `first_shield_applied` after one shield sync (P3-30): what the plan newly shields, else a shield on the main selection that was up already and stays. The monitor extension can raise the lock before the app's own sync reads the stores: registering a schedule whose window is running makes iOS start it at once, so the sync then finds nothing to change. Judged by the plan alone, most new installs' first lock went unreported. Asked at every sync; the once-set keeps it to one event per install. Nil without approved access, as nothing is planned then.
    public static func shieldContextAfterSync(plan: ShieldSync.Targets?, status: ShieldSync.Status) -> String? {
        guard status.authorization == .approved else { return nil }
        if let plan, let context = mainShieldContext(plan, status: status) { return context }
        if plan?.tasks ?? status.tasksBlocking { return "tasks" }
        if plan?.schedule ?? status.scheduleBlocking { return "schedule" }
        return nil
    }

    // MARK: The coordinator's next deadline (the web's own timer)

    /// An end more than a day away is not waited for: the coordinator's tick and its foreground read again.
    private static let deadlineHorizon: TimeInterval = 24 * 60 * 60

    /// `nextDeadline`: the next instant the coordinator must act on its own, from the stored session, the stored pass and the clock: the end of a session still running, or of a pass still running, whichever comes first. Nil when there is nothing to wait for: nothing stored, a session that is over or was cancelled (stored completed), a pass that is over, an end that does not read, or an end more than a day away. The web layer acted at these instants itself: `useStore` armed `setTimeout(report, left)` when a session started, so `focus_ended` with `completed` went out at the second `endsAt` passed, and its one-second tick lifted the focus shield and re-locked after the pass. A session that is already over is not a deadline: it is settled wherever the coordinator arms its timer (`settleFocus`: start, foreground, every tick) and reported before another is written (`startFocus`), so the timer never chases a past instant.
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

    /// The dates and times the native re-arm schedules are registered for (`App.tsx`'s `pendingLockDates`, `pendingTimedLockDates`).
    public struct PendingSchedules: Equatable {
        /// Days with an open locking to-do, or an all-day locking daily due and not done: the midnight schedule's.
        public let dates: [String]
        /// Per `HH:MM` start time of a timed locking daily, the days it is due and not done: one repeating schedule each.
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

    /// What the schedule sync registers and stops (the plugin's `updateSchedule` body, the coordinator's from P3-04b step 4): the midnight re-lock when a day with all-day locking items is pending, and one timed re-lock per start time that has a day pending. Armed only with the switch on, an approval and a selection: a switch-off arms nothing, whatever else is true, so its sync stops both families.
    public struct ScheduleArming: Equatable {
        public let midnight: Bool
        /// Each a local `HH:MM`, as `PendingSchedules.timedDates` is keyed.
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

    /// `activeScheduleIds`: the blocks in their window now, by id: what the screen marks "Active" (`ScheduledBlocksCard`).
    public static func activeScheduleIds(_ blocks: [ScheduledBlock], now: Date, timeZone: TimeZone = .current) -> [String] {
        computeActiveSchedules(blocks, now: now, timeZone: timeZone).map(\.id)
    }

    // MARK: Sessions and block windows (focusSessions.ts)

    /// `createFocusSession`: a session of `durationMinutes` from `now`. `startedAt` and `endsAt` are `Date.toISOString()` strings, the format `tl_focus` has always had.
    public static func createFocusSession(durationMinutes: Double, now: Date, id: String) -> FocusSession {
        FocusSession(id: id, duration: durationMinutes, startedAt: isoString(now), endsAt: isoString(now.addingTimeInterval(durationMinutes * 60)), completed: false)
    }

    /// `isFocusActive`.
    public static func isFocusActive(_ session: FocusSession?, now: Date) -> Bool {
        guard let session, !session.completed, let end = date(fromISO: session.endsAt) else { return false }
        return milliseconds(end) - milliseconds(now) > 0
    }

    /// `focusTimeRemaining`: the seconds left, never below 0; 0 for no session or one that is over (and for an end that does not read as a timestamp, where the web layer's sum would be NaN).
    public static func focusTimeRemaining(_ session: FocusSession?, now: Date) -> Int {
        guard let session, !session.completed, let end = date(fromISO: session.endsAt) else { return 0 }
        let ms = milliseconds(end) - milliseconds(now)
        guard ms.isFinite else { return 0 }
        return Int(max(0, (ms / 1000).rounded(.up)))
    }

    /// `computeActiveSchedules`: scheduled blocks in their window at `now`, as the native schedules the blocks are registered as: a block on day D starts at its start time on D, and when its end time is at or before its start it runs into D + 1. So a Monday 22:00-06:00 block is active Monday night and Tuesday morning, not Monday morning. A time that does not read as `HH:MM` (as JavaScript's `Number` reads it) never makes a block active, and neither does a break still holding at `now` (P3-20).
    public static func computeActiveSchedules(_ blocks: [ScheduledBlock], now: Date, timeZone: TimeZone = .current) -> [ScheduledBlock] {
        let today = TasksFormat.weekday(now, timeZone: timeZone)
        let yesterday = (today + 6) % 7
        let currentMinutes = Double(TasksFormat.minutesOfDay(now, timeZone: timeZone))
        return blocks.filter { block in
            guard block.enabled, !block.isSnoozed(at: now), let startMins = TaskRules.minutes(block.startTime), let endMins = TaskRules.minutes(block.endTime) else { return false }
            if endMins > startMins {
                return block.days.contains(today) && currentMinutes >= startMins && currentMinutes < endMins
            }
            // Crosses midnight (e.g. 22:00 to 06:00): today's block from its start, or yesterday's block until its end.
            return (block.days.contains(today) && currentMinutes >= startMins) || (block.days.contains(yesterday) && currentMinutes < endMins)
        }
    }

    // MARK: The pending dates (storeLogic.ts)

    /// `computePendingLockDates`: days (today onward, the next fourteen) with an incomplete locking to-do, plus days an all-day locking daily is due and not done. Timed dailies are left to `computePendingTimedLockDates`: they re-lock at their own start time, not at midnight.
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

    /// `computePendingTimedLockDates`: for each distinct start time among timed locking dailies, the days (today onward, the next fourteen) it should re-arm for, i.e. at least one daily due at that time isn't completed yet. Keyed by `HH:MM`, as `Daily.time`, so the native layer can register one repeating schedule per time-of-day.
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

    // MARK: JavaScript's dates and numbers

    /// A date the given number of whole days after `date` (`setDate(getDate() + days)`): the same time of day, across a clock change too.
    static func day(_ date: Date, offsetBy days: Int, timeZone: TimeZone) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(byAdding: .day, value: days, to: date)
    }

    /// `Date.parse` of an ISO 8601 timestamp with or without fractional seconds (the web layer writes `toISOString()`, with milliseconds, which a default ISO8601DateFormatter rejects). Nil for what JavaScript would read as NaN.
    public static func date(fromISO text: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return withFraction.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }

    /// `Date.prototype.toISOString()`: `YYYY-MM-DDTHH:mm:ss.sssZ`.
    public static func isoString(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    /// A date as the epoch milliseconds JavaScript counts (`getTime()`), rounded to the millisecond it stands for.
    static func milliseconds(_ date: Date) -> Double {
        (date.timeIntervalSince1970 * 1000).rounded()
    }

    /// `String(number)`: a whole number has no fraction.
    static func jsNumber(_ value: Double) -> String {
        guard value.isFinite else { return value.isNaN ? "NaN" : (value < 0 ? "-Infinity" : "Infinity") }
        if value == 0 { return "0" }
        if value == value.rounded(), abs(value) < 1e15 { return String(format: "%.0f", value) }
        return String(value)
    }
}

extension BlockerRules.ScheduleAction: Decodable {
    /// The web layer's `ScheduleAction` (src/lib/blockerActions.ts) as a request or a fixture carries it. A member that is missing or of the wrong type, a type this build does not know, or a block that does not read as one: an error, so the caller refuses the call and nothing is stored. What is extra is ignored, as a newer web layer's field would be.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        guard let type = try c.optional("type", as: String.self) else {
            throw DecodingError.dataCorruptedError(forKey: AnyKey("type"), in: c, debugDescription: "a schedule action needs a type")
        }
        switch type {
        case "add":
            self = .add(block: try c.required("block"))
        case "edit":
            // Qualified: inside an extension of the nested type, its sibling is not in scope unqualified.
            self = .edit(id: try c.required("id"), updates: try c.optional("updates") ?? BlockerRules.ScheduleUpdates())
        case "delete":
            self = .delete(id: try c.required("id"))
        case "toggle":
            self = .toggle(id: try c.required("id"))
        case "snooze":
            // `until`: the stored text of the break (`"forever"` or an instant); absent or null ends it.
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
