import SwiftUI
import TaskLockKit
import UIKit

// The paywall dismiss-reason question's app side (roadmap P1-17, natively
// P3-08): after a native paywall closed without buying, the rules decide
// (the kit's `DismissReasonRules`, the port of src/lib/dismissReason.ts) and
// the question shows as a sheet through the router — after the paywall's
// cover is gone, never stacked over it and never stacked over the weekly
// report (if that cover is still up, the question waits for it to close, as
// the web layer's sheet waited behind the report cover). The asked flag is
// written the moment the question opens, so a skip still counts; the answer
// goes out once, as `paywall_dismiss_reason`, and the `tl_paywall_dismiss`
// milestone is set once with it.

/// The dismiss-reason question's one driver per app.
@MainActor
final class DismissReasonPresenter {
    static let shared = DismissReasonPresenter()

    /// The question's host while it is on screen.
    private weak var host: UIViewController?
    /// The question's model while it is up: answers go through it, once.
    private var model: DismissReasonModel?
    /// A question the rules allowed while a cover (the weekly report) was up: shown when that cover closes.
    private var pending: DismissReasonRules.AskingItem?
    /// The sheet's outside-dismiss delegate, kept alive for the sheet's life.
    private var sheetDelegate: SheetDismissDelegate?
    /// Premium arriving while the question is up closes it with nothing sent.
    private var premiumListener: PurchaseService.Listener?

    private init() {
        premiumListener = PurchaseService.shared.listen { [weak self] in
            guard let self, let model = self.model, model.isAsking else { return }
            self.closeWithoutAnswer()
        }
    }

    // MARK: The decision

    /// Called after a native paywall's cover is gone (`PaywallPresenter`'s `onGone`), with the paywall's request and how it resolved. Nothing but a close of a paywall the user hit or opened can lead to the question.
    func afterDismiss(request: PaywallModel.Request, resolution: PaywallActions.Resolution) {
        guard resolution.outcome == .dismissed else { return }
        let inputs = DismissReasonRules.AskInputs(
            via: resolution.via ?? .withoutLocking,
            source: request.source,
            trigger: request.trigger,
            converted: false,
            asked: DismissReasonRules.isAsked(in: PersistedStore.shared),
            isPremium: PurchaseService.shared.isPremium,
            purchaseInFlight: resolution.purchaseInFlight ?? false,
            purchasePending: resolution.purchasePending ?? false
        )
        guard DismissReasonRules.shouldAsk(inputs) else { return }
        hold(request: request)
    }

    /// Stores the asked flag — the moment the question opens, so a skip still counts — and shows the question, or holds it while another cover is up.
    private func hold(request: PaywallModel.Request) {
        try? PersistedStore.shared.setText(
            DismissReasonRules.askedValue,
            forKey: StoredKey.paywallReasonAsked.rawValue,
            origin: .native
        )
        let item = DismissReasonRules.AskingItem(source: request.source, trigger: request.trigger, itemType: request.itemType)
        if NativeRouter.isPresented || NativeOnboardingPresenter.isPresented {
            // Another cover is up (the weekly report under its paywall): the question waits for it, as the web's sheet waited behind it.
            pending = item
            return
        }
        present(item)
    }

    /// The cover that held the question is gone: show it now. Called when the weekly report's cover closes and when the app comes to the foreground.
    func presentPendingIfDue() {
        guard let item = pending else { return }
        guard !NativeRouter.isPresented, !NativeOnboardingPresenter.isPresented else { return }
        pending = nil
        present(item)
    }

    // MARK: The sheet

    private func present(_ item: DismissReasonRules.AskingItem) {
        guard let shell = NativeRouter.shell else {
            // Nothing to present from (the shell is not up): asked for nothing, shown nothing. The flag stands: the question had its moment.
            return
        }
        let model = DismissReasonModel(
            appName: AppBrand.displayName,
            asking: item,
            onAnswer: { [weak self] answer in
                self?.answered(item, answer: answer)
            }
        )
        self.model = model
        ReviewPrompter.shared.setQuestionOpen(true)
        let host = UIHostingController(rootView: DismissReasonSheet(model: model))
        host.modalPresentationStyle = .pageSheet
        self.host = host
        // A tap or swipe outside is a skip, as the web sheet's backdrop was. UIKit
        // makes the presentation controller when the presentation begins, so the
        // delegate goes on in `onShown`, not here.
        let delegate = SheetDismissDelegate { [weak self] in
            MainActor.assumeIsolated { self?.dismissedOutside(item) }
        }
        sheetDelegate = delegate
        NativeRouter.present(host, from: shell) { [weak self] shown in
            guard let self else { return }
            if shown {
                self.host?.presentationController?.delegate = self.sheetDelegate
            }
            if !shown {
                // iOS refused the presentation: the question goes back to waiting, and is due when the next cover closes or the app comes back.
                self.model = nil
                self.host = nil
                self.sheetDelegate = nil
                ReviewPrompter.shared.setQuestionOpen(false)
                self.pending = item
            }
        }
    }

    /// An answer given through the sheet: report it once, then close.
    private func answered(_ item: DismissReasonRules.AskingItem, answer: DismissReasonRules.Answer) {
        send(item, answer: answer)
        close()
    }

    /// The sheet went away by itself (a swipe or tap outside): a skip. UIKit has taken it down already; the router is told, as the other two ways out tell it (the final audit's F7).
    private func dismissedOutside(_ item: DismissReasonRules.AskingItem) {
        send(item, answer: .skipped)
        let gone = host
        model = nil
        host = nil
        sheetDelegate = nil
        ReviewPrompter.shared.setQuestionOpen(false)
        if let gone { NativeRouter.didDismiss(gone) }
    }

    /// Premium arrived: the question goes away, unanswered and unreported (it still counts as asked).
    private func closeWithoutAnswer() {
        model?.dismissSilently()
        let going = host
        model = nil
        sheetDelegate = nil
        ReviewPrompter.shared.setQuestionOpen(false)
        if let going {
            if going.presentingViewController != nil, !going.isBeingDismissed {
                going.dismiss(animated: true)
            }
            NativeRouter.didDismiss(going)
        }
    }

    /// The question is over, however it ended.
    private func close() {
        let going = host
        model = nil
        sheetDelegate = nil
        ReviewPrompter.shared.setQuestionOpen(false)
        if let going {
            if going.presentingViewController != nil, !going.isBeingDismissed {
                going.dismiss(animated: true)
            }
            NativeRouter.didDismiss(going)
        }
    }

    /// `answerToSend`'s report: the event, then the RevenueCat milestone, first answer only.
    private func send(_ item: DismissReasonRules.AskingItem, answer: DismissReasonRules.Answer) {
        guard let props = DismissReasonRules.answerToSend(item, answer, isPremium: PurchaseService.shared.isPremium) else { return }
        var eventProps: [String: TelemetryProp?] = [
            "reason": .string(props.reason.rawValue),
            "source": .string(props.source),
            "trigger": .string(props.trigger),
        ]
        if let itemType = props.itemType { eventProps["item_type"] = .string(itemType) }
        Telemetry.shared.track(.paywallDismissReason, eventProps)
        RevenueAttributes.setOnce(["tl_paywall_dismiss": props.reason.rawValue])
    }
}

/// Reports a dismissal that was not one of the sheet's buttons, so it counts as a skip.
@MainActor
final class SheetDismissDelegate: NSObject, UIAdaptivePresentationControllerDelegate {
    private let onDismiss: () -> Void

    init(onDismiss: @escaping () -> Void) {
        self.onDismiss = onDismiss
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        onDismiss()
    }
}
