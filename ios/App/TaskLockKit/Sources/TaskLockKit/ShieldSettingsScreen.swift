import SwiftUI

// The block screen's card of the Settings tab (roadmap P3-06): the layout of
// ShieldSettingsCard.tsx over `SettingsModel`: a preview, the color themes
// and the custom message. Both are Premium extras (D4): a free user sees the
// default and is offered Premium when reaching for one. Formatting and
// layout only; the gates and the writes are `ShieldSettingsRules`', through
// the model. The copy is `SettingsText`'s (SettingsScreen.swift).

/// The block screen's look, as Settings edits it. The preview approximates the real shield, which the ShieldConfig extension draws from the App Group snapshot.
public struct ShieldSettingsScreen: View {
    let model: SettingsModel
    @FocusState private var messageFocused: Bool

    public init(model: SettingsModel) {
        self.model = model
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            preview
            colors
            message
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.card))
        // Leaving the field saves (`onBlur`); the draft follows the saved message when it changes underneath.
        .onChange(of: messageFocused) { _, focused in
            if !focused { model.saveMessage() }
        }
        .onChange(of: model.shownMessage) { _, _ in
            model.followSavedMessage()
        }
    }

    /// The theme the preview shows: the one the screen shows, the default when that is not a theme (never: the default is one).
    private var theme: ShieldSettingsRules.Theme {
        ShieldSettingsRules.themes.first { $0.id == model.shownTheme } ?? ShieldSettingsRules.themes[0]
    }

    // MARK: The preview

    private var preview: some View {
        let accent = ItemsTheme.color(hex: theme.accent)
        return VStack(spacing: 8) {
            Image(systemName: "lock.fill")
                .font(.title)
                .foregroundStyle(accent)
                .accessibilityHidden(true)
            Text(SettingsText.twoLockingItemsLeft)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
            Text(SettingsText.nextUp)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.6))
            Text(model.previewLine)
                .font(.caption)
                .italic()
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
            Text(SettingsText.closeApp)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(ItemsTheme.color(hex: theme.buttonText))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 8).fill(accent))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12).fill(ItemsTheme.color(hex: theme.background)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SettingsText.preview(SettingsText.themeName(theme.id)))
    }

    // MARK: The color themes

    private var colors: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(SettingsText.color).font(.subheadline.weight(.semibold))
                Spacer()
                if !model.hasPremiumExtras { SettingsTag(text: SettingsText.premiumBadge, tint: Palette.accentText, symbol: "sparkles") }
            }
            HStack(spacing: 8) {
                ForEach(ShieldSettingsRules.themes) { theme in
                    let selected = theme.id == model.shownTheme
                    let locked = !ShieldSettingsRules.canUseTheme(theme.id, isPremium: model.isPremiumUser)
                    let name = SettingsText.themeName(theme.id)
                    Button {
                        model.pickTheme(theme.id)
                    } label: {
                        VStack(spacing: 6) {
                            ZStack {
                                Circle().fill(ItemsTheme.color(hex: theme.background)).frame(width: 32, height: 32)
                                Circle().fill(ItemsTheme.color(hex: theme.accent)).frame(width: 16, height: 16)
                                if selected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(ItemsTheme.color(hex: theme.buttonText))
                                }
                            }
                            .overlay(Circle().strokeBorder(Color(.separator).opacity(0.5), lineWidth: 1))
                            .accessibilityHidden(true)
                            HStack(spacing: 2) {
                                Text(name).font(.caption2.weight(.medium))
                                if locked {
                                    Image(systemName: "lock.fill").font(.system(size: 7)).accessibilityHidden(true)
                                }
                            }
                            .foregroundStyle(Palette.textSecondary)
                            .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(selected ? Color(.tertiarySystemFill) : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .strokeBorder(selected ? Color.secondary.opacity(0.4) : Color(.separator).opacity(0.5), lineWidth: 1)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(locked ? SettingsText.premium(name) : name)
                    .accessibilityAddTraits(selected ? [.isSelected] : [])
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(SettingsText.blockScreenColor)
        }
    }

    // MARK: The custom message

    private var message: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(SettingsText.yourMessage).font(.subheadline.weight(.semibold))
                Spacer()
                if !model.canMessage { SettingsTag(text: SettingsText.premiumBadge, tint: Palette.accentText, symbol: "sparkles") }
            }
            if model.canMessage {
                HStack(spacing: 8) {
                    TextField(
                        SettingsText.messagePlaceholder,
                        text: Binding(get: { model.draft }, set: { model.editDraft($0) })
                    )
                    .focused($messageFocused)
                    .submitLabel(.done)
                    .onSubmit {
                        model.saveMessage()
                        messageFocused = false
                    }
                    .padding(.horizontal, 12)
                    // The field grows with the text size, so a large message is never clipped (the final audit's F19).
                    .frame(minHeight: 40)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(.tertiarySystemFill)))
                    .accessibilityLabel(SettingsText.blockScreenMessage)
                    if model.dirty {
                        Button(SettingsText.save) { model.saveMessage() }
                            .buttonStyle(.borderedProminent)
                            .tint(ItemsTheme.accent)
                    }
                }
                HStack {
                    Text(SettingsText.leaveEmpty).font(.caption2).foregroundStyle(Palette.textTertiary)
                    Spacer()
                    Text(verbatim: "\(model.draftCount)/\(ShieldSettingsRules.messageMax)")
                        .font(.caption2)
                        .foregroundStyle(Palette.textTertiary)
                }
            } else {
                Button {
                    model.showPaywall()
                } label: {
                    Text(SettingsText.writeYourOwn)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Palette.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        // The row grows with the text size, so a large label is never clipped (the final audit's F19).
                        .frame(minHeight: 40)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.tertiarySystemFill)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(SettingsText.writeYourOwnPremium)
            }
        }
    }
}
