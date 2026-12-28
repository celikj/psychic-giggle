import SwiftUI

public enum DailiesText {
    public static let locale: Locale = TasksFormat.appLocale

    public static let weekdayLetters: [String] = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        return calendar.veryShortStandaloneWeekdaySymbols
    }()

    static func time(_ time: String) -> String { ItemsFormat.time(time, locale: locale) }
    static func percent(_ percent: Int) -> String { TasksFormat.percent(percent, locale: locale) }

    static let title = String(localized: "dailies.title", defaultValue: "Dailies")
    static let subtitleEmpty = String(localized: "dailies.subtitle.empty", defaultValue: "Repeating routines, on the days you choose")
    static func subtitle(_ doneCount: Int, _ length: Int, _ pct: String) -> String {
        String(localized: "dailies.subtitle.count", defaultValue: "\(doneCount) of \(length) done today · \(pct)")
    }

    static let emptyTitle = String(localized: "dailies.empty.title", defaultValue: "No dailies yet")
    static let emptyBody = String(localized: "dailies.empty.body", defaultValue: "Routines that can lock your apps until done. Add a time, or require a barcode scan as proof.")
    static let notScheduled = String(localized: "dailies.section.not_scheduled", defaultValue: "Not scheduled today")
    static let quickStart = String(localized: "dailies.quick_start.title", defaultValue: "Quick start")
    static let hide = String(localized: "dailies.quick_start.hide", defaultValue: "Hide")
    static let hideQuickStart = String(localized: "dailies.quick_start.hide_label", defaultValue: "Hide quick start suggestions")
    static let add = String(localized: "dailies.add", defaultValue: "Add Daily")

    static func notDue(_ title: String) -> String {
        String(localized: "dailies.row.not_due", defaultValue: "\(title) is not due today")
    }
    static func uncheck(_ title: String) -> String {
        String(localized: "dailies.row.uncheck", defaultValue: "Uncheck \"\(title)\" for today")
    }
    static func scanToCheckOff(_ title: String) -> String {
        String(localized: "dailies.row.scan_label", defaultValue: "Scan barcode to check off \"\(title)\"")
    }
    static func checkOff(_ title: String) -> String {
        String(localized: "dailies.row.check", defaultValue: "Check off \"\(title)\" for today")
    }
    static func edit(_ title: String) -> String {
        String(localized: "dailies.row.edit", defaultValue: "Edit daily \"\(title)\"")
    }
    static func locksFrom(_ value: String) -> String {
        String(localized: "dailies.row.locks_from", defaultValue: "Locks from \(value)")
    }
    static let locksAllDay = String(localized: "dailies.row.locks_all_day", defaultValue: "Locks all day")
    static let scanToCheck = String(localized: "dailies.row.scan_to_check", defaultValue: "Scan to check")
    static func stats(_ title: String) -> String {
        String(localized: "dailies.row.stats", defaultValue: "View stats for \"\(title)\"")
    }
    static func delete(_ title: String) -> String {
        String(localized: "dailies.row.delete", defaultValue: "Delete daily \"\(title)\"")
    }

    static let editTitle = String(localized: "dailies.editor.edit_title", defaultValue: "Edit Daily")
    static let newTitle = String(localized: "dailies.editor.new_title", defaultValue: "New Daily")
    static let cancel = String(localized: "tasks.editor.cancel", defaultValue: "Cancel")
    static let placeholder = String(localized: "dailies.editor.placeholder", defaultValue: "Daily routine name...")
    static let emoji = String(localized: "dailies.editor.emoji", defaultValue: "Emoji")
    static let repeatOn = String(localized: "dailies.editor.repeat_on", defaultValue: "Repeat On")
    static let atASetTime = String(localized: "dailies.editor.set_time", defaultValue: "At a set time")
    static let dueFromTime = String(localized: "dailies.editor.due_from_time", defaultValue: "Due (and locks) from this time")
    static let dueAnyTime = String(localized: "dailies.editor.due_any_time", defaultValue: "Due any time of day")
    static let toggleSetTime = String(localized: "dailies.editor.toggle_time", defaultValue: "Toggle set time")
    static func lockingFrom(_ value: String) -> String {
        String(localized: "dailies.editor.locking_from", defaultValue: "Locking: apps block from \(value) until done")
    }
    static let lockingAllDay = String(localized: "dailies.editor.locking_all_day", defaultValue: "Locking: apps block all day until done")
    static let makeLocking = String(localized: "dailies.editor.make_locking", defaultValue: "Make this a locking daily")
    static func limitForm(_ FREE_LOCKING_DAILIES: Int) -> String {
        String(localized: "dailies.editor.limit", defaultValue: "The free plan has \(FREE_LOCKING_DAILIES) locking daily. Keep this one without locking, or go Premium for more.")
    }
    static func limitQuickStart(_ FREE_LOCKING_DAILIES: Int) -> String {
        String(localized: "dailies.quick_start.limit", defaultValue: "The free plan has \(FREE_LOCKING_DAILIES) locking daily. Add this suggestion without locking, or go Premium for more.")
    }
    static func barcodeRegistered(_ value: String) -> String {
        String(localized: "dailies.editor.barcode_registered", defaultValue: "Barcode registered · …\(value)")
    }
    static let removeBarcode = String(localized: "dailies.editor.remove_barcode", defaultValue: "Remove barcode")
    static let requireBarcode = String(localized: "dailies.editor.require_barcode", defaultValue: "Require a barcode scan to check off (optional)")
    static let save = String(localized: "tasks.editor.save", defaultValue: "Save Changes")
    static let saveWithoutLocking = String(localized: "tasks.editor.save_without_locking", defaultValue: "Save without locking")
    static let addWithoutLocking = String(localized: "tasks.editor.add_without_locking", defaultValue: "Add without locking")
    static let seePremium = String(localized: "tasks.editor.see_premium", defaultValue: "See Premium")

    public static func withoutLockingLabel(editing: Bool) -> String {
        editing ? saveWithoutLocking : addWithoutLocking
    }

    public static func templateWithoutLocking(_ title: String) -> String {
        String(localized: "dailies.quick_start.without_locking", defaultValue: "Add \"\(title)\" without locking")
    }

    public static let registerBarcode = String(localized: "dailies.scanner.register_title", defaultValue: "Register a barcode")
    public static let registerBarcodeBody = String(localized: "dailies.scanner.register_body", defaultValue: "Scan the barcode on the item tied to this routine, such as toothpaste, detergent, or anything else with a code.")
    public static func verify(_ title: String) -> String {
        String(localized: "dailies.scanner.verify_title", defaultValue: "Verify: \(title)")
    }
    public static let verifyBody = String(localized: "dailies.scanner.verify_body", defaultValue: "Scan the registered barcode to prove you're there, then it checks off.")

    static let promptTitle = String(localized: "dailies.prompt.title", defaultValue: "Get a heads-up?")
    static func promptBody(_ title: String, _ value: String, _ appName: String) -> String {
        String(localized: "dailies.prompt.body", defaultValue: "\"\(title)\" locks your apps at \(value). \(appName) can nudge you 15 minutes before, so it isn't a surprise.")
    }
    static let notNow = String(localized: "dailies.prompt.not_now", defaultValue: "Not now")
    static let remindMe = String(localized: "dailies.prompt.remind_me", defaultValue: "Remind me")

    static let strictTitle = String(localized: "tasks.alert.strict_title", defaultValue: "Strict Mode")
    static let errorTitle = String(localized: "tasks.alert.error_title", defaultValue: "Something went wrong")
    static let strictDelete = String(localized: "tasks.alert.strict_delete", defaultValue: "Strict Mode is active. You can't delete a locking item until your tasks are done or until midnight.")
    static let strictRemoveLocking = String(localized: "tasks.alert.strict_remove_locking", defaultValue: "Strict Mode is active. You can't remove the locking flag until your tasks are done.")
    static let couldNotSave = String(localized: "onboarding.first_item.failed", defaultValue: "That couldn't be saved. Please try again.")
    public static let listNotReadable = String(localized: "save.list_unreadable.message", defaultValue: "One item in this list is in a format this version can't read, so the list can't be changed. Import a backup, or reset the app data in Profile.")
    public static let openSettings = String(localized: "save.list_unreadable.open_settings", defaultValue: "Open Profile")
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

    static let brushTeeth = String(localized: "dailies.template.brush_teeth", defaultValue: "Brush teeth")
    static let doLaundry = String(localized: "dailies.template.do_laundry", defaultValue: "Do laundry")
    static let readBeforeBed = String(localized: "dailies.template.read_before_bed", defaultValue: "Read before bed")
    static let takeVitamins = String(localized: "dailies.template.take_vitamins", defaultValue: "Take vitamins")
    static let walkTheDog = String(localized: "dailies.template.walk_the_dog", defaultValue: "Walk the dog")
    static func everyNightLocking(_ time: String) -> String {
        String(localized: "dailies.template.every_night_locking", defaultValue: "Every night · \(time) · locking")
    }
    static let weekdaysLocking = String(localized: "dailies.template.weekdays_locking", defaultValue: "Weekdays · locking")
    static func everyMorning(_ time: String) -> String {
        String(localized: "dailies.template.every_morning", defaultValue: "Every morning · \(time)")
    }
    static let everyDay = String(localized: "dailies.template.every_day", defaultValue: "Every day")
    static let weekdays = String(localized: "habits.template.weekdays", defaultValue: "Weekdays")

    public static var templates: [DailyTemplate] {
        let everyDay = [0, 1, 2, 3, 4, 5, 6], weekdays = [1, 2, 3, 4, 5]
        return [
            DailyTemplate(emoji: "🪥", title: brushTeeth, subtitle: everyNightLocking(time("21:00")), targetDays: everyDay, time: "21:00", isLocking: true),
            DailyTemplate(emoji: "🧺", title: doLaundry, subtitle: weekdaysLocking, targetDays: weekdays, time: nil, isLocking: true),
            DailyTemplate(emoji: "📖", title: readBeforeBed, subtitle: everyNightLocking(time("22:00")), targetDays: everyDay, time: "22:00", isLocking: true),
            DailyTemplate(emoji: "💊", title: takeVitamins, subtitle: everyMorning(time("08:00")), targetDays: everyDay, time: "08:00", isLocking: false),
            DailyTemplate(emoji: "🐕", title: walkTheDog, subtitle: Self.everyDay, targetDays: everyDay, time: nil, isLocking: false),
        ]
    }

    static let presetEmojis = ["🪥", "🧺", "🍽️", "💊", "🚿", "🐕", "🛏️", "🌱", "📖", "🏃", "🧹", "🎯"]
}

