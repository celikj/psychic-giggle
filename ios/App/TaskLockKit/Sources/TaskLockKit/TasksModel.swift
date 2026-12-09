import Foundation
import Observation

// The native Tasks tab's decisions (roadmap P3-01b): a port of
// src/components/TasksView.tsx and of the task actions and the day handling
// of src/hooks/useStore.ts (docs/research/native-tasks-plan.md, section 3).
// Everything of the screen that is a decision rather than a view is here; the
// React code is the specification, and where this file and it differ, it wins.
//
// - **The store is the source of truth.** The model keeps no list of its own
//   to edit. Every write is one `TaskRules.Action` applied through
//   `TaskRules.apply(_:to:)`, which reads the stored list, changes it and
//   stores it in one step. What the screen shows is a view of the store, read
//   again on every change event, so a backup restore or a Clear data made
//   elsewhere shows at once and is never written over from a stale copy.
// - **Telemetry once per action.** Each action the screen carries out sends
//   what it caused through `Telemetry.track(_:)`, here and never in a view
//   body. The events are the web's task actions' (plan section 5); the
//   paywall's own events are the paywall cover's.
// - **No UIKit, no SwiftUI.** What the screen needs from around it is behind
//   three small protocols (the paywall, the shell's tabs, haptics) and a few
//   closures. `TasksScreen` and `TasksEnvironment` (App target) provide them.
//   The model names the messages the screen shows; the view spells them.

/// Shows the paywall when a locking to-do is over the free limit: the cover
/// of P2-05b, through the shell. The App target implements it.
@MainActor
public protocol TasksPaywall: AnyObject {
    /// Asks for the paywall for the limit on locking to-dos (its telemetry `source` is `locking`). `throttled` and `sessionViews` are the throttle's counts, sent with `paywall_viewed`. `withoutLockingLabel` is the limit's way out, as the cover shows it.
    ///
    /// `completion` runs exactly once, with how the cover ended or with nil when none appeared. A nil is not a close: nothing is recorded in the throttle and the editor is left as it was.
    func presentLimitPaywall(trigger: TasksPaywallThrottle.Trigger, throttled: Int, sessionViews: Int, withoutLockingLabel: String?, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void)
}

/// The shell's tabs, for the two places the Tasks tab leaves itself. The App
/// target implements it over the shell (`Shell.navigate` for a native screen).
@MainActor
public protocol TasksShell: AnyObject {
    /// Opens the Blocker tab, where Screen Time access and the apps to block are chosen.
    func openBlockerTab()
    /// Opens the stats. The web's, in the Settings tab, until P3-03 makes them native.
    func openStats()
}

/// The screen's haptics, as the web's `hapticTick`, `hapticDelete` and `hapticSuccess` (src/lib/haptics.ts).
@MainActor
public protocol TasksHaptics: AnyObject {
    /// A light tap: a check-off and a drop after a drag.
    func tick()
    /// A slightly heavier tap, before a to-do is deleted.
    func delete()
    /// The success buzz: the unlock celebration's beginning (`hapticSuccess`).
    func success()
}

/// The session's paywall throttle: a port of `createPaywallThrottle` in
/// src/lib/paywallTiming.ts (P1-12). After a dismiss, the same source cannot
/// open the paywall by itself for the window; a deliberate tap (`user`) never
/// is held back. It lives in memory only, so a cold start begins a new
/// session. Main thread only, as its one owner (`TasksModel`) is.
@MainActor
public final class TasksPaywallThrottle {
    /// `PAYWALL_REPEAT_WINDOW_MS`: five minutes.
    public static let repeatWindowMs: Double = 5 * 60 * 1000

    /// What opened the paywall, as `paywallTiming.ts` names its sources. `weeklyReport` (P2-06b) is the weekly report's, listed here so the Swift list is the TypeScript's; the report's paywall is not throttled (its button is a tap, and the day-7 report shows once per install).
    public enum Source: String, Equatable {
        case locking, daily, settings, stats
        case firstUnlock = "first_unlock"
        case weeklyReport = "weekly_report"
    }

