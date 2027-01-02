import Foundation
import Observation

public enum BlockerScreenRules {
    public struct LockingItem: Equatable, Identifiable {
        public let id: String
        public let title: String
        public let done: Bool
        public let time: String?

        public init(id: String, title: String, done: Bool, time: String? = nil) {
            self.id = id
            self.title = title
            self.done = done
            self.time = time
        }
    }

    public enum HeaderLine: Equatable {
        case finishItem
        case lockAgainAt
        case appsOpen
        case noLockingItems
    }

    public enum SwitchLine: Equatable {
        case off
        case lockedNow
        case unlockedAllDone
    }

    public enum LockPill: Equatable {
        case locked
        case unlocked
    }

    public enum AuthProblem: Equatable {
        case result
        case denied
    }

    public struct Progress: Equatable {
        public let done: Int
        public let total: Int
        public let percent: Int

        public init(done: Int, total: Int, percent: Int) {
            self.done = done
            self.total = total
            self.percent = percent
        }
    }

    public static func headerLine(allLockingDone: Bool, nextGateTime: String?, lockingItemCount: Int) -> HeaderLine {
        if !allLockingDone { return .finishItem }
        if let nextGateTime, !nextGateTime.isEmpty { return .lockAgainAt }
        if lockingItemCount > 0 { return .appsOpen }
        return .noLockingItems
    }

    public static func lockingItemsToday(tasks: [ToDo], dailies: [Daily], today: String, lock: TaskRules.LockState, isDone: (Daily) -> Bool) -> [LockingItem] {
        let fromTasks = tasks.filter { $0.date == today && $0.isLocking }.map { LockingItem(id: "t-\($0.id)", title: $0.title, done: $0.completed) }
        let fromDailies = dailies.filter { $0.isLocking && lock.dueDailyIds.contains($0.id) }.map { daily in
            LockingItem(id: "d-\(daily.id)", title: daily.title, done: isDone(daily), time: (daily.time ?? "").isEmpty ? nil : daily.time)
        }
        return fromTasks + fromDailies
    }

    public static func lockingProgress(_ items: [LockingItem]) -> Progress {
        let done = items.filter(\.done).count
        return Progress(done: done, total: items.count, percent: items.isEmpty ? 100 : Int((Double(done) / Double(items.count) * 100).rounded()))
    }

    public static func switchLines(enabled: Bool, blocking: Bool) -> (line: SwitchLine, pill: LockPill) {
        (line: !enabled ? .off : blocking ? .lockedNow : .unlockedAllDone, pill: blocking ? .locked : .unlocked)
    }

    public static func authProblemKind(last: ScreenTimeAuthResult?, authorization: ScreenTimeAuthorization) -> AuthProblem? {
        if let last, last.outcome != .granted { return .result }
        if authorization == .denied { return .denied }
        return nil
    }
}

@Observable
@MainActor
public final class BlockerModel {
    public enum Alert: Equatable {
        case strictIsActive
        case strictHoldsTheLock
        case nightIsLocked
        case couldNotSave
        case listNotReadable
    }

    public enum Confirmation: Equatable {
        case enableStrict
        case emergencyPass
    }

    public struct ScheduleForm: Equatable {
        public var label: String
        public var startTime: String
        public var endTime: String
        public var days: [Int]

        public init(label: String = "", startTime: String = "09:00", endTime: String = "17:00", days: [Int] = [1, 2, 3, 4, 5]) {
            self.label = label
            self.startTime = startTime
            self.endTime = endTime
            self.days = days
        }

        public var isTooShort: Bool { BlockerRules.isTooShort(startTime: startTime, endTime: endTime) }

        public var canSave: Bool { !days.isEmpty && !isTooShort }

        public mutating func toggleDay(_ day: Int) {
            if let index = days.firstIndex(of: day) {
                days.remove(at: index)
            } else {
                days.append(day)
                days.sort()
            }
        }
    }

    public private(set) var tasks: [ToDo] = []
    public private(set) var dailies: [Daily] = []
    public private(set) var scheduledBlocks: [ScheduledBlock] = []
    public private(set) var focusSession: FocusSession?
    public private(set) var strictEnabled = false
    public private(set) var emergencyPass: EmergencyPass?
    public private(set) var enabled = false

    public private(set) var status: ShieldSync.Status

