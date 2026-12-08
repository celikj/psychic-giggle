import Foundation
import Observation

/// The native Dailies tab's view model (roadmap P3-02;
/// docs/research/native-dailies-habits-plan.md, section 2): a port of
/// src/components/DailiesView.tsx and of the daily actions of
/// src/hooks/useStore.ts. The React screen is the specification.
///
/// As `TasksModel`: the store is the source of truth (every write is one
/// `ItemRules.DailyAction` through `ItemRules.apply(_:to:)`, and the list is
/// read again on every change event), telemetry is sent once per action from
/// here, and there is no UIKit or SwiftUI. `DailiesScreen` renders it.
@Observable
@MainActor
public final class DailiesModel {
    // MARK: Types

    /// The editor: a new daily, or one being changed in place.
    public struct Editor: Equatable {
        public enum Mode: Equatable {
            case add
            case edit(id: String)
        }

        public var mode: Mode
        public var title: String
        public var emoji: String
        public var targetDays: [Int]
        /// "At a set time": due, and locking, from `time`.
        public var useTime: Bool
        /// `HH:MM`, kept while the toggle is off so it comes back as it was.
        public var time: String
        public var isLocking: Bool
        public var barcode: String?
        /// The limit, explained in the form while the paywall is held back.
        public var limitNotice: Bool

        public var isEditing: Bool { editingId != nil }

        public var editingId: String? {
            if case let .edit(id) = mode { return id }
            return nil
        }

        /// What a new daily starts with (`resetForm`).
        public static let blank = Editor(mode: .add, title: "", emoji: "🎯", targetDays: [0, 1, 2, 3, 4, 5, 6], useTime: false, time: "21:00", isLocking: false, barcode: nil, limitNotice: false)
    }

    /// A message the screen shows as an alert. The view holds the copy.
    public enum Alert: Equatable {
        case strictBlocksDelete
        case strictBlocksRemovingLocking
        case couldNotSave
        /// The list holds an element this build cannot read, so nothing in it can be changed here (`SaveRefusal.Message.listNotReadable`): the alert names the two ways out and offers the Settings tab.
        case listNotReadable
    }

    /// The notification prompt, after the first timed locking daily (`NotificationPrompt`).
    public struct NotificationPrompt: Equatable {
        public let title: String
        public let time: String

        public init(title: String, time: String) {
            self.title = title
            self.time = time
        }
    }

    // MARK: What the store holds

    public private(set) var dailies: [Daily] = []
    public private(set) var tasks: [ToDo] = []
    public private(set) var strictEnabled = false
    public private(set) var emergencyPass: EmergencyPass?
    public private(set) var quickStartHidden = false
    public private(set) var notifPrompted = false

    // MARK: Screen state

    public private(set) var today: String
    public private(set) var weekday: Int
    public private(set) var nowMinutes: Int
    public private(set) var editor: Editor?
    public private(set) var alert: Alert?
    public private(set) var deleteConfirmation: Daily?
    public private(set) var pendingUndo: Daily?
    /// The suggestion whose limit is explained above the quick start, while the paywall is held back.
    public private(set) var quickStartNotice: DailyTemplate?
    public private(set) var notificationPrompt: NotificationPrompt?
    /// The stats sheet of a row (P3-03), while it is up.
    public private(set) var stats: ItemStatsModel?

    // MARK: Dependencies

    private let store: PersistedStore
    private let telemetry: Telemetry
    private let paywall: (any ItemsPaywall)?
    private let scanner: (any DailiesScanner)?
    private let notifications: (any DailiesNotifications)?
    private let haptics: (any TasksHaptics)?
    private let isPremium: @MainActor () -> Bool
    private let newId: @MainActor () -> String
    private let now: @Sendable () -> Date
    @ObservationIgnored private let throttle: TasksPaywallThrottle
    /// The quick-start suggestions in the user's language.
    public let templates: [DailyTemplate]
    /// The labels of the limit's way out: "Save/Add without locking", and for a suggestion "Add \"title\" without locking".
    private let withoutLockingLabel: @MainActor (_ isEditing: Bool) -> String
    private let templateWithoutLockingLabel: @MainActor (_ title: String) -> String
    /// Opens the Settings tab, where a list this build cannot read has its ways out (`SaveRefusal`).
    private let showSettings: @MainActor () -> Void

