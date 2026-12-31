import SwiftUI
import UIKit
import UniformTypeIdentifiers

public enum TasksText {
    static let locale: Locale = TasksFormat.appLocale

    static let unlocked = String(localized: "tasks.header.unlocked", defaultValue: "Apps Unlocked")
    static let today = String(localized: "tasks.today", defaultValue: "Today")
    static func count(_ done: Int, _ total: Int) -> String {
        String(localized: "tasks.header.count", defaultValue: "\(done) / \(total) tasks complete")
    }

    static let nudgeTitle = String(localized: "tasks.nudge.title", defaultValue: "Finish setup to start blocking")
    static let nudgeAllow = String(localized: "tasks.nudge.allow", defaultValue: "Allow Screen Time access on the Blocks tab")
    static let nudgeChoose = String(localized: "tasks.nudge.choose", defaultValue: "Choose which apps lock on the Blocks tab")
    static let nudgeOpen = String(localized: "tasks.nudge.open", defaultValue: "Open Blocks tab")
    static let reminderOfferTitle = String(localized: "tasks.reminder_offer.title", defaultValue: "Want a reminder?")
    static let reminderOfferBody = String(localized: "tasks.reminder_offer.body", defaultValue: "One in the evening if a locking item is still open, and one shortly before a timed routine locks your apps.")
    static let dismiss = String(localized: "tasks.dismiss", defaultValue: "Dismiss")

    static func overdue(_ length: Int) -> String {
        String(localized: "tasks.overdue.title", defaultValue: "Overdue · \(length)")
    }
    static let moveAllToToday = String(localized: "tasks.overdue.move_all", defaultValue: "Move all to today")
    static func moveToToday(_ title: String) -> String {
        String(localized: "tasks.overdue.move", defaultValue: "Move \"\(title)\" to today")
    }
    static func deleteOverdue(_ title: String) -> String {
        String(localized: "tasks.overdue.delete", defaultValue: "Delete overdue task \"\(title)\"")
    }

    static let emptyTitle = String(localized: "tasks.empty.title", defaultValue: "No tasks yet")
    static let emptyBody = String(localized: "tasks.empty.body", defaultValue: "Tap + to add your first task")

    static func markAsDone(_ title: String) -> String {
        String(localized: "tasks.row.mark_done", defaultValue: "Mark \"\(title)\" as done")
    }
    static func markAsNotDone(_ title: String) -> String {
        String(localized: "tasks.row.mark_not_done", defaultValue: "Mark \"\(title)\" as not done")
    }
    static func edit(_ title: String) -> String {
        String(localized: "tasks.row.edit", defaultValue: "Edit \"\(title)\"")
    }
    static let locking = String(localized: "tasks.row.locking", defaultValue: "Locking")
    static func editTask(_ title: String) -> String {
        String(localized: "tasks.row.edit_button", defaultValue: "Edit task \"\(title)\"")
    }
    static func delete(_ title: String) -> String {
        String(localized: "tasks.row.delete", defaultValue: "Delete \"\(title)\"")
    }
    static let moveUp = String(localized: "tasks.row.move_up", defaultValue: "Move up")
    static let moveDown = String(localized: "tasks.row.move_down", defaultValue: "Move down")

    static let editTitle = String(localized: "tasks.editor.edit_title", defaultValue: "Edit Task")
    static let newTitle = String(localized: "tasks.editor.new_title", defaultValue: "New Task")
    static let placeholder = String(localized: "tasks.editor.placeholder", defaultValue: "What needs to be done?")
    static let lockingOn = String(localized: "tasks.editor.locking_on", defaultValue: "Locking task: blocks apps until done")
    static let lockingOff = String(localized: "tasks.editor.locking_off", defaultValue: "Make this a locking task")
    static func limit(_ FREE_LOCKING_TASKS_PER_DAY: Int) -> String {
        String(localized: "tasks.editor.limit", defaultValue: "The free plan has \(FREE_LOCKING_TASKS_PER_DAY) open locking to-do per day. Finish it to add another, or keep this one without locking.")
    }
    static let cancel = String(localized: "tasks.editor.cancel", defaultValue: "Cancel")
    static let save = String(localized: "tasks.editor.save", defaultValue: "Save Changes")
    static let add = String(localized: "tasks.editor.add", defaultValue: "Add Task")
    static let saveWithoutLocking = String(localized: "tasks.editor.save_without_locking", defaultValue: "Save without locking")
    static let addWithoutLocking = String(localized: "tasks.editor.add_without_locking", defaultValue: "Add without locking")
    static let seePremium = String(localized: "tasks.editor.see_premium", defaultValue: "See Premium")

    public static func withoutLockingLabel(editing: Bool) -> String {
        editing ? saveWithoutLocking : addWithoutLocking
    }

    static let strictTitle = String(localized: "tasks.alert.strict_title", defaultValue: "Strict Mode")
    static let errorTitle = String(localized: "tasks.alert.error_title", defaultValue: "Something went wrong")
    static let strictDelete = String(localized: "tasks.alert.strict_delete", defaultValue: "Strict Mode is active. You can't delete a locking item until your tasks are done or until midnight.")
    static let strictRemoveLocking = String(localized: "tasks.alert.strict_remove_locking", defaultValue: "Strict Mode is active. You can't remove the locking flag until your tasks are done.")
    static let couldNotSave = String(localized: "onboarding.first_item.failed", defaultValue: "That couldn't be saved. Please try again.")
    static let listNotReadable = String(localized: "save.list_unreadable.message", defaultValue: "One item in this list is in a format this version can't read, so the list can't be changed. Import a backup, or reset the app data in Profile.")
    static let openSettings = String(localized: "save.list_unreadable.open_settings", defaultValue: "Open Profile")
    static let deleteWarning = String(localized: "tasks.delete.confirm_message", defaultValue: "This is locking your apps right now. Deleting it unlocks them without finishing it. Delete anyway?")
    static let deleteConfirm = String(localized: "tasks.delete.confirm_button", defaultValue: "Delete")

