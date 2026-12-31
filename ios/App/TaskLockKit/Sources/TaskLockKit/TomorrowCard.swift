import SwiftUI

public enum TomorrowIdeas {
    public static let limit = 3

    static var spare: [String] {
        [FirstTaskIdea.read, .chores, .workout].map(OnboardingText.FirstItem.idea)
    }

    public static func titles(tasks: [ToDo], today: String, spare: [String]) -> [String] {
        let finished = tasks.enumerated()
            .filter { $0.element.isLocking && $0.element.completed && $0.element.date <= today }
            .sorted { ($0.element.date, $0.offset) > ($1.element.date, $1.offset) }
            .map(\.element.title)
        var seen: Set<String> = []
        return Array(
            (finished + spare)
                .map(TaskRules.cleanTitle)
                .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
                .prefix(limit)
        )
    }
}

struct TomorrowCard: View {
    @Bindable var model: TasksModel
    @FocusState private var focused: Bool
    @State private var armed = false
    @Environment(\.shellChrome) private var chrome

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                HouseLock(size: 48, mood: armed ? .almost : .open, wear: chrome?.wear ?? .nothing)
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
            VStack(spacing: 8) {
                ForEach(model.tomorrowSuggestions, id: \.self) { title in
                    TomorrowPick(title: title, armed: $armed) { model.planTomorrow(title) }
                }
            }
            TextField(TasksText.tomorrowPlaceholder, text: $model.tomorrowTitle)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit { model.planTomorrow() }
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.textTertiary.opacity(0.5), lineWidth: 1))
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

private struct TomorrowPick: View {
    let title: String
    @Binding var armed: Bool
    let onPick: () -> Void

    @State private var pull: CGFloat = 0
    @State private var horizontal: Bool?
    @GestureState private var touching = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var reached: Bool { pull >= RowSwipe.threshold }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 12, style: .continuous) }

    private var fill: Double { 0.2 * Double(min(1, max(0, pull / RowSwipe.threshold))) }

    private var label: some View {
        HStack(spacing: 10) {
            AppIcon.image(reached ? "lock.fill" : "lock.open.fill")
                .font(.subheadline)
                .foregroundStyle(reached ? AnyShapeStyle(Palette.accentText) : AnyShapeStyle(Palette.textSecondary))
                .frame(width: 20)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 44)
    }

    private var card: some View {
        label
            .offset(x: pull)
            .background(Palette.lock.opacity(fill))
            .background(Palette.control)
            .clipShape(shape)
    }

    var body: some View {
        card
        .contentShape(shape)
        .onTapGesture(perform: onPick)
        .gesture(swipe)
        .onChange(of: reached) { _, now in
            armed = now
            if now { Haptic.selection() }
        }
        .onChange(of: touching) { _, down in
            guard !down else { return }
            Task { @MainActor in
                guard !touching, horizontal != nil else { return }
                horizontal = nil
                settle(velocity: 0)
            }
        }
        .onDisappear { armed = false }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint(TasksText.tomorrowAdd)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onPick() }
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: RowSwipe.slop, coordinateSpace: .global)
            .updating($touching) { _, down, _ in down = true }
            .onChanged { value in
                if horizontal == nil { horizontal = abs(value.translation.width) > abs(value.translation.height) }
                guard horizontal == true else { return }
                pull = max(0, RowSwipe.offset(value.translation.width, canCheck: true))
            }
            .onEnded { value in
                let swiped = horizontal == true
                horizontal = nil
                guard swiped else { return }
                settle(velocity: value.velocity.width)
                if RowSwipe.outcome(value.translation.width, predicted: value.predictedEndTranslation.width, canCheck: true) == .check { onPick() }
            }
    }

    private func settle(velocity: CGFloat) {
        withAnimation(Motion.adjusted(ReleaseSpring.home(from: pull, finger: velocity), reduceMotion: reduceMotion)) { pull = 0 }
    }
}

struct TomorrowPlanned: View {
    let title: String
    let canUndo: Bool
    let onUndo: () -> Void

    @State private var closed = false
    @Environment(\.shellChrome) private var chrome

    var body: some View {
        HStack(spacing: 12) {
            HouseLock(size: 48, mood: closed ? .asleep : .open, wear: chrome?.wear ?? .nothing)
            Text(TasksText.tomorrowPlanned(title))
                .font(.subheadline)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if canUndo {
                Button(action: onUndo) {
                    Text(TasksText.undo)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Palette.accentText)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(CardSurface(radius: 20))
        .task {
            try? await Task.sleep(for: .seconds(Motion.settleSeconds))
            closed = true
        }
        .onAppear { Spoken.say(TasksText.tomorrowPlanned(title), queued: true) }
    }
}
