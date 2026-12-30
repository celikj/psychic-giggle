import Foundation
import Observation

@Observable
@MainActor
public final class DailiesModel {
    public struct Editor: Equatable {
        public enum Mode: Equatable {
            case add
            case edit(id: String)
        }

        public var mode: Mode
        public var title: String
        public var emoji: String
        public var targetDays: [Int]
        public var useTime: Bool
        public var time: String
        public var isLocking: Bool
        public var barcode: String?
        public var limitNotice: Bool

        public var isEditing: Bool { editingId != nil }

        public var editingId: String? {
            if case let .edit(id) = mode { return id }
            return nil
        }

        public static let blank = Editor(mode: .add, title: "", emoji: "🎯", targetDays: [0, 1, 2, 3, 4, 5, 6], useTime: false, time: "21:00", isLocking: false, barcode: nil, limitNotice: false)
    }

    public enum Alert: Equatable {
        case strictBlocksDelete
        case strictBlocksRemovingLocking
        case strictBlocksPuttingOff
        case couldNotSave
        case listNotReadable
    }

    public struct NotificationPrompt: Equatable {
        public let title: String
        public let time: String

        public init(title: String, time: String) {
            self.title = title
            self.time = time
        }
    }

    public private(set) var dailies: [Daily] = []
    public private(set) var tasks: [ToDo] = []
    public private(set) var strictEnabled = false
    public private(set) var emergencyPass: EmergencyPass?
    public private(set) var quickStartHidden = false
    public private(set) var notifPrompted = false

    public private(set) var today: String
    public private(set) var weekday: Int
    public private(set) var nowMinutes: Int
    public private(set) var editor: Editor?
    public private(set) var alert: Alert?
    public private(set) var deleteConfirmation: Daily?
    public private(set) var pendingUndo: Daily?
    public private(set) var quickStartNotice: DailyTemplate?
    public private(set) var notificationPrompt: NotificationPrompt?
    public private(set) var stats: ItemStatsModel?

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
    public let templates: [DailyTemplate]
    private let withoutLockingLabel: @MainActor (_ isEditing: Bool) -> String
    private let templateWithoutLockingLabel: @MainActor (_ title: String) -> String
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

    public func checkTheTime() {
        let date = now()
        today = TasksFormat.localDay(date)
        weekday = TasksFormat.weekday(date)
        nowMinutes = TasksFormat.minutesOfDay(date)
        if stats?.today != today { stats?.today = today }
    }

    public func startClock() {
        guard clockJob == nil else { return }
        clockJob = ItemsJob(every: TasksModel.clockTickSeconds) { [weak self] in self?.checkTheTime() }
    }

    public func stopClock() {
        clockJob = nil
    }

    public func isDue(_ daily: Daily) -> Bool { daily.targetDays.contains(weekday) }
    public func isDone(_ daily: Daily) -> Bool { (daily.completedDates ?? []).contains(today) }

    public var dueToday: [Daily] { ItemsFormat.orderDailiesForList(dailies.filter(isDue)) }
    public var otherDays: [Daily] { dailies.filter { !isDue($0) } }
    public var doneCount: Int { dailies.filter { isDue($0) && isDone($0) }.count }
    public var percentDone: Int { ItemsFormat.percent(doneCount, of: dueToday.count) }
    public var showsEmptyState: Bool { dailies.isEmpty && editor == nil }
    public var last7Days: [String] { ItemsFormat.last7Days(today: today) }

    public func streak(_ daily: Daily) -> Int { ItemRules.dailyStreak(daily, today: today) }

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

    public var strict: TaskRules.StrictState {
        let lock = TaskRules.lockState(tasks: tasks, dailies: dailies, today: today, weekday: weekday, nowMinutes: nowMinutes)
        return TaskRules.strictState(strictEnabled: strictEnabled, lock: lock, emergencyUsedToday: emergencyPass?.date == today)
    }

    public func deleteWarns(_ daily: Daily) -> Bool { isDue(daily) && daily.isLocking && !isDone(daily) }

    public func deleteIsStrictBlocked(_ daily: Daily) -> Bool { deleteWarns(daily) && strict.isActive }

    public func check(_ daily: Daily) {
        guard isDue(daily) else { return }
        if !isDone(daily), let barcode = daily.barcode, !barcode.isEmpty {
            verify(daily)
            return
        }
        haptics?.tick()
        apply(.toggle(id: daily.id, today: today))
    }

    public func openScanner(forDailyId id: String) {
        guard let daily = dailies.first(where: { $0.id == id }), let barcode = daily.barcode, !barcode.isEmpty, !isDone(daily) else { return }
        verify(daily)
    }

