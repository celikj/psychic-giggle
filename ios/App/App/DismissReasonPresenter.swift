import SwiftUI
import TaskLockKit
import UIKit

@MainActor
final class DismissReasonPresenter {
    static let shared = DismissReasonPresenter()

    private weak var host: UIViewController?
    private var model: DismissReasonModel?
    private var pending: DismissReasonRules.AskingItem?
    private var sheetDelegate: SheetDismissDelegate?
    private var outsideTap: UITapGestureRecognizer?
    private var premiumListener: PurchaseService.Listener?

    private init() {
        premiumListener = PurchaseService.shared.listen { [weak self] in
            guard PurchaseService.shared.isPremium, let self, let model = self.model, model.isAsking else { return }
            self.closeWithoutAnswer()
        }
    }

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

    private func hold(request: PaywallModel.Request) {
        try? PersistedStore.shared.setText(
            DismissReasonRules.askedValue,
            forKey: StoredKey.paywallReasonAsked.rawValue,
            origin: .native
        )
        let item = DismissReasonRules.AskingItem(source: request.source, trigger: request.trigger, itemType: request.itemType)
        if NativeRouter.isPresented || NativeOnboardingPresenter.isPresented {
            pending = item
            return
        }
        present(item)
    }

    func presentPendingIfDue() {
        guard let item = pending else { return }
        guard !NativeRouter.isPresented, !NativeOnboardingPresenter.isPresented else { return }
        pending = nil
        present(item)
    }

    private func present(_ item: DismissReasonRules.AskingItem) {
        guard let shell = NativeRouter.shell else {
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
        let delegate = SheetDismissDelegate { [weak self] in
            MainActor.assumeIsolated { self?.dismissedOutside(item) }
        }
        sheetDelegate = delegate
        NativeRouter.present(host, from: shell) { [weak self] shown in
            guard let self else { return }
            if shown {
                self.host?.presentationController?.delegate = self.sheetDelegate
                if let host = self.host { self.cardLook(host) }
                self.watchOutsideTaps()
            }
            if !shown {
                self.model = nil
                self.host = nil
                self.sheetDelegate = nil
                self.forgetOutsideTap()
                ReviewPrompter.shared.setQuestionOpen(false)
                self.pending = item
            }
        }
    }

    private func cardLook(_ host: UIViewController) {
        guard let sheet = host.sheetPresentationController else { return }
        sheet.detents = [.medium(), .large()]
        sheet.selectedDetentIdentifier = .medium
        sheet.prefersGrabberVisible = true
        sheet.preferredCornerRadius = 24
    }

    private func watchOutsideTaps() {
        guard outsideTap == nil, let window = host?.view?.window, let sheetView = host?.view else { return }
        sheetDelegate?.sheetView = sheetView
        let tap = UITapGestureRecognizer(target: self, action: #selector(outsideTapped))
        tap.cancelsTouchesInView = false
        tap.delegate = sheetDelegate
        window.addGestureRecognizer(tap)
        outsideTap = tap
    }

    @objc private func outsideTapped() {
        model?.answer(.skipped)
    }

    private func answered(_ item: DismissReasonRules.AskingItem, answer: DismissReasonRules.Answer) {
        send(item, answer: answer)
        close()
    }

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

    private func forgetOutsideTap() {
        if let tap = outsideTap {
            tap.view?.removeGestureRecognizer(tap)
        }
        outsideTap = nil
    }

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

@MainActor
final class SheetDismissDelegate: NSObject, UIAdaptivePresentationControllerDelegate, UIGestureRecognizerDelegate {
    private let onDismiss: () -> Void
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