    static func deleted(_ value: String) -> String {
        String(localized: "tasks.undo.message", defaultValue: "Deleted \(value)")
    }
    static let untitled = String(localized: "tasks.undo.untitled", defaultValue: "item")
    static let undo = String(localized: "tasks.undo.button", defaultValue: "UNDO")
    static func undoLabel(_ message: String) -> String {
        String(localized: "tasks.undo.label", defaultValue: "Undo: \(message)")
    }

    static func dayCount(_ done: Int, _ total: Int) -> String {
        String(localized: "today.count", defaultValue: "\(done) of \(total) done today")
    }
    static func left(_ lockingLeft: Int) -> String {
        String(localized: "today.hero.left", defaultValue: "\(lockingLeft) left")
    }
    static let oneLeft = String(localized: "today.hero.left_one", defaultValue: "1 left")
    static let thenAppsOpen = String(localized: "today.hero.then", defaultValue: "Then your apps open")
    static let unlocksYourApps = String(localized: "today.section.unlocks", defaultValue: "Unlocks your apps")
    static let swipeWhenDone = String(localized: "today.first_check.tip", defaultValue: "Swipe right when it's done.")
    static let alsoToday = String(localized: "today.section.others", defaultValue: "Also today")
    static let doneSection = String(localized: "today.section.done", defaultValue: "Done")
    static let addItem = String(localized: "today.add", defaultValue: "Add a to-do or a daily")
    static let otherDays = String(localized: "today.other_days", defaultValue: "Other days")
    static let tomorrowTitle = String(localized: "today.tomorrow.title", defaultValue: "What unlocks your apps tomorrow?")
    static let tomorrowBody = String(localized: "today.tomorrow.body", defaultValue: "Your apps lock again tomorrow, until it's done.")
    static let tomorrowPlaceholder = String(localized: "today.tomorrow.placeholder", defaultValue: "One thing for tomorrow")
    static let tomorrowAdd = String(localized: "today.tomorrow.add", defaultValue: "Set for tomorrow")
    static func tomorrowAgain(_ title: String) -> String {
        String(localized: "today.tomorrow.again", defaultValue: "Same again: \(title)")
    }
    static func tomorrowPlanned(_ title: String) -> String {
        String(localized: "today.tomorrow.planned", defaultValue: "Tomorrow, \"\(title)\" unlocks your apps.")
    }
}

private enum TasksTheme {
    static let accent = Palette.accent
    static let done = Palette.done
    static let warning = Palette.warning
    static let danger = Palette.danger

    static func priority(_ priority: Priority) -> Color {
        switch priority {
        case .low: return Palette.muted
        case .medium: return warning
        case .high: return danger
        case .other: return .secondary
        }
    }
}

public struct TodayScreen: View {
    let tasks: TasksModel
    let dailies: DailiesModel
    let appName: String
    let reminderOffer: ReminderOffer?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var toggles = 0
    @State private var moves = 0
    @State private var lifted: String?
    @State private var wasAdding = false
    @State private var showsDays = false
    @State private var collapsed = false
    @State private var showsPadTip = DeviceKind.isPad && !IPadTip.isDismissed(in: .shared)

    public init(tasks: TasksModel, dailies: DailiesModel, appName: String, reminderOffer: ReminderOffer? = nil) {
        self.tasks = tasks
        self.dailies = dailies
        self.appName = appName
        self.reminderOffer = reminderOffer
    }

    private var offersReminders: Bool {
        guard let reminderOffer, tasks.isTodaySelected else { return false }
        let lock = tasks.lock
        return reminderOffer.isShown(setupComplete: !tasks.setupIncomplete, lockingItemOpen: !lock.allLockingDone || lock.nextGateId != nil)
    }

    private var list: TodayList {
        TodayList.make(
            tasks: tasks.tasks, dailies: dailies.dailies, day: tasks.selectedDate,
            today: tasks.today, weekday: tasks.weekday, lock: tasks.lock
        )
    }

    private func tip(_ list: TodayList) -> String? {
        guard tasks.isTodaySelected, tasks.editor == nil, dailies.editor == nil else { return nil }
        return FirstCheckTip.itemId(list, tasks: tasks.tasks, dailies: dailies.dailies)
    }

    private var spokenLock: LockSpoken.State {
        guard tasks.lock.hasLockingToday else { return .none }
        return tasks.allLockingDone ? .open : .locked
    }

    private var isAdding: Bool {
        tasks.editor.map { !$0.isEditing } ?? false || dailies.editor.map { !$0.isEditing } ?? false
    }

    private var editing: Set<String> {
        Set([tasks.editor?.editingId.map { "task-\($0)" }, dailies.editor?.editingId.map { "daily-\($0)" }].compactMap { $0 })
    }

