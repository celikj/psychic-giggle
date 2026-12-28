import SwiftUI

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

struct ItemsStreakBadge: View {
    let streak: Int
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
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

public enum ItemsMenuText {
    public static func more(_ title: String) -> String {
        String(localized: "items.menu.more", defaultValue: "More actions for \"\(title)\"")
    }
    public static let stats = String(localized: "items.menu.stats", defaultValue: "Stats")
    public static let edit = String(localized: "items.menu.edit", defaultValue: "Edit")
    public static let delete = String(localized: "items.menu.delete", defaultValue: "Delete")
}

public struct ItemsRowAction: Identifiable {
    public let id: String
    public let title: String
    public let systemImage: String
    public let accessibilityLabel: String
    public let destructive: Bool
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
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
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
                            .frame(maxWidth: .infinity, minHeight: 44)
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
                            .frame(maxWidth: .infinity, minHeight: 44)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
        .pullDownToDismiss(onDismiss)
        .transition(.move(edge: .bottom).combined(with: .opacity).orFade(reduceMotion))
    }
}

struct ItemsCheck: View {
    let done: Bool
    var color: Color = ItemsTheme.accent
    var symbol: String? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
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
            .scaleEffect(done || reduceMotion ? 1 : 0.5)
            .opacity(done ? 1 : 0)
        }
        .animation(Motion.faded(Motion.check, reduceMotion: reduceMotion), value: done)
        .frame(width: 24, height: 24)
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
    }
}

extension AnyTransition {
    public static func itemsRow(added: Bool) -> AnyTransition {
        added ? .asymmetric(insertion: .move(edge: .top).combined(with: .opacity), removal: .opacity) : .opacity
    }

    public static var itemsForm: AnyTransition {
        .scale(scale: 0.96, anchor: .bottom).combined(with: .opacity)
    }
}