    /// How it opened, sent as `trigger`: stopped at a free limit, a deliberate tap, or the app's own offer.
    public enum Trigger: String, Equatable {
        case limit, user, proactive
    }

    public enum Decision: Equatable {
        /// It opens. How many requests of this source were held back since its last view, and how many paywall views there were earlier in this session.
        case open(throttled: Int, sessionViews: Int)
        case heldBack
    }

    private let windowMs: Double
    private var dismissedAt: [Source: Double] = [:]
    private var heldBack: [Source: Int] = [:]
    private var views = 0

    public init(windowMs: Double = TasksPaywallThrottle.repeatWindowMs) {
        self.windowMs = windowMs
    }

    /// Asks to open the paywall for `source`; a view is recorded when allowed. `now` is in milliseconds.
    public func request(_ source: Source, trigger: Trigger, now: Double) -> Decision {
        if let last = dismissedAt[source], trigger != .user, now - last < windowMs {
            heldBack[source, default: 0] += 1
            return .heldBack
        }
        let decision = Decision.open(throttled: heldBack[source] ?? 0, sessionViews: views)
        heldBack[source] = nil
        views += 1
        return decision
    }

    /// The paywall opened for `source` was closed without buying.
    public func dismissed(_ source: Source, now: Double) {
        dismissedAt[source] = now
    }

    /// The paywall `decision` allowed never appeared: the router refused the cover. The view `request` counted is given back, and the requests it reported as held back wait for the next one again, so the next paywall's `session_views` counts covers that were seen. It also restores the held-back (throttled) count itself, not only the session view, so the window holds the source back exactly as often as it did before the cover that never appeared. For the decision `request` returned; `.heldBack` has nothing to give back. The web's throttle counts at the request, as the tabs' own asks still do (review 6215913513, finding 8).
    public func uncount(_ decision: Decision, for source: Source) {
        guard case let .open(throttled, _) = decision else { return }
        views = max(0, views - 1)
        if throttled > 0 {
            heldBack[source] = throttled
        } else {
            heldBack[source] = nil
        }
    }
}

/// Work on the main actor that ends with its owner. A stored `Task` would keep
/// running after the model is gone, and a `deinit` cannot touch the model's
/// isolated state; releasing the job cancels the task.
@MainActor
private final class MainActorJob {
    private let task: Task<Void, Never>

    /// Runs `work` every `interval` seconds until cancelled.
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

    /// Runs `work` once, `delay` seconds from now, unless cancelled first.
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

/// The native Tasks tab's view model (plan section 3, top to bottom): the
/// day, the list and its groups, the header's counts, the setup nudge, the
/// editor with Strict Mode and the free limit, and the undo of a delete.
///
/// Main actor only, as the screen is. `TasksScreen` (App target) renders it.
@Observable
@MainActor
public final class TasksModel {
    // MARK: Types

    /// Where the Screen Time setup stands, as the nudge reads it (`st.status` in TasksView.tsx).
    public struct SetupStatus: Equatable, Sendable {
        public let approved: Bool
        /// How many apps, categories and sites are chosen to block.
        public let selectionCount: Int

        public init(approved: Bool, selectionCount: Int) {
            self.approved = approved
            self.selectionCount = selectionCount
        }

        /// Nothing blocks apps until access is approved and something is chosen.
        public var isComplete: Bool { approved && selectionCount > 0 }
    }

    /// The editor: a new to-do, or one being changed in place.
    public struct Editor: Equatable {
        public enum Mode: Equatable {
            case add
            case edit(id: String)
        }

        public var mode: Mode
        /// The title field, as typed.
        public var title: String
        public var isLocking: Bool
        /// The limit, explained in the editor while the paywall is held back (`LimitNotice`).
        public var limitNotice: Bool

        public var isEditing: Bool {
            if case .edit = mode { return true }
            return false
        }

        /// The to-do being changed; nil for a new one.
        public var editingId: String? {
            if case let .edit(id) = mode { return id }
            return nil
        }
    }

    /// How a paywall the screen asked for ended (`PaywallActions.Resolution`, as far as the screen cares).
    public enum PaywallVia: String, Equatable {
        case close
        case withoutLocking = "without_locking"
    }