    public private(set) var today: String
    public private(set) var weekday: Int
    public private(set) var nowMinutes: Int
    public private(set) var now: Date
    public private(set) var confirmation: Confirmation?
    public private(set) var alert: Alert?
    public private(set) var lastAuth: ScreenTimeAuthResult?
    public private(set) var busy = false
    public private(set) var startProblem: BlockerFocusStart?
    public var startFailed: Bool { startProblem != nil }
    public private(set) var scheduleForm: ScheduleForm?
    public private(set) var waitingRoom = WaitingRoomSettings.standard
    public private(set) var waitingRoomSeconds: Int?
    public private(set) var sleep = SleepSettings()
    public private(set) var calendar = CalendarSettings()
    public private(set) var earlyStop: EarlyStop?
    public private(set) var earlyStopSeconds: Int?
    private var earlyStops: EarlyStops?
    @ObservationIgnored private var calendarChange: (@MainActor () -> Void)?
    public let snooze: ScheduleSnoozeFlow

    private let store: PersistedStore
    private let telemetry: Telemetry
    private let screenTime: (any BlockerScreenTime)?
    private let haptics: (any BlockerHaptics)?
    public let appName: String
    private let newId: @MainActor () -> String
    private let clock: @Sendable () -> Date
    private let timeZone: @Sendable () -> TimeZone
    private let showSettings: @MainActor () -> Void
    private let authMessage: (ScreenTimeAuthResult) -> String
    public let onMac: Bool
    @ObservationIgnored private let sessionOnce: SessionOnce
    private let isPremium: @MainActor () -> Bool
    @ObservationIgnored private var observation: PersistedStore.Observation?
    @ObservationIgnored private var clockJob: ItemsJob?

    private static let keysRead: Set<String> = Set([StoredKey.tasks, .dailies, .schedules, .focus, .strict, .emergencyPass, .screenTimeEnabled, .waitingRoom, .sleep, .earlyStops, .calendar].map(\.rawValue))

    public static let emergencyPassMinutes = ItemRules.emergencyPassMinutes

