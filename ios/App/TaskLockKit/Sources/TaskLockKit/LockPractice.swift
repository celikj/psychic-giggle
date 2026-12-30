import SwiftUI

public enum LockPracticeRules {
    public static let coachRounds = 3
    public static let coachTravel: CGFloat = 40

    public static func ring(_ offset: CGFloat) -> CGFloat {
        min(1, max(0, offset / RowSwipe.threshold))
    }

    public static func toggles(_ translation: CGFloat, predicted: CGFloat) -> Bool {
        RowSwipe.outcome(translation, predicted: predicted, canCheck: true) == .check
    }

    public static func offset(_ translation: CGFloat) -> CGFloat {
        max(0, RowSwipe.offset(translation, canCheck: true))
    }
}

public struct LockPractice: View {
    let task: String
    let hint: String
    let finished: String
    let locked: String
    let unlocked: String

    @State private var done: Bool
    @State private var open: Bool
    @State private var touched: Bool
    @State private var pull: CGFloat = 0
    @State private var horizontal: Bool?
    @State private var coach: CGFloat = 0
    @State private var coachShown = false
    @GestureState private var touching = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(task: String, hint: String, finished: String, locked: String, unlocked: String, done: Bool = false) {
        self.task = task
        self.hint = hint
        self.finished = finished
        self.locked = locked
        self.unlocked = unlocked
        _done = State(initialValue: done)
        _open = State(initialValue: done)
        _touched = State(initialValue: done)
    }

    private var offset: CGFloat { pull + coach * LockPracticeRules.coachTravel }
    private var armed: Bool { pull >= RowSwipe.threshold }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 16, style: .continuous) }

    public var body: some View {
        VStack(spacing: 12) {
            AppPile(mood: .almost, opened: open)
                .frame(height: 176)
            row
            note
        }
        .task(id: done) { await follow() }
        .task(id: touched) { await showHow() }
    }

    private var row: some View {
        HStack(spacing: 12) {
            check
            Text(task)
                .font(.body.weight(.semibold))
                .strikethrough(done)
                .foregroundStyle(Palette.houseScreen.opacity(done ? 0.6 : 1))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 60)
        .offset(x: offset)
        .background(Palette.done.opacity(done ? 0 : 0.18 * LockPracticeRules.ring(offset)))
        .background(Palette.house)
        .overlay(alignment: .leading) { fingertip }
        .clipShape(shape)
        .contentShape(shape)
        .onTapGesture { toggle() }
        .gesture(swipe)
        .onChange(of: armed) { _, now in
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(task)
        .accessibilityValue(open ? unlocked : locked)
        .accessibilityAddTraits(done ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { toggle() }
    }

    private var check: some View {
        let ring = LockPracticeRules.ring(offset)
        return ZStack {
            Circle().strokeBorder(Palette.houseScreen.opacity(0.5), lineWidth: 1.5)
            Circle()
                .trim(from: 0, to: ring)
                .stroke(Palette.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(1.5)
                .opacity(ring > 0 ? 1 : 0)
            ZStack {
                Circle().fill(Palette.done)
                AppIcon.image("checkmark")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Palette.house)
            }
            .scaleEffect(done || reduceMotion ? 1 : 0.5)
            .opacity(done ? 1 : 0)
        }
        .frame(width: 26, height: 26)
        .animation(Motion.faded(Motion.check, reduceMotion: reduceMotion), value: done)
    }

    private var fingertip: some View {
        Circle()
            .fill(Palette.houseScreen.opacity(0.3))
            .overlay { Circle().strokeBorder(Palette.houseScreen.opacity(0.7), lineWidth: 1.5) }
            .frame(width: 34, height: 34)
            .scaleEffect(coachShown ? 1 : 1.3)
            .offset(x: 12 + coach * 120)
            .opacity(coachShown ? 1 : 0)
            .allowsHitTesting(false)
    }

    private var note: some View {
        ZStack {
            Text(hint)
                .foregroundStyle(Palette.houseScreen.opacity(0.68))
                .opacity(open ? 0 : 1)
                .accessibilityHidden(open)
            Text(finished)
                .fontWeight(.semibold)
                .foregroundStyle(Palette.done)
                .opacity(open ? 1 : 0)
                .accessibilityHidden(!open)
        }
        .font(.subheadline)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .animation(Motion.fade, value: open)
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: RowSwipe.slop, coordinateSpace: .global)
            .updating($touching) { _, down, _ in down = true }
            .onChanged { value in
                if horizontal == nil { horizontal = abs(value.translation.width) > abs(value.translation.height) }
                guard horizontal == true else { return }
                touched = true
                pull = LockPracticeRules.offset(value.translation.width)
            }
            .onEnded { value in
                let swiped = horizontal == true
                horizontal = nil
                guard swiped else { return }
                settle(velocity: value.velocity.width)
                if LockPracticeRules.toggles(value.translation.width, predicted: value.predictedEndTranslation.width) { toggle() }
            }
    }

    private func toggle() {
        touched = true
        done.toggle()
        if done { Haptic.success() } else { Haptic.selection() }
    }

    private func settle(velocity: CGFloat) {
        withAnimation(Motion.adjusted(ReleaseSpring.home(from: pull, finger: velocity), reduceMotion: reduceMotion)) { pull = 0 }
    }

    private func follow() async {
        guard done else {
            open = false
            return
        }
        guard !open else { return }
        if !reduceMotion {
            try? await Task.sleep(for: .seconds(Motion.completeHoldSeconds + Motion.settleSeconds))
            guard !Task.isCancelled else { return }
        }
        open = true
        Haptic.light()
        Spoken.say(finished, queued: true)
    }

    private func showHow() async {
        guard !touched, !reduceMotion else {
            withAnimation(Motion.fade) { coachShown = false }
            withAnimation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion)) { coach = 0 }
            return
        }
        for _ in 0..<LockPracticeRules.coachRounds {
            guard await pause(1.2) else { return }
            withAnimation(Motion.fade) { coachShown = true }
            guard await pause(0.3) else { return }
            withAnimation(.easeInOut(duration: Motion.fillSeconds)) { coach = 1 }
            guard await pause(Motion.fillSeconds + 0.25) else { return }
            withAnimation(Motion.fade) { coachShown = false }
            withAnimation(Motion.slide) { coach = 0 }
        }
    }

    private func pause(_ seconds: TimeInterval) async -> Bool {
        try? await Task.sleep(for: .seconds(seconds))
        return !Task.isCancelled
    }
}
