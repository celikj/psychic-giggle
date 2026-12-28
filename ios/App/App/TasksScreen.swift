import SwiftUI
import TaskLockKit

// The native Tasks tab (roadmap P3-01b): the layout of
// docs/research/native-tasks-plan.md section 3 over `TasksModel`, top to
// bottom, as `TasksView.tsx` renders it. The React screen is the
// specification. This file holds formatting, layout and animation and no
// decision: everything the screen decides is the model's, and every write
// goes through it.
//
// The copy is P2-07's String Catalog (`TasksText`): the English is the web
// layer's text, verbatim, and every other language is the web layer's
// translation; scripts/sync-native-strings.mjs holds the catalog to both.

// MARK: - Copy

/// The Tasks screen's copy, by catalog key. A `\(name)` in an English text is the web layer's `{name}`: the sync script writes each language with the same placeholders.
enum TasksText {
    /// The locale of the app's strings (`TasksFormat.appLocale`): dates and numbers in the language of the text around them.
    static let locale: Locale = TasksFormat.appLocale

    // Header
    static let unlocked = String(localized: "tasks.header.unlocked", defaultValue: "Apps Unlocked")
    static func leftToUnlock(_ lockingLeft: Int) -> String {
        String(localized: "tasks.header.left_to_unlock", defaultValue: "\(lockingLeft) left to unlock")
    }
    static let today = String(localized: "tasks.today", defaultValue: "Today")
    static func count(_ done: Int, _ total: Int) -> String {
        String(localized: "tasks.header.count", defaultValue: "\(done) / \(total) tasks complete")
    }
    static let stats = String(localized: "tasks.header.stats", defaultValue: "View your stats")

    // The setup nudge
    static let nudgeTitle = String(localized: "tasks.nudge.title", defaultValue: "Finish setup to start blocking")
    static let nudgeAllow = String(localized: "tasks.nudge.allow", defaultValue: "Allow Screen Time access on the Blocks tab")
    static let nudgeChoose = String(localized: "tasks.nudge.choose", defaultValue: "Choose which apps lock on the Blocks tab")
    static let nudgeOpen = String(localized: "tasks.nudge.open", defaultValue: "Open Blocks tab")
    static let dismiss = String(localized: "tasks.dismiss", defaultValue: "Dismiss")

    // Overdue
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

    // The empty state
    static let emptyTitle = String(localized: "tasks.empty.title", defaultValue: "No tasks yet")
    static let emptyBody = String(localized: "tasks.empty.body", defaultValue: "Tap + to add your first task")

    // Rows
    static func reorder(_ title: String) -> String {
        String(localized: "tasks.row.reorder", defaultValue: "Reorder \"\(title)\"")
    }
    static func markAsDone(_ title: String) -> String {
        String(localized: "tasks.row.mark_done", defaultValue: "Mark \"\(title)\" as done")
    }
    static func markAsNotDone(_ title: String) -> String {
        String(localized: "tasks.row.mark_not_done", defaultValue: "Mark \"\(title)\" as not done")
    }
    static func edit(_ title: String) -> String {
        String(localized: "tasks.row.edit", defaultValue: "Edit \"\(title)\"")
    }
    static let lock = String(localized: "tasks.row.lock", defaultValue: "Lock")
    static let locking = String(localized: "tasks.row.locking", defaultValue: "Locking")
    static func editTask(_ title: String) -> String {
        String(localized: "tasks.row.edit_button", defaultValue: "Edit task \"\(title)\"")
    }
    static func delete(_ title: String) -> String {
        String(localized: "tasks.row.delete", defaultValue: "Delete \"\(title)\"")
    }
    static let moveUp = String(localized: "tasks.row.move_up", defaultValue: "Move up")
    static let moveDown = String(localized: "tasks.row.move_down", defaultValue: "Move down")

    // The editor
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

    /// The limit's way out in the editor's own words.
    static func withoutLockingLabel(editing: Bool) -> String {
        editing ? saveWithoutLocking : addWithoutLocking
    }

