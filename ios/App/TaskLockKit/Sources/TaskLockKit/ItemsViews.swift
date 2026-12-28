import SwiftUI

// The small views the item screens share (the Dailies tab, the To-Dos rows' menu,
// the routine builder). They lived with the Habits tab (roadmap P3-02) until
// P3-19 removed that tab; the views are unchanged.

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
            // An icon of the app's set, as the Today tab's empty list has.
            AppIcon.image(symbol)
                .font(.system(size: 44))
                .foregroundStyle(Palette.textTertiary)
                .accessibilityHidden(true)
                .padding(.bottom, 6)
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
                Capsule().fill(Palette.mark)
                Capsule()
                    .fill(ItemsTheme.accent)
                    .frame(width: proxy.size.width * Double(percent) / 100)
            }
        }
        .frame(height: 4)
        // The Today ring's sweep, so a check fills either tab at the same pace.
        .animation(Motion.adjusted(.easeInOut(duration: Motion.ringSweepSeconds), reduceMotion: reduceMotion), value: percent)
        .accessibilityHidden(true)
    }
}

struct ItemsStreakBadge: View {
    let streak: Int
    /// Counts the times the streak grew while the badge was on screen.
    @State private var grown = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 2) {
            AppIcon.image("flame.fill").foregroundStyle(ItemsTheme.streak)
                .keyframeAnimator(initialValue: 1.0, trigger: grown) { flame, scale in
                    flame.scaleEffect(scale, anchor: .bottom)
                } keyframes: { _ in
                    CubicKeyframe(1.3, duration: 0.12)
                    SpringKeyframe(1.0, duration: 0.28)
                }
            Text(verbatim: "\(streak)").foregroundStyle(Palette.textSecondary)
                .contentTransition(.numericText(value: Double(streak)))
        }
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: streak)
        .onChange(of: streak) { old, new in
            if new > old, !reduceMotion { grown += 1 }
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
            AppIcon.image(systemImage)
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
            AppIcon.image(systemImage)
                .font(.subheadline)
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 32, height: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// The short words of a row's ⋯ menu, shared by the To-Dos and Dailies rows.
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
                Label(item.title, icon: item.systemImage)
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
            AppIcon.image("ellipsis")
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
    @Environment(\.colorScheme) private var colorScheme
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
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                    ZStack {
                        Circle().fill(fill(m))
                        if m == .off {
                            Circle().strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [2]))
                                // In dark `mark` is a fill, too faint for a thin dashed line.
                                .foregroundStyle(colorScheme == .dark ? AnyShapeStyle(.quaternary) : AnyShapeStyle(Palette.mark))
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
        case .scheduled: return Palette.mark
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
                            .background(RoundedRectangle(cornerRadius: 10).fill(Palette.control.opacity(emoji == selected ? 1 : 0.5)))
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
                            .background(RoundedRectangle(cornerRadius: 10).fill(on ? color : Palette.control))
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
                Button(withoutLockingLabel, action: onWithoutLocking).secondaryButtonStyle()
                Button(seePremium, action: onSeePremium).prominentButtonStyle()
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
                    .background(RoundedRectangle(cornerRadius: 12).fill((tint ?? Palette.control).opacity(tint == nil ? 1 : 0.13)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    Text(subtitle).font(.caption).foregroundStyle(Palette.textSecondary)
                }
                Spacer()
                AppIcon.image("plus").foregroundStyle(Palette.textSecondary)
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
                AppIcon.image("plus.circle.fill").font(.title3)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Both states are always there, as on the Today rows: the check grows out of the ring, and a second tap turns it round midway.
        ZStack {
            Group {
                if let symbol {
                    AppIcon.image(symbol).font(.title3).foregroundStyle(Palette.textSecondary)
                } else {
                    Circle().strokeBorder(Palette.textTertiary, lineWidth: 1.5)
                }
            }
            .opacity(done ? 0 : 1)
            ZStack {
                Circle().fill(color)
                AppIcon.image("checkmark").font(.footnote.weight(.bold)).foregroundStyle(Palette.onAccent)
            }
            .scaleEffect(done ? 1 : 0.5)
            .opacity(done ? 1 : 0)
        }
        .animation(Motion.adjusted(Motion.check, reduceMotion: reduceMotion), value: done)
        .frame(width: 24, height: 24)
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
    }
}

extension AnyTransition {
    /// A row the add form just made: it rises out of the form's place into the list. Any other row that appears only fades.
    public static func itemsRow(added: Bool) -> AnyTransition {
        added ? .asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity) : .opacity
    }

    /// The add form: it folds towards the list as its row takes over.
    public static var itemsForm: AnyTransition {
        .scale(scale: 0.96, anchor: .top).combined(with: .opacity)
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