    public var body: some View {
        let list = list
        ScrollViewReader { scroller in
            page(list)
                .onChange(of: isAdding) { _, adding in
                    guard adding else { return }
                    withAnimation(Motion.adjusted(Motion.scroll, reduceMotion: reduceMotion)) { scroller.scrollTo(Self.top, anchor: .top) }
                }
        }
        .background(Palette.page)
        .compactBar(TodayTitle.title(tasks), fraction: list.unlockFraction, shown: collapsed)
        .tint(Palette.accent)
        .bottomToast { undoToast }
        .onChange(of: spokenLock) { old, now in
            if let words = LockSpoken.words(from: old, to: now, left: tasks.lockingLeft) { Spoken.say(words, queued: true) }
        }
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: tasks.pendingUndo)
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: dailies.pendingUndo)
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: tasks.editor)
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: dailies.editor)
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: tasks.showSetupNudge)
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: tasks.asksForTomorrow)
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: tasks.plannedTomorrow)
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: showsPadTip)
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: offersReminders)
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: showsDays)
        .modifier(TaskAlerts(model: tasks))
        .modifier(DailyAlerts(model: dailies, appName: appName))
        .onChange(of: tasks.editor) { _, editor in
            if let editor { wasAdding = !editor.isEditing }
        }
        .onChange(of: dailies.editor) { _, editor in
            if let editor { wasAdding = !editor.isEditing }
        }
        .onAppear {
            tasks.visitBegan()
            dailies.checkTheTime()
            dailies.startClock()
        }
        .onDisappear { dailies.stopClock() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            tasks.checkTheTime()
            tasks.refreshSetupStatus()
            dailies.checkTheTime()
        }
    }

    private static let top = "today.top"

    private func page(_ list: TodayList) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                TodayHeader(tasks: tasks, dailies: dailies, list: list, showsDays: $showsDays, collapsed: $collapsed)
                    .id(Self.top)
                if showsDays || !tasks.isTodaySelected {
                    dayStrip
                        .transition(.opacity.combined(with: .move(edge: .top)).orFadeIn(reduceMotion))
                }
                notices
                addForms
                if tasks.asksForTomorrow && dailies.editor == nil {
                    TomorrowCard(model: tasks)
                        .transition(.opacity.combined(with: .move(edge: .top)).orFadeIn(reduceMotion))
                } else if tasks.isTodaySelected, tasks.allLockingDone, let planned = tasks.plannedTomorrow {
                    TomorrowPlanned(title: planned)
                        .transition(.opacity)
                }
                if tasks.showsOverdue {
                    OverdueSection(model: tasks)
                }
                if list.isEmpty && !isAdding && !tasks.showsOverdue {
                    ItemsEmptyState(symbol: "clipboard", title: TasksText.emptyTitle, body: TasksText.emptyBody)
                }
                rows(TodayLine.lines(list, editing: editing), tip: tip(list))
                if tasks.isTodaySelected && dailies.showsQuickStart && !isAdding {
                    DailiesQuickStart(model: dailies)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
            .readableWidth(600)
        }
    }

    private var dayStrip: some View {
        StatsCalendarStrip(
            today: tasks.today,
            selected: tasks.selectedDate,
            completed: tasks.completedOn,
            withTasks: tasks.datesWithTasks,
            summary: { day in
                let dayTasks = tasks.tasks.filter { $0.date == day }
                return dayTasks.isEmpty ? nil : (done: dayTasks.filter(\.completed).count, total: dayTasks.count)
            },
            onSelect: { tasks.selectDate($0) }
        )
    }

    @ViewBuilder private var notices: some View {
        if showsPadTip {
            IPadTipCard {
                showsPadTip = false
                IPadTip.dismiss(in: .shared, telemetry: .shared)
            }
            .transition(.opacity.combined(with: .move(edge: .top)).orFadeIn(reduceMotion))
        }
        if tasks.showSetupNudge && !DeviceKind.isMac {
            SetupNudge(model: tasks)
                .transition(.opacity.combined(with: .move(edge: .top)).orFadeIn(reduceMotion))
        }
        if let reminderOffer, offersReminders {
            ReminderOfferCard(offer: reminderOffer)
                .transition(.opacity.combined(with: .move(edge: .top)).orFadeIn(reduceMotion))
        }
    }

    @ViewBuilder private var addForms: some View {
        if let editor = tasks.editor, !editor.isEditing {
            TaskEditor(model: tasks)
                .transition(.itemsForm.orFadeIn(reduceMotion))
        }
        if let editor = dailies.editor, !editor.isEditing {
            DailyEditorView(model: dailies)
                .transition(.itemsForm.orFadeIn(reduceMotion))
        }
    }

    private func rows(_ lines: [TodayLine], tip: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(lines) { line in
                switch line.content {
                case .header(let kind):
                    ItemsSectionLabel(text: title(kind))
                        .padding(.leading, 4)
                        .padding(.top, line.id == lines.first?.id ? 0 : 10)
                        .padding(.bottom, 8)
                        .transition(.opacity.orFadeIn(reduceMotion))
                case .editor(let item):
                    editor(item)
                        .padding(.vertical, 8)
                case .row(let item, let scheduled, let first, let last):
                    row(item, scheduled: scheduled, first: first, last: last, tip: item.id == tip ? TasksText.swipeWhenDone : nil)
                        .transition(.itemsRow(added: wasAdding).orFadeIn(reduceMotion))
                }
            }
        }
        .animation(Motion.adjusted(Motion.complete, reduceMotion: reduceMotion), value: toggles)
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: moves)
    }

    private func title(_ kind: TodaySectionKind) -> String {
        switch kind {
        case .unlocks: return TasksText.unlocksYourApps
        case .others: return TasksText.alsoToday
        case .done: return TasksText.doneSection
        case .notScheduled: return DailiesText.notScheduled
        }
    }

    @ViewBuilder private func editor(_ item: TodayItem) -> some View {
        switch item {
        case .task(let task):
            TaskEditor(model: tasks) {
                tasks.cancelEditing()
                DispatchQueue.main.async { tasks.requestDelete(task) }
            }
        case .daily(let daily):
            DailyEditorView(model: dailies, onStats: { dailies.openStats(daily) }) {
                dailies.cancelEditing()
                DispatchQueue.main.async { dailies.requestDelete(daily) }
            }
        }
    }

    @ViewBuilder private func row(_ item: TodayItem, scheduled: Bool, first: Bool, last: Bool, tip: String?) -> some View {
        switch item {
        case .task(let task):
            TodayRow(
                title: task.title,
                tip: tip,
                done: task.completed,
                first: first,
                last: last,
                checkLabel: task.completed ? TasksText.markAsNotDone(task.title) : TasksText.markAsDone(task.title),
                editLabel: TasksText.edit(task.title),
                spoken: RowSpoken.task(task),
                actions: actions(task),
                onToggle: {
                    toggles += 1
                    tasks.toggle(task)
                },
                onEdit: { tasks.startEditing(task) },
                onDelete: { tasks.requestDelete(task) }
            ) { EmptyView() }
            .reorders(tasks.canPlace(task), id: task.id, lifted: $lifted) { id in
                if tasks.place(id, onto: task.id) { moves += 1 }
            }
            .deleteWarning(
                TasksText.deleteWarning, confirm: TasksText.deleteConfirm, cancel: TasksText.cancel,
                shown: tasks.deleteConfirmation?.id == task.id,
                onConfirm: { tasks.confirmDelete() }, onCancel: { tasks.cancelDelete() }
            )
        case .daily(let daily):
            let done = dailies.isDone(daily)
            TodayRow(
                title: daily.title,
                emoji: daily.emoji,
                tip: tip,
                done: done,
                scheduled: scheduled,
                checkSymbol: daily.barcode?.isEmpty == false ? "barcode.viewfinder" : nil,
                first: first,
                last: last,
                checkLabel: checkLabel(daily, scheduled: scheduled, done: done),
                editLabel: DailiesText.edit(daily.title),
                spoken: RowSpoken.daily(daily, done: done, scheduled: scheduled, streak: dailies.streak(daily)),
                actions: actions(daily),
                onToggle: {
                    toggles += 1
                    dailies.check(daily)
                },
                onEdit: { dailies.startEditing(daily) },
                onDelete: { dailies.requestDelete(daily) }
            ) { DailyDetail(daily: daily, streak: dailies.streak(daily)) }
            .deleteWarning(
                DailiesText.deleteWarning, confirm: DailiesText.deleteConfirm, cancel: DailiesText.cancel,
                shown: dailies.deleteConfirmation?.id == daily.id,
                onConfirm: { dailies.confirmDelete() }, onCancel: { dailies.cancelDelete() }
            )
        }
    }

    private func actions(_ task: ToDo) -> [ItemsRowAction] {
        let blocked = tasks.deleteIsStrictBlocked(task)
        let group = task.completed ? [] : tasks.tasks(in: task.isLocking ? .openLocking : .openOther).map(\.id)
        var actions = [ItemsRowAction(id: "edit", title: ItemsMenuText.edit, systemImage: "pencil", accessibilityLabel: TasksText.editTask(task.title)) { tasks.startEditing(task) }]
        if let index = group.firstIndex(of: task.id) {
            if index > 0 { actions.append(move(task, up: true)) }
            if index < group.count - 1 { actions.append(move(task, up: false)) }
        }
        actions.append(ItemsRowAction(id: "delete", title: ItemsMenuText.delete, systemImage: "trash", accessibilityLabel: TasksText.delete(task.title), destructive: !blocked, accessibilityHint: blocked ? TasksText.strictDelete : nil) { tasks.requestDelete(task) })
        return actions
    }

    private func move(_ task: ToDo, up: Bool) -> ItemsRowAction {
        let title = up ? TasksText.moveUp : TasksText.moveDown
        return ItemsRowAction(id: up ? "up" : "down", title: title, systemImage: up ? "arrow.up" : "arrow.down", accessibilityLabel: title) {
            moves += 1
            tasks.move(task, up: up)
        }
    }

    private func actions(_ daily: Daily) -> [ItemsRowAction] {
        let blocked = dailies.deleteIsStrictBlocked(daily)
        return [
            ItemsRowAction(id: "stats", title: ItemsMenuText.stats, systemImage: "chart.bar", accessibilityLabel: DailiesText.stats(daily.title)) { dailies.openStats(daily) },
            ItemsRowAction(id: "edit", title: ItemsMenuText.edit, systemImage: "pencil", accessibilityLabel: DailiesText.edit(daily.title)) { dailies.startEditing(daily) },
            ItemsRowAction(id: "delete", title: ItemsMenuText.delete, systemImage: "trash", accessibilityLabel: DailiesText.delete(daily.title), destructive: !blocked, accessibilityHint: blocked ? DailiesText.strictDelete : nil) { dailies.requestDelete(daily) },
        ]
    }

    private func checkLabel(_ daily: Daily, scheduled: Bool, done: Bool) -> String {
        if !scheduled { return DailiesText.notDue(daily.title) }
        if done { return DailiesText.uncheck(daily.title) }
        if daily.barcode?.isEmpty == false { return DailiesText.scanToCheckOff(daily.title) }
        return DailiesText.checkOff(daily.title)
    }

    private var undoToast: some View {
        VStack(spacing: 0) {
            if let task = tasks.pendingUndo {
                ItemsUndoToast(
                    message: TasksText.deleted(task.title.isEmpty ? TasksText.untitled : task.title),
                    undo: TasksText.undo, label: TasksText.undoLabel,
                    onUndo: { tasks.undoDelete() }, onDismiss: { tasks.dismissUndo() }
                )
            }
            if let daily = dailies.pendingUndo {
                ItemsUndoToast(
                    message: DailiesText.deleted(daily.title.isEmpty ? DailiesText.untitled : daily.title),
                    undo: DailiesText.undo, label: DailiesText.undoLabel,
                    onUndo: { dailies.undoDelete() }, onDismiss: { dailies.dismissUndo() }
                )
            }
        }
    }
}