    // Alerts and the delete confirmation
    static let strictTitle = String(localized: "tasks.alert.strict_title", defaultValue: "Strict Mode")
    static let errorTitle = String(localized: "tasks.alert.error_title", defaultValue: "Something went wrong")
    static let strictDelete = String(localized: "tasks.alert.strict_delete", defaultValue: "Strict Mode is active. You can't delete a locking item until your tasks are done or until midnight.")
    static let strictRemoveLocking = String(localized: "tasks.alert.strict_remove_locking", defaultValue: "Strict Mode is active. You can't remove the locking flag until your tasks are done.")
    /// The onboarding's own sentence for the same thing, from the catalog.
    static let couldNotSave = String(localized: "onboarding.first_item.failed", defaultValue: "That couldn't be saved. Please try again.")
    // The alert for a list this build cannot read (`SaveRefusal`): the other screens take both from this one's catalog entry.
    static let listNotReadable = String(localized: "save.list_unreadable.message", defaultValue: "One item in this list is in a format this version can't read, so the list can't be changed. Import a backup, or reset the app data in Profile.")
    static let openSettings = String(localized: "save.list_unreadable.open_settings", defaultValue: "Open Profile")
    static let deleteWarning = String(localized: "tasks.delete.confirm_message", defaultValue: "This is locking your apps right now. Deleting it unlocks them without finishing it. Delete anyway?")
    static let deleteConfirm = String(localized: "tasks.delete.confirm_button", defaultValue: "Delete")

    // The undo toast
    static func deleted(_ value: String) -> String {
        String(localized: "tasks.undo.message", defaultValue: "Deleted \(value)")
    }
    static let untitled = String(localized: "tasks.undo.untitled", defaultValue: "item")
    static let undo = String(localized: "tasks.undo.button", defaultValue: "UNDO")
    static func undoLabel(_ message: String) -> String {
        String(localized: "tasks.undo.label", defaultValue: "Undo: \(message)")
    }
}

/// The web screen's palette (TasksView.tsx, BottomNav.tsx), from the kit's one palette (P3-10).
private enum TasksTheme {
    /// `#FF6B35`: the accent.
    static let accent = Palette.accent
    /// `#34D399`: done, unlocked.
    static let done = Palette.done
    /// `#F59E0B`: overdue, and the medium priority.
    static let warning = Palette.warning
    /// `#EF4444`: locking and the high priority.
    static let danger = Palette.danger

    /// The grip's colour: the stored priority (decision D12 keeps the field).
    static func priority(_ priority: Priority) -> Color {
        switch priority {
        case .low: return Palette.muted
        case .medium: return warning
        case .high: return danger
        case .other: return .secondary
        }
    }
}

// MARK: - The screen

