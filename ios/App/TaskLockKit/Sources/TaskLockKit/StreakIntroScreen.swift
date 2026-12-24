import SwiftUI

// The streak introduction's screen (roadmap P3-21): a full-screen cover in two
// steps. First the user presses and holds to light a flame inside a ring
// (a selection tick each tenth, the ring easing back if let go early); when
// it is full the flame bursts and the streak counts up. Then an end screen in
// one of three states (`StreakIntroState`) with three short lines on how a
// streak is kept. The decisions are StreakIntro.swift.

// MARK: - Copy

public enum StreakIntroText {
    public static let holdTitle = String(localized: "streak_intro.hold.title", defaultValue: "Light your streak")
    public static let holdBody = String(localized: "streak_intro.hold.body", defaultValue: "Every day you finish a daily keeps this flame burning. Press and hold to light it.")
    public static let holdHint = String(localized: "streak_intro.hold.hint", defaultValue: "Hold")
    public static let lit = String(localized: "streak_intro.hold.lit", defaultValue: "Lit")
    public static let currentStreak = String(localized: "streak_intro.hold.current", defaultValue: "Current streak")
    public static let skip = String(localized: "streak_intro.skip", defaultValue: "Skip")
    public static let continueLabel = String(localized: "streak_intro.continue", defaultValue: "Continue")
    public static let done = String(localized: "streak_intro.done", defaultValue: "Done")
    /// VoiceOver's name for the flame: what holding it does.
    public static let holdAccessibility = String(localized: "streak_intro.hold.accessibility", defaultValue: "Light the flame")

    public static func title(_ state: StreakIntroState, count: Int) -> String {
        switch state {
        case .noStreak: return String(localized: "streak_intro.end.none.title", defaultValue: "Your flame is ready")
        case .firstStreakUnlocked: return String(localized: "streak_intro.end.first.title", defaultValue: "Your streak has begun")
        case .finished: return String(localized: "streak_intro.end.running.title", defaultValue: "\(count) days in a row")
        }
    }

    public static func body(_ state: StreakIntroState) -> String {
        switch state {
        case .noStreak: return String(localized: "streak_intro.end.none.body", defaultValue: "Your streak starts the day you finish a daily. Check one off today to begin.")
        case .firstStreakUnlocked: return String(localized: "streak_intro.end.first.body", defaultValue: "Day one is done. Finish a daily again on its next day to make it two.")
        case .finished: return String(localized: "streak_intro.end.running.body", defaultValue: "You're already on a roll. Here is how to keep it going.")
        }
    }

    public static let keepTitle = String(localized: "streak_intro.row.keep.title", defaultValue: "Keep it going")
    public static let keepDetail = String(localized: "streak_intro.row.keep.detail", defaultValue: "Finish your dailies on the days they're due. Your longest run is your streak.")
    public static let freezeTitle = String(localized: "streak_intro.row.freeze.title", defaultValue: "Freezes have your back")
    public static let freezeDetail = String(localized: "streak_intro.row.freeze.detail", defaultValue: "Miss a day and a streak freeze you have left steps in by itself.")
    public static let milestoneTitle = String(localized: "streak_intro.row.milestone.title", defaultValue: "Milestones mark the way")
    public static func milestoneNext(_ count: Int) -> String {
        String(localized: "streak_intro.row.milestone.next", defaultValue: "Your next one comes at \(count) days in a row.")
    }
    public static let milestonePassed = String(localized: "streak_intro.row.milestone.passed", defaultValue: "You've passed every streak milestone. Keep the flame alive.")
}

// MARK: - The cover

/// The two steps. `onDone` closes it, saying whether the hold was completed.
public struct StreakIntroScreen: View {
    let state: StreakIntroState
    let streak: Int
    let onDone: (_ held: Bool) -> Void

    @State private var step = 0
    @State private var held = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(state: StreakIntroState, streak: Int, onDone: @escaping (_ held: Bool) -> Void) {
        self.state = state
        self.streak = streak
        self.onDone = onDone
    }

    public var body: some View {
        ZStack {
            Palette.page.ignoresSafeArea()
            if step == 0 {
                StreakIntroHoldStep(streak: streak, onContinue: { lit in
                    held = lit
                    withAnimation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion)) { step = 1 }
                })
                .transition(.opacity)
            } else {
                StreakIntroEndStep(state: state, streak: streak, onDone: { onDone(held) })
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .trailing)))
            }
        }
    }
}

