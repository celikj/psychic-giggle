import Foundation
import Observation

/// The native Habits tab's view model (roadmap P3-02;
/// docs/research/native-dailies-habits-plan.md, section 2): a port of
/// src/components/HabitsView.tsx and of the habit actions of
/// src/hooks/useStore.ts. As `DailiesModel`: every write is one
/// `ItemRules.HabitAction` through `ItemRules.apply(_:to:)`, the list is read
/// again on every change event, telemetry is sent once per action from here.
@Observable
@MainActor
public final class HabitsModel {
    public struct Editor: Equatable {
        public enum Mode: Equatable {
            case add
            case edit(id: String)
        }

        public var mode: Mode
        public var title: String
        public var emoji: String
        /// `#RRGGBB`, one of the preset colours.
        public var color: String
        public var targetDays: [Int]

        public var isEditing: Bool { editingId != nil }

        public var editingId: String? {
            if case let .edit(id) = mode { return id }
            return nil
        }

        public static let blank = Editor(mode: .add, title: "", emoji: "🎯", color: "#FF6B35", targetDays: [0, 1, 2, 3, 4, 5, 6])
    }

    public enum Alert: Equatable {
        case couldNotSave
        /// The list holds an element this build cannot read, so nothing in it can be changed here (`SaveRefusal.Message.listNotReadable`): the alert names the two ways out and offers the Settings tab.
        case listNotReadable
    }

    /// `PRESET_COLORS` of HabitsView.tsx.
    public static let presetColors = ["#FF6B35", "#4F9EF8", "#A78BFA", "#34D399", "#F472B6", "#FBBF24", "#F87171"]
    /// `PRESET_EMOJIS` of HabitsView.tsx.
    public static let presetEmojis = ["💪", "📚", "🧘", "📵", "🏃", "💧", "🛌", "✍️", "🎯", "🥗", "🧹", "🎸"]
    public static let undoSeconds: TimeInterval = 5

    public private(set) var habits: [Habit] = []
    public private(set) var quickStartHidden = false
    public private(set) var today: String
    public private(set) var editor: Editor?
    public private(set) var alert: Alert?
    public private(set) var pendingUndo: Habit?
    /// The stats sheet of a row (P3-03), while it is up.
    public private(set) var stats: ItemStatsModel?

    private let store: PersistedStore
    private let telemetry: Telemetry
    private let paywall: (any ItemsPaywall)?
    @ObservationIgnored private let throttle: TasksPaywallThrottle
    private let isPremium: @MainActor () -> Bool
    private let haptics: (any TasksHaptics)?
    private let newId: @MainActor () -> String
    private let now: @Sendable () -> Date
    /// Opens the Settings tab, where a list this build cannot read has its ways out (`SaveRefusal`).
    private let showSettings: @MainActor () -> Void
    public let templates: [HabitTemplate]

    @ObservationIgnored private var observation: PersistedStore.Observation?
    @ObservationIgnored private var undoJob: ItemsJob?

    private static let keysRead: Set<String> = Set([StoredKey.habits, .quickstartHabitsHidden].map(\.rawValue))

    public init(
        store: PersistedStore = .shared,
        telemetry: Telemetry = .shared,
        paywall: (any ItemsPaywall)? = nil,
        throttle: TasksPaywallThrottle? = nil,
        isPremium: @escaping @MainActor () -> Bool = { false },
        haptics: (any TasksHaptics)? = nil,
        templates: [HabitTemplate] = [],
        newId: @escaping @MainActor () -> String = { UUID().uuidString.lowercased() },
        now: @escaping @Sendable () -> Date = { Date() },
        openSettings: @escaping @MainActor () -> Void = {}
    ) {
        self.store = store
        self.telemetry = telemetry
        self.paywall = paywall
        // One per session (`usePaywall`); the App target shares the other tabs'.
        self.throttle = throttle ?? TasksPaywallThrottle()
        self.isPremium = isPremium
        self.haptics = haptics
        self.templates = templates
        self.newId = newId
        self.now = now
        self.showSettings = openSettings
        today = TasksFormat.localDay(now())
        readStore()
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
        habits = store.list(Habit.self, for: .habits)?.items ?? []
        quickStartHidden = store.value(Bool.self, for: .quickstartHabitsHidden) ?? false
    }

    /// The day rolls over (useStore's tick and foreground check).
    public func checkTheTime() {
        today = TasksFormat.localDay(now())
        // An open sheet reads today live, as the web sheet's prop.
        if stats?.today != today { stats?.today = today }
    }

    // MARK: Header and list

    public func isDone(_ habit: Habit, on day: String? = nil) -> Bool { (habit.completedDates ?? []).contains(day ?? today) }
    public var doneCount: Int { habits.filter { isDone($0) }.count }
    public var percentDone: Int { ItemsFormat.percent(doneCount, of: habits.count) }
    public var showsEmptyState: Bool { habits.isEmpty && editor == nil }
    public var last7Days: [String] { ItemsFormat.last7Days(today: today) }

    public func streak(_ habit: Habit) -> Int { ItemRules.habitStreak(habit, today: today) }
    public func longestStreak(_ habit: Habit) -> Int { ItemsFormat.longestStreak(habit.completedDates ?? []) }

