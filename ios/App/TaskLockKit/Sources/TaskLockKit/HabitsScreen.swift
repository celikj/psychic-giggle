import SwiftUI

// The native Habits tab (roadmap P3-02): the layout of HabitsView.tsx over
// `HabitsModel`, and the small views the Dailies and Habits screens share.
// Formatting, layout and animation only. In the kit, as DailiesScreen.swift.

// MARK: - Copy

public enum HabitsText {
    static let title = String(localized: "habits.title", defaultValue: "Habits")
    static func subtitle(_ totalDone: Int, _ length: Int, _ overallPct: String) -> String {
        String(localized: "habits.subtitle", defaultValue: "\(totalDone) of \(length) done today · \(overallPct)")
    }
    static let emptyTitle = String(localized: "habits.empty.title", defaultValue: "No habits yet")
    static let emptyBody = String(localized: "habits.empty.body", defaultValue: "Simple streak tracking, with no times and no app blocking. Need something that can lock your apps too? Try Dailies instead.")
    static func edit(_ title: String) -> String {
        String(localized: "habits.row.edit", defaultValue: "Edit habit \"\(title)\"")
    }
    static func bestStreak(_ longest: Int) -> String {
        String(localized: "habits.row.best_streak", defaultValue: "Best streak: \(longest) days")
    }
    static func bestStreakOne(_ longest: Int) -> String {
        String(localized: "habits.row.best_streak_one", defaultValue: "Best streak: \(longest) day")
    }
    /// `pluralMessage('best.streak.day', …)`: the `.one` form where the language's plural rules say "one" (1; in French also 0).
    static func best(_ longest: Int) -> String {
        let french = DailiesText.locale.language.languageCode?.identifier == "fr"
        return longest == 1 || (french && longest == 0) ? bestStreakOne(longest) : bestStreak(longest)
    }
    static func delete(_ title: String) -> String {
        String(localized: "habits.row.delete", defaultValue: "Delete habit \"\(title)\"")
    }
    static let editTitle = String(localized: "habits.editor.edit_title", defaultValue: "Edit Habit")
    static let newTitle = String(localized: "habits.editor.new_title", defaultValue: "New Habit")
    static let placeholder = String(localized: "habits.editor.placeholder", defaultValue: "Habit name...")
    static let color = String(localized: "habits.editor.color", defaultValue: "Color")
    static let targetDays = String(localized: "habits.editor.target_days", defaultValue: "Target Days")
    static let add = String(localized: "habits.add", defaultValue: "Add Habit")

    // The quick-start suggestions (`HABIT_TEMPLATES`)
    static let morningWorkout = String(localized: "habits.template.morning_workout", defaultValue: "Morning workout")
    static let meditate = String(localized: "habits.template.meditate", defaultValue: "Meditate")
    static let drinkWater = String(localized: "habits.template.drink_water", defaultValue: "Drink water")
    static let noSocialMedia = String(localized: "habits.template.no_social_media", defaultValue: "No social media")
    static let weekdays = String(localized: "habits.template.weekdays", defaultValue: "Weekdays")

    /// `HABIT_TEMPLATES`, in the user's language, for `HabitsModel(templates:)`.
    public static var templates: [HabitTemplate] {
        let everyDay = [0, 1, 2, 3, 4, 5, 6], weekdayList = [1, 2, 3, 4, 5]
        return [
            HabitTemplate(emoji: "💪", title: morningWorkout, subtitle: weekdays, color: "#FF6B35", targetDays: weekdayList),
            HabitTemplate(emoji: "🧘", title: meditate, subtitle: DailiesText.everyDay, color: "#A78BFA", targetDays: everyDay),
            HabitTemplate(emoji: "💧", title: drinkWater, subtitle: DailiesText.everyDay, color: "#4F9EF8", targetDays: everyDay),
            HabitTemplate(emoji: "📵", title: noSocialMedia, subtitle: weekdays, color: "#34D399", targetDays: weekdayList),
        ]
    }
}

// MARK: - The screen