enum ItemsTheme {
    static let accent = Palette.accent
    static let danger = Palette.danger
    static let streak = Palette.streak
    static let time = Palette.sky
    static let barcode = Palette.done
    static let frozen = Palette.sky

    static func color(hex: String) -> Color {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return accent }
        return Color(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }
}

public struct DailiesScreen: View {
    let model: DailiesModel
    let appName: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var wasAdding = false

    public init(model: DailiesModel, appName: String) {
        self.model = model
        self.appName = appName
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                header
                if model.showsEmptyState {
                    ItemsEmptyState(symbol: "repeat", title: DailiesText.emptyTitle, body: DailiesText.emptyBody)
                }
                ForEach(model.dueToday, id: \.id) { daily in
                    row(daily, due: true)
                }
                if !model.otherDays.isEmpty {
                    ItemsSectionLabel(text: DailiesText.notScheduled)
                    ForEach(model.otherDays, id: \.id) { daily in
                        row(daily, due: false)
                    }
                }
                if model.showsQuickStart {
                    quickStart
                }
                if let editor = model.editor, !editor.isEditing {
                    DailyEditorView(model: model)
                        .transition(.itemsForm)
                }
                if model.editor == nil {
                    ItemsAddButton(title: DailiesText.add) { model.startAdding() }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .readableWidth(600)
        }
        .background(Palette.page)
        .tint(ItemsTheme.accent)
        .bottomToast { undoToast }
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: model.pendingUndo)
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: model.editor)
        .alert(
            Text(model.alert.map(alertTitle) ?? ""),
            isPresented: Binding(get: { model.alert != nil }, set: { if !$0 { model.dismissAlert() } }),
            presenting: model.alert,
            actions: { alert in
                if alert == .listNotReadable {
                    Button(DailiesText.openSettings) { model.openSettings() }
                }
            },
            message: { Text(alertMessage($0)) }
        )
        .sheet(isPresented: Binding(get: { model.notificationPrompt != nil }, set: { if !$0 { model.dismissNotificationPrompt() } })) {
            if let prompt = model.notificationPrompt {
                notificationPrompt(prompt)
            }
        }
        .sheet(item: Binding(get: { model.stats }, set: { if $0 == nil { model.closeStats() } })) { stats in
            ItemStatsSheet(model: stats) { model.closeStats() }
        }
        .onChange(of: model.editor) { _, editor in
            if let editor { wasAdding = !editor.isEditing }
        }
        .onAppear {
            model.checkTheTime()
            model.startClock()
        }
        .onDisappear { model.stopClock() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            model.checkTheTime()
        }
    }

    private func alertTitle(_ alert: DailiesModel.Alert) -> String {
        switch alert {
        case .couldNotSave, .listNotReadable: return DailiesText.errorTitle
        case .strictBlocksDelete, .strictBlocksRemovingLocking: return DailiesText.strictTitle
        }
    }

    private func alertMessage(_ alert: DailiesModel.Alert) -> String {
        switch alert {
        case .strictBlocksDelete: return DailiesText.strictDelete
        case .strictBlocksRemovingLocking: return DailiesText.strictRemoveLocking
        case .couldNotSave: return DailiesText.couldNotSave
        case .listNotReadable: return DailiesText.listNotReadable
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(DailiesText.title)
                .font(.largeTitle.weight(.bold))
                .accessibilityAddTraits(.isHeader)
            Text(model.dueToday.isEmpty
                 ? DailiesText.subtitleEmpty
                 : DailiesText.subtitle(model.doneCount, model.dueToday.count, DailiesText.percent(model.percentDone)))
                .font(.subheadline)
                .foregroundStyle(Palette.textSecondary)
            if !model.dueToday.isEmpty {
                ItemsProgressBar(percent: model.percentDone)
                    .padding(.top, 8)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private func row(_ daily: Daily, due: Bool) -> some View {
        if model.isEditing(daily) {
            DailyEditorView(model: model)
        } else {
            let done = model.isDone(daily)
            let streak = model.streak(daily)
            VStack(spacing: 10) {
                HStack(spacing: 6) {
                    Button {
                        model.check(daily)
                    } label: {
                        ItemsCheck(done: done, symbol: daily.barcode?.isEmpty == false ? "barcode.viewfinder" : nil)
                    }
                    .buttonStyle(.plain)
                    .disabled(!due)
                    .accessibilityLabel(checkLabel(daily, due: due, done: done))

                    Text(daily.emoji)
                        .font(.title3)
                        .frame(width: 32)
                        .accessibilityHidden(true)

                    Button {
                        model.startEditing(daily)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(daily.title)
                                    .font(.body)
                                    .strikethrough(done)
                                    .foregroundStyle(done ? AnyShapeStyle(Palette.textSecondary) : AnyShapeStyle(.primary))
                                    .lineLimit(2)
                                    .fixedSize(horizontal: false, vertical: true)
                                if streak > 0 { ItemsStreakBadge(streak: streak) }
                            }
                            ItemsTagLine {
                                if let time = daily.time {
                                    ItemsTag(text: DailiesText.time(time), systemImage: "clock")
                                }
                                if daily.isLocking {
                                    ItemsTag(text: daily.time.map { DailiesText.locksFrom(DailiesText.time($0)) } ?? DailiesText.locksAllDay, systemImage: "lock.fill", color: ItemsTheme.accent)
                                }
                                if daily.barcode?.isEmpty == false {
                                    ItemsTag(text: DailiesText.scanToCheck, systemImage: "barcode.viewfinder")
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(DailiesText.edit(daily.title))

                    ItemsRowMenu(label: ItemsMenuText.more(daily.title), actions: actions(daily))
                }
                Divider()
                ItemsWeekStrip(days: model.last7Days, today: model.today, color: ItemsTheme.accent) { model.mark(daily, on: $0) }
            }
            .itemsRowCard()
            .contextMenu { ItemsRowMenuItems(actions: actions(daily)) }
            .confirmationDialog(
                Text(DailiesText.deleteWarning),
                isPresented: Binding(
                    get: { model.deleteConfirmation?.id == daily.id },
                    set: { shown in if !shown, model.deleteConfirmation?.id == daily.id { model.cancelDelete() } }
                ),
                titleVisibility: .visible
            ) {
                Button(DailiesText.deleteConfirm, role: .destructive) { model.confirmDelete() }
                Button(DailiesText.cancel, role: .cancel) { model.cancelDelete() }
            }
            .opacity(due ? 1 : 0.5)
            .transition(.itemsRow(added: wasAdding))
        }
    }

    private func actions(_ daily: Daily) -> [ItemsRowAction] {
        [
            ItemsRowAction(id: "stats", title: ItemsMenuText.stats, systemImage: "chart.bar", accessibilityLabel: DailiesText.stats(daily.title)) { model.openStats(daily) },
            ItemsRowAction(id: "edit", title: ItemsMenuText.edit, systemImage: "pencil", accessibilityLabel: DailiesText.edit(daily.title)) { model.startEditing(daily) },
            ItemsRowAction(id: "delete", title: ItemsMenuText.delete, systemImage: "trash", accessibilityLabel: DailiesText.delete(daily.title), destructive: !model.deleteIsStrictBlocked(daily), accessibilityHint: model.deleteIsStrictBlocked(daily) ? DailiesText.strictDelete : nil) { model.requestDelete(daily) },
        ]
    }

    private func checkLabel(_ daily: Daily, due: Bool, done: Bool) -> String {
        if !due { return DailiesText.notDue(daily.title) }
        if done { return DailiesText.uncheck(daily.title) }
        if daily.barcode?.isEmpty == false { return DailiesText.scanToCheckOff(daily.title) }
        return DailiesText.checkOff(daily.title)
    }

    private var quickStart: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                ItemsSectionLabel(text: DailiesText.quickStart)
                Spacer()
                Button(DailiesText.hide) { model.hideQuickStart() }
                    .font(.caption.weight(.semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(Palette.textSecondary)
                    .accessibilityLabel(DailiesText.hideQuickStart)
            }
            if let template = model.quickStartNotice {
                ItemsLimitNotice(
                    text: DailiesText.limitQuickStart(ItemRules.freeLockingDailies),
                    withoutLockingLabel: model.templateWithoutLockingText(template),
                    seePremium: DailiesText.seePremium,
                    onWithoutLocking: { model.addTemplateWithoutLocking(template) },
                    onSeePremium: { model.seePremium() }
                )
            }
            ForEach(model.remainingTemplates) { template in
                ItemsTemplateRow(emoji: template.emoji, title: template.title, subtitle: template.subtitle, tint: nil) {
                    model.addTemplate(template)
                }
            }
        }
        .padding(.top, 8)
    }

    @ViewBuilder private var undoToast: some View {
        if let daily = model.pendingUndo {
            ItemsUndoToast(
                message: DailiesText.deleted(daily.title.isEmpty ? DailiesText.untitled : daily.title),
                undo: DailiesText.undo,
                label: DailiesText.undoLabel,
                onUndo: { model.undoDelete() },
                onDismiss: { model.dismissUndo() }
            )
        }
    }

    private func notificationPrompt(_ prompt: DailiesModel.NotificationPrompt) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            AppIcon.image("bell.fill")
                .foregroundStyle(ItemsTheme.accent)
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: 12).fill(ItemsTheme.accent.opacity(0.15)))
                .accessibilityHidden(true)
            Text(DailiesText.promptTitle).font(.title3.weight(.bold))
            Text(DailiesText.promptBody(prompt.title, DailiesText.time(prompt.time), appName))
                .font(.subheadline)
                .foregroundStyle(Palette.textSecondary)
            HStack(spacing: 8) {
                Button(DailiesText.notNow) { model.dismissNotificationPrompt() }
                    .secondaryButtonStyle()
                    .frame(maxWidth: .infinity)
                Button(DailiesText.remindMe) { model.enableReminders() }
                    .prominentButtonStyle()
                    .frame(maxWidth: .infinity)
            }
            .controlSize(.large)
        }
        .padding(24)
        .presentationDetents([.medium])
    }
}

