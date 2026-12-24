import Foundation
import Observation

// The native Blocker tab's view model (roadmap P3-04b;
// docs/research/native-blocker-plan.md, section 5): a port of
// BlockerView.tsx, FocusCard.tsx and ScheduledBlocksCard.tsx with the actions
// of useStore.ts and useScreenTime.ts they call. The React screens are the
// specification; the pure decisions they make are `BlockerScreenRules` below,
// held with XCTest to the `screen` cases of
// `src/lib/__fixtures__/blocker-rules.json`.
//
// As `DailiesModel`: the store is the source of truth (every write goes
// through the one writer of its key in `BlockerWriters`, and the keys are read
// again on every change event), telemetry is sent once per action from here,
// and there is no UIKit or SwiftUI. `BlockerScreen` renders it. Screen Time is
// reached only through `BlockerScreenTime`; the shield work itself is the
// coordinator's (P3-04b), as it was the plugin's.

// MARK: - What the screen derives

/// What `BlockerView.tsx` derives from the store for display, as src/lib/nativeBlockerPlan.ts names it.
public enum BlockerScreenRules {
    /// One row of "Locking items today": a to-do as `t-<id>`, a daily as `d-<id>`, so the two never share a key.
    public struct LockingItem: Equatable, Identifiable {
        public let id: String
        public let title: String
        public let done: Bool
        /// `HH:MM` for a timed locking daily, shown while it is open.
        public let time: String?

        public init(id: String, title: String, done: Bool, time: String? = nil) {
            self.id = id
            self.title = title
            self.done = done
            self.time = time
        }
    }

    /// The line under the header's title, the first that applies.
    public enum HeaderLine: Equatable {
        case finishItem
        case lockAgainAt
        case appsOpen
        case noLockingItems
    }

    /// The line under "Lock until tasks done".
    public enum SwitchLine: Equatable {
        case off
        case lockedNow
        case unlockedAllDone
    }

    /// The pill under the switch.
    public enum LockPill: Equatable {
        case locked
        case unlocked
    }

    /// Why the "Allow Screen Time access" step shows a warning.
    public enum AuthProblem: Equatable {
        /// The last tap's own result, when it was not granted.
        case result
        /// The status reads denied.
        case denied
    }

    /// "Progress toward unlock".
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

    /// `headerLine`: the lock is on, so N items to finish; or the apps are open and lock again at the next gate; or everything is done and there was something to do; or nothing gates today.
    public static func headerLine(allLockingDone: Bool, nextGateTime: String?, lockingItemCount: Int) -> HeaderLine {
        if !allLockingDone { return .finishItem }
        if let nextGateTime, !nextGateTime.isEmpty { return .lockAgainAt }
        if lockingItemCount > 0 { return .appsOpen }
        return .noLockingItems
    }

    /// `lockingItemsToday`: everything that gates apps today, always today's items: today's locking to-dos in stored order, then the locking dailies due today (the lock state's due dailies, stored order), each with whether it is done today.
    public static func lockingItemsToday(tasks: [ToDo], dailies: [Daily], today: String, lock: TaskRules.LockState, isDone: (Daily) -> Bool) -> [LockingItem] {
        let fromTasks = tasks.filter { $0.date == today && $0.isLocking }.map { LockingItem(id: "t-\($0.id)", title: $0.title, done: $0.completed) }
        let fromDailies = dailies.filter { $0.isLocking && lock.dueDailyIds.contains($0.id) }.map { daily in
            LockingItem(id: "d-\(daily.id)", title: daily.title, done: isDone(daily), time: (daily.time ?? "").isEmpty ? nil : daily.time)
        }
        return fromTasks + fromDailies
    }

    /// `lockingProgress`: done over all gating items, rounded; 100 with nothing to do.
    public static func lockingProgress(_ items: [LockingItem]) -> Progress {
        let done = items.filter(\.done).count
        return Progress(done: done, total: items.count, percent: items.isEmpty ? 100 : Int((Double(done) / Double(items.count) * 100).rounded()))
    }

