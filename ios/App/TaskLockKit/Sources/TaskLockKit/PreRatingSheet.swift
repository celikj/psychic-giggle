import SwiftUI
import UIKit

enum PreRatingText {
    static func mailSubject(_ appName: String) -> String {
        String(localized: "prerating.mail.subject", defaultValue: "Feedback on \(appName)")
    }
    static func ratingTitle(_ appName: String) -> String {
        String(localized: "prerating.rating.title", defaultValue: "How is \(appName) working for you?")
    }
    static let tapAStar = String(localized: "prerating.rating.tap", defaultValue: "Tap a star")
    static let one = String(localized: "prerating.word.one", defaultValue: "Not for me")
    static let two = String(localized: "prerating.word.two", defaultValue: "Could be better")
    static let three = String(localized: "prerating.word.three", defaultValue: "It's okay")
    static let four = String(localized: "prerating.word.four", defaultValue: "I like it")
    static let five = String(localized: "prerating.word.five", defaultValue: "I love it")
    static func word(for rating: Int) -> String {
        switch rating {
        case 1: return one
        case 2: return two
        case 3: return three
        case 4: return four
        case 5: return five
        default: return tapAStar
        }
    }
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

    static let commentTitle = String(localized: "prerating.comment.title", defaultValue: "Want to add a few words?")
    static let commentDetail = String(localized: "prerating.comment.detail", defaultValue: "A short review on the App Store tells other people what to expect.")
    static let writeReview = String(localized: "prerating.comment.write", defaultValue: "Write a review")
}

public struct PreRatingSheet: View {
    static let peekSize: CGFloat = 104
    static let starSize: CGFloat = 36
    static let wordHoldSeconds: TimeInterval = 0.9

    @Bindable var model: PreRatingModel
    let wear: LockWear
    let onHeight: @MainActor (CGFloat) -> Void
    @State private var lit = 0
    @State private var pending: Task<Void, Never>?
    @FocusState private var writing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(model: PreRatingModel, wear: LockWear = .nothing, onHeight: @escaping @MainActor (CGFloat) -> Void = { _ in }) {
        self.model = model
        self.wear = wear
        self.onHeight = onHeight
    }