struct DailyEditorView: View {
    let model: DailiesModel
    @FocusState private var titleFocused: Bool

    var body: some View {
        if let editor = model.editor {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(editor.isEditing ? DailiesText.editTitle : DailiesText.newTitle)
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Button { model.cancelEditing() } label: { AppIcon.image("xmark") }
                        .buttonStyle(.plain)
                        .foregroundStyle(Palette.textSecondary)
                        .accessibilityLabel(DailiesText.cancel)
                }
                HStack(spacing: 8) {
                    Text(editor.emoji)
                        .font(.title2)
                        .frame(width: 44, height: 44)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.control))
                    TextField(DailiesText.placeholder, text: Binding(get: { model.editor?.title ?? "" }, set: { model.setTitle($0) }))
                        .focused($titleFocused)
                        .submitLabel(.done)
                        .onSubmit { model.submitEditor() }
                        .padding(.horizontal, 10)
                        .frame(minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.control))
                }
                ItemsEmojiGrid(label: DailiesText.emoji, emojis: DailiesText.presetEmojis, selected: editor.emoji) { model.setEmoji($0) }
                ItemsWeekdayPicker(label: DailiesText.repeatOn, selected: editor.targetDays, color: ItemsTheme.accent) { model.toggleDay($0) }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(DailiesText.atASetTime).font(.subheadline.weight(.medium))
                        Text(editor.useTime ? DailiesText.dueFromTime : DailiesText.dueAnyTime)
                            .font(.caption)
                            .foregroundStyle(Palette.textSecondary)
                    }
                    Spacer()
                    if editor.useTime {
                        DatePicker("", selection: timeBinding, displayedComponents: .hourAndMinute)
                            .labelsHidden()
                            .environment(\.locale, DailiesText.locale)
                    }
                    Toggle(DailiesText.toggleSetTime, isOn: Binding(get: { model.editor?.useTime ?? false }, set: { model.setUseTime($0) }))
                        .labelsHidden()
                }

                Button { model.toggleLocking() } label: {
                    Label(lockingText(editor), icon: "lock.fill")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .foregroundStyle(editor.isLocking ? AnyShapeStyle(ItemsTheme.danger) : AnyShapeStyle(Palette.textSecondary))
                        .background(RoundedRectangle(cornerRadius: 12).fill(editor.isLocking ? ItemsTheme.danger.opacity(0.15) : Palette.control))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(editor.isLocking ? .isSelected : [])

                if editor.limitNotice && editor.isLocking {
                    ItemsLimitNotice(
                        text: DailiesText.limitForm(ItemRules.freeLockingDailies),
                        withoutLockingLabel: model.withoutLockingText,
                        seePremium: DailiesText.seePremium,
                        onWithoutLocking: { model.saveWithoutLocking() },
                        onSeePremium: { model.seePremium() }
                    )
                }

                if let barcode = editor.barcode {
                    HStack {
                        Label(DailiesText.barcodeRegistered(String(barcode.suffix(6))), icon: "barcode.viewfinder")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                        Spacer()
                        Button { model.removeBarcode() } label: { AppIcon.image("xmark") }
                            .buttonStyle(.plain)
                            .accessibilityLabel(DailiesText.removeBarcode)
                    }
                    .foregroundStyle(ItemsTheme.barcode)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 12).fill(ItemsTheme.barcode.opacity(0.12)))
                } else {
                    Button { model.registerBarcode() } label: {
                        Label(DailiesText.requireBarcode, icon: "barcode.viewfinder")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .foregroundStyle(Palette.textSecondary)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Palette.control))
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 8) {
                    Button(DailiesText.cancel) { model.cancelEditing() }
                        .secondaryButtonStyle()
                        .frame(maxWidth: .infinity)
                    Button(editor.isEditing ? DailiesText.save : DailiesText.add) { model.submitEditor() }
                        .prominentButtonStyle()
                        .frame(maxWidth: .infinity)
                        .disabled(!model.canSubmit)
                }
                .controlSize(.large)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.card))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(ItemsTheme.accent.opacity(0.3)))
            .onAppear { titleFocused = !editor.isEditing }
        }
    }

    private func lockingText(_ editor: DailiesModel.Editor) -> String {
        guard editor.isLocking else { return DailiesText.makeLocking }
        return editor.useTime ? DailiesText.lockingFrom(DailiesText.time(editor.time)) : DailiesText.lockingAllDay
    }

    private var timeBinding: Binding<Date> {
        Binding(
            get: {
                let parts = (model.editor?.time ?? "21:00").split(separator: ":").compactMap { Int($0) }
                return Calendar.current.date(bySettingHour: parts.first ?? 21, minute: parts.count > 1 ? parts[1] : 0, second: 0, of: Date()) ?? Date()
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                model.setTime(String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0))
            }
        )
    }
}

