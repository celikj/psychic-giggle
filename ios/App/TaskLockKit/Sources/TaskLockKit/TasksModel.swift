import Foundation
import Observation

@MainActor
public protocol TasksPaywall: AnyObject {
    func presentLimitPaywall(trigger: TasksPaywallThrottle.Trigger, throttled: Int, withoutLockingLabel: String?, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void)
}

@MainActor
public protocol TasksShell: AnyObject {
    func openBlockerTab()
}

@MainActor
public protocol TasksHaptics: AnyObject {
    func tick()
    func delete()
    func success()
}

@MainActor
public final class TasksPaywallThrottle {
    public static let repeatWindowMs: Double = 5 * 60 * 1000
    public static let offerPauseMs: Double = 60 * 60 * 1000

    public enum Source: String, Equatable {
        case locking, daily, settings, stats, header
        case firstUnlock = "first_unlock"
        case weeklyReport = "weekly_report"
    }

    public enum Trigger: String, Equatable {
        case limit, user, proactive
    }

    public enum Decision: Equatable {
        case open(throttled: Int)
        case heldBack
    }

    private var offersPausedUntil: Double?
    private let windowMs: Double
    private var dismissedAt: [Source: Double] = [:]
    private var heldBack: [Source: Int] = [:]

    public init(windowMs: Double = TasksPaywallThrottle.repeatWindowMs) {
        self.windowMs = windowMs
    }

    public func pauseOffers(now: Double) {
        offersPausedUntil = now + Self.offerPauseMs
    }

    public func request(_ source: Source, trigger: Trigger, now: Double) -> Decision {
        if trigger == .proactive, let offersPausedUntil, now < offersPausedUntil {
            heldBack[source, default: 0] += 1
            return .heldBack
        }
        if let last = dismissedAt[source], trigger != .user, now - last < windowMs {
            heldBack[source, default: 0] += 1
            return .heldBack
        }
        let decision = Decision.open(throttled: heldBack[source] ?? 0)
        heldBack[source] = nil
        return decision
    }

    public func dismissed(_ source: Source, now: Double) {
        dismissedAt[source] = now
    }

    public func uncount(_ decision: Decision, for source: Source) {
        guard case let .open(throttled) = decision else { return }
        if throttled > 0 {
            heldBack[source] = throttled
        } else {
            heldBack[source] = nil
        }
    }
}

@MainActor
public final class PaywallSessionViews {
    public static let shared = PaywallSessionViews()

    public private(set) var count = 0

    public init() {}

    public func appeared() -> Int {
        defer { count += 1 }
        return count
    }
}

@MainActor
private final class MainActorJob {
    private let task: Task<Void, Never>

    init(every interval: TimeInterval, work: @escaping @MainActor () -> Void) {
        task = Task { @MainActor in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(interval))
                } catch {
                    return
                }
                guard !Task.isCancelled else { return }
                work()
            }
        }
    }

    init(after delay: TimeInterval, work: @escaping @MainActor () -> Void) {
        task = Task { @MainActor in
            do {
                try await Task.sleep(for: .seconds(delay))
            } catch {
                return
            }
            work()
        }
    }

    func cancel() {
        task.cancel()
    }

    deinit {
        task.cancel()
    }
}

@Observable
@MainActor
public final class TasksModel {
    public struct SetupStatus: Equatable, Sendable {
        public let approved: Bool
        public let selectionCount: Int

        public init(approved: Bool, selectionCount: Int) {
            self.approved = approved
            self.selectionCount = selectionCount
        }

        public var isComplete: Bool { approved && selectionCount > 0 }
    }

    public struct Editor: Equatable {
        public enum Mode: Equatable {
            case add
            case edit(id: String)
        }

        public var mode: Mode
        public var title: String
        public var isLocking: Bool
        public var limitNotice: Bool

        public var isEditing: Bool {
            if case .edit = mode { return true }
            return false
        }

        public var editingId: String? {
            if case let .edit(id) = mode { return id }
            return nil
        }
    }

    public enum PaywallVia: String, Equatable {
        case close
        case withoutLocking = "without_locking"
    }

    public enum PaywallOutcome: Equatable {
        case dismissed(PaywallVia)
        case converted
    }

    public enum Alert: Equatable {
        case strictBlocksDelete
        case strictBlocksRemovingLocking
        case couldNotSave
        case listNotReadable
    }