    /// One dot of the last seven days: done, frozen, or neither (habits are not scheduled).
    public func mark(_ habit: Habit, on day: String) -> DailiesModel.DayMark {
        if isDone(habit, on: day) { return .done }
        if (habit.frozenDates ?? []).contains(day) { return .frozen }
        return .scheduled
    }

    public func isEditing(_ habit: Habit) -> Bool { editor?.editingId == habit.id }

    // MARK: Rows

    /// The check button: done today, or not done again, with a haptic tick.
    public func toggle(_ habit: Habit) {
        haptics?.tick()
        apply(.toggle(id: habit.id, date: today))
    }

    /// Done on a day of the history, or not done again (`toggleHabit(id, date)`).
    public func toggle(_ habit: Habit, on day: String) {
        guard Lenient.isLocalDate(day) else { return }
        haptics?.tick()
        apply(.toggle(id: habit.id, date: day))
    }

    /// Delete has no locking warning and no Strict Mode refusal: a habit never locks.
    public func delete(_ habit: Habit) {
        haptics?.delete()
        guard let result = apply(.delete(id: habit.id)), let deleted = result.deleted else { return }
        pendingUndo = deleted
        undoJob = ItemsJob(after: Self.undoSeconds) { [weak self] in self?.pendingUndo = nil }
    }

    public func undoDelete() {
        guard let habit = pendingUndo else { return }
        undoJob = nil
        pendingUndo = nil
        apply(.undoDelete(habit))
    }

    public func dismissUndo() {
        undoJob = nil
        pendingUndo = nil
    }

    /// The row's stats sheet, over the habit as the row shows it now.
    public func openStats(_ habit: Habit) {
        stats = ItemStatsModel(habit: habit, today: today, isPremium: isPremium(), paywall: paywall, throttle: throttle, premiumNow: isPremium, now: now)
    }

    public func closeStats() {
        stats = nil
    }

    // MARK: The editor

    public func startAdding() {
        guard editor == nil else { return }
        editor = .blank
    }

    public func startEditing(_ habit: Habit) {
        editor = Editor(mode: .edit(id: habit.id), title: habit.title, emoji: habit.emoji, color: habit.color, targetDays: habit.targetDays)
    }

    public func cancelEditing() { editor = nil }
    public func setTitle(_ title: String) { editor?.title = title }
    public func setEmoji(_ emoji: String) { editor?.emoji = emoji }
    public func setColor(_ color: String) { editor?.color = color }

    public func toggleDay(_ day: Int) {
        guard var editor else { return }
        if let index = editor.targetDays.firstIndex(of: day) {
            editor.targetDays.remove(at: index)
        } else {
            editor.targetDays.append(day)
        }
        self.editor = editor
    }

    public var canSubmit: Bool {
        guard let editor else { return false }
        return !TaskRules.cleanTitle(editor.title).isEmpty && !editor.targetDays.isEmpty
    }

    /// Save: an edit sorts the days, an add keeps them as picked, as HabitsView.tsx does.
    public func submitEditor() {
        guard canSubmit, let editor else { return }
        let title = TaskRules.cleanTitle(editor.title)
        let action: ItemRules.HabitAction
        switch editor.mode {
        case .edit(let id):
            action = .edit(id: id, fields: ItemRules.HabitFields(title: title, emoji: editor.emoji, color: editor.color, targetDays: editor.targetDays.sorted()))
        case .add:
            action = .add(id: newId(), fields: ItemRules.HabitFields(title: title, emoji: editor.emoji, color: editor.color, targetDays: editor.targetDays))
        }
        if apply(action) != nil { self.editor = nil }
    }

    // MARK: Quick start

    public var remainingTemplates: [HabitTemplate] {
        notYetAdded(templates, title: \.title, existing: habits.map(\.title))
    }

    public var showsQuickStart: Bool { editor == nil && !quickStartHidden && !remainingTemplates.isEmpty }

    public func hideQuickStart() {
        do {
            try store.write(true, for: .quickstartHabitsHidden)
        } catch {
            refused(error)
        }
    }

    public func addTemplate(_ template: HabitTemplate) {
        apply(.add(id: newId(), fields: ItemRules.HabitFields(title: template.title, emoji: template.emoji, color: template.color, targetDays: template.targetDays)))
    }

    public func dismissAlert() {
        alert = nil
    }

    /// The alert of a list this build cannot read: the Settings tab, where a backup is imported or the app data is reset.
    public func openSettings() {
        showSettings()
    }

    /// The store refused a write: the alert is the one `SaveRefusal` picks for it (a list this build cannot read is named, with its ways out), and `app_error` carries the refusal once per kind and name per session.
    private func refused(_ error: Error) {
        switch SaveRefusal.message(for: error) {
        case .listNotReadable: alert = .listNotReadable
        case .couldNotSave: alert = .couldNotSave
        }
        SaveRefusal.report(error, to: telemetry)
    }

    @discardableResult
    private func apply(_ action: ItemRules.HabitAction) -> ItemRules.Result<Habit>? {
        do {
            let result = try ItemRules.apply(action, to: store)
            telemetry.track(result)
            return result
        } catch {
            refused(error)
            return nil
        }
    }
}