public enum StreakSavedText {
    static let noneLeft = String(localized: "freezes.note.none_left", defaultValue: "no freezes left this month")
    static func left(_ freezesLeft: Int) -> String {
        String(localized: "freezes.note.left", defaultValue: "\(freezesLeft) freezes left this month")
    }
    static func leftOne(_ freezesLeft: Int) -> String {
        String(localized: "freezes.note.left_one", defaultValue: "\(freezesLeft) freeze left this month")
    }
    static let savedOne = String(localized: "freezes.note.saved_one", defaultValue: "Streak saved")
    static func keptOne(_ left: String) -> String {
        String(localized: "freezes.note.kept_one", defaultValue: "A freeze kept it going (\(left)).")
    }
    static func saved(_ count: Int) -> String {
        String(localized: "freezes.note.saved", defaultValue: "\(count) streaks saved")
    }
    static func kept(_ count: Int, _ left: String) -> String {
        String(localized: "freezes.note.kept", defaultValue: "\(count) freezes kept them going (\(left)).")
    }

    static func isOne(_ count: Int) -> Bool {
        count == 1 || (count == 0 && DailiesText.locale.language.languageCode?.identifier == "fr")
    }

    public static func note(count: Int, freezesLeft: Int) -> (title: String, body: String) {
        let left = freezesLeft == 0 ? noneLeft : (isOne(freezesLeft) ? leftOne(freezesLeft) : self.left(freezesLeft))
        if count == 1 { return (savedOne, keptOne(left)) }
        return (saved(count), kept(count, left))
    }
}

