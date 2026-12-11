import SwiftUI

// The native Dailies tab (roadmap P3-02): the layout of DailiesView.tsx over
// `DailiesModel`. Formatting, layout and animation only: every decision and
// every write is the model's. In the kit, not the App target, so it needs no
// project file entry; it imports SwiftUI and nothing of Capacitor or Screen
// Time. The App target hosts it in the shell (see the PR's Handoff).
//
// The copy is P2-07's String Catalog, in the App's bundle (`Bundle.main`, which
// a localized string reads when no bundle is named): the
// English is the web layer's text, verbatim, and the other languages are the
// web layer's translations; scripts/sync-native-strings.mjs holds the catalog
// to both (scripts/native-strings/dailies.json).

// MARK: - Copy

/// The Dailies and Habits screens' copy, by catalog key. A `\(name)` in an English text is the web layer's `{name}`.
public enum DailiesText {
    /// The locale of the app's strings (`TasksFormat.appLocale`): dates and numbers in the language of the text around them.
    public static let locale: Locale = TasksFormat.appLocale

    /// The weekdays' narrow names, Sunday first (`weekdayLabels('narrow')`).
    public static let weekdayLetters: [String] = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        return calendar.veryShortStandaloneWeekdaySymbols
    }()

    static func time(_ time: String) -> String { ItemsFormat.time(time, locale: locale) }
    static func percent(_ percent: Int) -> String { TasksFormat.percent(percent, locale: locale) }

    // Header
    static let title = String(localized: "dailies.title", defaultValue: "Dailies")
    static let subtitleEmpty = String(localized: "dailies.subtitle.empty", defaultValue: "Repeating routines, on the days you choose")
    static func subtitle(_ doneCount: Int, _ length: Int, _ pct: String) -> String {
        String(localized: "dailies.subtitle.count", defaultValue: "\(doneCount) of \(length) done today · \(pct)")
    }

    // Empty state and sections
    static let emptyTitle = String(localized: "dailies.empty.title", defaultValue: "No dailies yet")
    static let emptyBody = String(localized: "dailies.empty.body", defaultValue: "Routines that can lock your apps until done. Add a time, or require a barcode scan as proof. For plain streaks with no blocking, try Habits instead.")
    static let notScheduled = String(localized: "dailies.section.not_scheduled", defaultValue: "Not scheduled today")
    static let quickStart = String(localized: "dailies.quick_start.title", defaultValue: "Quick start")
    static let hide = String(localized: "dailies.quick_start.hide", defaultValue: "Hide")
    static let hideQuickStart = String(localized: "dailies.quick_start.hide_label", defaultValue: "Hide quick start suggestions")
    static let add = String(localized: "dailies.add", defaultValue: "Add Daily")

    // Rows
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

    // The editor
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

    /// The limit's way out in the editor's own words, for `DailiesModel(withoutLockingLabel:)`.
    public static func withoutLockingLabel(editing: Bool) -> String {
        editing ? saveWithoutLocking : addWithoutLocking
    }

    /// A suggestion's way out, for `DailiesModel(templateWithoutLockingLabel:)`.
    public static func templateWithoutLocking(_ title: String) -> String {
        String(localized: "dailies.quick_start.without_locking", defaultValue: "Add \"\(title)\" without locking")
    }

    // The scanner, for the App target's `DailiesScanner`
    public static let registerBarcode = String(localized: "dailies.scanner.register_title", defaultValue: "Register a barcode")
    public static let registerBarcodeBody = String(localized: "dailies.scanner.register_body", defaultValue: "Scan the barcode on the item tied to this routine, such as toothpaste, detergent, or anything else with a code.")
    public static func verify(_ title: String) -> String {
        String(localized: "dailies.scanner.verify_title", defaultValue: "Verify: \(title)")
    }
    public static let verifyBody = String(localized: "dailies.scanner.verify_body", defaultValue: "Scan the registered barcode to prove you're there, then it checks off.")

    // The notification prompt
    static let promptTitle = String(localized: "dailies.prompt.title", defaultValue: "Get a heads-up?")
    static func promptBody(_ title: String, _ value: String, _ appName: String) -> String {
        String(localized: "dailies.prompt.body", defaultValue: "\"\(title)\" locks your apps at \(value). \(appName) can nudge you 15 minutes before, so it isn't a surprise.")
    }
    static let notNow = String(localized: "dailies.prompt.not_now", defaultValue: "Not now")
    static let remindMe = String(localized: "dailies.prompt.remind_me", defaultValue: "Remind me")

    // Alerts, delete and undo: the Tasks screen's sentences
    static let strictTitle = String(localized: "tasks.alert.strict_title", defaultValue: "Strict Mode")
    static let errorTitle = String(localized: "tasks.alert.error_title", defaultValue: "Something went wrong")
    static let strictDelete = String(localized: "tasks.alert.strict_delete", defaultValue: "Strict Mode is active. You can't delete a locking item until your tasks are done or until midnight.")
    static let strictRemoveLocking = String(localized: "tasks.alert.strict_remove_locking", defaultValue: "Strict Mode is active. You can't remove the locking flag until your tasks are done.")
    static let couldNotSave = String(localized: "onboarding.first_item.failed", defaultValue: "That couldn't be saved. Please try again.")
    /// The alert for a list this build cannot read (`SaveRefusal`): the Tasks screen's sentences, from its catalog entry. The Habits screen and the routine builder show the same.
    public static let listNotReadable = String(localized: "save.list_unreadable.message", defaultValue: "One item in this list is in a format this version can't read, so the list can't be changed. Import a backup, or reset the app data in Settings.")
    public static let openSettings = String(localized: "save.list_unreadable.open_settings", defaultValue: "Open Settings")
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

    // The quick-start suggestions (`DAILY_TEMPLATES`)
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

    /// `DAILY_TEMPLATES`, in the user's language, for `DailiesModel(templates:)`.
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

    /// `PRESET_EMOJIS` of DailiesView.tsx.
    static let presetEmojis = ["🪥", "🧺", "🍽️", "💊", "🚿", "🐕", "🛏️", "🌱", "📖", "🏃", "🧹", "🎯"]
}

