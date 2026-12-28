import SwiftUI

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

    public static func choice(_ reason: DismissReasonRules.Reason) -> String {
        switch reason {
        case .tooExpensive: return expensive
        case .maybeLater: return later
        case .notNeeded: return unneeded
        case .other: return other
        }
    }
}

@MainActor
public final class DismissReasonModel: ObservableObject {
    public let appName: String
    public let asking: DismissReasonRules.AskingItem

    private let onAnswer: @MainActor (DismissReasonRules.Answer) -> Void
    private var settled = false

    public init(appName: String, asking: DismissReasonRules.AskingItem, onOpen: @escaping @MainActor () -> Void = {}, onAnswer: @escaping @MainActor (DismissReasonRules.Answer) -> Void) {
        self.appName = appName
        self.asking = asking
        self.onAnswer = onAnswer
        onOpen()
    }

    public func answer(_ reason: DismissReasonRules.Answer) {
        guard !settled else { return }
        settled = true
        onAnswer(reason)
    }

    public func dismissSilently() {
        settled = true
    }

    public var isAsking: Bool { !settled }
}

public struct DismissReasonSheet: View {
    @ObservedObject var model: DismissReasonModel

    public init(model: DismissReasonModel) {
        self.model = model
    }

    public var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                Text(DismissReasonText.title)
                    .font(.title3.bold())
                    .foregroundStyle(.primary)
                Text(DismissReasonText.body(model.appName))
                    .font(.footnote)
                    .foregroundStyle(Palette.textSecondary)
                    .padding(.top, 4)
                VStack(spacing: 8) {
                    ForEach(DismissReasonRules.reasons, id: \.rawValue) { reason in
                        Button {
                            Haptic.selection()
                            model.answer(reason.asAnswer)
                        } label: {
                            Text(DismissReasonText.choice(reason))
                                .font(.subheadline.weight(.medium))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 12)
                                .padding(.horizontal, 16)
                        }
                        .buttonStyle(.plain)
                        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 12))
                    }
                    Button {
                        model.answer(.skipped)
                    } label: {
                        Text(DismissReasonText.skip)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Palette.textSecondary)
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
        .background(Palette.page)
    }
}