public struct HabitsScreen: View {
    let model: HabitsModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(model: HabitsModel) {
        self.model = model
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(HabitsText.title)
                        .font(.largeTitle.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                    Text(HabitsText.subtitle(model.doneCount, model.habits.count, DailiesText.percent(model.percentDone)))
                        .font(.subheadline)
                        .foregroundStyle(Palette.textSecondary)
                    ItemsProgressBar(percent: model.percentDone)
                        .padding(.top, 8)
                }
                .padding(.vertical, 8)

                if model.showsEmptyState {
                    ItemsEmptyState(symbol: "🌱", title: HabitsText.emptyTitle, body: HabitsText.emptyBody)
                }
                ForEach(model.habits, id: \.id) { habit in
                    if model.isEditing(habit) {
                        HabitEditorView(model: model)
                    } else {
                        row(habit)
                    }
                }
                if model.showsQuickStart {
                    HStack {
                        ItemsSectionLabel(text: DailiesText.quickStart)
                        Spacer()
                        Button(DailiesText.hide) { model.hideQuickStart() }
                            .font(.caption.weight(.semibold))
                            .textCase(.uppercase)
                            .foregroundStyle(Palette.textSecondary)
                            .accessibilityLabel(DailiesText.hideQuickStart)
                    }
                    .padding(.top, 8)
                    ForEach(model.remainingTemplates) { template in
                        ItemsTemplateRow(emoji: template.emoji, title: template.title, subtitle: template.subtitle, tint: ItemsTheme.color(hex: template.color)) {
                            model.addTemplate(template)
                        }
                    }
                }
                if let editor = model.editor, !editor.isEditing {
                    HabitEditorView(model: model)
                }
                if model.editor == nil {
                    ItemsAddButton(title: HabitsText.add) { model.startAdding() }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .tint(ItemsTheme.accent)
        .overlay(alignment: .bottom) {
            if let habit = model.pendingUndo {
                ItemsUndoToast(
                    message: DailiesText.deleted(habit.title.isEmpty ? DailiesText.untitled : habit.title),
                    undo: DailiesText.undo,
                    label: DailiesText.undoLabel,
                    onUndo: { model.undoDelete() },
                    onDismiss: { model.dismissUndo() }
                )
            }
        }
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: model.pendingUndo)
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: model.editor)
        .alert(
            Text(DailiesText.errorTitle),
            isPresented: Binding(get: { model.alert != nil }, set: { if !$0 { model.dismissAlert() } }),
            presenting: model.alert,
            actions: { alert in
                // The one refusal with a way out on this device: Settings, where a backup is imported or the app data is reset.
                if alert == .listNotReadable {
                    Button(DailiesText.openSettings) { model.openSettings() }
                }
            },
            message: { alert in
                Text(alert == .listNotReadable ? DailiesText.listNotReadable : DailiesText.couldNotSave)
            }
        )
        // A row's stats (P3-03): native from P3-03 on, no longer the web's sheet.
        .sheet(item: Binding(get: { model.stats }, set: { if $0 == nil { model.closeStats() } })) { stats in
            ItemStatsSheet(model: stats) { model.closeStats() }
        }
        .onAppear { model.checkTheTime() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            model.checkTheTime()
        }
    }

    private func row(_ habit: Habit) -> some View {
        let color = ItemsTheme.color(hex: habit.color)
        let done = model.isDone(habit)
        let streak = model.streak(habit)
        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                Text(habit.emoji)
                    .font(.title3)
                    .frame(width: 32)
                    .accessibilityHidden(true)
                Button {
                    model.startEditing(habit)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(habit.title)
                                .font(.body)
                                .foregroundStyle(.primary)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                            if streak > 0 { ItemsStreakBadge(streak: streak) }
                        }
                        Text(HabitsText.best(model.longestStreak(habit)))
                            .font(.footnote)
                            .foregroundStyle(Palette.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(HabitsText.edit(habit.title))

                Button {
                    model.toggle(habit)
                } label: {
                    ItemsCheck(done: done, color: color)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(done ? DailiesText.uncheck(habit.title) : DailiesText.checkOff(habit.title))

                ItemsRowMenu(label: ItemsMenuText.more(habit.title), actions: actions(habit))
            }
            Divider()
            ItemsWeekStrip(days: model.last7Days, today: model.today, color: color) { model.mark(habit, on: $0) }
        }
        .itemsRowCard()
        .contextMenu { ItemsRowMenuItems(actions: actions(habit)) }
    }

    private func actions(_ habit: Habit) -> [ItemsRowAction] {
        [
            ItemsRowAction(id: "stats", title: ItemsMenuText.stats, systemImage: "chart.bar", accessibilityLabel: DailiesText.stats(habit.title)) { model.openStats(habit) },
            ItemsRowAction(id: "edit", title: ItemsMenuText.edit, systemImage: "pencil", accessibilityLabel: HabitsText.edit(habit.title)) { model.startEditing(habit) },
            ItemsRowAction(id: "delete", title: ItemsMenuText.delete, systemImage: "trash", accessibilityLabel: HabitsText.delete(habit.title), destructive: true) { model.delete(habit) },
        ]
    }
}