    /// `switchLines`: the line under "Lock until tasks done" and the pill below it, from the switch and the real shield status.
    public static func switchLines(enabled: Bool, blocking: Bool) -> (line: SwitchLine, pill: LockPill) {
        (line: !enabled ? .off : blocking ? .lockedNow : .unlockedAllDone, pill: blocking ? .locked : .unlocked)
    }

    /// `advancedOpenByDefault`: the Advanced disclosure opens by default once Strict Mode or a block is in use, so returning users need not re-expand it.
    public static func advancedOpenByDefault(strictEnabled: Bool, blockCount: Int) -> Bool {
        strictEnabled || blockCount > 0
    }

    /// `authProblemKind`: the last tap's result when it was not granted, else the status reading "denied"; nil: nothing to explain.
    public static func authProblemKind(last: ScreenTimeAuthResult?, authorization: ScreenTimeAuthorization) -> AuthProblem? {
        if let last, last.outcome != .granted { return .result }
        if authorization == .denied { return .denied }
        return nil
    }
}

// MARK: - The model

@Observable
@MainActor
public final class BlockerModel {
    // MARK: Types

    /// A message the screen shows as an alert. The view holds the copy.
    public enum Alert: Equatable {
        /// Strict Mode is active: the blocker switch and Strict Mode's own switch are locked (`strictState.reason`).
        case strictIsActive
        case couldNotSave
        /// A list holds an element this build cannot read (the scheduled blocks), so nothing in it can be changed here (`SaveRefusal.Message.listNotReadable`): the alert names the two ways out and offers the Settings tab.
        case listNotReadable
    }

    /// A question the screen asks first (`ConfirmSheet`). The view holds the copy.
    public enum Confirmation: Equatable {
        case enableStrict
        case emergencyPass
    }

    /// The schedule editor's form (`ScheduledBlocksCard.tsx`): a new block only.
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

        /// Save needs a day (`disabled={selectedDays.length === 0}`).
        public var canSave: Bool { !days.isEmpty }

