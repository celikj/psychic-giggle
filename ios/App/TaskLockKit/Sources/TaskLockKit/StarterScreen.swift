import SwiftUI

public struct StarterScreen: View {
    let model: StarterModel
    let onDone: @MainActor () -> Void

    @State private var finished = false
    @State private var saveFailed = false

    public init(model: StarterModel, onDone: @escaping @MainActor () -> Void) {
        self.model = model
        self.onDone = onDone
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(Array(model.questions.enumerated()), id: \.element.id) { index, question in
                        row(question, index: index)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            actions
        }
        .readableWidth(600)
        .background(Palette.page)
        .tint(ItemsTheme.accent)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text(StarterText.title)
                    .font(.title2.weight(.bold))
            } icon: {
                AppIcon.image("sparkles")
                    .foregroundStyle(ItemsTheme.accent)
            }
            .accessibilityAddTraits(.isHeader)
            Text(StarterText.body)
                .font(.subheadline)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.top, 24)
        .padding(.bottom, 16)
    }

    private func row(_ question: StarterQuestionText, index: Int) -> some View {
        let on = model.isSelected(index)
        let capped = model.cappedRows.contains(index)
        return HStack(spacing: 12) {
            Button { model.toggle(index) } label: {
                HStack(spacing: 12) {
                    AppIcon.image(on ? "checkmark.square.fill" : "square")
                        .font(.title3)
                        .foregroundStyle(on ? ItemsTheme.accent : .secondary)
                        .accessibilityHidden(true)
                    Text(question.emoji)
                        .font(.title3)
                        .frame(width: 36, height: 36)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Palette.control))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(question.question)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 6) {
                            Text(question.schedule)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(Palette.textSecondary)
                            if question.isLocking {
                                if capped {
                                    ItemsTag(text: StarterText.lockingNeedsPremium, systemImage: "lock.fill", color: Palette.caution)
                                } else {
                                    ItemsTag(text: StarterText.locksAppsFrom(DailiesText.time(model.times[index])), systemImage: "lock.fill", color: ItemsTheme.accent)
                                }
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? [.isSelected] : [])

            DatePicker(StarterText.timeFor(question.title), selection: timeBinding(index), displayedComponents: .hourAndMinute)
                .labelsHidden()
                .environment(\.locale, DailiesText.locale)
                .accessibilityLabel(StarterText.timeFor(question.title))
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(on ? ItemsTheme.accent.opacity(0.1) : Palette.surface))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(on ? ItemsTheme.accent.opacity(0.4) : Color(.separator).opacity(0.5)))
    }

    private var actions: some View {
        VStack(spacing: 4) {
            Button {
                guard !finished, model.canAdd else { return }
                guard model.add() else {
                    saveFailed = true
                    return
                }
                finished = true
                onDone()
            } label: {
                Text(StarterText.add(model.selected.count))
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
            }
            .prominentButtonStyle()
            .buttonBorderShape(.roundedRectangle(radius: 16))
            .disabled(!model.canAdd || finished)

            Button {
                guard !finished else { return }
                finished = true
                model.skip()
                onDone()
            } label: {
                Text(StarterText.skip)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Palette.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .disabled(finished)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
        .alert(
            Text(DailiesText.errorTitle),
            isPresented: $saveFailed,
            actions: {},
            message: { Text(DailiesText.couldNotSave) }
        )
    }

    private func timeBinding(_ index: Int) -> Binding<Date> {
        Binding(
            get: {
                let parts = model.times[index].split(separator: ":").compactMap { Int($0) }
                return Calendar.current.date(bySettingHour: parts.first ?? 9, minute: parts.count > 1 ? parts[1] : 0, second: 0, of: Date()) ?? Date()
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                model.setTime(String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0), at: index)
            }
        )
    }
}