/// The web screens' palette (DailiesView.tsx, HabitsView.tsx), from the one palette (P3-10). A habit's own colour (`color(hex:)`) is the user's and the same in both modes.
enum ItemsTheme {
    static let accent = Palette.accent
    static let danger = Palette.danger
    static let streak = Palette.streak
    static let time = Palette.sky
    static let barcode = Palette.done
    static let frozen = Palette.sky

    /// `#RRGGBB`; the accent for anything else.
    static func color(hex: String) -> Color {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return accent }
        return Color(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }
}

// MARK: - The screen

/// The Dailies tab. `appName` is the app's display name (`AppBrand.displayName` in the App target), for the notification prompt.
public struct DailiesScreen: View {
    let model: DailiesModel
    let appName: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(model: DailiesModel, appName: String) {
        self.model = model
        self.appName = appName
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                header
                if model.showsEmptyState {
                    ItemsEmptyState(symbol: "🔁", title: DailiesText.emptyTitle, body: DailiesText.emptyBody)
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
                }
                if model.editor == nil {
                    ItemsAddButton(title: DailiesText.add) { model.startAdding() }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .tint(ItemsTheme.accent)
        .overlay(alignment: .bottom) { undoToast }
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: model.pendingUndo)
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: model.editor)
        .alert(
            Text(model.alert.map(alertTitle) ?? ""),
            isPresented: Binding(get: { model.alert != nil }, set: { if !$0 { model.dismissAlert() } }),
            presenting: model.alert,
            actions: { alert in
                // The one refusal with a way out on this device: Settings, where a backup is imported or the app data is reset.
                if alert == .listNotReadable {
                    Button(DailiesText.openSettings) { model.openSettings() }
                }
            },
            message: { Text(alertMessage($0)) }
        )
        .confirmationDialog(
            Text(DailiesText.deleteWarning),
            isPresented: Binding(get: { model.deleteConfirmation != nil }, set: { if !$0 { model.cancelDelete() } }),
            titleVisibility: .visible,
            presenting: model.deleteConfirmation
        ) { _ in
            Button(DailiesText.deleteConfirm, role: .destructive) { model.confirmDelete() }
            Button(DailiesText.cancel, role: .cancel) { model.cancelDelete() }
        } message: { _ in
            EmptyView()
        }
        .sheet(isPresented: Binding(get: { model.notificationPrompt != nil }, set: { if !$0 { model.dismissNotificationPrompt() } })) {
            if let prompt = model.notificationPrompt {
                notificationPrompt(prompt)
            }
        }
        // A row's stats (P3-03): native from P3-03 on, no longer the web's sheet.
        .sheet(item: Binding(get: { model.stats }, set: { if $0 == nil { model.closeStats() } })) { stats in
            ItemStatsSheet(model: stats) { model.closeStats() }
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

    // MARK: Header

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

    // MARK: Rows

    @ViewBuilder
    private func row(_ daily: Daily, due: Bool) -> some View {
        if model.isEditing(daily) {
            DailyEditorView(model: model)
        } else {
            let done = model.isDone(daily)
            let streak = model.streak(daily)
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Button {
                        model.check(daily)
                    } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10)
                                .fill(done ? ItemsTheme.accent : Color(.tertiarySystemFill))
                            if done {
                                Image(systemName: "checkmark").font(.subheadline.weight(.bold)).foregroundStyle(Palette.onAccent)
                            } else if daily.barcode?.isEmpty == false {
                                Image(systemName: "barcode.viewfinder").foregroundStyle(Palette.textSecondary)
                            } else {
                                Image(systemName: "circle").foregroundStyle(Palette.textTertiary)
                            }
                        }
                        .frame(width: 36, height: 36)
                    }
                    .buttonStyle(.plain)
                    .disabled(!due)
                    .accessibilityLabel(checkLabel(daily, due: due, done: done))