        /// `toggleDay`: the seven day buttons, the selection kept in order.
        public mutating func toggleDay(_ day: Int) {
            if let index = days.firstIndex(of: day) {
                days.remove(at: index)
            } else {
                days.append(day)
                days.sort()
            }
        }
    }

    // MARK: What the store holds

    public private(set) var tasks: [ToDo] = []
    public private(set) var dailies: [Daily] = []
    public private(set) var scheduledBlocks: [ScheduledBlock] = []
    public private(set) var focusSession: FocusSession?
    public private(set) var strictEnabled = false
    public private(set) var emergencyPass: EmergencyPass?
    /// `tl_screentime_enabled`: "Lock until tasks done".
    public private(set) var enabled = false

    /// The shields as `ScreenTime.getStatus` last reported them.
    public private(set) var status: ShieldSync.Status

    // MARK: Screen state

    public private(set) var today: String
    public private(set) var weekday: Int
    public private(set) var nowMinutes: Int
    /// The clock, read every second while the screen is shown (FocusCard's timer and the pass's countdown).
    public private(set) var now: Date
    /// `showAdvanced`: screen state, reset per visit, opening by default once Strict Mode or a block is in use.
    public private(set) var showAdvanced: Bool
    public private(set) var confirmation: Confirmation?
    public private(set) var alert: Alert?
    /// Result of the last "allow access" tap this visit, so a denial or a device-level failure gets an explanation.
    public private(set) var lastAuth: ScreenTimeAuthResult?
    /// A start the screen is waiting on (the picker, the authorization prompt): the spinner.
    public private(set) var busy = false
    /// The last focus start was refused (no focus apps chosen); cleared at the next start tap.
    public private(set) var startFailed = false
    public private(set) var scheduleForm: ScheduleForm?
    /// The pause before a pass unlocks (P3-14), as stored.
    public private(set) var waitingRoom = WaitingRoomSettings.standard
    /// The waiting room is open, for this many seconds; nil when it is not.
    public private(set) var waitingRoomSeconds: Int?
    /// The nightly lock (P3-14), as stored.
    public private(set) var sleep = SleepSettings()
    /// A block's break (P3-20): the offer before a delete, the length picker, the line after.
    public let snooze: ScheduleSnoozeFlow

    // MARK: Dependencies

    private let store: PersistedStore
    private let telemetry: Telemetry
    private let screenTime: (any BlockerScreenTime)?
    private let haptics: (any BlockerHaptics)?
    /// The app's display name (`AppBrand.displayName` in the App target), for the privacy line and the denial's text.
    public let appName: String
    private let newId: @MainActor () -> String
    private let clock: @Sendable () -> Date
    private let timeZone: @Sendable () -> TimeZone
    /// Opens the Settings tab, where a list this build cannot read has its ways out (`SaveRefusal`).
    private let showSettings: @MainActor () -> Void
    /// Gives a Screen Time result's message in the screen's language: the App target passes the onboarding's catalog lookup (`OnboardingText.Auth.message`), so the Blocker tab's warning box is translated as the onboarding's is.
    private let authMessage: (ScreenTimeAuthResult) -> String
    /// The iPad app on a Mac (`DeviceKind.isMac`): Screen Time cannot block apps there, so the screen shows the Mac notice in place of its blocking controls, and nothing asks for access or opens the picker.
    public let onMac: Bool
    @ObservationIgnored private let sessionOnce: SessionOnce
    /// Whether Premium is active, read when the day's passes are counted (`emergencyPassesPerDay`).
    private let isPremium: @MainActor () -> Bool
    @ObservationIgnored private var observation: PersistedStore.Observation?
    @ObservationIgnored private var clockJob: ItemsJob?

    private static let keysRead: Set<String> = Set([StoredKey.tasks, .dailies, .schedules, .focus, .strict, .emergencyPass, .screenTimeEnabled, .waitingRoom, .sleep].map(\.rawValue))

    public static let emergencyPassMinutes = ItemRules.emergencyPassMinutes

    /// - Parameter authMessage: A result's message in the screen's language; the result's own English by default.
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
        showAdvanced = false
        readStore()
        resetAdvanced()
        snooze.apply = { [weak self] action in self?.apply(action) }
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
        // Its block deleted from the schedules' list: the lock reads as off, and turning it on adds a new one.
        if night.enabled, !scheduledBlocks.contains(where: { $0.id == night.blockId }) { night.enabled = false }
        sleep = night
    }

    /// The shields as they are now, as the hook's `refresh()` read them after every plugin call, at the foreground and at the screen's start.
    public func refreshStatus() {
        status = screenTime?.status() ?? .unavailable
    }

    /// The screen appeared (the web component mounted): the Advanced disclosure is as a visit starts with it, whatever the last visit left, and the clock is read. `BlockerScreen` calls it in `onAppear`, so every visit starts fresh, as `BlockerView`'s `useState` did.
    public func appear() {
        resetAdvanced()
        checkTheTime()
    }

    /// The Advanced disclosure as a visit starts with it (`BlockerView`'s `useState` initializer): open once Strict Mode or a block is in use, else closed, so a first-run user sees the three things that matter.
    private func resetAdvanced() {
        showAdvanced = BlockerScreenRules.advancedOpenByDefault(strictEnabled: strictEnabled, blockCount: scheduledBlocks.count)
    }

    // MARK: The clock

    /// Reads the clock again: the day rolls over, the countdowns move, and the shields are read again (the hook's foreground check).
    public func checkTheTime() {
        let date = clock()
        now = date
        today = TasksFormat.localDay(date, timeZone: timeZone())
        weekday = TasksFormat.weekday(date, timeZone: timeZone())
        nowMinutes = TasksFormat.minutesOfDay(date, timeZone: timeZone())
        refreshStatus()
    }

    /// The one-second clock of FocusCard.tsx and the pass's countdown, while the screen is shown. The end of a session that runs out is the coordinator's to settle and report (`reportFocusEndIfDue`), by its own one-shot timer at the second and before another session is written; the screen only shows it.
    public func startClock() {
        guard clockJob == nil else { return }
        clockJob = ItemsJob(every: 1) { [weak self] in self?.checkTheTime() }
    }

    public func stopClock() {
        clockJob = nil
    }

    private var nowMs: Double { BlockerRules.milliseconds(now) }

    // MARK: The lock over today's items

    public var lock: TaskRules.LockState {
        TaskRules.lockState(tasks: tasks, dailies: dailies, today: today, weekday: weekday, nowMinutes: nowMinutes)
    }

    public var strict: TaskRules.StrictState {
        TaskRules.strictState(strictEnabled: strictEnabled, lock: lock, emergencyUsedToday: emergencyPass?.date == today)
    }

    public func isDone(_ daily: Daily) -> Bool { (daily.completedDates ?? []).contains(today) }

    /// Today's to-dos, locking or not ("x/y to-dos done today").
    public var todaysTasks: [ToDo] { tasks.filter { $0.date == today } }
    public var completedToday: Int { todaysTasks.filter(\.completed).count }

    /// One merged list of everything that gates apps today.
    public var lockingItems: [BlockerScreenRules.LockingItem] { BlockerScreenRules.lockingItemsToday(tasks: tasks, dailies: dailies, today: today, lock: lock, isDone: isDone) }
    public var progress: BlockerScreenRules.Progress { BlockerScreenRules.lockingProgress(lockingItems) }

    public var allLockingDone: Bool { lock.allLockingDone }
    public var lockingLeft: Int { lock.lockingLeft }

    private var nextGateTime: String? {
        guard let id = lock.nextGateId else { return nil }
        return dailies.first { $0.id == id }?.time
    }

    /// The next timed locking daily of today that has not started, for "Apps lock again at {time} ({title})".
    public var nextGate: (time: String, title: String)? {
        guard let id = lock.nextGateId, let daily = dailies.first(where: { $0.id == id }), let time = daily.time else { return nil }
        return (time, daily.title)
    }

    public var headerLine: BlockerScreenRules.HeaderLine {
        BlockerScreenRules.headerLine(allLockingDone: lock.allLockingDone, nextGateTime: nextGateTime, lockingItemCount: lockingItems.count)
    }

    // MARK: The emergency pass

    public var emergencyActive: Bool { BlockerRules.emergencyActive(emergencyPass, nowMs: nowMs) }
    public var emergencyUsedToday: Bool { emergencyPass?.date == today }
    /// Passes a day: one on the free plan, three with Premium.
    public var emergencyPassesPerDay: Int { ItemRules.emergencyPassesPerDay(isPremium: isPremium()) }
    /// The passes still free today.
    public var emergencyPassesLeft: Int {
        ItemRules.emergencyPassesLeft(emergencyPass.map { ItemRules.EmergencyPass(date: $0.date, expiresAt: $0.expiresAt, uses: $0.uses) }, today: today, perDay: emergencyPassesPerDay)
    }
    /// The seconds left while the pass runs, as `emergencySecondsLeft` counts them.
    public var emergencySecondsLeft: Int {
        guard emergencyActive, let expiresAt = emergencyPass?.expiresAt else { return 0 }
        return Int(((expiresAt - nowMs) / 1000).rounded(.up))
    }

    /// Unlock asks first (`ConfirmSheet`).
    public func askForEmergencyPass() { confirmation = .emergencyPass }

    /// The pass's Unlock: a warning haptic, the pass record through the item writer (the day's allowance, `emergency_pass_used` with `strict_mode`), then the coordinator lifts the shields for its minutes, armed exactly once, as today (P3-02).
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

    // MARK: The waiting room (P3-14)

    /// The pass's Unlock: with the waiting room on, the room opens first and the pass waits for it; off, the pass is used now.
    public func unlockTapped() {
        guard waitingRoom.enabled else { return confirmEmergencyPass() }
        confirmation = nil
        waitingRoomSeconds = waitingRoom.wait
    }

    /// The room closes: `unlock` uses the pass (only offered once the wait is over), else nothing is spent. `waiting_room_finished` either way.
    public func finishWaitingRoom(unlock: Bool) {
        guard let seconds = waitingRoomSeconds else { return }
        waitingRoomSeconds = nil
        telemetry.track(.waitingRoomFinished, ["outcome": .string(unlock ? "unlocked" : "left"), "seconds": .string(String(seconds))])
        if unlock { confirmEmergencyPass() }
    }

    // MARK: Templates and sleep (P3-14)

    /// Templates whose times no block has yet, for the suggestions card.
    public var scheduleSuggestions: [ScheduleTemplate] { ScheduleTemplate.suggestions(existing: scheduledBlocks) }

    /// The form, filled from a template; the label is the template's name in the screen's language.
    public func useTemplate(_ template: ScheduleTemplate, label: String) {
        scheduleForm = ScheduleForm(label: label, startTime: template.startTime, endTime: template.endTime, days: template.days)
    }

    /// A suggestion's Add: the block, enabled, straight away.
    public func addTemplate(_ template: ScheduleTemplate, label: String) {
        apply(.add(block: ScheduledBlock(id: newId(), label: label, startTime: template.startTime, endTime: template.endTime, days: template.days, enabled: true)))
    }

    /// The sleep card's save: the block through the schedules' writer, then `tl_sleep`; `sleep_lock_changed` when the user would call it a change.
    public func saveSleep(_ new: SleepSettings, label: String) {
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

    // MARK: Screen Time access and the picker

    public var approved: Bool { status.authorization == .approved }
    public var hasSelection: Bool { status.selectionCount > 0 }

    public var authProblem: BlockerScreenRules.AuthProblem? {
        BlockerScreenRules.authProblemKind(last: lastAuth, authorization: status.authorization)
    }

    /// The warning box's text, in the screen's language: the last tap's own message, else the denial's.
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

    /// The "Allow Screen Time access" / "Try again" tap (`requestPermission('blocker')`): asks, classifies, reports, and keeps the result for the explanation.
    public func requestAccess() {
        // On a Mac the request can only fail: the screen shows the Mac notice instead of the button, and a stray call asks nothing.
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

    /// The picker's button (`chooseApps(type, source)`): Apple's picker for the main selection (`source` blocker, or scheduled from the blocks card) or the focus one, then the pick is reported and the first selection turns the switch on.
    public func chooseApps(type: BlockerRules.PickerType, source: String) {
        guard let screenTime, !busy, !onMac else { return }
        let hadSelection = hasSelection
        busy = true
        screenTime.chooseApps(type: type) { [weak self] count in
            guard let self else { return }
            self.refreshStatus()
            self.busy = false
            let events = (try? BlockerRules.appsChosen(count: count, hadSelection: hadSelection, source: source, type: type, in: self.store)) ?? []
            self.telemetry.track(events)
        }
    }

    /// The App Blocker card's picker: the main selection, `source: blocker`.
    public func chooseMainApps() { chooseApps(type: .tasks, source: "blocker") }

    /// The Scheduled Blocks card's picker: the main selection, `source: scheduled`.
    public func chooseScheduledApps() { chooseApps(type: .tasks, source: "scheduled") }

    /// The focus card's picker: the focus selection, `source: focus`. A tap clears the error of an earlier start.
    public func chooseFocusApps() {
        startFailed = false
        chooseApps(type: .focus, source: "focus")
    }

    // MARK: The switch

    public var switchLines: (line: BlockerScreenRules.SwitchLine, pill: BlockerScreenRules.LockPill) {
        BlockerScreenRules.switchLines(enabled: enabled, blocking: status.tasksBlocking || status.scheduleBlocking)
    }

    /// The "Lock until tasks done" switch. Refused with the reason while Strict Mode is active (the switch dimmed but tappable); else the key, `blocking_enabled` / `blocking_disabled` (`toggle`), and on off the shields are released at once.
    public func toggleLockSwitch() {
        let strict = strict
        if strict.isActive && !strict.canToggleBlocker {
            alert = .strictIsActive
            return
        }
        setEnabled(!enabled)
    }

    private func setEnabled(_ value: Bool) {
        if let event = try? BlockerRules.setEnabled(value, source: "toggle", in: store) { telemetry.track(event) }
        if !value { screenTime?.setEnabled(false) }
        refreshStatus()
    }

    // MARK: Strict Mode

    /// Strict Mode's switch: on asks first; off while active is refused with the reason; else the key.
    public func toggleStrict() {
        if !strictEnabled {
            confirmation = .enableStrict
        } else if strict.isActive {
            alert = .strictIsActive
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

    // MARK: Advanced

    /// The disclosure's toggle, with a tick haptic.
    public func toggleAdvanced() {
        haptics?.hapticTick()
        showAdvanced.toggle()
    }

    // MARK: Scheduled blocks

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

    /// The store refused a write: the alert is the one `SaveRefusal` picks for it (a list this build cannot read is named, with its ways out), and `app_error` carries the refusal once per kind and name per session.
    private func refused(_ error: Error) {
        switch SaveRefusal.message(for: error) {
        case .listNotReadable: alert = .listNotReadable
        case .couldNotSave: alert = .couldNotSave
        }
        SaveRefusal.report(error, to: telemetry)
    }

    /// The alert of a list this build cannot read: the Settings tab, where a backup is imported or the app data is reset.
    public func openSettings() {
        showSettings()
    }

    /// Save: the block, enabled, with a new id (`addSchedule`). The form closes and resets.
    public func saveSchedule() {
        guard let form = scheduleForm, form.canSave else { return }
        apply(.add(block: ScheduledBlock(id: newId(), label: form.label, startTime: form.startTime, endTime: form.endTime, days: form.days, enabled: true)))
        scheduleForm = nil
    }

    public func toggleSchedule(_ id: String) { apply(.toggle(id: id)) }
    public func deleteSchedule(_ id: String) { apply(.delete(id: id)) }
    /// The row's delete (P3-20): a break is offered first; "delete anyway" deletes (`snooze.deleteAnyway`).
    public func askDeleteSchedule(_ id: String) { snooze.askDelete(id) }

    // MARK: The Mac notice

    /// The Mac notice appeared: `mac_notice_viewed` with `source` blocker, once per session (`SessionOnce`, shared with the onboarding's).
    public func macNoticeAppeared() {
        sessionOnce.track(.macNoticeViewed, ["source": .string("blocker")], with: telemetry)
    }

    // MARK: Focus sessions

    public var focusActive: Bool { BlockerRules.isFocusActive(focusSession, now: now) }
    /// The seconds left, counting down every second (`focusTimeRemaining`).
    public var focusSecondsLeft: Int { focusActive ? BlockerRules.focusTimeRemaining(focusSession, now: now) : 0 }

    /// A preset (`FocusCard.tsx`): the session written and `focus_started` sent, then the coordinator's shield. Refused (no focus apps chosen): the session is marked completed, `focus_ended` with `start_failed`, and the error shown. The error of an earlier start is cleared at the tap.
    public func startFocus(minutes: Double) {
        startFailed = false
        do {
            let started = try BlockerRules.startFocus(durationMinutes: minutes, source: nil, in: store, now: now, id: newId())
            telemetry.track(started.events)
            if let screenTime, !screenTime.startFocus(id: started.session.id, endsAt: started.session.endsAt, tryNow: false) {
                // Native refused: the timer must not run with nothing blocked at all.
                let events = (try? BlockerRules.cancelFocus(reason: .startFailed, in: store, now: now)) ?? []
                telemetry.track(events)
                startFailed = true
            }
        } catch {
            // The store refused the session's write: nothing was stored, nothing was sent.
            refused(error)
            return
        }
        refreshStatus()
    }

    /// Cancel: the coordinator's shield ends first, then the session is marked completed and `focus_ended` with `cancelled` is sent.
    public func cancelFocus() {
        if let session = focusSession { screenTime?.cancelFocus(id: session.id) }
        let events = (try? BlockerRules.cancelFocus(reason: .cancelled, in: store, now: now)) ?? []
        telemetry.track(events)
        refreshStatus()
    }
}