private struct TodayHeader: View {
    let tasks: TasksModel
    let dailies: DailiesModel
    let list: TodayList
    @Binding var showsDays: Bool
    @Binding var collapsed: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.wideLayout) private var wide
    @Environment(\.shellChrome) private var chrome
    @ScaledMetric(relativeTo: .largeTitle) private var figure: CGFloat = 44

    private var wear: LockWear {
        chrome?.wear ?? .of(streak: StreakForecast.current(dailies: dailies.dailies, habits: [], today: tasks.today).streak)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            topRow
            hero
                .shrinksOnScroll(reduceMotion: reduceMotion)
            progressLine
                .collapses($collapsed)
        }
    }

    private var topRow: some View {
        HStack(spacing: 8) {
            Button {
                Haptic.selection()
                if tasks.isTodaySelected {
                    showsDays.toggle()
                } else {
                    tasks.selectDate(tasks.today)
                    showsDays = false
                }
            } label: {
                HStack(spacing: 6) {
                    Text(TasksFormat.overdueDate(tasks.selectedDate, locale: TasksText.locale))
                        .font(.headline)
                        .foregroundStyle(Palette.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    AppIcon.image("chevron.down")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Palette.textSecondary)
                        .rotationEffect(.degrees(showsDays || !tasks.isTodaySelected ? 180 : 0))
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(TasksText.otherDays)
            if wide {
                AddItemMenu(tasks: tasks, dailies: dailies, label: {
                    AppIcon.image("plus")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.primary)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Palette.card))
                        .contentShape(Circle())
                })
            }
            ChromeButtons()
        }
    }

    private var hero: some View {
        HStack(spacing: 18) {
            HouseLock(size: 104, lit: tasks.allLockingDone ? 1 : list.unlockFraction, open: tasks.allLockingDone, wear: wear, playful: true)
                .unlocksFromHere()
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(TodayTitle.title(tasks))
                        .font(.system(size: figure, weight: .bold))
                        .tracking(-0.8)
                        .lineLimit(2)
                        .minimumScaleFactor(0.5)
                    Text(TodayTitle.detail(tasks, list: list))
                        .font(.subheadline)
                        .foregroundStyle(Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                LockedAppsStrip(size: 28, room: 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 4)
    }

    private var progressLine: some View {
        UnlockLine(fraction: list.unlockFraction)
            .accessibilityElement()
            .accessibilityLabel(BlockerText.progressTowardUnlock)
            .accessibilityValue(BlockerText.percent(Int((list.unlockFraction * 100).rounded())))
    }
}

@MainActor
private enum TodayTitle {
    private static func locked(_ tasks: TasksModel) -> Bool {
        tasks.isTodaySelected && tasks.lock.hasLockingToday && !tasks.allLockingDone
    }

    static func title(_ tasks: TasksModel) -> String {
        if !tasks.isTodaySelected { return TasksFormat.headerDate(tasks.selectedDate, locale: TasksText.locale) }
        if !tasks.lock.hasLockingToday { return TasksText.today }
        if tasks.allLockingDone { return TasksText.unlocked }
        return tasks.lockingLeft == 1 ? TasksText.oneLeft : TasksText.left(tasks.lockingLeft)
    }

    static func detail(_ tasks: TasksModel, list: TodayList) -> String {
        if locked(tasks) { return TasksText.thenAppsOpen }
        return tasks.isTodaySelected ? TasksText.dayCount(list.done, list.total) : TasksText.count(list.done, list.total)
    }
}

public struct AddItemMenu<Label: View>: View {
    let tasks: TasksModel
    let dailies: DailiesModel
    let willAdd: @MainActor () -> Void
    let label: () -> Label

    public init(tasks: TasksModel, dailies: DailiesModel, willAdd: @escaping @MainActor () -> Void = {}, @ViewBuilder label: @escaping () -> Label) {
        self.tasks = tasks
        self.dailies = dailies
        self.willAdd = willAdd
        self.label = label
    }

    public var body: some View {
        Menu {
            Button {
                willAdd()
                tasks.startAdding()
            } label: { SwiftUI.Label(TasksText.add, icon: "checklist") }
            if tasks.isTodaySelected {
                Button {
                    willAdd()
                    dailies.startAdding()
                } label: { SwiftUI.Label(DailiesText.add, icon: "repeat") }
            }
        } label: {
            label()
        }
        .disabled(tasks.editor != nil || dailies.editor != nil)
        .accessibilityLabel(TasksText.addItem)
    }
}

public struct AddBarButton: View {
    let tasks: TasksModel
    let dailies: DailiesModel
    let openToday: @MainActor () -> Void

    public init(tasks: TasksModel, dailies: DailiesModel, openToday: @escaping @MainActor () -> Void) {
        self.tasks = tasks
        self.dailies = dailies
        self.openToday = openToday
    }

    private var ready: Bool { tasks.editor == nil && dailies.editor == nil }

    @Environment(\.barIsSmall) private var small

    public var body: some View {
        let side = small ? BarSize.smallButton : BarSize.button
        AddItemMenu(tasks: tasks, dailies: dailies, willAdd: openToday, label: {
            AppIcon.image("plus")
                .font(.system(size: small ? 20 : 24, weight: .semibold))
                .foregroundStyle(Palette.houseScreen)
                .opacity(ready ? 1 : 0.5)
                .frame(width: side, height: side)
                .barGlass(in: Circle(), tint: Palette.lock)
                .contentShape(Circle())
        })
    }
}

struct UnlockLine: View {
    let fraction: Double
    var tint: Color = Palette.peek
    var track: Color = Palette.mark
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule()
                    .fill(tint)
                    .frame(width: max(10, proxy.size.width * fraction))
            }
        }
        .frame(height: 6)
        .animation(Motion.adjusted(.easeInOut(duration: Motion.ringSweepSeconds), reduceMotion: reduceMotion), value: fraction)
    }
}