    @ObservationIgnored private var observation: PersistedStore.Observation?
    @ObservationIgnored private var undoJob: ItemsJob?
    @ObservationIgnored private var clockJob: ItemsJob?
    @ObservationIgnored private var paywallOpen = false

    private static let keysRead: Set<String> = Set([StoredKey.dailies, .tasks, .strict, .emergencyPass, .quickstartDailiesHidden, .notifPrompted].map(\.rawValue))

    public static let undoSeconds: TimeInterval = 5

    public init(
        store: PersistedStore = .shared,
        telemetry: Telemetry = .shared,
        paywall: (any ItemsPaywall)? = nil,
        scanner: (any DailiesScanner)? = nil,
        notifications: (any DailiesNotifications)? = nil,
        haptics: (any TasksHaptics)? = nil,
        templates: [DailyTemplate] = [],
        throttle: TasksPaywallThrottle? = nil,
        isPremium: @escaping @MainActor () -> Bool = { false },
        withoutLockingLabel: @escaping @MainActor (_ isEditing: Bool) -> String = { _ in "" },
        templateWithoutLockingLabel: @escaping @MainActor (_ title: String) -> String = { _ in "" },
        newId: @escaping @MainActor () -> String = { UUID().uuidString.lowercased() },
        now: @escaping @Sendable () -> Date = { Date() },
        openSettings: @escaping @MainActor () -> Void = {}
    ) {
        self.store = store
        self.telemetry = telemetry
        self.paywall = paywall
        self.scanner = scanner
        self.notifications = notifications
        self.haptics = haptics
        self.templates = templates
        // One per session in the web layer (`usePaywall`); the App target may share the Tasks tab's. A new one otherwise.
        self.throttle = throttle ?? TasksPaywallThrottle()
        self.isPremium = isPremium
        self.withoutLockingLabel = withoutLockingLabel
        self.templateWithoutLockingLabel = templateWithoutLockingLabel
        self.newId = newId
        self.now = now
        self.showSettings = openSettings
        let date = now()
        today = TasksFormat.localDay(date)
        weekday = TasksFormat.weekday(date)
        nowMinutes = TasksFormat.minutesOfDay(date)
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
        dailies = store.list(Daily.self, for: .dailies)?.items ?? []
        tasks = store.list(ToDo.self, for: .tasks)?.items ?? []
        strictEnabled = store.value(Bool.self, for: .strict) ?? false
        emergencyPass = store.value(EmergencyPass.self, for: .emergencyPass)
        quickStartHidden = store.value(Bool.self, for: .quickstartDailiesHidden) ?? false
        notifPrompted = store.value(Bool.self, for: .notifPrompted) ?? false
    }

    // MARK: The clock

    /// Reads the clock again: the day rolls over and the minute moves (useStore's tick and foreground check).
    public func checkTheTime() {
        let date = now()
        today = TasksFormat.localDay(date)
        weekday = TasksFormat.weekday(date)
        nowMinutes = TasksFormat.minutesOfDay(date)
        // An open sheet reads today live, as the web sheet's prop: next can reach a month that began meanwhile.
        if stats?.today != today { stats?.today = today }
    }

    public func startClock() {
        guard clockJob == nil else { return }
        clockJob = ItemsJob(every: TasksModel.clockTickSeconds) { [weak self] in self?.checkTheTime() }
    }

    public func stopClock() {
        clockJob = nil
    }

    // MARK: The list

    public func isDue(_ daily: Daily) -> Bool { daily.targetDays.contains(weekday) }
    public func isDone(_ daily: Daily) -> Bool { (daily.completedDates ?? []).contains(today) }

    /// Due today, locking first (`orderDailiesForList`).
    public var dueToday: [Daily] { ItemsFormat.orderDailiesForList(dailies.filter(isDue)) }
    /// "Not scheduled today", in stored order.
    public var otherDays: [Daily] { dailies.filter { !isDue($0) } }
    public var doneCount: Int { dailies.filter { isDue($0) && isDone($0) }.count }
    public var percentDone: Int { ItemsFormat.percent(doneCount, of: dueToday.count) }
    public var showsEmptyState: Bool { dailies.isEmpty && editor == nil }
    public var last7Days: [String] { ItemsFormat.last7Days(today: today) }

