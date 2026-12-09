import SwiftUI

// The paywall dismiss-reason question's screen (roadmap P1-17, natively
// P3-08): the port of src/components/DismissReasonSheet.tsx. A bottom
// sheet with the question, the four fixed answers in order and a Skip of
// the same weight; the App target presents it through the router after the
// paywall's cover is gone, as a card half way up whose rows scroll when the
// text outgrows it, and a tap or swipe outside counts as a skip.
// No free text, ever.
//
// It imports SwiftUI and nothing of Screen Time frameworks. The texts are
// the web layer's (`paywall.survey.*` and `skip`), frozen in
// scripts/native-strings/web-messages.json; the English here must stay
// verbatim, the sync script checks it.

/// English source copy (keys for P2-07's String Catalog). The keys are the
/// web layer's, so the catalog takes its translations from the frozen
/// snapshot; the body's `{appName}` is the display name, from the single
/// source the caller passes in.
public enum DismissReasonText {
    public static let title = String(localized: "paywall.survey.title", defaultValue: "Before you go")
    public static func body(_ appName: String) -> String {
        String(localized: "paywall.survey.body", defaultValue: "What kept you from upgrading today? One tap helps shape \(appName). We'll only ask once.")
    }
    public static let expensive = String(localized: "paywall.survey.expensive", defaultValue: "Too expensive")
    public static let later = String(localized: "paywall.survey.later", defaultValue: "Maybe later")
    public static let unneeded = String(localized: "paywall.survey.unneeded", defaultValue: "I don't need Premium")
    public static let other = String(localized: "paywall.survey.other", defaultValue: "Something else")
    public static let skip = String(localized: "skip", defaultValue: "Skip")

    /// The label of a reason's choice.
    public static func choice(_ reason: DismissReasonRules.Reason) -> String {
        switch reason {
        case .tooExpensive: return expensive
        case .maybeLater: return later
        case .notNeeded: return unneeded
        case .other: return other
        }
    }
}

/// The question's view model. The App target writes `tl_paywall_reason_asked`
/// when it holds the question (so a skip still counts as asked), makes this
/// when the question opens (`onOpen` runs then), and hands each answer over
/// (`onAnswer`) once: a double tap sends one answer, and once Premium arrived
/// (`dismissSilently`) nothing is sent at all.
@MainActor
public final class DismissReasonModel: ObservableObject {
    /// The display name, for the body's `{appName}`.
    public let appName: String
    /// The paywall the question is about: the answer's properties carry its context.
    public let asking: DismissReasonRules.AskingItem

    private let onAnswer: @MainActor (DismissReasonRules.Answer) -> Void
    private var settled = false

    /// `onOpen` runs once, at init: the question is on its way. The asked flag is not written here; the App target wrote it before, when it held the question.
    public init(appName: String, asking: DismissReasonRules.AskingItem, onOpen: @escaping @MainActor () -> Void = {}, onAnswer: @escaping @MainActor (DismissReasonRules.Answer) -> Void) {
        self.appName = appName
        self.asking = asking
        self.onAnswer = onAnswer
        onOpen()
    }

    /// An answer, a reason or the skip. Sent once; later taps do nothing.
    public func answer(_ reason: DismissReasonRules.Answer) {
        guard !settled else { return }
        settled = true
        onAnswer(reason)
    }

    /// Premium arrived while the question was open: it just goes away, unanswered and unreported.
    public func dismissSilently() {
        settled = true
    }

    /// Whether an answer can still be sent.
    public var isAsking: Bool { !settled }
}

/// The question's view: the title, the body, the four choices in the fixed
/// order, then the Skip, every one as easy as the others.
public struct DismissReasonSheet: View {
    @ObservedObject var model: DismissReasonModel

    public init(model: DismissReasonModel) {
        self.model = model
    }

    public var body: some View {
        // The rows scroll when the text outgrows the card (the largest accessibility sizes, a small phone), so each stays reachable.
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                Text(DismissReasonText.title)
                    .font(.title3.bold())
                    .foregroundStyle(.primary)
                Text(DismissReasonText.body(model.appName))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
                VStack(spacing: 8) {
                    ForEach(DismissReasonRules.reasons, id: \.rawValue) { reason in
                        Button {
                            model.answer(reason.asAnswer)
                        } label: {
                            Text(DismissReasonText.choice(reason))
                                .font(.subheadline.weight(.medium))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 12)
                                .padding(.horizontal, 16)
                        }
                        .buttonStyle(.plain)
                        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                    }
                    Button {
                        model.answer(.skipped)
                    } label: {
                        Text(DismissReasonText.skip)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 20)
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        // The rounded typeface every cover has (the final audit's F20).
        .fontDesign(.rounded)
        .background(Color(.systemBackground))
    }
}