struct HabitEditorView: View {
    let model: HabitsModel
    @FocusState private var titleFocused: Bool

    var body: some View {
        if let editor = model.editor {
            let color = ItemsTheme.color(hex: editor.color)
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(editor.isEditing ? HabitsText.editTitle : HabitsText.newTitle)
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
                    TextField(HabitsText.placeholder, text: Binding(get: { model.editor?.title ?? "" }, set: { model.setTitle($0) }))
                        .focused($titleFocused)
                        .submitLabel(.done)
                        .onSubmit { model.submitEditor() }
                        .padding(.horizontal, 10)
                        // The field grows with the text size, so a large title is never clipped (the final audit's F19).
                        .frame(minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.tertiarySystemFill)))
                }
                ItemsEmojiGrid(label: DailiesText.emoji, emojis: HabitsModel.presetEmojis, selected: editor.emoji) { model.setEmoji($0) }
                VStack(alignment: .leading, spacing: 8) {
                    ItemsSectionLabel(text: HabitsText.color)
                    HStack(spacing: 10) {
                        ForEach(HabitsModel.presetColors, id: \.self) { hex in
                            Button { model.setColor(hex) } label: {
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(ItemsTheme.color(hex: hex))
                                    .frame(width: 32, height: 32)
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(editor.color == hex ? 0.6 : 0), lineWidth: 2))
                                    .scaleEffect(editor.color == hex ? 1.15 : 1)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(hex)
                            .accessibilityAddTraits(editor.color == hex ? .isSelected : [])
                        }
                    }
                }
                ItemsWeekdayPicker(label: HabitsText.targetDays, selected: editor.targetDays, color: color) { model.toggleDay($0) }
                HStack(spacing: 8) {
                    Button(DailiesText.cancel) { model.cancelEditing() }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                    Button(editor.isEditing ? DailiesText.save : HabitsText.add) { model.submitEditor() }
                        .buttonStyle(.borderedProminent)
                        .tint(color)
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
}

// MARK: - Shared pieces

struct ItemsSectionLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Palette.textSecondary)
            .padding(.top, 8)
            .accessibilityAddTraits(.isHeader)
    }
}

struct ItemsEmptyState: View {
    let symbol: String
    let title: String
    let body_: String

    init(symbol: String, title: String, body: String) {
        self.symbol = symbol
        self.title = title
        self.body_ = body
    }

    var body: some View {
        VStack(spacing: 6) {
            Text(symbol).font(.system(size: 44)).accessibilityHidden(true)
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(Palette.textSecondary)
            Text(body_).font(.caption).foregroundStyle(Palette.textTertiary).multilineTextAlignment(.center).frame(maxWidth: 280)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
    }
}

struct ItemsProgressBar: View {
    let percent: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(.tertiarySystemFill))
                Capsule()
                    .fill(ItemsTheme.accent)
                    .frame(width: proxy.size.width * Double(percent) / 100)
            }
        }
        .frame(height: 4)
        .animation(Motion.adjusted(.easeInOut(duration: Motion.fillSeconds), reduceMotion: reduceMotion), value: percent)
        .accessibilityHidden(true)
    }
}

struct ItemsStreakBadge: View {
    let streak: Int

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: "flame.fill").foregroundStyle(ItemsTheme.streak)
            Text(verbatim: "\(streak)").foregroundStyle(Palette.textSecondary)
        }
        .font(.footnote.weight(.medium))
        .monospacedDigit()
        .fixedSize()
    }
}