public enum StarterText {
    public static let title = String(localized: "starter.title", defaultValue: "Build your routine")
    public static let body = String(localized: "starter.body", defaultValue: "A few quick questions. Tap the ones that sound like you, tweak the times, and they become your dailies. You can change everything later.")
    public static let lockingNeedsPremium = String(localized: "starter.row.locking_needs_premium", defaultValue: "Locking needs Premium")
    public static func locksAppsFrom(_ time: String) -> String {
        String(localized: "starter.row.locks_from", defaultValue: "Locks apps from \(time)")
    }
    public static func timeFor(_ title: String) -> String {
        String(localized: "starter.row.time_for", defaultValue: "Time for \(title)")
    }
    public static let pickOne = String(localized: "starter.add.none", defaultValue: "Pick at least one")
    static func addMany(_ size: Int) -> String {
        String(localized: "starter.add.many", defaultValue: "Add \(size) dailies")
    }
    static func addOne(_ size: Int) -> String {
        String(localized: "starter.add.one", defaultValue: "Add \(size) daily")
    }
    public static func add(_ size: Int) -> String {
        size == 0 ? pickOne : (StreakSavedText.isOne(size) ? addOne(size) : addMany(size))
    }
    public static let skip = String(localized: "starter.skip", defaultValue: "Skip for now")

