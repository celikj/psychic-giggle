import SwiftUI

// The first-run routine builder (roadmap P3-02b): StarterSetup.tsx as a
// SwiftUI screen over `StarterModel`. A handful of yes/no questions about
// common routines: tap a row to say yes, tweak its time without toggling it,
// and "Add" turns the answers into dailies in one step. The App target shows
// it full screen after a first run without a first item, and carries out
// `onDone` (`tl_starter_done` and the landing tab, `FirstRunCompletion.finishStarter`).
// Its copy is `StarterText` (in DailiesScreen.swift), already in the catalog.

/// The routine builder. `onDone` runs once, after "Add" (the dailies are stored by then) or "Skip for now". A store that refuses "Add" ends nothing: the cover stays up and says so, as the other screens do.
public struct StarterScreen: View {
    let model: StarterModel
    let onDone: @MainActor () -> Void

    /// Bumped on "Add", for the success haptic (`hapticSuccess`).
    @State private var added = 0
    @State private var finished = false
    /// The store refused "Add" (`StarterModel.add`): the builder stays up and its answers with it.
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
        .frame(maxWidth: 600)
        .frame(maxWidth: .infinity)
        .background(Color(.systemBackground))
        .tint(ItemsTheme.accent)
        // `hapticTick` on a toggle, `hapticSuccess` on "Add".
        .sensoryFeedback(.impact(weight: .light), trigger: model.selected)
        .sensoryFeedback(.success, trigger: added)
        // The cover's own root: the builder reads rounded like every screen (P3-07).
        .fontDesign(.rounded)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text(StarterText.title)
                    .font(.title2.weight(.bold))
            } icon: {
                Image(systemName: "sparkles")
                    .foregroundStyle(ItemsTheme.accent)
            }
            .accessibilityAddTraits(.isHeader)
            Text(StarterText.body)
                .font(.subheadline)
                .foregroundStyle(.secondary)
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
                    Image(systemName: on ? "checkmark.square.fill" : "square")
                        .font(.title3)
                        .foregroundStyle(on ? ItemsTheme.accent : .secondary)
                        .accessibilityHidden(true)
                    Text(question.emoji)
                        .font(.title3)
                        .frame(width: 36, height: 36)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color(.tertiarySystemFill)))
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
                                .foregroundStyle(.secondary)
                            if question.isLocking {
                                // Selected past the free plan's locking allowance: it is added as a regular daily (planStarterDailies).
                                if capped {
                                    ItemsTag(text: StarterText.lockingNeedsPremium, systemImage: "lock.fill", color: .orange)
                                } else {
                                    ItemsTag(text: StarterText.locksAppsFrom(DailiesText.time(model.times[index])), systemImage: "lock.fill", color: ItemsTheme.danger)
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

            // The time, editable without toggling the row.
            DatePicker(StarterText.timeFor(question.title), selection: timeBinding(index), displayedComponents: .hourAndMinute)
                .labelsHidden()
                .environment(\.locale, DailiesText.locale)
                .accessibilityLabel(StarterText.timeFor(question.title))
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16).fill(on ? ItemsTheme.accent.opacity(0.1) : Color(.secondarySystemBackground)))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(on ? ItemsTheme.accent.opacity(0.4) : Color(.separator).opacity(0.5)))
    }

    private var actions: some View {
        VStack(spacing: 4) {
            Button {
                guard !finished, model.canAdd else { return }
                // The store refused the write: nothing ends here. The cover stays up with its answers, the failure is said as the other screens say it, and `tl_starter_done` is left to a later "Add" or "Skip for now" (review 6215581983, note 3).
                guard model.add() else {
                    saveFailed = true
                    return
                }
                finished = true
                added += 1
                onDone()
            } label: {
                Text(StarterText.add(model.selected.count))
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
            }
            .buttonStyle(.borderedProminent)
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
                    .foregroundStyle(.secondary)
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

    /// The row's `HH:MM` as a date today, and back.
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