                    Text(daily.emoji)
                        .font(.title2)
                        .frame(width: 44, height: 44)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color(.tertiarySystemFill)))
                        .accessibilityHidden(true)

                    Button {
                        model.startEditing(daily)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(daily.title)
                                    .font(.subheadline.weight(.semibold))
                                    .strikethrough(done)
                                    .foregroundStyle(done ? .secondary : .primary)
                                    .lineLimit(2)
                                    .fixedSize(horizontal: false, vertical: true)
                                if streak > 0 { ItemsStreakBadge(streak: streak) }
                            }
                            ItemsTagLine {
                                if let time = daily.time {
                                    ItemsTag(text: DailiesText.time(time), systemImage: "clock", color: ItemsTheme.time)
                                }
                                if daily.isLocking {
                                    ItemsTag(text: daily.time.map { DailiesText.locksFrom(DailiesText.time($0)) } ?? DailiesText.locksAllDay, systemImage: "lock.fill", color: ItemsTheme.danger)
                                }
                                if daily.barcode?.isEmpty == false {
                                    ItemsTag(text: DailiesText.scanToCheck, systemImage: "barcode.viewfinder", color: ItemsTheme.barcode)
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
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 16).fill(Palette.card))
            .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 16))
            .contextMenu { ItemsRowMenuItems(actions: actions(daily)) }
            .opacity(due ? 1 : 0.5)
        }
    }

    /// The row's ⋯ menu. Delete stays in it under Strict Mode: the tap says why it is refused.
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

    // MARK: Quick start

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

    // MARK: Undo and the prompt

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
            Image(systemName: "bell.fill")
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
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity)
                Button(DailiesText.remindMe) { model.enableReminders() }
                    .buttonStyle(.borderedProminent)
                    .frame(maxWidth: .infinity)
            }
            .controlSize(.large)
        }
        .padding(24)
        .presentationDetents([.medium])
    }
}

// MARK: - The editor