    private func verify(_ daily: Daily) {
        guard let scanner, let expected = daily.barcode else { return }
        scanner.scan(.verify(title: daily.title, expected: expected)) { [weak self] code in
            guard let self, let code, BarcodeRules.matches(code, expected) else { return }
            self.haptics?.tick()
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

    public func openStats(_ daily: Daily) {
        stats = ItemStatsModel(daily: daily, today: today, isPremium: isPremium(), paywall: paywall, throttle: throttle, premiumNow: isPremium, now: now)
    }

    public func closeStats() {
        stats = nil
    }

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

    public func registerBarcode() {
        guard let scanner, editor != nil else { return }
        scanner.scan(.register) { [weak self] code in
            guard let code else { return }
            let stored = BarcodeRules.normalize(code)
            guard !stored.isEmpty else { return }
            self?.editor?.barcode = stored
        }
    }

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

    private func putsOffToday(_ editor: Editor) -> Bool {
        guard strict.isActive, let id = editor.editingId, let stored = dailies.first(where: { $0.id == id }),
              stored.isLocking, isDue(stored), !isDone(stored) else { return false }
        guard editor.targetDays.contains(weekday) else { return true }
        guard editor.useTime, let wanted = TaskRules.minutes(editor.time) else { return false }
        return wanted > max(stored.time.flatMap(TaskRules.minutes) ?? 0, Double(nowMinutes))
    }

    public func submitEditor() {
        guard canSubmit, var editor else { return }
        checkTheTime()
        if putsOffToday(editor) {
            alert = .strictBlocksPuttingOff
            return
        }
        if atLockingLimit {
            if !requestPaywall(trigger: .limit, withoutLocking: .editor) {
                editor.limitNotice = true
                self.editor = editor
            }
            return
        }
        commit(locking: editor.isLocking)
    }

    public func saveWithoutLocking() {
        guard canSubmit else { return }
        commit(locking: false)
    }

    public var withoutLockingText: String { withoutLockingLabel(editor?.isEditing ?? false) }

    public func seePremium() {
        if let template = quickStartNotice {
            requestPaywall(trigger: .user, withoutLocking: .template(template))
        } else {
            requestPaywall(trigger: .user, withoutLocking: .editor)
        }
    }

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
            if fields.isLocking, let time = fields.time, !notifPrompted, notifications?.canAskForReminders == true {
                notificationPrompt = NotificationPrompt(title: fields.title, time: time)
                setFlag(.notifPrompted)
            }
        }
        self.editor = nil
        quickStartNotice = nil
    }

    public var remainingTemplates: [DailyTemplate] {
        notYetAdded(templates, title: \.title, existing: dailies.map(\.title))
    }

    public var showsQuickStart: Bool { editor == nil && !quickStartHidden && !remainingTemplates.isEmpty }

    public func hideQuickStart() {
        setFlag(.quickstartDailiesHidden)
    }

    public func addTemplate(_ template: DailyTemplate) {
        if template.isLocking && !ItemsFormat.canAddLockingDaily(dailies, isPremium: isPremium()) {
            if !requestPaywall(trigger: .limit, withoutLocking: .template(template)) {
                quickStartNotice = template
            }
            return
        }
        addTemplate(template, locking: template.isLocking)
    }

    public func addTemplateWithoutLocking(_ template: DailyTemplate) {
        addTemplate(template, locking: false)
    }

    public func templateWithoutLockingText(_ template: DailyTemplate) -> String { templateWithoutLockingLabel(template.title) }

    private func addTemplate(_ template: DailyTemplate, locking: Bool) {
        let fields = ItemRules.DailyFields(title: template.title, emoji: template.emoji, targetDays: template.targetDays, time: template.time, isLocking: locking)
        apply(.add(id: newId(), fields: fields, source: "chip", userSet: true))
        quickStartNotice = nil
    }

    public func enableReminders() {
        notificationPrompt = nil
        notifications?.enableReminders()
    }

    public func dismissNotificationPrompt() {
        notificationPrompt = nil
    }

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

    public func dismissAlert() {
        alert = nil
    }

    public func openSettings() {
        showSettings()
    }

    private func refused(_ error: Error) {
        switch SaveRefusal.message(for: error) {
        case .listNotReadable: alert = .listNotReadable
        case .couldNotSave: alert = .couldNotSave
        }
        SaveRefusal.report(error, to: telemetry)
    }

    private func setFlag(_ key: StoredKey) {
        do {
            try store.write(true, for: key)
        } catch {
            refused(error)
        }
    }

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