/// Step one: hold to light the flame.
struct StreakIntroHoldStep: View {
    let streak: Int
    let onContinue: (_ lit: Bool) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The ring's fill, 0 to 1.
    @State private var progress: Double = 0
    @State private var pressing = false
    @State private var lit = false
    /// The pop and glow when the ring fills.
    @State private var burst = false
    /// The number under the flame, counting up once lit.
    @State private var shown = 0
    /// Bumped at each tenth while filling: the selection tick.
    @State private var ticks = 0
    @State private var successes = 0
    @State private var lastTick = 0
    @State private var loop: Task<Void, Never>?

    private let ringSize: CGFloat = 220

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                if !lit {
                    Button(StreakIntroText.skip) {
                        loop?.cancel()
                        onContinue(false)
                    }
                    .font(.body.weight(.medium))
                    .foregroundStyle(Palette.textSecondary)
                    .buttonHaptic()
                }
            }
            .frame(height: 44)
            .padding(.horizontal, 20)

            Spacer(minLength: 12)
            VStack(spacing: 10) {
                Text(StreakIntroText.holdTitle)
                    .font(.largeTitle.weight(.bold))
                    .multilineTextAlignment(.center)
                Text(StreakIntroText.holdBody)
                    .font(.body)
                    .foregroundStyle(Palette.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 32)

            Spacer(minLength: 24)
            flame
            Spacer(minLength: 16)

            VStack(spacing: 4) {
                Text(StreakIntroText.currentStreak)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.textSecondary)
                    .textCase(.uppercase)
                Text(shown, format: .number)
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(lit ? AnyShapeStyle(Palette.streak) : AnyShapeStyle(Palette.textTertiary))
                    .contentTransition(.numericText(value: Double(shown)))
            }
            .opacity(lit ? 1 : 0)
            .accessibilityElement(children: .combine)
            .accessibilityHidden(!lit)

            Spacer(minLength: 16)
            Button {
                onContinue(true)
            } label: {
                Text(StreakIntroText.continueLabel).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .prominentButtonStyle()
            .tint(Palette.accent)
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
            .opacity(lit ? 1 : 0)
            .disabled(!lit)
        }
        .sensoryFeedback(.selection, trigger: ticks)
        .sensoryFeedback(.success, trigger: successes)
        .onDisappear { loop?.cancel() }
    }

    private var flame: some View {
        ZStack {
            // The glow behind a lit flame.
            Circle()
                .fill(RadialGradient(colors: [Palette.glow.opacity(0.55), .clear], center: .center, startRadius: 10, endRadius: ringSize * 0.75))
                .frame(width: ringSize * 1.5, height: ringSize * 1.5)
                .scaleEffect(burst && !reduceMotion ? 1 : 0.6)
                .opacity(burst && !reduceMotion ? 1 : 0)
            Circle()
                .stroke(colorScheme == .dark ? Palette.inset : Palette.mark, lineWidth: 10)
                .frame(width: ringSize, height: ringSize)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    AngularGradient(colors: [Palette.amber, Palette.orange, Palette.accent], center: .center),
                    style: StrokeStyle(lineWidth: 10, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .frame(width: ringSize, height: ringSize)
            ZStack {
                Image(systemName: "flame.fill")
                    .foregroundStyle(Palette.muted)
                Image(systemName: "flame.fill")
                    .foregroundStyle(LinearGradient(colors: [Palette.amber, Palette.accent], startPoint: .top, endPoint: .bottom))
                    .opacity(lit ? 1 : progress)
            }
            .font(.system(size: 96))
            .scaleEffect(flameScale)
            .accessibilityHidden(true)
            if !lit {
                Text(StreakIntroText.holdHint)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.textSecondary)
                    .textCase(.uppercase)
                    .offset(y: ringSize / 2 + 26)
                    .opacity(pressing ? 0 : 1)
            } else {
                Text(StreakIntroText.lit)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.streak)
                    .textCase(.uppercase)
                    .offset(y: ringSize / 2 + 26)
            }
        }
        .frame(width: ringSize + 40, height: ringSize + 40)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !pressing, !lit else { return }
                    pressing = true
                    run(filling: true)
                }
                .onEnded { _ in
                    guard pressing else { return }
                    pressing = false
                    if !lit { run(filling: false) }
                }
        )
        .accessibilityElement()
        .accessibilityLabel(StreakIntroText.holdAccessibility)
        .accessibilityValue(lit ? StreakIntroText.lit : "\(Int((progress * 100).rounded()))%")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if !lit { light() } }
    }

    private var flameScale: CGFloat {
        guard !reduceMotion else { return 1 }
        let base = 0.8 + 0.3 * progress
        return burst ? base * 1.15 : base
    }

    /// Fills while held, drains when let go, a frame at a time.
    private func run(filling: Bool) {
        loop?.cancel()
        loop = Task { @MainActor in
            var last = Date()
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16))
                guard !Task.isCancelled else { return }
                let now = Date()
                let next = StreakIntroRules.progress(from: progress, elapsed: now.timeIntervalSince(last), filling: filling)
                last = now
                progress = next
                let tick = StreakIntroRules.tick(next)
                if filling {
                    // A tick at each tenth reached while filling; none with Reduce Motion, which keeps only the success.
                    if tick > lastTick, !reduceMotion, tick < StreakIntroRules.tickSteps { ticks += 1 }
                    lastTick = max(lastTick, tick)
                    if next >= 1 {
                        light()
                        return
                    }
                } else {
                    lastTick = tick
                    if next <= 0 { return }
                }
            }
        }
    }

    /// The ring is full: the burst, the success haptic, the count up, then Continue.
    private func light() {
        loop?.cancel()
        progress = 1
        lit = true
        successes += 1
        withAnimation(Motion.adjusted(Motion.press, reduceMotion: reduceMotion)) { burst = true }
        let target = max(streak, 0)
        guard target > 0 else { return }
        guard !reduceMotion else {
            shown = target
            return
        }
        // Up from 0 in at most 20 steps over about 0.8 s, so a long streak takes no longer than a short one.
        let steps = min(target, 20)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            for index in 1...steps {
                try? await Task.sleep(for: .milliseconds(40))
                withAnimation(.snappy(duration: 0.2)) { shown = index == steps ? target : target * index / steps }
            }
        }
    }
}