/// The add form at the end of the list, or the edit form in place of its row.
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
                    Button { model.cancelEditing() } label: { Image(systemName: "xmark") }
                        .buttonStyle(.plain)
                        .foregroundStyle(Palette.textSecondary)
                        .accessibilityLabel(DailiesText.cancel)
                }
                HStack(spacing: 8) {
                    Text(editor.emoji)
                        .font(.title2)
                        .frame(width: 44, height: 44)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.tertiarySystemFill)))
                    TextField(DailiesText.placeholder, text: Binding(get: { model.editor?.title ?? "" }, set: { model.setTitle($0) }))
                        .focused($titleFocused)
                        .submitLabel(.done)
                        .onSubmit { model.submitEditor() }
                        .padding(.horizontal, 10)
                        // The field grows with the text size, so a large title is never clipped (the final audit's F19).
                        .frame(minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.tertiarySystemFill)))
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
                    Label(lockingText(editor), systemImage: "lock.fill")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .foregroundStyle(editor.isLocking ? ItemsTheme.danger : .secondary)
                        .background(RoundedRectangle(cornerRadius: 12).fill(editor.isLocking ? ItemsTheme.danger.opacity(0.15) : Color(.tertiarySystemFill)))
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
                        Label(DailiesText.barcodeRegistered(String(barcode.suffix(6))), systemImage: "barcode.viewfinder")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                        Spacer()
                        Button { model.removeBarcode() } label: { Image(systemName: "xmark") }
                            .buttonStyle(.plain)
                            .accessibilityLabel(DailiesText.removeBarcode)
                    }
                    .foregroundStyle(ItemsTheme.barcode)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 12).fill(ItemsTheme.barcode.opacity(0.12)))
                } else {
                    Button { model.registerBarcode() } label: {
                        Label(DailiesText.requireBarcode, systemImage: "barcode.viewfinder")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .foregroundStyle(Palette.textSecondary)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color(.tertiarySystemFill)))
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 8) {
                    Button(DailiesText.cancel) { model.cancelEditing() }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                    Button(editor.isEditing ? DailiesText.save : DailiesText.add) { model.submitEditor() }
                        .buttonStyle(.borderedProminent)
                        .frame(maxWidth: .infinity)
                        .disabled(!model.canSubmit)
                }
                .controlSize(.large)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 16).fill(Palette.card))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(ItemsTheme.accent.opacity(0.3)))
            .onAppear { titleFocused = !editor.isEditing }
        }
    }

    private func lockingText(_ editor: DailiesModel.Editor) -> String {
        guard editor.isLocking else { return DailiesText.makeLocking }
        return editor.useTime ? DailiesText.lockingFrom(DailiesText.time(editor.time)) : DailiesText.lockingAllDay
    }

    /// The editor's `HH:MM` as the picker's date (today, in the device's time zone) and back.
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

// MARK: - The "streak saved" note and the routine builder's copy

/// `describeAutoFreezes`: the note for a day's automatic freezes, one for the whole batch, for the App target to show once when `FreezeDriver.Outcome.announces`.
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

    /// The `.one` plural category as `Intl.PluralRules` gives it for the app's languages: 1, and in French also 0.
    static func isOne(_ count: Int) -> Bool {
        count == 1 || (count == 0 && DailiesText.locale.language.languageCode?.identifier == "fr")
    }

    /// The note's title and body for `count` freezes applied, with `freezesLeft` left.
    public static func note(count: Int, freezesLeft: Int) -> (title: String, body: String) {
        let left = freezesLeft == 0 ? noneLeft : (isOne(freezesLeft) ? leftOne(freezesLeft) : self.left(freezesLeft))
        if count == 1 { return (savedOne, keptOne(left)) }
        return (saved(count), kept(count, left))
    }
}

/// The routine builder's copy (StarterSetup.tsx, `STARTER_QUESTIONS`).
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
    /// The add button for `size` selected rows.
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

    /// `STARTER_QUESTIONS`, in their order (it matters under the free plan: locking rows keep their lock in list order).
    public static var questions: [StarterQuestionText] {
        let all = [0, 1, 2, 3, 4, 5, 6], weekdays = [1, 2, 3, 4, 5]
        return [
            StarterQuestionText(emoji: "🪥", question: brushQuestion, title: DailiesText.brushTeeth, schedule: everyNight, targetDays: all, time: "21:30", isLocking: true, preselected: true),
            StarterQuestionText(emoji: "🚿", question: morningQuestion, title: morningRoutine, schedule: everyMorning, targetDays: all, time: "07:30", isLocking: true),
            StarterQuestionText(emoji: "🛏️", question: bedQuestion, title: makeTheBed, schedule: everyMorning, targetDays: all, time: "08:00", isLocking: false),
            StarterQuestionText(emoji: "💊", question: vitaminsQuestion, title: DailiesText.takeVitamins, schedule: everyMorning, targetDays: all, time: "09:00", isLocking: false),
            StarterQuestionText(emoji: "🏃", question: moveQuestion, title: exercise, schedule: HabitsText.weekdays, targetDays: weekdays, time: "17:30", isLocking: false),
            StarterQuestionText(emoji: "🧹", question: tidyQuestion, title: tidyUp, schedule: everyEvening, targetDays: all, time: "19:00", isLocking: false),
            StarterQuestionText(emoji: "📖", question: readQuestion, title: DailiesText.readBeforeBed, schedule: everyNight, targetDays: all, time: "22:00", isLocking: true),
        ]
    }
}