/// The Tasks tab. `TasksScreen(model:)` is all the shell needs to know.
struct TasksScreen: View {
    let model: TasksModel

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// A drag to reorder under way (TasksView.tsx's `drag`).
    @State private var drag: RowDrag?
    /// Where each open row was when the body last laid out, in the list's coordinate space.
    @State private var rowFrames: [String: CGRect] = [:]
    /// Counts the to-dos checked and unchecked here. The list's re-sort is animated by this alone, so a change of day, an
    /// edit or a drop never waits for the completion's hold.
    @State private var toggles = 0
    /// Whether the editor last open was the add form, so that only the row it made rises into the list.
    @State private var wasAdding = false
    /// The iPad tip ("Use it on your iPhone too"): on an iPad, not on a Mac, until it is closed once (`tl_ipad_tip_dismissed`).
    @State private var showsPadTip = DeviceKind.isPad && !IPadTip.isDismissed(in: .shared)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header
                if showsPadTip {
                    IPadTipCard {
                        showsPadTip = false
                        IPadTip.dismiss(in: .shared, telemetry: .shared)
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
                // Not on a Mac: Screen Time cannot block apps there, so there is nothing to set up (the Blocker tab says so).
                if model.showSetupNudge && !DeviceKind.isMac {
                    setupNudge
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
                // The calendar strip (item 3): the kit's, shared with P3-03's stats.
                StatsCalendarStrip(
                    today: model.today,
                    selected: model.selectedDate,
                    completed: model.completedOn,
                    withTasks: model.datesWithTasks,
                    summary: { day in
                        let dayTasks = model.tasks.filter { $0.date == day }
                        return dayTasks.isEmpty ? nil : (done: dayTasks.filter(\.completed).count, total: dayTasks.count)
                    },
                    onSelect: { model.selectDate($0) }
                )
                list
                    .padding(.top, 4)
                // The add form renders at the end; an edit form replaces its row, up in the list.
                if let editor = model.editor, !editor.isEditing {
                    TaskEditor(model: model)
                        .transition(.itemsForm)
                }
                if model.editor == nil {
                    Button {
                        model.startAdding()
                    } label: {
                        Label(TasksText.add, icon: "plus")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .prominentButtonStyle()
                    .controlSize(.large)
                    .padding(.top, 8)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 24)
            .readableWidth(600)
        }
        .background(Palette.page)
        .tint(TasksTheme.accent)
        .bottomToast { undoToast }
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: model.pendingUndo)
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: model.editor)
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: model.showSetupNudge)
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: showsPadTip)
        .alert(
            Text(model.alert.map(alertTitle) ?? ""),
            isPresented: Binding(get: { model.alert != nil }, set: { shown in if !shown { model.dismissAlert() } }),
            presenting: model.alert,
            actions: { alert in
                // The one refusal with a way out on this device: Settings, where a backup is imported or the app data is reset.
                if alert == .listNotReadable {
                    Button(TasksText.openSettings) { model.openSettings() }
                }
            },
            message: { alert in Text(alertMessage(alert)) }
        )
        .onChange(of: model.editor) { _, editor in
            if let editor { wasAdding = !editor.isEditing }
        }
        .onAppear { model.visitBegan() }
        // Back from iOS Settings or the Blocker tab: the day, the clock and the setup may have moved.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            model.checkTheTime()
            model.refreshSetupStatus()
        }
    }

    private func alertTitle(_ alert: TasksModel.Alert) -> String {
        switch alert {
        case .strictBlocksDelete, .strictBlocksRemovingLocking: return TasksText.strictTitle
        case .couldNotSave, .listNotReadable: return TasksText.errorTitle
        }
    }

    private func alertMessage(_ alert: TasksModel.Alert) -> String {
        switch alert {
        case .strictBlocksDelete: return TasksText.strictDelete
        case .strictBlocksRemovingLocking: return TasksText.strictRemoveLocking
        case .couldNotSave: return TasksText.couldNotSave
        case .listNotReadable: return TasksText.listNotReadable
        }
    }

    // MARK: Header (section 3, item 1)

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(model.allLockingDone ? TasksTheme.done : TasksTheme.danger)
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)
                    Text(model.allLockingDone ? TasksText.unlocked : TasksText.leftToUnlock(model.lockingLeft))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Palette.textSecondary)
                }
                .accessibilityElement(children: .combine)
                Text(model.isTodaySelected ? TasksText.today : TasksFormat.headerDate(model.selectedDate, locale: TasksText.locale))
                    .font(.largeTitle.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                Text(TasksText.count(model.completedCount, model.dayTasks.count))
                    .font(.subheadline)
                    .foregroundStyle(Palette.textSecondary)
            }
            Spacer(minLength: 8)
            progressRing
        }
        .padding(.top, 8)
    }

    @ScaledMetric(relativeTo: .caption) private var ringSize: CGFloat = 56

    /// The share of the selected day's to-dos that are done. Green once every locking item is done, orange otherwise. A tap opens the stats.
    private var progressRing: some View {
        let percent = TasksFormat.percent(model.percentDone, locale: TasksText.locale)
        return Button {
            model.openStats()
        } label: {
            ZStack {
                Circle().stroke(Color(.systemFill), lineWidth: 3)
                Circle()
                    .trim(from: 0, to: Double(model.percentDone) / 100)
                    .stroke(model.allLockingDone ? TasksTheme.done : TasksTheme.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(percent)
                    .font(.caption.weight(.bold))
            }
            .frame(width: ringSize, height: ringSize)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(TasksText.stats)
        .accessibilityValue(Text(percent))
        .animation(Motion.adjusted(.easeInOut(duration: Motion.ringSweepSeconds), reduceMotion: reduceMotion), value: model.percentDone)
        .animation(Motion.adjusted(.easeInOut(duration: Motion.ringSettleSeconds), reduceMotion: reduceMotion), value: model.allLockingDone)
    }

    // MARK: The setup nudge (item 2)

    private var setupNudge: some View {
        let detail = model.setupNudgeText == .chooseApps ? TasksText.nudgeChoose : TasksText.nudgeAllow
        return HStack(spacing: 12) {
            AppIcon.image("exclamationmark.shield")
                .foregroundStyle(TasksTheme.danger)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 10).fill(TasksTheme.danger.opacity(0.15)))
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
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.card))
    }

    /// A small icon button with a 44-point target, as every tappable thing has.
    private func icon(_ symbol: String, size: CGFloat, colour: Color) -> some View {
        AppIcon.image(symbol)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(colour)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    // MARK: The list (items 4 to 6)

    private var list: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.showsOverdue {
                OverdueSection(model: model)
            }
            if model.showsEmptyState {
                emptyState
            }
            // One loop over the three groups: a to-do that changes group is still the same row, so it moves to its new
            // place instead of leaving one loop and appearing in another.
            ForEach(rows, id: \.id) { task in
                rowOrEditor(task, group: group(of: task))
            }
        }
        .animation(Motion.adjusted(Motion.complete, reduceMotion: reduceMotion), value: toggles)
        .coordinateSpace(.named("tasksList"))
        .onPreferenceChange(RowFramesKey.self) { rowFrames = $0 }
    }

    /// The day's to-dos as the list shows them: open locking, open other, done.
    private var rows: [ToDo] {
        let groups = model.groups
        return groups.openLocking + groups.openOther + groups.completed
    }

    private func group(of task: ToDo) -> TasksModel.RowGroup? {
        if task.completed { return nil }
        return task.isLocking ? .openLocking : .openOther
    }

    private func toggle(_ task: ToDo) {
        toggles += 1
        model.toggle(task)
    }

    /// The editor replaces the row it edits, so the form opens under the finger that tapped it.
    @ViewBuilder private func rowOrEditor(_ task: ToDo, group: TasksModel.RowGroup?) -> some View {
        if model.isEditing(task) {
            TaskEditor(model: model)
        } else {
            TaskRow(
                task: task,
                group: group,
                model: model,
                offset: rowOffset(task, group: group),
                dragged: drag?.id == task.id,
                swipeDisabled: drag != nil,
                onToggle: { toggle(task) },
                onDragChanged: { value in
                    if let group { dragChanged(task, group: group, value: value) }
                },
                onDragEnded: dragEnded
            )
            .transition(.itemsRow(added: wasAdding))
            // On the row, not the screen: on iOS 26 the confirmation is a popover that points at the view it is
            // attached to, so it opens at the row whose delete was tapped.
            .confirmationDialog(
                Text(TasksText.deleteWarning),
                isPresented: Binding(
                    get: { model.deleteConfirmation?.id == task.id },
                    set: { shown in if !shown, model.deleteConfirmation?.id == task.id { model.cancelDelete() } }
                ),
                titleVisibility: .visible
            ) {
                Button(TasksText.deleteConfirm, role: .destructive) { model.confirmDelete() }
                Button(TasksText.cancel, role: .cancel) { model.cancelDelete() }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            AppIcon.image("clipboard")
                .font(.system(size: 44))
                .foregroundStyle(Palette.textTertiary)
                .accessibilityHidden(true)
                .padding(.bottom, 6)
            Text(TasksText.emptyTitle)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Palette.textSecondary)
            Text(TasksText.emptyBody)
                .font(.caption)
                .foregroundStyle(Palette.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
        .transition(.opacity)
    }

    // MARK: The undo toast

    @ViewBuilder private var undoToast: some View {
        if let task = model.pendingUndo {
            let message = TasksText.deleted(task.title.isEmpty ? TasksText.untitled : task.title)
            HStack(spacing: 12) {
                Text(message)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    model.undoDelete()
                } label: {
                    Label(TasksText.undo, icon: "arrow.uturn.backward")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(TasksTheme.accent.opacity(0.15)))
                        .foregroundStyle(Palette.accentText)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(TasksText.undoLabel(message))
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.card).shadow(color: .black.opacity(0.15), radius: 8, y: 4))
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .accessibilityElement(children: .contain)
        }
    }

    // MARK: Drag to reorder (TasksView.tsx)

    /// The drag began, or the finger moved: the row follows, and the rows of its own group between the start and the heading shift aside.
    private func dragChanged(_ task: ToDo, group: TasksModel.RowGroup, value: DragGesture.Value) {
        if var current = drag, current.id == task.id {
            current.translation = value.translation.height
            // Judged on the frames as they were when the drag began: the rows shifting aside must not move the target under the finger.
            let heading = current.heading()
            if heading != current.to {
                var transaction = Transaction(animation: Motion.adjusted(.easeInOut(duration: Motion.quickSeconds), reduceMotion: reduceMotion))
                transaction.isContinuous = true
                withTransaction(transaction) {
                    current.to = heading
                    drag = current
                }
            } else {
                drag = current
            }
            return
        }
        let ids = model.tasks(in: group).map(\.id)
        drag = RowDrag(id: task.id, group: group, groupIds: ids, from: ids.firstIndex(of: task.id) ?? 0, translation: value.translation.height, frames: rowFrames)
    }

    /// The finger lifted: the drop commits with a haptic tick, unless it is where the drag began.
    private func dragEnded() {
        guard let drag else { return }
        self.drag = nil
        model.reorder(in: drag.group, from: drag.from, to: drag.to)
    }

    /// How far a row is drawn from its place while a row of its own group is dragged.
    private func rowOffset(_ task: ToDo, group: TasksModel.RowGroup?) -> CGFloat {
        guard let drag, let group, drag.group == group, let index = drag.groupIds.firstIndex(of: task.id) else { return 0 }
        if index == drag.from { return drag.translation }
        if drag.from < drag.to, index > drag.from, index <= drag.to { return -drag.height }
        if drag.from > drag.to, index >= drag.to, index < drag.from { return drag.height }
        return 0
    }
}