public enum RowSpoken {
    public static func task(_ task: ToDo) -> String {
        task.isLocking && !task.completed ? TasksText.locking : ""
    }

    public static func daily(_ daily: Daily, done: Bool, scheduled: Bool, streak: Int) -> String {
        var parts: [String] = []
        if daily.isLocking, !done, daily.time == nil { parts.append(TasksText.locking) }
        if !scheduled { parts.append(DailiesText.notScheduled) }
        parts.append(when(daily, names: StatsFormat.weekdayNames()))
        if streak > 0 { parts.append(EngagementText.currentStreak(streak)) }
        return parts.joined(separator: ", ")
    }

    static func when(_ daily: Daily, names: [String] = BlockerText.weekdayNames) -> String {
        if let time = daily.time {
            return daily.isLocking ? DailiesText.locksFrom(DailiesText.time(time)) : DailiesText.time(time)
        }
        let days = daily.targetDays.sorted()
        if days.count == 7 { return BlockerText.everyDay }
        return days.compactMap { names.indices.contains($0) ? names[$0] : nil }.joined(separator: ", ")
    }
}

private struct DailyDetail: View {
    let daily: Daily
    let streak: Int

    var body: some View {
        HStack(spacing: 8) {
            ItemsTag(text: RowSpoken.when(daily), systemImage: daily.time == nil ? "repeat" : "clock")
            if streak > 0 { ItemsStreakBadge(streak: streak) }
        }
    }
}