/// A row's detail (a time, "Locks from …", "Scan to check"): secondary text with
/// its symbol, as the system's lists show a detail line. `color` tints the symbol
/// only when it says something the text must not lose (a lock); otherwise pass nil.
struct ItemsTag: View {
    let text: String
    let systemImage: String
    var color: Color? = nil

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: systemImage)
                .imageScale(.small)
                .foregroundStyle(color.map { AnyShapeStyle($0) } ?? AnyShapeStyle(Palette.textSecondary))
                .accessibilityHidden(true)
            Text(text).foregroundStyle(Palette.textSecondary)
        }
        .font(.footnote)
        .lineLimit(1)
    }
}

struct ItemsIconButton: View {
    let systemImage: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.subheadline)
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 32, height: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// The short words of a row's ⋯ menu, shared by the To-Dos, Dailies and Habits rows.
public enum ItemsMenuText {
    public static func more(_ title: String) -> String {
        String(localized: "items.menu.more", defaultValue: "More actions for \"\(title)\"")
    }
    public static let stats = String(localized: "items.menu.stats", defaultValue: "Stats")
    public static let edit = String(localized: "items.menu.edit", defaultValue: "Edit")
    public static let delete = String(localized: "items.menu.delete", defaultValue: "Delete")
}

/// One entry of a row's ⋯ menu: the short word shown, and the full sentence
/// VoiceOver reads (it names the item, as the row's icon buttons did).
public struct ItemsRowAction: Identifiable {
    public let id: String
    public let title: String
    public let systemImage: String
    public let accessibilityLabel: String
    public let destructive: Bool
    /// Read after the label, e.g. why Strict Mode refuses a delete.
    public let accessibilityHint: String?
    public let action: () -> Void

    public init(id: String, title: String, systemImage: String, accessibilityLabel: String, destructive: Bool = false, accessibilityHint: String? = nil, action: @escaping () -> Void) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.accessibilityLabel = accessibilityLabel
        self.destructive = destructive
        self.accessibilityHint = accessibilityHint
        self.action = action
    }
}

/// The entries of a row's menu, for the ⋯ button and for a long press on the row.
public struct ItemsRowMenuItems: View {
    let actions: [ItemsRowAction]

    public init(actions: [ItemsRowAction]) { self.actions = actions }

    public var body: some View {
        ForEach(actions) { item in
            Button(role: item.destructive ? .destructive : nil, action: item.action) {
                Label(item.title, systemImage: item.systemImage)
            }
            .accessibilityLabel(item.accessibilityLabel)
            .accessibilityHint(item.accessibilityHint.map { Text($0) } ?? Text(""))
        }
    }
}

/// A row's actions behind one ⋯ button, so the title and its tags keep the
/// row's width instead of being cut short by a line of icons.
public struct ItemsRowMenu: View {
    let label: String
    let actions: [ItemsRowAction]

    public init(label: String, actions: [ItemsRowAction]) {
        self.label = label
        self.actions = actions
    }

    public var body: some View {
        Menu {
            ItemsRowMenuItems(actions: actions)
        } label: {
            Image(systemName: "ellipsis")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 36, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }
}

/// A row's tags on one line when they fit, one under another when they do not:
/// a tag is never cut short.
struct ItemsTagLine<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { content() }
            VStack(alignment: .leading, spacing: 4) { content() }
        }
    }
}

/// The last seven days under a row: done, frozen (❄), due, or not scheduled; today ringed.
struct ItemsWeekStrip: View {
    let days: [String]
    let today: String
    let color: Color
    let mark: (String) -> DailiesModel.DayMark

    var body: some View {
        HStack(spacing: 6) {
            ForEach(days, id: \.self) { day in
                let m = mark(day)
                VStack(spacing: 4) {
                    Text(ItemsFormat.weekday(of: day).map { DailiesText.weekdayLetters[$0] } ?? "")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(Palette.textTertiary)
                    ZStack {
                        Circle().fill(fill(m))
                        if m == .off {
                            Circle().strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [2])).foregroundStyle(.quaternary)
                        }
                        if m == .done { Text("✓").font(.system(size: 9, weight: .bold)).foregroundStyle(Palette.onAccent) }
                        if m == .frozen { Text("❄").font(.system(size: 9, weight: .bold)).foregroundStyle(ItemsTheme.frozen) }
                    }
                    .frame(width: 20, height: 20)
                    .overlay(Circle().stroke(day == today ? ring(m) : .clear, lineWidth: 1.5).padding(-2))
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    private func fill(_ m: DailiesModel.DayMark) -> Color {
        switch m {
        case .done: return color
        case .frozen: return ItemsTheme.frozen.opacity(0.2)
        case .scheduled: return Color(.tertiarySystemFill)
        case .off: return .clear
        }
    }

    private func ring(_ m: DailiesModel.DayMark) -> Color {
        switch m {
        case .done: return color
        case .frozen: return ItemsTheme.frozen
        default: return Color.secondary
        }
    }
}

struct ItemsEmojiGrid: View {
    let label: String
    let emojis: [String]
    let selected: String
    let onSelect: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ItemsSectionLabel(text: label)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                ForEach(emojis, id: \.self) { emoji in
                    Button { onSelect(emoji) } label: {
                        Text(emoji)
                            .font(.title3)
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color(.tertiarySystemFill).opacity(emoji == selected ? 1 : 0.5)))
                            .scaleEffect(emoji == selected ? 1.1 : 1)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(emoji == selected ? .isSelected : [])
                }
            }
        }
    }
}

