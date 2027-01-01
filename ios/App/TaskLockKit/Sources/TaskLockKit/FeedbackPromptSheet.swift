import SwiftUI
import UIKit

enum FeedbackPromptText {
    static let detail = String(localized: "feedback.prompt.detail", defaultValue: "We read every message, and it decides what we fix next.")
    static let placeholder = String(localized: "feedback.prompt.placeholder", defaultValue: "Anything that bugs you, or something you miss")
    static let worksWell = String(localized: "feedback.prompt.works_well", defaultValue: "It works well for me")
    static let thanksTitle = String(localized: "feedback.prompt.thanks.title", defaultValue: "Glad to hear it!")
    static let thanksDetail = String(localized: "feedback.prompt.thanks.detail", defaultValue: "Thank you for telling us.")

    static let copyTitle = String(localized: "feedback.prompt.copy.title", defaultValue: "No mail app could open")
    static func copyDetail(_ address: String) -> String {
        String(localized: "feedback.prompt.copy.detail", defaultValue: "Your message is still here. Copy it and send it to \(address).")
    }
    static let copy = String(localized: "feedback.prompt.copy.button", defaultValue: "Copy the message")
    static let copied = String(localized: "feedback.prompt.copy.done", defaultValue: "Copied")

    static let giftTitle = String(localized: "feedback.gift.title", defaultValue: "A gift for you")
    static let giftDetail = String(localized: "feedback.gift.detail", defaultValue: "You were here early. This lock opens without a task.")
    static let giftOpen = String(localized: "feedback.gift.open", defaultValue: "Open it")
    static let giftYear = String(localized: "feedback.gift.year", defaultValue: "1 year of Premium is yours")
    static func giftUntil(_ date: String) -> String {
        String(localized: "feedback.gift.until", defaultValue: "Until \(date)")
    }
    static let giftThanks = String(localized: "feedback.gift.thanks", defaultValue: "Thank you for being one of our first users. It's already on: nothing to pay, nothing renews.")
    static let giftTell = String(localized: "feedback.gift.tell", defaultValue: "Tell us what to improve")
    static let signature = "Ali Firat"
}

public struct FeedbackPromptSheet: View {
    static let peekSize: CGFloat = 72

    @Bindable var model: FeedbackPromptModel
    let wear: LockWear
    let onHeight: @MainActor (CGFloat) -> Void
    @FocusState private var writing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(model: FeedbackPromptModel, wear: LockWear = .nothing, onHeight: @escaping @MainActor (CGFloat) -> Void = { _ in }) {
        self.model = model
        self.wear = wear
        self.onHeight = onHeight
    }

    public var body: some View {
        HouseSheetPage(onHeight: onHeight) {
            if model.step == .wrapped || model.step == .opened {
                GiftPeek(opened: model.step == .opened, wear: wear) { model.open() }
                    .transition(Motion.step(reduceMotion: reduceMotion))
            } else if !writing {
                HouseLock(size: Self.peekSize, mood: model.step == .sent ? .open : .almost, wear: wear, playful: true)
                    .padding(.top, HouseLock.headroom(size: Self.peekSize, mood: .open, wear: wear) + 12)
                    .transition(Motion.step(reduceMotion: reduceMotion))
            }
            ZStack {
                switch model.step {
                case .wrapped: wrapped.transition(Motion.step(reduceMotion: reduceMotion))
                case .opened: opened.transition(Motion.step(reduceMotion: reduceMotion))
                case .question: question.transition(Motion.step(reduceMotion: reduceMotion))
                case .copy: copy.transition(Motion.step(reduceMotion: reduceMotion))
                case .sent: sent.transition(Motion.step(reduceMotion: reduceMotion))
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, 16)
            .frame(maxWidth: 520)
        }
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: model.step)
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: writing)
        .onChange(of: model.step) { _, step in
            if step == .opened { Haptic.success() }
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
        .onDisappear { model.sheetClosed() }
    }

    private var wrapped: some View {
        VStack(spacing: 20) {
            HouseTitle(title: FeedbackPromptText.giftTitle, detail: FeedbackPromptText.giftDetail)
            VStack(spacing: 4) {
                HouseButton(title: FeedbackPromptText.giftOpen, red: true) { model.open() }
                HouseTextButton(title: PreRatingText.notNow) { model.finish() }
            }
        }
    }

    private var opened: some View {
        VStack(spacing: 20) {
            VStack(spacing: 8) {
                HouseTitle(title: FeedbackPromptText.giftYear)
                if let until = model.giftUntil {
                    Text(FeedbackPromptText.giftUntil(until.formatted(date: .long, time: .omitted)))
                        .font(.headline)
                        .foregroundStyle(Palette.visitor)
                }
                Text(FeedbackPromptText.giftThanks)
                    .font(.subheadline)
                    .foregroundStyle(Palette.houseScreen.opacity(0.68))
                Text(verbatim: "- \(FeedbackPromptText.signature)")
                    .font(.custom("SnellRoundhand-Bold", size: 28, relativeTo: .title2))
                    .foregroundStyle(Palette.houseScreen)
                    .padding(.top, 4)
                    .accessibilityLabel(Text(verbatim: FeedbackPromptText.signature))
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 4) {
                HouseButton(title: FeedbackPromptText.giftTell, red: true) { model.ask() }
                HouseTextButton(title: PreRatingText.notNow) { model.finish() }
            }
        }
    }

    private var question: some View {
        VStack(spacing: 16) {
            HouseTitle(title: model.title, detail: model.detail)
            HouseNoteField(text: $model.note, placeholder: FeedbackPromptText.placeholder, writing: $writing)
            VStack(spacing: 4) {
                HouseButton(title: PreRatingText.send, disabled: !model.canSend, red: true) {
                    writing = false
                    Task { await model.send() }
                }
                HouseTextButton(title: FeedbackPromptText.worksWell) {
                    writing = false
                    model.worksWell()
                }
                HouseTextButton(title: PreRatingText.notNow) { model.finish() }
            }
        }
    }

    private var copy: some View {
        VStack(spacing: 16) {
            HouseTitle(title: FeedbackPromptText.copyTitle, detail: FeedbackPromptText.copyDetail(model.supportEmail))
            Text(model.note)
                .font(.body)
                .foregroundStyle(Palette.houseScreen)
                .lineLimit(5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(Palette.houseRaised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            VStack(spacing: 4) {
                HouseButton(title: model.copied ? FeedbackPromptText.copied : FeedbackPromptText.copy, red: true) {
                    Haptic.success()
                    model.copyNote()
                }
                HouseTextButton(title: PreRatingText.done) { model.finish() }
            }
        }
    }

    private var sent: some View {
        let happy = model.answer == .worksWell
        return VStack(spacing: 20) {
            HouseTitle(
                title: happy ? FeedbackPromptText.thanksTitle : PreRatingText.sentTitle,
                detail: happy ? FeedbackPromptText.thanksDetail : PreRatingText.sentDetail
            )
            HouseButton(title: PreRatingText.done, red: true) { model.finish() }
        }
    }
}

public final class FeedbackPromptHost: HouseSheetHost<FeedbackPromptSheet> {
    public init(model: FeedbackPromptModel, wear: LockWear) {
        super.init { FeedbackPromptSheet(model: model, wear: wear, onHeight: $0) }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        return nil
    }
}
