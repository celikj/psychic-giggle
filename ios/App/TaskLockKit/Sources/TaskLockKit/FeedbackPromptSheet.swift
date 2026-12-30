import SwiftUI

enum FeedbackPromptText {
    static let detail = String(localized: "feedback.prompt.detail", defaultValue: "One tap helps decide what gets fixed next.")
    static let worksWell = String(localized: "feedback.prompt.works_well", defaultValue: "It works well for me")
    static let hardToUse = String(localized: "feedback.prompt.hard_to_use", defaultValue: "It's hard to set up or use")
    static let notBlocking = String(localized: "feedback.prompt.not_blocking", defaultValue: "Apps aren't blocked as expected")
    static let missingFeature = String(localized: "feedback.prompt.missing_feature", defaultValue: "Something I need is missing")
    static let other = String(localized: "feedback.prompt.other", defaultValue: "Something else")
    static let noteTitle = String(localized: "feedback.prompt.note.title", defaultValue: "Thank you! Want to tell me more?")
    static let noteDetail = String(localized: "feedback.prompt.note.detail", defaultValue: "Your note opens in your mail app and goes straight to the developer.")

    static func choice(_ answer: FeedbackAnswer) -> String {
        switch answer {
        case .worksWell: return worksWell
        case .hardToUse: return hardToUse
        case .notBlocking: return notBlocking
        case .missingFeature: return missingFeature
        case .other: return other
        }
    }
}

public struct FeedbackPromptSheet: View {
    @Bindable var model: FeedbackPromptModel
    @FocusState private var writing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(model: FeedbackPromptModel) {
        self.model = model
    }

    public var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 20) {
                switch model.step {
                case .question: question
                case .note: note
                case .sent: sent
                }
            }
            .padding(24)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Palette.page)
        .animation(Motion.adjusted(.easeInOut(duration: Motion.easeSeconds), reduceMotion: reduceMotion), value: model.step)
        .onDisappear { model.sheetClosed() }
    }

    @ViewBuilder private var question: some View {
        header(model.title, model.detail)
        VStack(spacing: 8) {
            ForEach(FeedbackAnswer.allCases, id: \.rawValue) { answer in
                Button {
                    Haptic.selection()
                    model.choose(answer)
                } label: {
                    Text(FeedbackPromptText.choice(answer))
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 12)
                        .padding(.horizontal, 16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        Button(PreRatingText.notNow) { model.finish() }
            .secondaryButtonStyle()
    }

    @ViewBuilder private var note: some View {
        header(FeedbackPromptText.noteTitle, FeedbackPromptText.noteDetail)
        ZStack(alignment: .topLeading) {
            if model.note.isEmpty {
                Text(PreRatingText.feedbackPlaceholder)
                    .foregroundStyle(Palette.textTertiary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 8)
            }
            TextEditor(text: $model.note)
                .focused($writing)
                .scrollContentBackground(.hidden)
        }
        .frame(minHeight: 110, maxHeight: 160)
        .padding(8)
        .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        Button {
            writing = false
            model.send()
        } label: { Text(PreRatingText.send).frame(maxWidth: .infinity) }
            .prominentButtonStyle()
            .disabled(!model.canSend)
        Button(PreRatingText.done) { model.finish() }
            .secondaryButtonStyle()
    }

    @ViewBuilder private var sent: some View {
        header(PreRatingText.sentTitle, PreRatingText.sentDetail)
        Button { model.finish() } label: { Text(PreRatingText.done).frame(maxWidth: .infinity) }
            .prominentButtonStyle()
    }

    private func header(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.title3.weight(.bold))
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(Palette.textSecondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }
}