    public func streak(_ daily: Daily) -> Int { ItemRules.dailyStreak(daily, today: today) }

    /// One dot of the last seven days.
    public enum DayMark: Equatable {
        case done, frozen, scheduled, off
    }

    public func mark(_ daily: Daily, on day: String) -> DayMark {
        if (daily.completedDates ?? []).contains(day) { return .done }
        if (daily.frozenDates ?? []).contains(day) { return .frozen }
        guard let weekday = ItemsFormat.weekday(of: day) else { return .off }
        return daily.targetDays.contains(weekday) ? .scheduled : .off
    }

    public func isEditing(_ daily: Daily) -> Bool { editor?.editingId == daily.id }

    // MARK: Strict Mode

    public var strict: TaskRules.StrictState {
        let lock = TaskRules.lockState(tasks: tasks, dailies: dailies, today: today, weekday: weekday, nowMinutes: nowMinutes)
        return TaskRules.strictState(strictEnabled: strictEnabled, lock: lock, emergencyUsedToday: emergencyPass?.date == today)
    }

    /// The delete asks first: the daily is locking apps today (`warnLocking`).
    public func deleteWarns(_ daily: Daily) -> Bool { isDue(daily) && daily.isLocking && !isDone(daily) }

    /// Strict Mode refuses the delete (`strictBlocked`): the dimmed button.
    public func deleteIsStrictBlocked(_ daily: Daily) -> Bool { deleteWarns(daily) && strict.isActive }

    // MARK: Rows

    /// The checkbox. Unchecking is always free; checking a barcode daily needs the scan. Not due today: nothing.
    public func check(_ daily: Daily) {
        guard isDue(daily) else { return }
        if !isDone(daily), let barcode = daily.barcode, !barcode.isEmpty {
            verify(daily)
            return
        }
        haptics?.tick()
        apply(.toggle(id: daily.id, today: today))
    }

    /// A widget's "mark done" on a daily that needs its barcode (P1-05): the scanner opens, as its checkbox would.
    public func openScanner(forDailyId id: String) {
        guard let daily = dailies.first(where: { $0.id == id }), let barcode = daily.barcode, !barcode.isEmpty, !isDone(daily) else { return }
        verify(daily)
    }

    private func verify(_ daily: Daily) {
        guard let scanner, let expected = daily.barcode else { return }
        scanner.scan(.verify(title: daily.title, expected: expected)) { [weak self] code in
            // The scanner answers the expected code, as `BarcodeRules` stores it; this is the second check, by the same rule.
            guard let self, let code, BarcodeRules.matches(code, expected) else { return }
            self.haptics?.tick()
            // Completed, never toggled: a scan only ever sets done (as a widget tap does), so a reply that lands after something else checked the daily off cannot uncheck it.
            if let current = self.dailies.first(where: { $0.id == daily.id }), !self.isDone(current) {
                self.apply(.complete(id: daily.id, today: self.today))
            }
        }
    }

    public func requestDelete(_ daily: Daily) {
        if deleteIsStrictBlocked(daily) {
            alert = .strictBlocksDelete
            return
        }
        if deleteWarns(daily) {
            deleteConfirmation = daily
            return
        }
        delete(daily)
    }

    public func confirmDelete() {
        guard let daily = deleteConfirmation else { return }
        deleteConfirmation = nil
        delete(daily)
    }

    public func cancelDelete() {
        deleteConfirmation = nil
    }

    private func delete(_ daily: Daily) {
        haptics?.delete()
        guard let result = apply(.delete(id: daily.id)), let deleted = result.deleted else { return }
        pendingUndo = deleted
        undoJob = ItemsJob(after: Self.undoSeconds) { [weak self] in self?.pendingUndo = nil }
    }

    public func undoDelete() {
        guard let daily = pendingUndo else { return }
        undoJob = nil
        pendingUndo = nil
        apply(.undoDelete(daily))
    }

    public func dismissUndo() {
        undoJob = nil
        pendingUndo = nil
    }

    /// The row's stats sheet, over the daily as the row shows it now.
    public func openStats(_ daily: Daily) {
        stats = ItemStatsModel(daily: daily, today: today, isPremium: isPremium(), paywall: paywall, throttle: throttle, premiumNow: isPremium, now: now)
    }

