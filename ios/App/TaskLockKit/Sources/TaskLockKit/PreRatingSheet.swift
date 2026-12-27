import SwiftUI

// The rating sheet's view (roadmap P3-20): one step at a time, each sliding
// in as the last goes, with a tick on every star and a success tap on the
// thanks. The App Target presents it in a sheet (`ReviewPrompter`).

enum PreRatingText {
    static func ratingTitle(_ appName: String) -> String {
        String(localized: "prerating.rating.title", defaultValue: "How is \(appName) working for you?")
    }
    static let ratingDetail = String(localized: "prerating.rating.detail", defaultValue: "Tap a star to rate your experience so far.")
    static func starLabel(_ count: Int) -> String {
        count == 1
            ? String(localized: "prerating.star.one", defaultValue: "1 star")
            : String(localized: "prerating.star.other", defaultValue: "\(count) stars")
    }
    static let notNow = String(localized: "prerating.not_now", defaultValue: "Not now")

    static let feedbackTitle = String(localized: "prerating.feedback.title", defaultValue: "What could be better?")
    static let feedbackDetail = String(localized: "prerating.feedback.detail", defaultValue: "Tell us what got in your way. Your note goes straight to the developer.")
    static let feedbackPlaceholder = String(localized: "prerating.feedback.placeholder", defaultValue: "Write your thoughts here")
    static let send = String(localized: "prerating.feedback.send", defaultValue: "Send")
    static let sentTitle = String(localized: "prerating.feedback.sent.title", defaultValue: "Thank you for the honesty")
    static let sentDetail = String(localized: "prerating.feedback.sent.detail", defaultValue: "Your mail app has the note ready. Every message is read.")
    static let done = String(localized: "prerating.done", defaultValue: "Done")

    static let thanksTitle = String(localized: "prerating.thanks.title", defaultValue: "Glad to hear it!")
    static func thanksDetail(_ appName: String) -> String {
        String(localized: "prerating.thanks.detail", defaultValue: "A rating on the App Store helps other people find \(appName).")
    }
    static let rate = String(localized: "prerating.thanks.rate", defaultValue: "Rate on the App Store")

    static let commentTitle = String(localized: "prerating.comment.title", defaultValue: "Thanks for the rating")
    static let commentDetail = String(localized: "prerating.comment.detail", defaultValue: "Got a minute more? A few words in a review mean a lot.")
    static let writeReview = String(localized: "prerating.comment.write", defaultValue: "Write a review")
}

/// The rating sheet: the star question, then thanks and the App Store, or a note to the developer.
public struct PreRatingSheet: View {
    @Bindable var model: PreRatingModel
    /// The stars lit while the chosen count settles, before the step moves on.
    @State private var lit = 0
    @FocusState private var writing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(model: PreRatingModel) {
        self.model = model
    }