    public enum PaywallOutcome: Equatable {
        /// `dismissed` covers the close button and the limit's way out.
        case dismissed(PaywallVia)
        case converted
    }

    /// A message the screen shows as an alert. The view holds the copy.
    public enum Alert: Equatable {
        /// A delete was asked for that Strict Mode refuses.
        case strictBlocksDelete
        /// The locking flag cannot be taken off while Strict Mode is active.
        case strictBlocksRemovingLocking
        /// The store refused the write (a list this build cannot fully read, P2-02b): nothing was changed.
        case couldNotSave
        /// The list holds an element this build cannot read, so nothing in it can be changed here (`SaveRefusal.Message.listNotReadable`): the alert names the two ways out and offers the Settings tab.
        case listNotReadable
    }

    /// The text of the setup nudge's second line.
    public enum SetupNudgeText: Equatable {
        /// Screen Time is not approved yet.
        case allowAccess
        /// Access is approved, but nothing is chosen to block.
        case chooseApps
    }

    /// The two groups of open rows. A drag to reorder stays inside the row's own group: the partition would put a locking to-do back on top on the next render, so a drop across that line would visibly not stick.
    public enum RowGroup: Equatable {
        case openLocking
        case openOther
    }

    /// One day's to-dos as the list shows them, in three groups that each keep the stored order.
    public struct Groups: Equatable {
        public let openLocking: [ToDo]
        public let openOther: [ToDo]
        public let completed: [ToDo]

        public var isEmpty: Bool { openLocking.isEmpty && openOther.isEmpty && completed.isEmpty }
    }

    // MARK: What the store holds, read again on every change

    /// The stored to-dos. A view of the store for the screen, never the thing a write is made from: every write reads the store itself.
    public private(set) var tasks: [ToDo] = []
    public private(set) var dailies: [Daily] = []
    public private(set) var strictEnabled = false
    public private(set) var emergencyPass: EmergencyPass?
    /// Days where every to-do is done.
    public private(set) var completedOn: Set<String> = []
    /// Days with at least one to-do, done or not.
    public private(set) var datesWithTasks: Set<String> = []

    // MARK: Screen state, not persisted (ADR 0001, section 2)

    /// The local day (`YYYY-MM-DD`), kept current by the clock.
    public private(set) var today: String
    /// The day the list shows. It follows today over midnight when the user was on today, so new to-dos are not filed under yesterday.
    public private(set) var selectedDate: String
    public private(set) var nowMinutes: Int
    /// 0 for Sunday, as the web layer counts weekdays.
    public private(set) var weekday: Int
    public private(set) var setup: SetupStatus
    /// The nudge was dismissed for this visit only: there is no stored flag, and it comes back while setup is unfinished.
    public private(set) var setupDismissed = false
    public private(set) var editor: Editor?
    public private(set) var alert: Alert?
    /// The open locking to-do whose delete is waiting for the user to confirm.
    public private(set) var deleteConfirmation: ToDo?
    /// The to-do the last delete removed, while its undo toast is up.
    public private(set) var pendingUndo: ToDo?
    /// The last locking item of today was just done: the web's "Apps Unlocked!" celebration (App.tsx), for the time the native tab covers the web view.
    public private(set) var celebrating = false

    // MARK: Dependencies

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
    /// Opens the Settings tab, where a list this build cannot read has its ways out (`SaveRefusal`).
    private let showSettings: @MainActor () -> Void

    /// Called when a paywall this screen asked for was closed without buying. The App target no longer sets it: its paywall covers report their own resolution to `DismissReasonPresenter.afterDismiss(request:resolution:)` (`NativeRouter.swift`, `TasksEnvironment.swift`), which is where the dismiss-reason question (P1-17) is decided; a test holds the hook.
    @ObservationIgnored public var onPaywallDismissed: (@MainActor () -> Void)?