/// A drag to reorder under way. The row's frame is taken when the drag began, so the shifting rows do not move the target under the finger.
private struct RowDrag: Equatable {
    let id: String
    let group: TasksModel.RowGroup
    /// The rows of the dragged one's own group, in order.
    let groupIds: [String]
    let from: Int
    var to: Int
    var translation: CGFloat
    let frames: [String: CGRect]

    init(id: String, group: TasksModel.RowGroup, groupIds: [String], from: Int, translation: CGFloat, frames: [String: CGRect]) {
        self.id = id
        self.group = group
        self.groupIds = groupIds
        self.from = from
        self.to = from
        self.translation = translation
        self.frames = frames
    }

    /// The dragged row's own height: what the rows between shift by.
    var height: CGFloat { frames[id]?.height ?? 60 }

    /// The row of the group whose centre is nearest to where the dragged row's centre is now.
    func heading() -> Int {
        guard let origin = frames[id] else { return from }
        let centre = origin.midY + translation
        var best = from
        var distance = CGFloat.greatestFiniteMagnitude
        for (index, other) in groupIds.enumerated() {
            guard let frame = frames[other] else { continue }
            let gap = abs(frame.midY - centre)
            if gap < distance {
                distance = gap
                best = index
            }
        }
        return best
    }
}