    public enum SetupNudgeText: Equatable {
        case allowAccess
        case chooseApps
    }

    public enum RowGroup: Equatable {
        case openLocking
        case openOther
    }

    public struct Groups: Equatable {
        public let openLocking: [ToDo]
        public let openOther: [ToDo]
        public let completed: [ToDo]

        public var isEmpty: Bool { openLocking.isEmpty && openOther.isEmpty && completed.isEmpty }
    }

    public private(set) var tasks: [ToDo] = []
    public private(set) var dailies: [Daily] = []
    public private(set) var strictEnabled = false
    public private(set) var emergencyPass: EmergencyPass?
    public private(set) var completedOn: Set<String> = []
    public private(set) var datesWithTasks: Set<String> = []

    public private(set) var today: String
    public private(set) var selectedDate: String
    public private(set) var nowMinutes: Int
    public private(set) var weekday: Int
    public private(set) var setup: SetupStatus
    public private(set) var setupDismissed = false
    public private(set) var editor: Editor?
    public private(set) var alert: Alert?
    public private(set) var deleteConfirmation: ToDo?
    public private(set) var pendingUndo: ToDo?
    public private(set) var celebrating = false
    public var tomorrowTitle = ""
    public private(set) var plannedTomorrow: String?
    private var plannedTomorrowId: String?
    private var tomorrowHiddenOn: String?

    private let store: PersistedStore
    private let telemetry: Telemetry
    private let paywall: (any TasksPaywall)?
    private let shell: (any TasksShell)?
    private let haptics: (any TasksHaptics)?
    private let isPremium: @MainActor () -> Bool
    private let readSetupStatus: @MainActor () -> SetupStatus
    private let withoutLockingLabel: @MainActor (Bool) -> String
    private let newId: @MainActor () -> String
    private let now: @Sendable () -> Date
    private let showSettings: @MainActor () -> Void

    @ObservationIgnored public var onPaywallDismissed: (@MainActor () -> Void)?

    private let throttle: TasksPaywallThrottle
    @ObservationIgnored private var observation: PersistedStore.Observation?
    @ObservationIgnored private var clockJob: MainActorJob?
    @ObservationIgnored private var undoJob: MainActorJob?
    @ObservationIgnored private var celebrationJob: MainActorJob?
    @ObservationIgnored private var paywallOpen = false
    @ObservationIgnored private var wasAllDone = false

    private static let keysRead: Set<String> = Set([StoredKey.tasks, .dailies, .strict, .emergencyPass].map(\.rawValue))

    @ObservationIgnored public var onUnlockDay: (() -> Void)?

    public static let celebrationSeconds: TimeInterval = 3
    public static let clockTickSeconds: TimeInterval = 30