    /// The session's one throttle: the App target hands the same one to the Dailies tab (`DailiesModel`), as the web layer has one per session.
    private let throttle: TasksPaywallThrottle
    @ObservationIgnored private var observation: PersistedStore.Observation?
    @ObservationIgnored private var clockJob: MainActorJob?
    @ObservationIgnored private var undoJob: MainActorJob?
    @ObservationIgnored private var celebrationJob: MainActorJob?
    /// A paywall this screen asked for is open, or on its way: no second one is asked for.
    @ObservationIgnored private var paywallOpen = false
    @ObservationIgnored private var wasAllDone = false

    /// The keys whose change the screen shows at once: the four it reads.
    private static let keysRead: Set<String> = Set([StoredKey.tasks, .dailies, .strict, .emergencyPass].map(\.rawValue))

    /// The unlock moment, for the app's review prompt (P1-17): called when the day's locking items all became done and the celebration starts — the moment the web layer called `review.noteUnlock()`. Nil in the tests that drive the model by hand.
    @ObservationIgnored public var onUnlockDay: (() -> Void)?

    /// How long the undo toast stays up (`UndoToast`'s `durationMs`).
    public static let undoSeconds: TimeInterval = 5
    /// How long the unlock celebration stays up (`UNLOCK_CELEBRATION_MS`).
    public static let celebrationSeconds: TimeInterval = 3
    /// How often the day and the minute are read again while the app is open (`useStore`'s interval).
    public static let clockTickSeconds: TimeInterval = 30

    /// - Parameters:
    ///   - store: The one store. `TasksModel` reads it on every change and writes `tl_tasks` through `TaskRules.apply(_:to:)` only.
    ///   - isPremium: Whether Premium is active, read when the limit is judged (`canAddLockingTask`, `canMakeTaskLocking`).
    ///   - setupStatus: Where the Screen Time setup stands, read when a visit begins.
    ///   - withoutLockingLabel: The limit's way out in the editor's own words: "Save without locking" or "Add without locking" (`isEditing`).
    ///   - throttle: The session's paywall throttle, shared with the Dailies tab. A new one when nil.
    ///   - newId: The id of a new to-do. The web layer's `uid()`: a random UUID.
    ///   - now: The clock.
    ///   - openSettings: Shows the Settings tab, from the alert of a list this build cannot read.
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
        // Locals first: an observable property's getter needs the model complete.
        let nowToday = TasksFormat.localDay(date)
        today = nowToday
        selectedDate = nowToday
        weekday = TasksFormat.weekday(date)
        nowMinutes = TasksFormat.minutesOfDay(date)
        setup = setupStatus()
        // What is stored now is the starting point, not a change: a launch never celebrates.
        readStore()
        wasAllDone = lock.allLockingDone