private struct TodayRow<Detail: View>: View {
    let title: String
    var emoji: String?
    var tip: String?
    let done: Bool
    var scheduled = true
    var checkSymbol: String?
    let first: Bool
    let last: Bool
    let checkLabel: String
    let editLabel: String
    let spoken: String
    let actions: [ItemsRowAction]
    let onToggle: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    @ViewBuilder let detail: () -> Detail

    @State private var pull: CGFloat = 0
    @State private var horizontal: Bool?
    @State private var toTheRight = true
    @State private var nudge: CGFloat = 0
    @State private var touched = false
    @GestureState private var touching = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var armed: RowSwipe? { RowSwipe.armed(pull, canCheck: scheduled) }
    private var offset: CGFloat { pull + nudge * FirstCheckTip.travel }
    private var coaches: Bool { tip != nil && !touched && !done && !reduceMotion }

    private var shape: UnevenRoundedRectangle {
        let top: CGFloat = first ? 20 : 0
        let bottom: CGFloat = last ? 20 : 0
        return UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bottom, topTrailingRadius: top, style: .continuous)
    }

    var body: some View {
        ZStack {
            hint
            content.offset(x: offset)
        }
        .clipShape(shape)
        .overlay {
            shape
                .strokeBorder(CardSurface.edge, lineWidth: 1)
                .padding(.top, first ? 0 : -1)
                .padding(.bottom, last ? 0 : -1)
                .clipped()
                .allowsHitTesting(false)
        }
        .geometryGroup()
        .task(id: coaches) { await coach() }
        .onChange(of: armed) { _, now in
            if now != nil { Haptic.selection() }
        }
        .onChange(of: touching) { _, down in
            guard !down else { return }
            Task { @MainActor in
                guard !touching, horizontal != nil else { return }
                horizontal = nil
                settle(velocity: 0)
            }
        }
        .overlay(alignment: .top) {
            if !first {
                Divider().padding(.leading, 56).padding(.trailing, 14)
            }
        }
    }

    private var hint: some View {
        Rectangle()
            .fill(toTheRight ? Palette.done.opacity(0.15) : Palette.danger.opacity(0.15))
            .overlay(alignment: toTheRight ? .leading : .trailing) {
                AppIcon.image(toTheRight ? "checkmark.circle.fill" : "trash.fill")
                    .font(.title3)
                    .foregroundStyle(toTheRight ? Palette.done : Palette.danger)
                    .scaleEffect(armed == nil || reduceMotion ? 1 : 1.2)
                    .animation(Motion.adjusted(Motion.check, reduceMotion: reduceMotion), value: armed)
                    .padding(.horizontal, 20)
            }
            .opacity(toTheRight && !scheduled ? 0 : min(1, abs(offset) / RowSwipe.threshold))
            .accessibilityHidden(true)
    }

    private var content: some View {
        HStack(spacing: 6) {
            Button(action: onToggle) {
                ItemsCheck(done: done, symbol: checkSymbol, progress: scheduled ? RowSwipe.progress(offset) : 0)
            }
            .buttonStyle(.plain)
            .disabled(!scheduled)
            .accessibilityLabel(checkLabel)
            Button(action: onEdit) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        if let emoji { Text(emoji).accessibilityHidden(true) }
                        Text(title)
                            .strikethrough(done, color: .secondary)
                            .foregroundStyle(done ? AnyShapeStyle(Palette.textSecondaryColor) : AnyShapeStyle(Color.primary))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.body)
                    detail()
                    if let tip {
                        Text(tip)
                            .font(.footnote)
                            .foregroundStyle(Palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(editLabel)
            .accessibilityValue(spoken)
            .accessibilityActions { ItemsRowMenuItems(actions: actions) }
        }
        .padding(.leading, 6)
        .padding(.trailing, 14)
        .padding(.vertical, 6)
        .frame(minHeight: 56)
        .opacity(scheduled ? (done ? 0.7 : 1) : 0.5)
        .background(Palette.card)
        .animation(.easeOut(duration: Motion.quickSeconds), value: done)
        .geometryGroup()
        .contentShape(Rectangle())
        .gesture(swipe)
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: RowSwipe.slop, coordinateSpace: .global)
            .updating($touching) { _, down, _ in down = true }
            .onChanged { value in
                if horizontal == nil { horizontal = abs(value.translation.width) > abs(value.translation.height) }
                guard horizontal == true else { return }
                touched = true
                pull = RowSwipe.offset(value.translation.width, canCheck: scheduled)
                if pull != 0 { toTheRight = pull > 0 }
            }
            .onEnded { value in
                let swiped = horizontal == true
                horizontal = nil
                guard swiped else { return }
                let outcome = RowSwipe.outcome(value.translation.width, predicted: value.predictedEndTranslation.width, canCheck: scheduled)
                settle(velocity: value.velocity.width)
                switch outcome {
                case .check: onToggle()
                case .delete: onDelete()
                case nil: break
                }
            }
    }

    private func settle(velocity: CGFloat) {
        withAnimation(Motion.adjusted(ReleaseSpring.home(from: pull, finger: velocity), reduceMotion: reduceMotion)) { pull = 0 }
    }

    private func coach() async {
        guard coaches else {
            guard nudge != 0 else { return }
            withAnimation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion)) { nudge = 0 }
            return
        }
        for _ in 0..<FirstCheckTip.rounds {
            guard await pause(1.6) else { return }
            toTheRight = true
            withAnimation(.easeInOut(duration: Motion.fillSeconds)) { nudge = 1 }
            guard await pause(Motion.fillSeconds + 0.35) else { return }
            withAnimation(Motion.slide) { nudge = 0 }
        }
    }

    private func pause(_ seconds: TimeInterval) async -> Bool {
        try? await Task.sleep(for: .seconds(seconds))
        return !Task.isCancelled
    }
}