    public init(
        store: PersistedStore = .shared,
        telemetry: Telemetry = .shared,
        paywall: (any TasksPaywall)? = nil,
        shell: (any TasksShell)? = nil,
        haptics: (any TasksHaptics)? = nil,
        isPremium: @escaping @MainActor () -> Bool = { false },
        setupStatus: @escaping @MainActor () -> SetupStatus = { SetupStatus(approved: false, selectionCount: 0) },
        withoutLockingLabel: @escaping @MainActor (_ isEditing: Bool) -> String = { _ in "" },
        throttle: TasksPaywallThrottle? = nil,
        newId: @escaping @MainActor () -> String = { UUID().uuidString.lowercased() },
        now: @escaping @Sendable () -> Date = { Date() },
        openSettings: @escaping @MainActor () -> Void = {}
    ) {
        self.throttle = throttle ?? TasksPaywallThrottle()
        self.store = store
        self.telemetry = telemetry
        self.paywall = paywall
        self.shell = shell
        self.haptics = haptics
        self.isPremium = isPremium
        self.readSetupStatus = setupStatus
        self.withoutLockingLabel = withoutLockingLabel
        self.newId = newId
        self.now = now
        self.showSettings = openSettings

        let date = now()
        let nowToday = TasksFormat.localDay(date)
        today = nowToday
        selectedDate = nowToday
        weekday = TasksFormat.weekday(date)
        nowMinutes = TasksFormat.minutesOfDay(date)
        setup = setupStatus()
        readStore()
        wasAllDone = lock.allLockingDone

        observation = store.observe { [weak self] change in
            guard Self.keysRead.contains(change.key) else { return }
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.storeChanged() }
            } else {
                Task { @MainActor in self?.storeChanged() }
            }
        }
    }

    private func readStore() {
        tasks = store.list(ToDo.self, for: .tasks)?.items ?? []
        dailies = store.list(Daily.self, for: .dailies)?.items ?? []
        strictEnabled = store.value(Bool.self, for: .strict) ?? false
        emergencyPass = store.value(EmergencyPass.self, for: .emergencyPass)
        completedOn = TaskRules.completedDates(tasks)
        datesWithTasks = Set(tasks.map(\.date))
    }

    private func reload() {
        readStore()
        noteLockChange()
    }

    private func storeChanged() {
        reload()
    }

    public func checkTheTime() {
        let date = now()
        let nowToday = TasksFormat.localDay(date)
        if nowToday != today {
            let previous = today
            today = nowToday
            plannedTomorrow = nil
            plannedTomorrowId = nil
            tomorrowTitle = ""
            if selectedDate == previous { selectedDate = nowToday }
        }
        weekday = TasksFormat.weekday(date)
        nowMinutes = TasksFormat.minutesOfDay(date)
        noteLockChange()
    }

    public func startClock() {
        guard clockJob == nil else { return }
        let interval = Self.clockTickSeconds
        clockJob = MainActorJob(every: interval) { [weak self] in self?.checkTheTime() }
    }

    public func stopClock() {
        clockJob = nil
    }

    public var isTodaySelected: Bool { selectedDate == today }

    public func selectDate(_ date: String) {
        guard Lenient.isLocalDate(date) else { return }
        selectedDate = date
    }

    public var lock: TaskRules.LockState {
        TaskRules.lockState(tasks: tasks, dailies: dailies, today: today, weekday: weekday, nowMinutes: nowMinutes)
    }

    public var allLockingDone: Bool { lock.allLockingDone }
    public var lockingLeft: Int { lock.lockingLeft }

    public var dayTasks: [ToDo] { tasks.filter { $0.date == selectedDate } }
    public var completedCount: Int { dayTasks.filter(\.completed).count }

    public var percentDone: Int {
        let total = dayTasks.count
        guard total > 0 else { return 0 }
        return Int((Double(completedCount) / Double(total) * 100).rounded())
    }

    public var groups: Groups {
        let ordered = TaskRules.orderForList(dayTasks)
        return Groups(
            openLocking: ordered.filter { !$0.completed && $0.isLocking },
            openOther: ordered.filter { !$0.completed && !$0.isLocking },
            completed: ordered.filter(\.completed)
        )
    }

    public func tasks(in group: RowGroup) -> [ToDo] {
        switch group {
        case .openLocking: return groups.openLocking
        case .openOther: return groups.openOther
        }
    }

    public var showsEmptyState: Bool { groups.isEmpty && editor == nil && !showsOverdue }

    public func isEditing(_ task: ToDo) -> Bool { editor?.editingId == task.id }

    public var overdue: [ToDo] { TaskRules.overdue(tasks, today: today) }

    public var showsOverdue: Bool { isTodaySelected && !overdue.isEmpty }

    public var canMoveAllOverdue: Bool { overdue.count > 1 }

    public func moveToToday(_ task: ToDo) {
        apply(.moveToToday(id: task.id, today: today))
    }

    public func moveAllOverdueToToday() {
        apply(.moveAllOverdue(today: today))
    }

    public func toggle(_ task: ToDo) {
        haptics?.tick()
        apply(.toggle(id: task.id))
    }

    public func reorder(in group: RowGroup, from source: Int, to target: Int) {
        var ids = tasks(in: group).map(\.id)
        guard ids.indices.contains(source), ids.indices.contains(target), source != target else { return }
        let moved = ids.remove(at: source)
        ids.insert(moved, at: target)
        haptics?.tick()
        apply(.reorder(ids: ids))
    }

    public func move(_ task: ToDo, up: Bool) {
        let group: RowGroup = task.isLocking ? .openLocking : .openOther
        let ids = tasks(in: group).map(\.id)
        guard let index = ids.firstIndex(of: task.id) else { return }
        reorder(in: group, from: index, to: up ? index - 1 : index + 1)
    }

    public func place(_ id: String, onto target: String) -> Bool {
        for group in [RowGroup.openLocking, .openOther] {
            let ids = tasks(in: group).map(\.id)
            guard let from = ids.firstIndex(of: id), let to = ids.firstIndex(of: target), from != to else { continue }
            reorder(in: group, from: from, to: to)
            return true
        }
        return false
    }

    public func canPlace(_ task: ToDo) -> Bool {
        !task.completed && tasks(in: task.isLocking ? .openLocking : .openOther).count > 1
    }

    public func requestDelete(_ task: ToDo) {
        if TaskRules.strictModeRefuses(task, strictActive: strict.isActive) {
            alert = .strictBlocksDelete
            return
        }
        if task.isLocking && !task.completed {
            deleteConfirmation = task
            return
        }
        delete(task)
    }

    public func confirmDelete() {
        guard let task = deleteConfirmation else { return }
        deleteConfirmation = nil
        delete(task)
    }

    public func cancelDelete() {
        deleteConfirmation = nil
    }

    public func deleteOverdue(_ task: ToDo) {
        delete(task)
    }

    private func delete(_ task: ToDo) {
        haptics?.delete()
        guard let result = apply(.delete(id: task.id)), let deleted = result.deleted else { return }
        pendingUndo = deleted
        let delay = UndoTime.current
        undoJob = MainActorJob(after: delay) { [weak self] in self?.pendingUndo = nil }
    }

    public func undoDelete() {
        guard let task = pendingUndo else { return }
        undoJob = nil
        pendingUndo = nil
        apply(.undoDelete(task))
    }

    public func dismissUndo() {
        undoJob = nil
        pendingUndo = nil
    }

    public var strict: TaskRules.StrictState {
        TaskRules.strictState(strictEnabled: strictEnabled, lock: lock, emergencyUsedToday: emergencyPass?.date == today)
    }

    public func deleteIsStrictBlocked(_ task: ToDo) -> Bool {
        TaskRules.strictModeRefuses(task, strictActive: strict.isActive)
    }

    public func startAdding() {
        guard editor == nil else { return }
        editor = Editor(mode: .add, title: "", isLocking: false, limitNotice: false)
    }

    public func startEditing(_ task: ToDo) {
        editor = Editor(mode: .edit(id: task.id), title: task.title, isLocking: task.isLocking, limitNotice: false)
    }

    public func cancelEditing() {
        editor = nil
    }

    public func setEditorTitle(_ title: String) {
        editor?.title = title
    }

    public var canSubmit: Bool {
        editor.map { !TaskRules.cleanTitle($0.title).isEmpty } ?? false
    }

    public func toggleEditorLocking() {
        guard var editor else { return }
        if editor.isLocking, strict.isActive, let id = editor.editingId,
           let existing = tasks.first(where: { $0.id == id }), existing.isLocking, !existing.completed {
            alert = .strictBlocksRemovingLocking
            return
        }
        editor.isLocking.toggle()
        editor.limitNotice = false
        self.editor = editor
    }

    public var atLockingLimit: Bool {
        guard let editor, editor.isLocking else { return false }
        let premium = isPremium()
        if let id = editor.editingId {
            return !TaskRules.canMakeTaskLocking(tasks, taskId: id, date: selectedDate, isPremium: premium)
        }
        return !TaskRules.canAddLockingTask(tasks, date: selectedDate, isPremium: premium)
    }

    public func submitEditor() {
        guard var editor, !TaskRules.cleanTitle(editor.title).isEmpty else { return }
        if atLockingLimit {
            if !requestPaywall(trigger: .limit) {
                editor.limitNotice = true
                self.editor = editor
            }
            return
        }
        save(locking: editor.isLocking)
    }

    public func saveWithoutLocking() {
        save(locking: false)
    }

    public var withoutLockingText: String { withoutLockingLabel(editor?.isEditing ?? false) }

    public func seePremium() {
        requestPaywall(trigger: .user)
    }

    private func save(locking: Bool) {
        guard let editor else { return }
        let action: TaskRules.Action
        switch editor.mode {
        case .add:
            action = .add(id: newId(), title: editor.title, isLocking: locking, date: selectedDate, source: "form", userSet: true)
        case .edit(let id):
            action = .edit(id: id, title: editor.title, isLocking: locking)
        }
        if apply(action) != nil {
            self.editor = nil
        }
    }

    @discardableResult
    public func requestPaywall(trigger: TasksPaywallThrottle.Trigger) -> Bool {
        guard !paywallOpen, let editor, let paywall else { return false }
        let decision = throttle.request(.locking, trigger: trigger, now: now().timeIntervalSince1970 * 1000)
        guard case let .open(throttled) = decision else { return false }
        paywallOpen = true
        let label = withoutLockingLabel(editor.isEditing)
        paywall.presentLimitPaywall(trigger: trigger, throttled: throttled, withoutLockingLabel: label) { [weak self] outcome in
            self?.paywallEnded(outcome)
        }
        return true
    }

    private func paywallEnded(_ outcome: PaywallOutcome?) {
        paywallOpen = false
        guard let outcome else { return }
        switch outcome {
        case .dismissed(let via):
            throttle.dismissed(.locking, now: now().timeIntervalSince1970 * 1000)
            if via == .withoutLocking { save(locking: false) }
            onPaywallDismissed?()
        case .converted:
            break
        }
    }

    public func dismissAlert() {
        alert = nil
    }

    public var setupIncomplete: Bool { !setup.isComplete }

    public var showSetupNudge: Bool { setupIncomplete && !setupDismissed }

    public var setupNudgeText: SetupNudgeText { setup.approved ? .chooseApps : .allowAccess }

    public func visitBegan() {
        setup = readSetupStatus()
        setupDismissed = false
        checkTheTime()
    }

    public func refreshSetupStatus() {
        setup = readSetupStatus()
    }

    public func dismissSetupNudge() {
        setupDismissed = true
    }

    public func openBlockerTab() {
        shell?.openBlockerTab()
    }

    public func openSettings() {
        showSettings()
    }

    private var tomorrow: String? { TasksFormat.day(today, offsetBy: 1) }

    public var asksForTomorrow: Bool {
        guard isTodaySelected, setup.isComplete, editor == nil, tomorrowHiddenOn != today,
              lock.hasLockingToday, lock.allLockingDone, let tomorrow else { return false }
        return !TaskRules.lockState(tasks: tasks, dailies: dailies, today: tomorrow, weekday: (weekday + 1) % 7, nowMinutes: 0).hasLockingToday
    }

    public var tomorrowSuggestions: [String] {
        TomorrowIdeas.titles(tasks: tasks, today: today, spare: TomorrowIdeas.spare)
    }

    public var canPlanTomorrow: Bool { !TaskRules.cleanTitle(tomorrowTitle).isEmpty }

    public func planTomorrow() {
        planTomorrow(tomorrowTitle)
    }

    public func planTomorrow(_ title: String) {
        let title = TaskRules.cleanTitle(title)
        guard asksForTomorrow, !title.isEmpty, let tomorrow else { return }
        let id = newId()
        guard apply(.add(id: id, title: title, isLocking: true, date: tomorrow, source: "tomorrow", userSet: true)) != nil else { return }
        haptics?.success()
        tomorrowTitle = ""
        plannedTomorrow = title
        plannedTomorrowId = id
    }

    private var plannedTomorrowTask: ToDo? {
        guard let plannedTomorrowId else { return nil }
        return tasks.first { $0.id == plannedTomorrowId && $0.date == tomorrow && !$0.completed }
    }

    public var canUndoTomorrow: Bool {
        plannedTomorrowTask.map { !deleteIsStrictBlocked($0) } ?? false
    }

    public func undoTomorrow() {
        guard canUndoTomorrow, let task = plannedTomorrowTask, apply(.delete(id: task.id)) != nil else { return }
        plannedTomorrow = nil
        plannedTomorrowId = nil
    }

    public func hideTomorrow() {
        tomorrowHiddenOn = today
    }

    private func noteLockChange() {
        let lock = self.lock
        if !wasAllDone, lock.allLockingDone, lock.hasLockingToday {
            celebrating = true
            haptics?.success()
            let delay = Self.celebrationSeconds
            celebrationJob = MainActorJob(after: delay) { [weak self] in self?.celebrating = false }
            onUnlockDay?()
        } else if !lock.allLockingDone {
            celebrating = false
            celebrationJob = nil
        }
        wasAllDone = lock.allLockingDone
    }

    @discardableResult
    private func apply(_ action: TaskRules.Action) -> TaskRules.Result? {
        do {
            let result = try TaskRules.apply(action, to: store)
            telemetry.track(result)
            return result
        } catch {
            refused(error)
            return nil
        }
    }

    private func refused(_ error: Error) {
        switch SaveRefusal.message(for: error) {
        case .listNotReadable: alert = .listNotReadable
        case .couldNotSave: alert = .couldNotSave
        }
        SaveRefusal.report(error, to: telemetry)
    }
}