        // A change made anywhere, by this screen, the web layer or a restore,
        // shows at once. The handler runs on the thread that made the change:
        // on the main thread it is synchronous, otherwise it hops.
        observation = store.observe { [weak self] change in
            guard Self.keysRead.contains(change.key) else { return }
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.storeChanged() }
            } else {
                Task { @MainActor in self?.storeChanged() }
            }
        }
    }

    // MARK: Reading the store

    /// The store's values as the screen shows them, and nothing done about them.
    private func readStore() {
        // The to-dos that read. An absent key starts empty, as for the web layer; a list holding an element this build cannot read shows the others, and text that is not a list shows none. Neither can be written over: the store refuses every write, the screen says so when one is tried, and nothing is lost (P2-02b).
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

    // MARK: The clock

    /// Reads the clock again, as the web's tick and its foreground check do: the day rolls over, a selected today follows it, and the minute moves for the timed routines.
    public func checkTheTime() {
        let date = now()
        let nowToday = TasksFormat.localDay(date)
        if nowToday != today {
            let previous = today
            today = nowToday
            if selectedDate == previous { selectedDate = nowToday }
        }
        weekday = TasksFormat.weekday(date)
        nowMinutes = TasksFormat.minutesOfDay(date)
        noteLockChange()
    }

    /// Keeps reading the clock while the app is open, every `clockTickSeconds`. Idempotent.
    public func startClock() {
        guard clockJob == nil else { return }
        let interval = Self.clockTickSeconds
        clockJob = MainActorJob(every: interval) { [weak self] in self?.checkTheTime() }
    }

    public func stopClock() {
        clockJob = nil
    }

    // MARK: The day

    public var isTodaySelected: Bool { selectedDate == today }

    /// Selecting a day on the calendar strip changes the list. A text that is not a local day is ignored.
    public func selectDate(_ date: String) {
        guard Lenient.isLocalDate(date) else { return }
        selectedDate = date
    }

    // MARK: Header

    /// What gates apps now, computed for display as the web computes it (plan section 4). It never drives a shield.
    public var lock: TaskRules.LockState {
        TaskRules.lockState(tasks: tasks, dailies: dailies, today: today, weekday: weekday, nowMinutes: nowMinutes)
    }

    public var allLockingDone: Bool { lock.allLockingDone }
    public var lockingLeft: Int { lock.lockingLeft }

    /// The selected day's to-dos (`todayTasks` in the web store, which are the selected date's).
    public var dayTasks: [ToDo] { tasks.filter { $0.date == selectedDate } }
    public var completedCount: Int { dayTasks.filter(\.completed).count }

    /// The percentage of the selected day's to-dos that are done, rounded as `Math.round` does; 0 for a day without to-dos.
    public var percentDone: Int {
        let total = dayTasks.count
        guard total > 0 else { return 0 }
        return Int((Double(completedCount) / Double(total) * 100).rounded())
    }

    // MARK: The list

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

    /// "No tasks yet": hidden while the editor is open or the Overdue section shows.
    public var showsEmptyState: Bool { groups.isEmpty && editor == nil && !showsOverdue }

    /// Whether the editor is open in place of this row.
    public func isEditing(_ task: ToDo) -> Bool { editor?.editingId == task.id }

    // MARK: Overdue (today only)

    /// Incomplete to-dos from earlier days, oldest first.
    public var overdue: [ToDo] { TaskRules.overdue(tasks, today: today) }

    public var showsOverdue: Bool { isTodaySelected && !overdue.isEmpty }

    /// "Move all to today" shows when there is more than one.
    public var canMoveAllOverdue: Bool { overdue.count > 1 }

    /// "Today" on an overdue row. Sends nothing, as on the web.
    public func moveToToday(_ task: ToDo) {
        apply(.moveToToday(id: task.id, today: today))
    }

    public func moveAllOverdueToToday() {
        apply(.moveAllOverdue(today: today))
    }

    // MARK: Rows

    /// The checkbox, or a swipe right: done, or not done again. With a haptic tick.
    public func toggle(_ task: ToDo) {
        haptics?.tick()
        apply(.toggle(id: task.id))
    }

    /// A drop after dragging the grip: the dragged row moves from `source` to `target` among the rows of its own group, and the others keep their stored positions (`reorderByIds`). Nothing moves and nothing ticks when the drop is where the drag began or outside the group. Sends nothing, as on the web.
    public func reorder(in group: RowGroup, from source: Int, to target: Int) {
        var ids = tasks(in: group).map(\.id)
        guard ids.indices.contains(source), ids.indices.contains(target), source != target else { return }
        let moved = ids.remove(at: source)
        ids.insert(moved, at: target)
        haptics?.tick()
        apply(.reorder(ids: ids))
    }

    /// VoiceOver's way to reorder, as a drag is closed to it: one row up or down within the to-do's own group. At the group's edge, nothing moves.
    public func move(_ task: ToDo, up: Bool) {
        let group: RowGroup = task.isLocking ? .openLocking : .openOther
        let ids = tasks(in: group).map(\.id)
        guard let index = ids.firstIndex(of: task.id) else { return }
        reorder(in: group, from: index, to: up ? index - 1 : index + 1)
    }

    /// The delete button or a swipe left on a list row. Strict Mode may refuse it (the button says why), and an open locking to-do asks first: deleting it would unlock the apps without finishing it.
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

    /// "Delete anyway?" answered yes.
    public func confirmDelete() {
        guard let task = deleteConfirmation else { return }
        deleteConfirmation = nil
        delete(task)
    }

    public func cancelDelete() {
        deleteConfirmation = nil
    }

    /// An overdue row's delete: no warning and no refusal, since a past day does not gate.
    public func deleteOverdue(_ task: ToDo) {
        delete(task)
    }

    private func delete(_ task: ToDo) {
        haptics?.delete()
        guard let result = apply(.delete(id: task.id)), let deleted = result.deleted else { return }
        // The toast is for what was really removed, as the store held it.
        pendingUndo = deleted
        let delay = Self.undoSeconds
        undoJob = MainActorJob(after: delay) { [weak self] in self?.pendingUndo = nil }
    }

    /// Undo on the toast: the to-do comes back at the end of the list (`undoDelete`).
    public func undoDelete() {
        guard let task = pendingUndo else { return }
        undoJob = nil
        pendingUndo = nil
        apply(.undoDelete(task))
    }

    /// The toast's time ran out, or the user swiped it away: the delete stands.
    public func dismissUndo() {
        undoJob = nil
        pendingUndo = nil
    }

    // MARK: Strict Mode

    /// From `computeStrictState`, with its inputs read from the store: the setting, the lock state and whether today's emergency pass was used.
    public var strict: TaskRules.StrictState {
        TaskRules.strictState(strictEnabled: strictEnabled, lock: lock, emergencyUsedToday: emergencyPass?.date == today)
    }

    /// Whether Strict Mode refuses this row's delete (the dimmed button).
    public func deleteIsStrictBlocked(_ task: ToDo) -> Bool {
        TaskRules.strictModeRefuses(task, strictActive: strict.isActive)
    }

    // MARK: The editor

    /// Add Task below the list. Only while no editor is open, as the button is hidden then.
    public func startAdding() {
        guard editor == nil else { return }
        editor = Editor(mode: .add, title: "", isLocking: false, limitNotice: false)
    }

    /// The title or the pencil of a row: the editor replaces the row.
    public func startEditing(_ task: ToDo) {
        editor = Editor(mode: .edit(id: task.id), title: task.title, isLocking: task.isLocking, limitNotice: false)
    }

    /// Cancel, the close button, or Escape.
    public func cancelEditing() {
        editor = nil
    }

    public func setEditorTitle(_ title: String) {
        editor?.title = title
    }

    /// Save is worth offering only for a title that is not blank.
    public var canSubmit: Bool {
        editor.map { !TaskRules.cleanTitle($0.title).isEmpty } ?? false
    }

    /// The locking toggle. While Strict Mode is active, the flag cannot be taken off an open locking to-do: the alert text says so, and the toggle stays.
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

    /// Whether a locking to-do saved as the editor holds it would be over the free limit (`canAddLockingTask` for a new one, `canMakeTaskLocking` for a change).
    public var atLockingLimit: Bool {
        guard let editor, editor.isLocking else { return false }
        let premium = isPremium()
        if let id = editor.editingId {
            return !TaskRules.canMakeTaskLocking(tasks, taskId: id, date: selectedDate, isPremium: premium)
        }
        return !TaskRules.canAddLockingTask(tasks, date: selectedDate, isPremium: premium)
    }

    /// Add Task or Save Changes, or the keyboard's Return. Over the limit, the paywall opens, or the limit is explained inline when the throttle holds the paywall back.
    public func submitEditor() {
        guard var editor, !TaskRules.cleanTitle(editor.title).isEmpty else { return }
        if atLockingLimit {
            // Just dismissed for this limit: say it here instead of reopening.
            if !requestPaywall(trigger: .limit) {
                editor.limitNotice = true
                self.editor = editor
            }
            return
        }
        save(locking: editor.isLocking)
    }

    /// The limit's way out, from the paywall or from the inline note: the same to-do, as typed, without locking.
    public func saveWithoutLocking() {
        save(locking: false)
    }

    /// The way out's label in the editor's own words.
    public var withoutLockingText: String { withoutLockingLabel(editor?.isEditing ?? false) }

    /// "See Premium" next to the inline note: a deliberate tap, so the throttle never holds it back. Another paywall being open, nothing happens.
    public func seePremium() {
        requestPaywall(trigger: .user)
    }

    private func save(locking: Bool) {
        guard let editor else { return }
        let action: TaskRules.Action
        switch editor.mode {
        case .add:
            // The form's own to-do: typed by the user, for the selected day. No priority is chosen (D12).
            action = .add(id: newId(), title: editor.title, isLocking: locking, date: selectedDate, source: "form", userSet: true)
        case .edit(let id):
            action = .edit(id: id, title: editor.title, isLocking: locking)
        }
        // A write the store refused keeps the editor open with the text as typed; `apply` said why.
        if apply(action) != nil {
            self.editor = nil
        }
    }

    /// Asks for the paywall. True when it was asked for (so no inline note), false when another is open, none can be shown, or the throttle holds this source back.
    @discardableResult
    public func requestPaywall(trigger: TasksPaywallThrottle.Trigger) -> Bool {
        guard !paywallOpen, let editor, let paywall else { return false }
        let decision = throttle.request(.locking, trigger: trigger, now: now().timeIntervalSince1970 * 1000)
        guard case let .open(throttled, sessionViews) = decision else { return false }
        paywallOpen = true
        let label = withoutLockingLabel(editor.isEditing)
        paywall.presentLimitPaywall(trigger: trigger, throttled: throttled, sessionViews: sessionViews, withoutLockingLabel: label) { [weak self] outcome in
            self?.paywallEnded(outcome)
        }
        return true
    }

    private func paywallEnded(_ outcome: PaywallOutcome?) {
        paywallOpen = false
        // The cover never appeared: not a close. Nothing is recorded and the editor is left as it was.
        guard let outcome else { return }
        switch outcome {
        case .dismissed(let via):
            throttle.dismissed(.locking, now: now().timeIntervalSince1970 * 1000)
            // The limit's way out keeps what was typed, as a plain to-do.
            if via == .withoutLocking { save(locking: false) }
            onPaywallDismissed?()
        case .converted:
            // Premium is read again when the limit is next judged.
            break
        }
    }

    // MARK: Alerts

    public func dismissAlert() {
        alert = nil
    }

    // MARK: The setup nudge

    /// Whether Screen Time is not approved or no apps are chosen: nothing blocks apps until then.
    public var setupIncomplete: Bool { !setup.isComplete }

    public var showSetupNudge: Bool { setupIncomplete && !setupDismissed }

    /// The nudge's second line: what is left to do.
    public var setupNudgeText: SetupNudgeText { setup.approved ? .chooseApps : .allowAccess }

    /// A visit to the tab begins: the setup is read again (the user may have just come back from the Blocker tab or iOS Settings), and a dismissal from an earlier visit no longer holds.
    public func visitBegan() {
        setup = readSetupStatus()
        setupDismissed = false
        checkTheTime()
    }

    /// The setup may have changed while the app was away (iOS Settings): read it again.
    public func refreshSetupStatus() {
        setup = readSetupStatus()
    }

    /// Hides the nudge for this visit only.
    public func dismissSetupNudge() {
        setupDismissed = true
    }

    public func openBlockerTab() {
        shell?.openBlockerTab()
    }

    /// The progress ring's tap.
    public func openStats() {
        shell?.openStats()
    }

    /// The alert of a list this build cannot read: the Settings tab, where a backup is imported or the app data is reset.
    public func openSettings() {
        showSettings()
    }

    // MARK: The celebration

    /// App.tsx's rule: shown when the last locking item of today is done, gone at once when something is locking again. The beginning is `hapticSuccess` (App.tsx's effect), whatever tab the model serves.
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

    // MARK: The one writer

    /// Carries one action out through the one writer and sends what it caused, once. Nil when the store refused the write: nothing was stored, nothing was sent, the screen is told which message to show, and the refusal is reported (`refused`).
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

    /// The store refused a write: the alert is the one `SaveRefusal` picks for it (a list this build cannot read is named, with its ways out), and `app_error` carries the refusal once per kind and name per session.
    private func refused(_ error: Error) {
        switch SaveRefusal.message(for: error) {
        case .listNotReadable: alert = .listNotReadable
        case .couldNotSave: alert = .couldNotSave
        }
        SaveRefusal.report(error, to: telemetry)
    }
}