/// Step two: where the streak stands, and how it is kept.
struct StreakIntroEndStep: View {
    let state: StreakIntroState
    let streak: Int
    let onDone: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 24) {
                    ZStack {
                        Circle().fill(Palette.streak.opacity(0.15)).frame(width: 120, height: 120)
                        Image(systemName: state == .noStreak ? "flame" : "flame.fill")
                            .font(.system(size: 56))
                            .foregroundStyle(state == .noStreak ? AnyShapeStyle(Palette.muted) : AnyShapeStyle(LinearGradient(colors: [Palette.amber, Palette.accent], startPoint: .top, endPoint: .bottom)))
                    }
                    .accessibilityHidden(true)
                    .padding(.top, 40)
                    VStack(spacing: 10) {
                        Text(StreakIntroText.title(state, count: streak))
                            .font(.title.weight(.bold))
                            .multilineTextAlignment(.center)
                        Text(StreakIntroText.body(state))
                            .font(.body)
                            .foregroundStyle(Palette.textSecondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 8)
                    VStack(alignment: .leading, spacing: 18) {
                        row(symbol: "checkmark.circle.fill", tint: Palette.done, title: StreakIntroText.keepTitle, detail: StreakIntroText.keepDetail)
                        row(symbol: "snowflake", tint: Palette.sky, title: StreakIntroText.freezeTitle, detail: StreakIntroText.freezeDetail)
                        row(
                            symbol: "flag.checkered", tint: Palette.streak, title: StreakIntroText.milestoneTitle,
                            detail: StreakIntroRules.nextMilestone(after: streak).map(StreakIntroText.milestoneNext) ?? StreakIntroText.milestonePassed
                        )
                    }
                    .padding(18)
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                .padding(.horizontal, 24)
            }
            Button(action: onDone) {
                Text(StreakIntroText.done).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .prominentButtonStyle()
            .tint(Palette.accent)
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
    }

    private func row(symbol: String, tint: Color, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(tint)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

public extension View {
    /// Shows the streak introduction when its model says so, over the whole app.
    func streakIntro(_ model: StreakIntroModel) -> some View {
        // Read here, in the caller's body, so the view follows the model.
        let state = model.presented
        let streak = model.streak
        return fullScreenCover(isPresented: Binding(get: { state != nil }, set: { if !$0 { model.finish(held: false) } })) {
            StreakIntroScreen(state: state ?? .noStreak, streak: streak) { held in model.finish(held: held) }
        }
    }
}