    static let brushQuestion = String(localized: "starter.q.brush", defaultValue: "Brush your teeth before bed?")
    static let morningQuestion = String(localized: "starter.q.morning", defaultValue: "A morning routine before you check your phone?")
    static let bedQuestion = String(localized: "starter.q.bed", defaultValue: "Make your bed in the morning?")
    static let vitaminsQuestion = String(localized: "starter.q.vitamins", defaultValue: "Vitamins or meds to take?")
    static let moveQuestion = String(localized: "starter.q.move", defaultValue: "Move your body during the day?")
    static let tidyQuestion = String(localized: "starter.q.tidy", defaultValue: "A quick 10-minute tidy-up?")
    static let readQuestion = String(localized: "starter.q.read", defaultValue: "Read before sleep?")
    static let morningRoutine = String(localized: "starter.title.morning_routine", defaultValue: "Morning routine")
    static let makeTheBed = String(localized: "starter.title.make_the_bed", defaultValue: "Make the bed")
    static let exercise = String(localized: "starter.title.exercise", defaultValue: "Exercise")
    static let tidyUp = String(localized: "starter.title.tidy_up", defaultValue: "Tidy up")
    static let everyNight = String(localized: "starter.schedule.every_night", defaultValue: "Every night")
    static let everyMorning = String(localized: "starter.schedule.every_morning", defaultValue: "Every morning")
    static let everyEvening = String(localized: "starter.schedule.every_evening", defaultValue: "Every evening")