    public var body: some View {
        ZStack {
            Palette.house.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    Capsule()
                        .fill(Palette.houseScreen.opacity(0.3))
                        .frame(width: 36, height: 5)
                        .padding(.top, 8)
                        .accessibilityHidden(true)
                    if showsPeek {
                        HouseLock(size: Self.peekSize, mood: mood, wear: wear, playful: true)
                            .padding(.top, HouseLock.headroom(size: Self.peekSize, mood: .open, wear: wear) + 12)
                            .transition(Motion.step(reduceMotion: reduceMotion))
                    }
                    ZStack {
                        switch model.step {
                        case .rating: ratingStep.transition(Motion.step(reduceMotion: reduceMotion))
                        case .feedback: feedbackStep.transition(Motion.step(reduceMotion: reduceMotion))
                        case .thanksRating: thanksStep.transition(Motion.step(reduceMotion: reduceMotion))
                        case .thanksComment: commentStep.transition(Motion.step(reduceMotion: reduceMotion))
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                    .padding(.bottom, 16)
                    .frame(maxWidth: 520)
                }
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self) { $0.size.height.rounded(.up) } action: { onHeight($0) }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .tint(Palette.accent)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: model.step)
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: model.feedbackSent)
        .onChange(of: model.step) { _, step in
            if step == .thanksRating { Haptic.success() }
        }
        .onDisappear {
            settle()
            model.sheetClosed()
        }
    }

    private var showsPeek: Bool { model.step != .feedback || model.feedbackSent }

    private var mood: LockMood {
        switch model.step {
        case .rating: return PreRatingRules.mood(for: lit)
        case .thanksRating: return .open
        case .feedback, .thanksComment: return .almost
        }
    }

    private var ratingStep: some View {
        VStack(spacing: 0) {
            HouseTitle(title: PreRatingText.ratingTitle(model.appName))
            HStack(spacing: 4) {
                ForEach(Array(PreRatingRules.stars), id: \.self) { star($0) }
            }
            .padding(.top, 16)
            Text(PreRatingText.word(for: lit))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(lit == 0 ? Palette.houseScreen.opacity(0.68) : Palette.visitor)
                .contentTransition(.opacity)
                .animation(Motion.fade, value: lit)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.top, 8)
            HouseTextButton(title: PreRatingText.notNow) { leave() }
                .padding(.top, 12)
        }
    }

    private func star(_ count: Int) -> some View {
        let on = count <= lit
        return Button {
            tap(count)
        } label: {
            AppIcon.image("star.fill")
                .font(.system(size: Self.starSize))
                .foregroundStyle(on ? Palette.visitor : Palette.houseScreen.opacity(0.35))
                .scaleEffect(on ? 1.08 : 1)
                .animation(Motion.adjusted(Motion.check.delay(Double(count) * Motion.flyStagger), reduceMotion: reduceMotion), value: lit)
                .frame(width: 52, height: 52)
                .contentShape(Rectangle())
        }
        .buttonStyle(HousePress())
        .accessibilityLabel(PreRatingText.starLabel(count))
        .accessibilityAddTraits(count == lit ? .isSelected : [])
    }

    private var feedbackStep: some View {
        VStack(spacing: 16) {
            if model.feedbackSent {
                HouseTitle(title: PreRatingText.sentTitle, detail: PreRatingText.sentDetail)
                HouseButton(title: PreRatingText.done) { model.finish() }
            } else {
                HouseTitle(title: PreRatingText.feedbackTitle, detail: PreRatingText.feedbackDetail)
                ZStack(alignment: .topLeading) {
                    if model.feedback.isEmpty {
                        Text(PreRatingText.feedbackPlaceholder)
                            .foregroundStyle(Palette.houseScreen.opacity(0.55))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 8)
                            .accessibilityHidden(true)
                    }
                    TextEditor(text: $model.feedback)
                        .foregroundStyle(Palette.houseScreen)
                        .scrollContentBackground(.hidden)
                        .focused($writing)
                        .accessibilityLabel(PreRatingText.feedbackPlaceholder)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .frame(height: 120)
                .background(Palette.houseRaised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                VStack(spacing: 4) {
                    HouseButton(title: PreRatingText.send, disabled: !model.canSend) {
                        writing = false
                        model.sendFeedback()
                    }
                    HouseTextButton(title: PreRatingText.notNow) { model.skip() }
                }
            }
        }
        .onAppear { writing = !model.feedbackSent }
    }

    private var thanksStep: some View {
        VStack(spacing: 20) {
            HouseTitle(title: PreRatingText.thanksTitle, detail: PreRatingText.thanksDetail(model.appName))
            VStack(spacing: 4) {
                HouseButton(title: PreRatingText.rate) { model.rateOnAppStore() }
                HouseTextButton(title: PreRatingText.notNow) { model.skip() }
            }
        }
    }

    private var commentStep: some View {
        VStack(spacing: 20) {
            HouseTitle(title: PreRatingText.commentTitle, detail: PreRatingText.commentDetail)
            VStack(spacing: 4) {
                HouseButton(title: PreRatingText.writeReview) { model.writeReview() }
                HouseTextButton(title: PreRatingText.done) { model.finish() }
            }
        }
    }

    private func tap(_ count: Int) {
        guard model.step == .rating else { return }
        Haptic.selection()
        lit = count
        pending?.cancel()
        pending = Task { @MainActor in
            try? await Task.sleep(for: .seconds(Self.wordHoldSeconds))
            guard !Task.isCancelled else { return }
            pending = nil
            model.choose(count)
        }
    }

    private func settle() {
        guard pending != nil else { return }
        pending?.cancel()
        pending = nil
        model.choose(lit)
    }

    private func leave() {
        pending?.cancel()
        pending = nil
        model.skip()
    }
}

public final class PreRatingHost: UIHostingController<PreRatingSheet> {
    static let firstHeight: CGFloat = 420
    static let padWidth: CGFloat = 440

    private final class Relay {
        var changed: (@MainActor (CGFloat) -> Void)?
    }

    public private(set) var contentHeight = PreRatingHost.firstHeight

    public init(model: PreRatingModel, wear: LockWear) {
        let relay = Relay()
        super.init(rootView: PreRatingSheet(model: model, wear: wear, onHeight: { relay.changed?($0) }))
        relay.changed = { [weak self] in self?.fit($0) }
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = PaletteToken.house.uiColor
        modalPresentationStyle = .formSheet
        preferredContentSize = CGSize(width: Self.padWidth, height: contentHeight)
        guard let sheet = sheetPresentationController else { return }
        sheet.detents = [.custom(identifier: .init("content")) { [weak self] context in
            min(self?.contentHeight ?? Self.firstHeight, context.maximumDetentValue)
        }]
        sheet.prefersGrabberVisible = false
        sheet.preferredCornerRadius = 28
        sheet.prefersEdgeAttachedInCompactHeight = true
        sheet.widthFollowsPreferredContentSizeWhenEdgeAttached = true
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        return nil
    }

    private func fit(_ height: CGFloat) {
        guard height > 0, height != contentHeight else { return }
        contentHeight = height
        preferredContentSize = CGSize(width: Self.padWidth, height: height)
        guard let sheet = sheetPresentationController else { return }
        guard viewIfLoaded?.window != nil, !UIAccessibility.isReduceMotionEnabled else {
            sheet.invalidateDetents()
            return
        }
        sheet.animateChanges { sheet.invalidateDetents() }
    }
}