    public func closeStats() {
        stats = nil
    }

    // MARK: The editor

    public func startAdding() {
        guard editor == nil else { return }
        editor = .blank
    }

    public func startEditing(_ daily: Daily) {
        editor = Editor(
            mode: .edit(id: daily.id), title: daily.title, emoji: daily.emoji, targetDays: daily.targetDays,
            useTime: daily.time != nil, time: daily.time ?? "21:00", isLocking: daily.isLocking, barcode: daily.barcode, limitNotice: false
        )
    }

    public func cancelEditing() {
        editor = nil
    }

    public func setTitle(_ title: String) { editor?.title = title }
    public func setEmoji(_ emoji: String) { editor?.emoji = emoji }
    public func setUseTime(_ on: Bool) { editor?.useTime = on }
    public func setTime(_ time: String) { editor?.time = time }
    public func removeBarcode() { editor?.barcode = nil }

    public func toggleDay(_ day: Int) {
        guard var editor else { return }
        if let index = editor.targetDays.firstIndex(of: day) {
            editor.targetDays.remove(at: index)
        } else {
            editor.targetDays.append(day)
        }
        self.editor = editor
    }

    /// The locking toggle. In Strict Mode an open locking daily cannot be unmarked while editing.
    public func toggleLocking() {
        guard var editor else { return }
        if let id = editor.editingId, editor.isLocking, strict.isActive,
           let existing = dailies.first(where: { $0.id == id }), existing.isLocking, !isDone(existing) {
            alert = .strictBlocksRemovingLocking
            return
        }
        editor.isLocking.toggle()
        editor.limitNotice = false
        self.editor = editor
        quickStartNotice = nil
    }

    /// "Require a barcode scan to check off": the scanner registers a code, stored as `BarcodeRules` stores it (P3-05).
    public func registerBarcode() {
        guard let scanner, editor != nil else { return }
        scanner.scan(.register) { [weak self] code in
            guard let code else { return }
            let stored = BarcodeRules.normalize(code)
            guard !stored.isEmpty else { return }
            self?.editor?.barcode = stored
        }
    }

    /// The title trimmed as JavaScript's `trim()` does, and at least one weekday.
    public var canSubmit: Bool {
        guard let editor else { return false }
        return !TaskRules.cleanTitle(editor.title).isEmpty && !editor.targetDays.isEmpty
    }

    public var atLockingLimit: Bool {
        guard let editor, editor.isLocking else { return false }
        let premium = isPremium()
        if let id = editor.editingId { return !ItemsFormat.canMakeDailyLocking(dailies, dailyId: id, isPremium: premium) }
        return !ItemsFormat.canAddLockingDaily(dailies, isPremium: premium)
    }

    public func submitEditor() {
        guard canSubmit, var editor else { return }
        if atLockingLimit {
            if !requestPaywall(trigger: .limit, withoutLocking: .editor) {
                editor.limitNotice = true
                self.editor = editor
            }
            return
        }
        commit(locking: editor.isLocking)
    }

    /// The limit's way out from the form: the same daily, as typed, without locking.
    public func saveWithoutLocking() {
        guard canSubmit else { return }
        commit(locking: false)
    }

    public var withoutLockingText: String { withoutLockingLabel(editor?.isEditing ?? false) }

    /// "See Premium" next to an inline note: a deliberate tap.
    public func seePremium() {
        if let template = quickStartNotice {
            requestPaywall(trigger: .user, withoutLocking: .template(template))
        } else {
            requestPaywall(trigger: .user, withoutLocking: .editor)
        }
    }

    /// The form's fields as the web layer's `formPayload` builds them: trimmed title, sorted days, the time only when set.
    private func formFields(_ editor: Editor, locking: Bool) -> ItemRules.DailyFields {
        ItemRules.DailyFields(
            title: TaskRules.cleanTitle(editor.title), emoji: editor.emoji, targetDays: editor.targetDays.sorted(),
            time: editor.useTime ? editor.time : nil, isLocking: locking, barcode: editor.barcode
        )
    }