    public static var questions: [StarterQuestionText] {
        let all = [0, 1, 2, 3, 4, 5, 6], weekdays = [1, 2, 3, 4, 5]
        return [
            StarterQuestionText(emoji: "🪥", question: brushQuestion, title: DailiesText.brushTeeth, schedule: everyNight, targetDays: all, time: "21:30", isLocking: true, preselected: true),
            StarterQuestionText(emoji: "🚿", question: morningQuestion, title: morningRoutine, schedule: everyMorning, targetDays: all, time: "07:30", isLocking: true),
            StarterQuestionText(emoji: "🛏️", question: bedQuestion, title: makeTheBed, schedule: everyMorning, targetDays: all, time: "08:00", isLocking: false),
            StarterQuestionText(emoji: "💊", question: vitaminsQuestion, title: DailiesText.takeVitamins, schedule: everyMorning, targetDays: all, time: "09:00", isLocking: false),
            StarterQuestionText(emoji: "🏃", question: moveQuestion, title: exercise, schedule: DailiesText.weekdays, targetDays: weekdays, time: "17:30", isLocking: false),
            StarterQuestionText(emoji: "🧹", question: tidyQuestion, title: tidyUp, schedule: everyEvening, targetDays: all, time: "19:00", isLocking: false),
            StarterQuestionText(emoji: "📖", question: readQuestion, title: DailiesText.readBeforeBed, schedule: everyNight, targetDays: all, time: "22:00", isLocking: true),
        ]
    }
}