/// Each open row's frame in the list's coordinate space, collected while the body lays out.
private struct RowFramesKey: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]

    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

// MARK: - Overdue (item 4)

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
                }
            }
            ForEach(model.overdue, id: \.id) { task in
                row(task)
            }
        }
        .padding(.bottom, 4)
    }

    /// A past day's open to-do: its date, a way back to today, and a delete that never asks.
    private func row(_ task: ToDo) -> some View {
        HStack(spacing: 10) {
            // The priority-coloured bar, as the grips are tinted.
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
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.card))
    }
}

// MARK: - A row (item 6)

private struct TaskRow: View {
    let task: ToDo
    /// Nil for a done row, which cannot be dragged.
    let group: TasksModel.RowGroup?
    let model: TasksModel
    /// The shift while a row of this one's group is dragged.
    let offset: CGFloat
    let dragged: Bool
    let swipeDisabled: Bool
    let onToggle: () -> Void
    let onDragChanged: (DragGesture.Value) -> Void
    let onDragEnded: () -> Void

    /// The swipe under way: how far the row is pulled, and on which axis the first movement went.
    @State private var pull: CGFloat = 0
    @State private var horizontal: Bool?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// TasksView.tsx's `SwipeableRow`: the pull that commits, and the most it follows the finger.
    private static let threshold: CGFloat = 72
    private static let maxPull: CGFloat = 108