    private func commit(locking: Bool) {
        guard let editor else { return }
        let fields = formFields(editor, locking: locking)
        switch editor.mode {
        case .edit(let id):
            guard apply(.edit(id: id, fields: fields)) != nil else { return }
        case .add:
            guard apply(.add(id: newId(), fields: fields, source: "form", userSet: true)) != nil else { return }
            // The first timed locking daily: ask about reminders, once whatever the answer.
            if fields.isLocking, let time = fields.time, !notifPrompted, notifications?.canAskForReminders == true {
                notificationPrompt = NotificationPrompt(title: fields.title, time: time)
                setFlag(.notifPrompted)
            }
        }
        self.editor = nil
        quickStartNotice = nil
    }

    // MARK: Quick start

    /// The suggestions not on the list yet; hidden by the user or while the editor is open.
    public var remainingTemplates: [DailyTemplate] {
        notYetAdded(templates, title: \.title, existing: dailies.map(\.title))
    }

    public var showsQuickStart: Bool { editor == nil && !quickStartHidden && !remainingTemplates.isEmpty }

    public func hideQuickStart() {
        setFlag(.quickstartDailiesHidden)
    }

    /// A suggestion's tap. A locking one over the free limit opens the paywall, or the inline note when it is held back.
    public func addTemplate(_ template: DailyTemplate) {
        if template.isLocking && !ItemsFormat.canAddLockingDaily(dailies, isPremium: isPremium()) {
            if !requestPaywall(trigger: .limit, withoutLocking: .template(template)) {
                quickStartNotice = template
            }
            return
        }
        addTemplate(template, locking: template.isLocking)
    }

    /// The suggestion's way out: added without locking.
    public func addTemplateWithoutLocking(_ template: DailyTemplate) {
        addTemplate(template, locking: false)
    }

    public func templateWithoutLockingText(_ template: DailyTemplate) -> String { templateWithoutLockingLabel(template.title) }

    private func addTemplate(_ template: DailyTemplate, locking: Bool) {
        let fields = ItemRules.DailyFields(title: template.title, emoji: template.emoji, targetDays: template.targetDays, time: template.time, isLocking: locking)
        apply(.add(id: newId(), fields: fields, source: "chip", userSet: true))
        quickStartNotice = nil
    }

    // MARK: The notification prompt

    public func enableReminders() {
        notificationPrompt = nil
        notifications?.enableReminders()
    }

    public func dismissNotificationPrompt() {
        notificationPrompt = nil
    }

    // MARK: The paywall

    private enum WithoutLocking {
        case editor
        case template(DailyTemplate)
    }

    @discardableResult
    private func requestPaywall(trigger: TasksPaywallThrottle.Trigger, withoutLocking: WithoutLocking) -> Bool {
        guard !paywallOpen, let paywall else { return false }
        guard case let .open(throttled, sessionViews) = throttle.request(.daily, trigger: trigger, now: now().timeIntervalSince1970 * 1000) else { return false }
        paywallOpen = true
        let label: String
        switch withoutLocking {
        case .editor: label = withoutLockingLabel(editor?.isEditing ?? false)
        case .template(let template): label = templateWithoutLockingLabel(template.title)
        }
        paywall.presentLimitPaywall(source: .daily, trigger: trigger, throttled: throttled, sessionViews: sessionViews, withoutLockingLabel: label) { [weak self] outcome in
            guard let self else { return }
            self.paywallOpen = false
            guard case let .dismissed(via)? = outcome else { return }
            self.throttle.dismissed(.daily, now: self.now().timeIntervalSince1970 * 1000)
            guard via == .withoutLocking else { return }
            switch withoutLocking {
            case .editor: self.saveWithoutLocking()
            case .template(let template): self.addTemplateWithoutLocking(template)
            }
        }
        return true
    }

    // MARK: Alerts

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

    // MARK: Writing

    /// A flag of this screen's own (`tl_notif_prompted`, `tl_quickstart_dailies_hidden`): set to true.
    private func setFlag(_ key: StoredKey) {
        do {
            try store.write(true, for: key)
        } catch {
            refused(error)
        }
    }

    /// Carries one action out through the one writer of `tl_dailies` and sends what it caused, once. Nil when the store refused the write.
    @discardableResult
    private func apply(_ action: ItemRules.DailyAction) -> ItemRules.Result<Daily>? {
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
