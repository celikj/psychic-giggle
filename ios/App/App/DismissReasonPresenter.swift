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
//
// The sheet is the web build's card (the final audit's F13 and F20): half
// way up, with a grabber, full height a swipe away; the rows scroll when the
// text is larger than the card. A tap on the dimmed area outside it is a
// skip, as the web sheet's backdrop was, and so is a swipe down.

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
    /// The tap on the dimmed area outside the sheet, kept with the sheet for its life.
    private var outsideTap: UITapGestureRecognizer?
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
        cardLook(host)
        self.host = host
        // A swipe down is a skip, as on the web sheet. The delegate goes on
        // in `onShown`, once the sheet's presentation controller is there
        // for certain, with the tap reader.
        let delegate = SheetDismissDelegate { [weak self] in
            MainActor.assumeIsolated { self?.dismissedOutside(item) }
        }
        sheetDelegate = delegate
        NativeRouter.present(host, from: shell) { [weak self] shown in
            guard let self else { return }
            if shown {
                self.host?.presentationController?.delegate = self.sheetDelegate
                // Once more: UIKit may make the sheet's controller only as it presents, and the card is shaped as soon as it is on screen.
                if let host = self.host { self.cardLook(host) }
                self.watchOutsideTaps()
            }
            if !shown {
                // iOS refused the presentation: the question goes back to waiting, and is due when the next cover closes or the app comes back.
                self.model = nil
                self.host = nil
                self.sheetDelegate = nil
                self.forgetOutsideTap()
                ReviewPrompter.shared.setQuestionOpen(false)
                self.pending = item
            }
        }
    }

    /// The web build's card: half way up, full height a swipe away, with a grabber that stays when the rows scroll, and the web card's rounded top corners.
    private func cardLook(_ host: UIViewController) {
        guard let sheet = host.sheetPresentationController else { return }
        sheet.detents = [.medium(), .large()]
        sheet.selectedDetent = sheet.detents[0]
        sheet.prefersGrabberVisible = true
        sheet.preferredCornerRadius = 24
    }

    /// A tap on the dimmed area outside the sheet is a skip, as the web sheet's backdrop was. UIKit's sheet ignores that tap, so the taps on the presentation's container are read, and only those outside the sheet's own view: the answer goes the way Skip's does, so it is sent once and the sheet is taken down.
    private func watchOutsideTaps() {
        guard outsideTap == nil, let container = host?.presentationController?.view, let sheetView = host?.view else { return }
        sheetDelegate?.sheetView = sheetView
        let tap = UITapGestureRecognizer(target: self, action: #selector(outsideTapped))
        tap.cancelsTouchesInView = false
        tap.delegate = sheetDelegate
        container.addGestureRecognizer(tap)
        outsideTap = tap
    }

    @objc private func outsideTapped() {
        model?.answer(.skipped)
    }

    /// An answer given through the sheet: report it once, then close.
    private func answered(_ item: DismissReasonRules.AskingItem, answer: DismissReasonRules.Answer) {
        send(item, answer: answer)
        close()
    }

    /// The sheet went away by itself (a swipe down): a skip. UIKit has taken it down already; the router is told, as the other two ways out tell it (the final audit's F7).
    private func dismissedOutside(_ item: DismissReasonRules.AskingItem) {
        send(item, answer: .skipped)
        let gone = host
        model = nil
        host = nil
        sheetDelegate = nil
        forgetOutsideTap()
        ReviewPrompter.shared.setQuestionOpen(false)
        if let gone { NativeRouter.didDismiss(gone) }
    }

    /// The sheet is gone, or never came: its tap reader goes with it.
    private func forgetOutsideTap() {
        if let tap = outsideTap {
            tap.view?.removeGestureRecognizer(tap)
        }
        outsideTap = nil
    }

    /// Premium arrived: the question goes away, unanswered and unreported (it still counts as asked).
    private func closeWithoutAnswer() {
        model?.dismissSilently()
        let going = host
        model = nil
        sheetDelegate = nil
        forgetOutsideTap()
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
        forgetOutsideTap()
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

/// Reports a dismissal that was not one of the sheet's buttons, so it counts as a skip: the swipe down, through UIKit's own delegate; and it lets the tap reader through only where the sheet is not.
@MainActor
final class SheetDismissDelegate: NSObject, UIAdaptivePresentationControllerDelegate, UIGestureRecognizerDelegate {
    private let onDismiss: () -> Void
    /// The sheet's own view while it is up: a touch inside it is the sheet's, never the outside.
    weak var sheetView: UIView?

    init(onDismiss: @escaping () -> Void) {
        self.onDismiss = onDismiss
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        onDismiss()
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let sheetView else { return false }
        return !sheetView.bounds.contains(touch.location(in: sheetView))
    }
}