    private var strictBlocked: Bool { model.deleteIsStrictBlocked(task) }

    var body: some View {
        ZStack {
            hint
            content
                .offset(x: pull)
        }
        // The release of a swipe, at once even when it checks the to-do: the list's own animation holds first.
        .animation(horizontal == nil ? Motion.adjusted(.easeOut(duration: Motion.settleSeconds), reduceMotion: reduceMotion) : nil, value: horizontal == nil)
        // The row's place in the list belongs to the list's animation, not to the ones inside the row.
        .geometryGroup()
        .opacity(task.completed ? 0.55 : 1)
        .offset(y: offset)
        .zIndex(dragged ? 1 : 0)
        .shadow(color: .black.opacity(0.25), radius: dragged ? 12 : 0, y: dragged ? 4 : 0)
        .animation(Motion.adjusted(.easeInOut(duration: Motion.quickSeconds), reduceMotion: reduceMotion), value: shiftedBy)
        .background(
            GeometryReader { proxy in
                Color.clear.preference(key: RowFramesKey.self, value: [task.id: proxy.frame(in: .named("tasksList"))])
            }
        )
    }

    /// What shifts a row that is not being dragged: the drag's heading.
    private var shiftedBy: CGFloat { dragged ? 0 : offset }

    /// The coloured layer the swipe reveals: done to the right, delete to the left.
    private var hint: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(pull >= 0 ? TasksTheme.done.opacity(0.15) : TasksTheme.danger.opacity(0.15))
            .overlay(alignment: pull >= 0 ? .leading : .trailing) {
                AppIcon.image(pull >= 0 ? "checkmark.circle.fill" : "trash.fill")
                    .font(.title3)
                    .foregroundStyle(pull >= 0 ? TasksTheme.done : TasksTheme.danger)
                    .padding(.horizontal, 20)
            }
            .opacity(min(1, abs(pull) / Self.threshold))
            .accessibilityHidden(true)
    }

    private var content: some View {
        HStack(spacing: 6) {
            if let group {
                grip
            } else {
                Color.clear.frame(width: 16, height: 1)
            }
            checkbox
            title
            if task.isLocking && !task.completed {
                lockTag
            }
            // Edit and delete behind one ⋯ button, as on the Dailies and Habits rows, so the
            // title keeps the row's width. Delete stays in it under Strict Mode (not shown as
            // destructive): the tap says why it is refused.
            ItemsRowMenu(label: ItemsMenuText.more(task.title), actions: [
                ItemsRowAction(id: "edit", title: ItemsMenuText.edit, systemImage: "pencil", accessibilityLabel: TasksText.editTask(task.title)) { model.startEditing(task) },
                ItemsRowAction(id: "delete", title: ItemsMenuText.delete, systemImage: "trash", accessibilityLabel: TasksText.delete(task.title), destructive: !strictBlocked, accessibilityHint: strictBlocked ? TasksText.strictDelete : nil) { model.requestDelete(task) },
            ])
        }
        .padding(.leading, group == nil ? 14 : 10)
        .padding(.trailing, 6)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.card))
        // The line through the title, the lock and the grip answer the tap at once, while the row still holds its place.
        .animation(Motion.adjusted(.easeOut(duration: Motion.quickSeconds), reduceMotion: reduceMotion), value: task.completed)
        .geometryGroup()
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 12)
                .onChanged { value in
                    guard !swipeDisabled else { return }
                    if horizontal == nil {
                        horizontal = abs(value.translation.width) > abs(value.translation.height)
                    }
                    guard horizontal == true else { return }
                    pull = min(Self.maxPull, max(-Self.maxPull, value.translation.width))
                }
                .onEnded { _ in
                    defer {
                        pull = 0
                        horizontal = nil
                    }
                    guard horizontal == true else { return }
                    if pull >= Self.threshold {
                        onToggle()
                    } else if pull <= -Self.threshold {
                        model.requestDelete(task)
                    }
                }
        )
    }

    /// The handle: drag to reorder within the row's own group. Tinted by the stored priority. For VoiceOver, actions that move the row.
    private var grip: some View {
        AppIcon.image("line.3.horizontal")
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(TasksTheme.priority(task.priority))
            .frame(width: 32, height: 44)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged(onDragChanged)
                    .onEnded { _ in onDragEnded() }
            )
            .accessibilityLabel(TasksText.reorder(task.title))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(named: Text(TasksText.moveUp)) { model.move(task, up: true) }
            .accessibilityAction(named: Text(TasksText.moveDown)) { model.move(task, up: false) }
    }

    private var checkbox: some View {
        Button {
            onToggle()
        } label: {
            // Both are always there, so the check grows out of the circle and a second tap turns it round midway.
            ZStack {
                AppIcon.image("circle")
                    .foregroundStyle(Color.secondary.opacity(0.6))
                    .opacity(task.completed ? 0 : 1)
                AppIcon.image("checkmark.circle.fill")
                    .foregroundStyle(TasksTheme.done)
                    .scaleEffect(task.completed ? 1 : 0.5)
                    .opacity(task.completed ? 1 : 0)
            }
                .font(.title3)
                .animation(Motion.adjusted(Motion.check, reduceMotion: reduceMotion), value: task.completed)
                .frame(width: 32, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.completed ? TasksText.markAsNotDone(task.title) : TasksText.markAsDone(task.title))
    }

    /// The title: a tap edits the to-do in place. A locking open to-do says so for VoiceOver, as the tag is only a picture to it.
    private var title: some View {
        Button {
            model.startEditing(task)
        } label: {
            Text(task.title)
                .font(.body)
                .multilineTextAlignment(.leading)
                .strikethrough(task.completed, color: .secondary)
                .foregroundStyle(task.completed ? AnyShapeStyle(Palette.textSecondaryColor) : AnyShapeStyle(Color.primary))
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(TasksText.edit(task.title))
        .accessibilityValue(task.isLocking && !task.completed ? Text(TasksText.locking) : Text(""))
    }

    /// A locking open to-do: the lock symbol in the accent, as a detail beside the title, with no pill.
    private var lockTag: some View {
        AppIcon.image("lock.fill")
            .font(.footnote)
            .foregroundStyle(TasksTheme.accent)
            .padding(.horizontal, 4)
            .accessibilityHidden(true)
    }
}

// MARK: - The editor (item 7)

private struct TaskEditor: View {
    let model: TasksModel
    @FocusState private var focused: Bool

    private var editing: Bool { model.editor?.isEditing ?? false }
    private var isLocking: Bool { model.editor?.isLocking ?? false }

    /// The text field, as typed, kept in the model so a refused write never loses it.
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
                Button {
                    model.cancelEditing()
                } label: {
                    AppIcon.image("xmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(TasksText.cancel)
            }
            // The keyboard's Return saves; Escape is the web form's, which iOS has no key for: Cancel and the close button are here.
            TextField(TasksText.placeholder, text: title)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit { model.submitEditor() }
                .accessibilityLabel(TasksText.placeholder)
            // No priority selector (D12): a new to-do is medium, an edited one keeps its own.
            Button {
                model.toggleEditorLocking()
            } label: {
                Label(isLocking ? TasksText.lockingOn : TasksText.lockingOff, icon: "lock")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isLocking ? AnyShapeStyle(TasksTheme.danger) : AnyShapeStyle(Palette.textSecondaryColor))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 12).fill(isLocking ? TasksTheme.danger.opacity(0.15) : Palette.control))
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
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.card))
        .onAppear {
            // The title field gets focus when the editor opens (TasksView.tsx waits 50 ms for the form to be on screen).
            Task {
                try? await Task.sleep(for: .milliseconds(50))
                focused = true
            }
        }
    }
}

/// The free limit, explained in place without the paywall (LimitNotice.tsx): shown when the throttle holds the paywall back.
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