    public var body: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Color.secondary.opacity(0.35))
                .frame(width: 36, height: 5)
                .padding(.top, 8)
            ZStack {
                switch model.step {
                case .rating: ratingStep.transition(stepTransition)
                case .feedback: feedbackStep.transition(stepTransition)
                case .thanksRating: thanksStep.transition(stepTransition)
                case .thanksComment: commentStep.transition(stepTransition)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            .frame(maxWidth: 520)
        }
        .frame(maxWidth: .infinity)
        .animation(Motion.adjusted(.spring(response: 0.45, dampingFraction: 0.85), reduceMotion: reduceMotion), value: model.step)
        .animation(Motion.adjusted(.easeInOut(duration: Motion.easeSeconds), reduceMotion: reduceMotion), value: model.feedbackSent)
        .onChange(of: model.step) { _, step in
            if step == .thanksRating || step == .thanksComment { Haptic.success() }
        }
        .onDisappear { model.sheetClosed() }
    }

    private var stepTransition: AnyTransition {
        .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity))
    }

    // MARK: The steps

    private var ratingStep: some View {
        VStack(spacing: 20) {
            AppIcon.image("star.bubble.fill")
                .font(.system(size: 44))
                .foregroundStyle(.yellow)
                .symbolEffect(.bounce, value: reduceMotion ? 0 : lit)
            header(PreRatingText.ratingTitle(model.appName), PreRatingText.ratingDetail)
            HStack(spacing: 10) {
                ForEach(Array(PreRatingRules.stars), id: \.self) { count in
                    Button {
                        tap(count)
                    } label: {
                        AppIcon.image(count <= lit ? "star.fill" : "star")
                            .font(.system(size: 36, weight: .semibold))
                            .foregroundStyle(count <= lit ? Color.yellow : Color.secondary.opacity(0.5))
                            .scaleEffect(count <= lit ? 1.12 : 1)
                            .animation(Motion.adjusted(.spring(response: 0.3, dampingFraction: 0.55).delay(Double(count) * 0.03), reduceMotion: reduceMotion), value: lit)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(PreRatingText.starLabel(count))
                }
            }
            .disabled(lit > 0)
            Button(PreRatingText.notNow) { model.skip() }
                .secondaryButtonStyle()
        }
    }

    private var feedbackStep: some View {
        VStack(spacing: 16) {
            if model.feedbackSent {
                AppIcon.image("envelope.badge.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(.tint)
                    .symbolEffect(.bounce, value: model.feedbackSent)
                header(PreRatingText.sentTitle, PreRatingText.sentDetail)
                Button { model.finish() } label: { Text(PreRatingText.done).frame(maxWidth: .infinity) }
                    .prominentButtonStyle()
            } else {
                header(PreRatingText.feedbackTitle, PreRatingText.feedbackDetail)
                ZStack(alignment: .topLeading) {
                    if model.feedback.isEmpty {
                        Text(PreRatingText.feedbackPlaceholder)
                            .foregroundStyle(Palette.textTertiary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 8)
                    }
                    TextEditor(text: $model.feedback)
                        .focused($writing)
                        .scrollContentBackground(.hidden)
                }
                .frame(minHeight: 110, maxHeight: 160)
                .padding(8)
                .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                Button {
                    writing = false
                    model.sendFeedback()
                } label: { Text(PreRatingText.send).frame(maxWidth: .infinity) }
                    .prominentButtonStyle()
                    .disabled(!model.canSend)
                Button(PreRatingText.notNow) { model.skip() }
                    .secondaryButtonStyle()
            }
        }
        .onAppear { writing = !model.feedbackSent }
    }

    private var thanksStep: some View {
        VStack(spacing: 20) {
            AppIcon.image("heart.fill")
                .font(.system(size: 44))
                .foregroundStyle(.pink)
                .symbolEffect(.bounce, value: model.step)
            header(PreRatingText.thanksTitle, PreRatingText.thanksDetail(model.appName))
            Button { model.rateOnAppStore() } label: { Text(PreRatingText.rate).frame(maxWidth: .infinity) }
                .prominentButtonStyle()
            Button(PreRatingText.notNow) { model.skip() }
                .secondaryButtonStyle()
        }
    }

    private var commentStep: some View {
        VStack(spacing: 20) {
            AppIcon.image("text.bubble.fill")
                .font(.system(size: 44))
                .foregroundStyle(.tint)
            header(PreRatingText.commentTitle, PreRatingText.commentDetail)
            Button { model.writeReview() } label: { Text(PreRatingText.writeReview).frame(maxWidth: .infinity) }
                .prominentButtonStyle()
            Button(PreRatingText.done) { model.finish() }
                .secondaryButtonStyle()
        }
    }

    private func header(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.title3.weight(.bold))
                .multilineTextAlignment(.center)
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// A star: the stars up to it light one after another with a tick, then the step moves on once they have settled.
    private func tap(_ count: Int) {
        guard lit == 0 else { return }
        Haptic.selection()
        lit = count
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            model.choose(count)
        }
    }
}