private extension UTType {
    static let todayRow = UTType(exportedAs: "com.celikj.tasklock.today-row", conformingTo: .data)
}

private struct RowDrop: DropDelegate {
    let target: String
    @Binding var lifted: String?
    let onEnter: (String) -> Void

    func validateDrop(info: DropInfo) -> Bool { lifted != nil }

    func dropEntered(info: DropInfo) {
        guard let lifted, lifted != target else { return }
        onEnter(lifted)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        lifted = nil
        return true
    }
}

private extension View {
    func reorders(_ enabled: Bool, id: String, lifted: Binding<String?>, onEnter: @escaping (String) -> Void) -> some View {
        contentShape(.dragPreview, RoundedRectangle(cornerRadius: 20, style: .continuous))
            .onDrag {
                lifted.wrappedValue = enabled ? id : nil
                let provider = NSItemProvider()
                guard enabled else { return provider }
                provider.registerDataRepresentation(forTypeIdentifier: UTType.todayRow.identifier, visibility: .ownProcess) { done in
                    done(Data(), nil)
                    return nil
                }
                return provider
            }
            .onDrop(of: [.todayRow], delegate: RowDrop(target: id, lifted: lifted, onEnter: onEnter))
    }

    func deleteWarning(_ message: String, confirm: String, cancel: String, shown: Bool, onConfirm: @escaping () -> Void, onCancel: @escaping () -> Void) -> some View {
        confirmationDialog(
            Text(message),
            isPresented: Binding(get: { shown }, set: { if !$0 { onCancel() } }),
            titleVisibility: .visible
        ) {
            Button(confirm, role: .destructive, action: onConfirm)
            Button(cancel, role: .cancel, action: onCancel)
        }
    }
}

private struct TaskAlerts: ViewModifier {
    let model: TasksModel

    func body(content: Content) -> some View {
        content.alert(
            Text(model.alert.map(title) ?? ""),
            isPresented: Binding(get: { model.alert != nil }, set: { if !$0 { model.dismissAlert() } }),
            presenting: model.alert,
            actions: { alert in
                if alert == .listNotReadable {
                    Button(TasksText.openSettings) { model.openSettings() }
                }
            },
            message: { Text(message($0)) }
        )
    }

    private func title(_ alert: TasksModel.Alert) -> String {
        switch alert {
        case .strictBlocksDelete, .strictBlocksRemovingLocking: return TasksText.strictTitle
        case .couldNotSave, .listNotReadable: return TasksText.errorTitle
        }
    }

    private func message(_ alert: TasksModel.Alert) -> String {
        switch alert {
        case .strictBlocksDelete: return TasksText.strictDelete
        case .strictBlocksRemovingLocking: return TasksText.strictRemoveLocking
        case .couldNotSave: return TasksText.couldNotSave
        case .listNotReadable: return TasksText.listNotReadable
        }
    }
}

private struct SetupNudge: View {
    let model: TasksModel