    public init(
        store: PersistedStore = .shared,
        telemetry: Telemetry = .shared,
        screenTime: (any BlockerScreenTime)? = nil,
        haptics: (any BlockerHaptics)? = nil,
        appName: String,
        newId: @escaping @MainActor () -> String = { UUID().uuidString.lowercased() },
        now: @escaping @Sendable () -> Date = { Date() },
        timeZone: @escaping @Sendable () -> TimeZone = { .current },
        openSettings: @escaping @MainActor () -> Void = {},
        authMessage: @escaping (ScreenTimeAuthResult) -> String = { $0.message ?? "" },
        onMac: Bool = DeviceKind.isMac,
        sessionOnce: SessionOnce = .shared,
        isPremium: @escaping @MainActor () -> Bool = { false }
    ) {
        self.store = store
        self.telemetry = telemetry
        self.screenTime = screenTime
        self.haptics = haptics
        self.appName = appName
        self.newId = newId
        self.clock = now
        self.timeZone = timeZone
        self.showSettings = openSettings
        self.authMessage = authMessage
        self.onMac = onMac
        self.sessionOnce = sessionOnce
        self.isPremium = isPremium
        snooze = ScheduleSnoozeFlow(now: now)
        let date = now()
        self.now = date
        today = TasksFormat.localDay(date, timeZone: timeZone())
        weekday = TasksFormat.weekday(date, timeZone: timeZone())
        nowMinutes = TasksFormat.minutesOfDay(date, timeZone: timeZone())
        status = screenTime?.status() ?? .unavailable
        readStore()
        snooze.apply = { [weak self] action in self?.request(.schedule(action)) }
        snooze.waits = { [weak self] action in self?.passes(.schedule(action)) == false }
        observation = store.observe { [weak self] change in
            guard Self.keysRead.contains(change.key) else { return }
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.readStore() }
            } else {
                Task { @MainActor in self?.readStore() }
            }
        }
    }

    private func readStore() {
        tasks = store.list(ToDo.self, for: .tasks)?.items ?? []
        dailies = store.list(Daily.self, for: .dailies)?.items ?? []
        scheduledBlocks = store.list(ScheduledBlock.self, for: .schedules)?.items ?? []
        focusSession = store.value(FocusSession.self, for: .focus)
        strictEnabled = store.value(Bool.self, for: .strict) ?? false
        emergencyPass = store.value(EmergencyPass.self, for: .emergencyPass)
        enabled = store.value(Bool.self, for: .screenTimeEnabled) ?? false
        waitingRoom = WaitingRoomSettings.read(in: store)
        var night = store.value(SleepSettings.self, for: .sleep) ?? SleepSettings()
        if night.enabled, !scheduledBlocks.contains(where: { $0.id == night.blockId }) { night.enabled = false }
        sleep = night
        calendar = CalendarSettings.read(in: store)
        earlyStops = store.value(EarlyStops.self, for: .earlyStops)
    }

    public func refreshStatus() {
        status = screenTime?.status() ?? .unavailable
    }

    public func appear() {
        checkTheTime()
    }

    public func checkTheTime() {
        let date = clock()
        now = date
        today = TasksFormat.localDay(date, timeZone: timeZone())
        weekday = TasksFormat.weekday(date, timeZone: timeZone())
        nowMinutes = TasksFormat.minutesOfDay(date, timeZone: timeZone())
        refreshStatus()
    }

    public func startClock() {
        guard clockJob == nil else { return }
        clockJob = ItemsJob(every: 1) { [weak self] in self?.checkTheTime() }
    }

    public func stopClock() {
        clockJob = nil
    }

    private var nowMs: Double { BlockerRules.milliseconds(now) }

    public var lock: TaskRules.LockState {
        TaskRules.lockState(tasks: tasks, dailies: dailies, today: today, weekday: weekday, nowMinutes: nowMinutes)
    }

    public var strict: TaskRules.StrictState {
        TaskRules.strictState(strictEnabled: strictEnabled, lock: lock, emergencyUsedToday: emergencyPass?.date == today)
    }

    public func isDone(_ daily: Daily) -> Bool { (daily.completedDates ?? []).contains(today) }

    public var lockingItems: [BlockerScreenRules.LockingItem] { BlockerScreenRules.lockingItemsToday(tasks: tasks, dailies: dailies, today: today, lock: lock, isDone: isDone) }
    public var progress: BlockerScreenRules.Progress { BlockerScreenRules.lockingProgress(lockingItems) }

    public var allLockingDone: Bool { lock.allLockingDone }
    public var lockingLeft: Int { lock.lockingLeft }

    private var nextGateTime: String? {
        guard let id = lock.nextGateId else { return nil }
        return dailies.first { $0.id == id }?.time
    }

    public var nextGate: (time: String, title: String)? {
        guard let id = lock.nextGateId, let daily = dailies.first(where: { $0.id == id }), let time = daily.time else { return nil }
        return (time, daily.title)
    }

    public var headerLine: BlockerScreenRules.HeaderLine {
        BlockerScreenRules.headerLine(allLockingDone: lock.allLockingDone, nextGateTime: nextGateTime, lockingItemCount: lockingItems.count)
    }

    public var emergencyActive: Bool { BlockerRules.emergencyActive(emergencyPass, nowMs: nowMs) }
    public var emergencyPassesPerDay: Int { ItemRules.emergencyPassesPerDay(isPremium: isPremium()) }
    public var emergencyPassesLeft: Int {
        ItemRules.emergencyPassesLeft(emergencyPass.map { ItemRules.EmergencyPass(date: $0.date, expiresAt: $0.expiresAt, uses: $0.uses) }, today: today, perDay: emergencyPassesPerDay)
    }
    public var emergencySecondsLeft: Int {
        guard emergencyActive, let expiresAt = emergencyPass?.expiresAt else { return 0 }
        return Int(((expiresAt - nowMs) / 1000).rounded(.up))
    }

    public func askForEmergencyPass() { confirmation = .emergencyPass }

    public func confirmEmergencyPass() {
        confirmation = nil
        haptics?.hapticWarning()
        let strictFlag = store.value(Bool.self, for: .strict) ?? false
        let started = try? ItemRules.startEmergencyPass(in: store, today: today, now: nowMs, minutes: ItemRules.emergencyPassMinutes, strictEnabled: strictFlag, perDay: emergencyPassesPerDay)
        if let started {
            telemetry.track(started.events)
            if started.pass != nil, !started.events.isEmpty { screenTime?.startEmergencyPass(minutes: ItemRules.emergencyPassMinutes) }
        }
        refreshStatus()
    }

    public func cancelConfirmation() { confirmation = nil }

    public func unlockTapped() {
        guard waitingRoom.enabled else { return confirmEmergencyPass() }
        confirmation = nil
        waitingRoomSeconds = waitingRoom.wait
    }

    public func finishWaitingRoom(unlock: Bool) {
        guard let seconds = waitingRoomSeconds else { return }
        waitingRoomSeconds = nil
        telemetry.track(.waitingRoomFinished, ["outcome": .string(unlock ? "unlocked" : "left"), "seconds": .string(String(seconds))])
        if unlock { confirmEmergencyPass() }
    }

    public var scheduleSuggestions: [ScheduleTemplate] { ScheduleTemplate.suggestions(existing: scheduledBlocks) }

    public func useTemplate(_ template: ScheduleTemplate, label: String) {
        scheduleForm = ScheduleForm(label: label, startTime: template.startTime, endTime: template.endTime, days: template.days)
    }

    public func addTemplate(_ template: ScheduleTemplate, label: String) {
        apply(.add(block: ScheduledBlock(id: newId(), label: label, startTime: template.startTime, endTime: template.endTime, days: template.days, enabled: true)))
    }

    public func saveSleep(_ new: SleepSettings, label: String) {
        request(.sleep(new, label: label))
    }

    private func writeSleep(_ new: SleepSettings, label: String) {
        let old = sleep
        do {
            telemetry.track(try SleepRules.apply(new, in: store, newId: newId(), label: label))
            if let change = SleepRules.event(from: old, to: new, source: "blocker") { telemetry.track(change.0, change.1) }
        } catch {
            refused(error)
        }
        readStore()
    }
    public func dismissAlert() { alert = nil }

    public var approved: Bool { status.authorization == .approved }
    public var hasSelection: Bool { status.selectionCount > 0 }

    public var authProblem: BlockerScreenRules.AuthProblem? {
        BlockerScreenRules.authProblemKind(last: lastAuth, authorization: status.authorization)
    }

    public var authProblemText: String {
        switch authProblem {
        case .result:
            let own = lastAuth.map(authMessage) ?? ""
            return own.isEmpty ? denialText : own
        case .denied:
            return denialText
        case nil:
            return ""
        }
    }

    private var denialText: String {
        authMessage(ScreenTimeAuthClassifier.deniedResult(appName: appName))
    }

    public func requestAccess() {
        guard let screenTime, !busy, !onMac else { return }
        busy = true
        telemetry.track(.screenTimeAuthRequested, ["source": .string("blocker")])
        screenTime.requestAccess { [weak self] answer in
            guard let self else { return }
            busy = false
            self.gotAccess(answer)
        }
    }

    private func gotAccess(_ answer: BlockerAuthAnswer) {
        let result = ScreenTimeAuthClassifier.classify(approved: answer.approved, errorCode: answer.errorCode, statusAfter: answer.statusAfter, appName: appName)
        switch result.outcome {
        case .granted:
            telemetry.track(.screenTimeAuthGranted, ["source": .string("blocker")])
        case .denied:
            telemetry.track(.screenTimeAuthDenied, ["source": .string("blocker"), "code": result.code.map(TelemetryProp.string)])
        case .failed, .unavailable:
            telemetry.track(.screenTimeAuthFailed, ["source": .string("blocker"), "code": .string(result.code ?? result.outcome.rawValue)])
        }
        lastAuth = result
        refreshStatus()
    }

    public var keepsApps: Bool {
        checkTheTime()
        return strict.isActive || nightIsLocked || (strictEnabled && heldLockRuns)
    }

    public func chooseApps(type: BlockerRules.PickerType, source: String) {
        guard let screenTime, !busy, !onMac else { return }
        if type == .tasks {
            checkTheTime()
            if nightIsLocked {
                alert = .nightIsLocked
                return
            }
            if strictEnabled, heldLockRuns {
                alert = .strictHoldsTheLock
                return
            }
        }
        let hadSelection = hasSelection
        busy = true
        screenTime.chooseApps(type: type, addsOnly: type == .tasks && strict.isActive) { [weak self] count in
            guard let self else { return }
            self.refreshStatus()
            self.busy = false
            let events = (try? BlockerRules.appsChosen(count: count, hadSelection: hadSelection, source: source, type: type, in: self.store)) ?? []
            self.telemetry.track(events)
        }
    }

    public func chooseMainApps() { chooseApps(type: .tasks, source: "blocker") }

    public func chooseScheduledApps() { chooseApps(type: .tasks, source: "scheduled") }

    public func chooseFocusApps() {
        startProblem = nil
        chooseApps(type: .focus, source: "focus")
    }

    public var switchLines: (line: BlockerScreenRules.SwitchLine, pill: BlockerScreenRules.LockPill) {
        BlockerScreenRules.switchLines(enabled: enabled, blocking: status.tasksBlocking || status.scheduleBlocking)
    }

    public func toggleLockSwitch() {
        let strict = strict
        if strict.isActive && !strict.canToggleBlocker {
            alert = .strictIsActive
            return
        }
        if enabled {
            request(.lockSwitch)
        } else {
            setEnabled(true)
        }
    }

    private func setEnabled(_ value: Bool) {
        if let event = try? BlockerRules.setEnabled(value, source: "toggle", in: store) { telemetry.track(event) }
        if !value { screenTime?.setEnabled(false) }
        refreshStatus()
    }

    public func toggleStrict() {
        if !strictEnabled {
            confirmation = .enableStrict
        } else if strict.isActive {
            alert = .strictIsActive
        } else if strictHolds {
            alert = .strictHoldsTheLock
        } else {
            setStrict(false)
        }
    }

    public func confirmEnableStrict() {
        confirmation = nil
        setStrict(true)
    }

    private func setStrict(_ value: Bool) {
        if let event = try? BlockerRules.setStrict(value, in: store) { telemetry.track(event) }
    }

    public var activeScheduleIds: [String] { BlockerRules.activeScheduleIds(scheduledBlocks, now: now, timeZone: timeZone()) }

    public func openScheduleForm() { scheduleForm = ScheduleForm() }
    public func closeScheduleForm() { scheduleForm = nil }
    public func setScheduleLabel(_ label: String) { scheduleForm?.label = label }
    public func setScheduleStart(_ time: String) { scheduleForm?.startTime = time }
    public func setScheduleEnd(_ time: String) { scheduleForm?.endTime = time }
    public func toggleScheduleDay(_ day: Int) { scheduleForm?.toggleDay(day) }

    private func apply(_ action: BlockerRules.ScheduleAction) {
        do {
            let result = try BlockerRules.apply(action, to: store)
            telemetry.track(result.event)
        } catch {
            refused(error)
        }
    }

    private func refused(_ error: Error) {
        switch SaveRefusal.message(for: error) {
        case .listNotReadable: alert = .listNotReadable
        case .couldNotSave: alert = .couldNotSave
        }
        SaveRefusal.report(error, to: telemetry)
    }

    public func openSettings() {
        showSettings()
    }

    public func saveSchedule() {
        guard let form = scheduleForm, form.canSave else { return }
        apply(.add(block: ScheduledBlock(id: newId(), label: form.label, startTime: form.startTime, endTime: form.endTime, days: form.days, enabled: true)))
        scheduleForm = nil
    }

    public func toggleSchedule(_ id: String) { request(.schedule(.toggle(id: id))) }
    public func deleteSchedule(_ id: String) { request(.schedule(.delete(id: id))) }
    public func askDeleteSchedule(_ id: String) {
        guard !refuses(.schedule(.delete(id: id))) else { return }
        snooze.askDelete(id)
    }
    public func pauseSchedule(_ id: String) {
        guard !refuses(.schedule(.delete(id: id))) else { return }
        snooze.start(id)
    }

    private enum Verdict {
        case go
        case wait
        case refused(Alert)
    }

    public var holdsApps: Bool { enabled && approved && hasSelection }

    private var runningBlocks: [ScheduledBlock] {
        guard holdsApps else { return [] }
        let active = Set(activeScheduleIds)
        return scheduledBlocks.filter { active.contains($0.id) }
    }

    public var scheduleRuns: Bool { !runningBlocks.isEmpty }

    private var heldBlockRuns: Bool { runningBlocks.contains(where: EarlyStopRules.leavesAGap) }

    public var calendarLockEnd: Date? {
        guard holdsApps, calendar.enabled, status.scheduleBlocking || emergencyActive else { return nil }
        return CalendarRules.runningEnd(calendar.windows, now: now)
    }

    public var calendarRuns: Bool { calendarLockEnd != nil }

    private var heldLockRuns: Bool { heldBlockRuns || calendarRuns }

    public var strictHolds: Bool { strictEnabled && (strict.isActive || heldLockRuns || focusActive) }

    public func changeCalendar(endsALock: Bool, _ change: @escaping @MainActor () -> Void) {
        guard endsALock else { return change() }
        calendarChange = change
        request(.calendar)
        if earlyStop != .calendar { calendarChange = nil }
    }

    public var nightIsLocked: Bool {
        guard sleep.enabled, sleep.level == .allNight else { return false }
        return runningBlocks.contains { $0.id == sleep.blockId && EarlyStopRules.leavesAGap($0) }
    }

    private func verdict(_ stop: EarlyStop) -> Verdict {
        switch stop {
        case .focus:
            guard focusActive else { return .go }
            return strictEnabled ? .refused(.strictHoldsTheLock) : .wait
        case .lockSwitch:
            guard scheduleRuns || calendarRuns else { return .go }
            if nightIsLocked { return .refused(.nightIsLocked) }
            return strictEnabled && heldLockRuns ? .refused(.strictHoldsTheLock) : .wait
        case .calendar:
            guard calendarRuns else { return .go }
            return strictEnabled ? .refused(.strictHoldsTheLock) : .wait
        case let .schedule(action):
            guard let id = EarlyStopRules.weakenedBlock(action) else { return .go }
            return verdict(block: id)
        case let .sleep(new, _):
            guard let id = sleep.blockId, !EarlyStopRules.onlyTightens(sleep, new) else { return .go }
            return verdict(block: id)
        }
    }

    private func verdict(block id: String) -> Verdict {
        guard let block = runningBlocks.first(where: { $0.id == id }) else { return .go }
        if id == sleep.blockId, nightIsLocked { return .refused(.nightIsLocked) }
        return strictEnabled && EarlyStopRules.leavesAGap(block) ? .refused(.strictHoldsTheLock) : .wait
    }

    private func passes(_ stop: EarlyStop) -> Bool {
        checkTheTime()
        if case .go = verdict(stop) { return true }
        return false
    }

    private func refuses(_ stop: EarlyStop) -> Bool {
        checkTheTime()
        guard case let .refused(why) = verdict(stop) else { return false }
        alert = why
        return true
    }

    private func request(_ stop: EarlyStop) {
        guard !refuses(stop) else { return }
        guard case .wait = verdict(stop) else { return carryOut(stop) }
        earlyStop = stop
        earlyStopSeconds = EarlyStopRules.wait(after: EarlyStopRules.stops(earlyStops, on: today))
    }

    public func finishEarlyStop(_ ends: Bool) {
        guard let stop = earlyStop, let seconds = earlyStopSeconds else { return }
        earlyStop = nil
        earlyStopSeconds = nil
        telemetry.track(.waitingRoomFinished, ["outcome": .string(ends ? "unlocked" : "left"), "seconds": .string(String(seconds)), "ends": .string(stop.name)])
        defer { if stop == .calendar { calendarChange = nil } }
        guard ends, !refuses(stop) else { return }
        try? store.write(EarlyStops(date: today, count: EarlyStopRules.stops(earlyStops, on: today) + 1), for: .earlyStops)
        carryOut(stop)
    }

    private func carryOut(_ stop: EarlyStop) {
        switch stop {
        case let .schedule(action): apply(action)
        case let .sleep(new, label): writeSleep(new, label: label)
        case .focus: endFocus()
        case .lockSwitch: setEnabled(false)
        case .calendar: calendarChange?()
        }
    }

    public func macNoticeAppeared() {
        sessionOnce.track(.macNoticeViewed, ["source": .string("blocker")], with: telemetry)
    }

    public var focusActive: Bool { BlockerRules.isFocusActive(focusSession, now: now) }
    public var focusSecondsLeft: Int { focusActive ? BlockerRules.focusTimeRemaining(focusSession, now: now) : 0 }

    public func startFocus(minutes: Double) {
        startProblem = nil
        do {
            let started = try BlockerRules.startFocus(durationMinutes: minutes, source: nil, in: store, now: now, id: newId())
            telemetry.track(started.events)
            if let answer = screenTime?.startFocus(id: started.session.id, endsAt: started.session.endsAt, tryNow: false), answer != .started {
                let events = (try? BlockerRules.cancelFocus(reason: .startFailed, in: store, now: now)) ?? []
                telemetry.track(events)
                startProblem = answer
            }
        } catch {
            refused(error)
            return
        }
        refreshStatus()
    }

    public func cancelFocus() { request(.focus) }

    private func endFocus() {
        if let session = focusSession { screenTime?.cancelFocus(id: session.id) }
        let events = (try? BlockerRules.cancelFocus(reason: .cancelled, in: store, now: now)) ?? []
        telemetry.track(events)
        refreshStatus()
    }
}