struct ItemsWeekdayPicker: View {
    let label: String
    let selected: [Int]
    let color: Color
    let onToggle: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ItemsSectionLabel(text: label)
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { day in
                    let on = selected.contains(day)
                    Button { onToggle(day) } label: {
                        Text(DailiesText.weekdayLetters[day])
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .foregroundStyle(on ? AnyShapeStyle(Palette.onAccent) : AnyShapeStyle(Palette.textSecondaryColor))
                            .background(RoundedRectangle(cornerRadius: 10).fill(on ? color : Color(.tertiarySystemFill)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }
}

/// The free limit, explained in place while the paywall is held back (`LimitNotice.tsx`).
struct ItemsLimitNotice: View {
    let text: String
    let withoutLockingLabel: String
    let seePremium: String
    let onWithoutLocking: () -> Void
    let onSeePremium: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text).font(.caption).foregroundStyle(Palette.textSecondary)
            HStack(spacing: 8) {
                Button(withoutLockingLabel, action: onWithoutLocking).buttonStyle(.bordered)
                Button(seePremium, action: onSeePremium).buttonStyle(.borderedProminent)
            }
            .controlSize(.small)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(ItemsTheme.accent.opacity(0.1)))
    }
}

struct ItemsTemplateRow: View {
    let emoji: String
    let title: String
    let subtitle: String
    let tint: Color?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Text(emoji)
                    .font(.title3)
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 12).fill((tint ?? Color(.tertiarySystemFill)).opacity(tint == nil ? 1 : 0.13)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    Text(subtitle).font(.caption).foregroundStyle(Palette.textSecondary)
                }
                Spacer()
                Image(systemName: "plus").foregroundStyle(Palette.textSecondary)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.card))
        }
        .buttonStyle(.plain)
    }
}

struct ItemsAddButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label {
                Text(title).font(.body.weight(.semibold))
            } icon: {
                Image(systemName: "plus.circle.fill").font(.title3)
            }
            .foregroundStyle(ItemsTheme.accent)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
    }
}

struct ItemsUndoToast: View {
    let message: String
    let undo: String
    let label: (String) -> String
    let onUndo: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(message).font(.subheadline.weight(.semibold)).lineLimit(1)
            Spacer()
            Button(undo, action: onUndo)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Palette.accentText)
                .accessibilityLabel(label(message))
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14).fill(Palette.card).shadow(color: .black.opacity(0.15), radius: 8, y: 4))
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .gesture(DragGesture(minimumDistance: 20).onEnded { _ in onDismiss() })
    }
}

/// A row's round check, as the system's Reminders: an empty ring, or a filled
/// circle with a checkmark once done. `symbol` stands in for the ring when the
/// check is done another way (a barcode scan).
struct ItemsCheck: View {
    let done: Bool
    var color: Color = ItemsTheme.accent
    var symbol: String? = nil

    var body: some View {
        ZStack {
            if done {
                Circle().fill(color)
                Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(Palette.onAccent)
            } else if let symbol {
                Image(systemName: symbol).font(.title3).foregroundStyle(Palette.textSecondary)
            } else {
                Circle().strokeBorder(Palette.textTertiary, lineWidth: 1.5)
            }
        }
        .frame(width: 24, height: 24)
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
    }
}

extension View {
    /// The card every item row sits on: the grouped list's cell, with its press preview.
    func itemsRowCard() -> some View {
        self
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.card))
            .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