    var body: some View {
        let detail = model.setupNudgeText == .chooseApps ? TasksText.nudgeChoose : TasksText.nudgeAllow
        return HStack(spacing: 12) {
            AppIcon.image("exclamationmark.shield")
                .foregroundStyle(Palette.warning)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 10).fill(Palette.warning.opacity(0.15)))
                .accessibilityHidden(true)
            Button {
                model.openBlockerTab()
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(TasksText.nudgeTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Palette.textSecondary)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            Button {
                model.openBlockerTab()
            } label: {
                icon("chevron.right", size: 14, colour: .secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(TasksText.nudgeOpen)
            Button {
                model.dismissSetupNudge()
            } label: {
                icon("xmark", size: 12, colour: .secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(TasksText.dismiss)
        }
        .padding(12)
        .background(CardSurface(radius: 16))
    }

    private func icon(_ symbol: String, size: CGFloat, colour: Color) -> some View {
        AppIcon.image(symbol)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(colour)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }
}

private struct TomorrowCard: View {
    @Bindable var model: TasksModel
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(TasksText.tomorrowTitle)
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Text(TasksText.tomorrowBody)
                        .font(.subheadline)
                        .foregroundStyle(Palette.textSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    model.hideTomorrow()
                } label: {
                    AppIcon.image("xmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                        .padding(-10)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(TasksText.dismiss)
            }
            if let again = model.tomorrowSuggestion {
                Button {
                    model.planTomorrow(again)
                } label: {
                    Label(TasksText.tomorrowAgain(again), icon: "repeat")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.control))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            TextField(TasksText.tomorrowPlaceholder, text: $model.tomorrowTitle)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit { model.planTomorrow() }
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(RoundedRectangle(cornerRadius: 12).fill(Palette.control))
                .accessibilityLabel(TasksText.tomorrowPlaceholder)
            if focused || model.canPlanTomorrow {
                Button {
                    model.planTomorrow()
                } label: {
                    Text(TasksText.tomorrowAdd).frame(maxWidth: .infinity)
                }
                .prominentButtonStyle()
                .controlSize(.large)
                .disabled(!model.canPlanTomorrow)
            }
        }
        .padding(16)
        .background(CardSurface(radius: 20))
    }
}

private struct TomorrowPlanned: View {
    let title: String

    var body: some View {
        Label(TasksText.tomorrowPlanned(title), icon: "lock.fill")
            .font(.subheadline)
            .foregroundStyle(Palette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }
}

private struct OverdueSection: View {
    let model: TasksModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(TasksText.overdue(model.overdue.count))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(TasksTheme.warning)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.leading, 4)
                Spacer()
                if model.canMoveAllOverdue {
                    Button(TasksText.moveAllToToday) {
                        model.moveAllOverdueToToday()
                    }
                    .font(.caption.weight(.semibold))
                    .frame(minHeight: 44)
                }
            }
            ForEach(model.overdue, id: \.id) { task in
                row(task)
            }
        }
        .padding(.bottom, 4)
    }

    private func row(_ task: ToDo) -> some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2)
                .fill(TasksTheme.priority(task.priority))
                .frame(width: 4, height: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(task.title)
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(TasksFormat.overdueDate(task.date, locale: TasksText.locale))
                    .font(.caption)
                    .foregroundStyle(TasksTheme.warning)
            }
            Button {
                model.moveToToday(task)
            } label: {
                Label(TasksText.today, icon: "calendar.badge.checkmark")
                    .font(.caption.weight(.semibold))
            }
            .secondaryButtonStyle()
            .controlSize(.small)
            .accessibilityLabel(TasksText.moveToToday(task.title))
            Button {
                model.deleteOverdue(task)
            } label: {
                AppIcon.image("trash")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(TasksTheme.danger)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(TasksText.deleteOverdue(task.title))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(CardSurface(radius: 16))
    }
}

private struct TaskEditor: View {
    let model: TasksModel
    var onDelete: (() -> Void)?
    @FocusState private var focused: Bool

    private var editing: Bool { model.editor?.isEditing ?? false }
    private var isLocking: Bool { model.editor?.isLocking ?? false }

    private var title: Binding<String> {
        Binding(get: { model.editor?.title ?? "" }, set: { model.setEditorTitle($0) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(editing ? TasksText.editTitle : TasksText.newTitle)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.textSecondary)
                Spacer()
                if let onDelete {
                    ItemsIconButton(systemImage: "trash", label: ItemsMenuText.delete, action: onDelete)
                        .padding(.vertical, -6)
                }
                Button {
                    model.cancelEditing()
                } label: {
                    AppIcon.image("xmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                        .padding(-6)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(TasksText.cancel)
            }
            TextField(TasksText.placeholder, text: title)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit { model.submitEditor() }
                .accessibilityLabel(TasksText.placeholder)
            Button {
                model.toggleEditorLocking()
            } label: {
                Label(isLocking ? TasksText.lockingOn : TasksText.lockingOff, icon: "lock")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isLocking ? AnyShapeStyle(Palette.accentText) : AnyShapeStyle(Palette.textSecondaryColor))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 12).fill(isLocking ? TasksTheme.accent.opacity(0.15) : Palette.control))
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isLocking ? [.isSelected] : [])
            if model.editor?.limitNotice == true, isLocking {
                LimitNotice(model: model)
            }
            HStack(spacing: 12) {
                Button(TasksText.cancel) {
                    model.cancelEditing()
                }
                .secondaryButtonStyle()
                .frame(maxWidth: .infinity)
                Button(editing ? TasksText.save : TasksText.add) {
                    model.submitEditor()
                }
                .prominentButtonStyle()
                .frame(maxWidth: .infinity)
                .disabled(!model.canSubmit)
            }
            .controlSize(.large)
        }
        .padding(16)
        .background(CardSurface(radius: 20))
        .onAppear {
            Task {
                try? await Task.sleep(for: .milliseconds(50))
                focused = true
            }
        }
    }
}

private struct LimitNotice: View {
    let model: TasksModel

    var body: some View {
        let text = TasksText.limit(TaskRules.freeLockingTasksPerDay)
        VStack(alignment: .leading, spacing: 10) {
            Label(text, icon: "exclamationmark.shield")
                .font(.footnote)
                .foregroundStyle(Palette.textSecondary)
            HStack(spacing: 10) {
                Button(model.withoutLockingText) {
                    model.saveWithoutLocking()
                }
                .secondaryButtonStyle()
                .frame(maxWidth: .infinity)
                Button(TasksText.seePremium) {
                    model.seePremium()
                }
                .secondaryButtonStyle()
                .tint(TasksTheme.accent)
                .frame(maxWidth: .infinity)
            }
            .font(.footnote.weight(.semibold))
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(TasksTheme.warning.opacity(0.08)).overlay(RoundedRectangle(cornerRadius: 12).stroke(TasksTheme.warning.opacity(0.25))))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(text)
    }
}
