@testable import TaskLockKit
import UIKit
import UIKit.UIGestureRecognizerSubclass

@MainActor
final class FeedbackPresenter {
    static let shared = FeedbackPresenter()
    var isBusy: @MainActor () -> Bool = { false }
    private var isLocked: Bool { true }

    private func isCovered(_ shell: UIViewController) -> Bool {
        shell.presentedViewController != nil
            || NativeRouter.isPresented
            || NativeOnboardingPresenter.isPresented
            || StarterPresenter.isPresented
            || ReviewPrompter.shared.isAsking
            || isBusy()
    }

    func isRightMoment(touches: TouchWatch?, invited: Bool) -> Bool {
        guard let shell = NativeRouter.shell, let touches, UIApplication.shared.applicationState == .active else { return false }
        return FeedbackMoment.isRight(FeedbackMoment.Signals(
            firstRunDone: FirstRunFlags.read(.onboarded, in: .shared) == true,
            covered: isCovered(shell),
            editing: shell.view.holdsTextFocus,
            touching: touches.isTouching,
            secondsSinceTouch: touches.secondsSinceTouch,
            locked: isLocked,
            askedRecently: ReviewPrompter.shared.askedRecently,
            invited: invited
        ))
    }

}

final class TouchWatch: UIGestureRecognizer {
    private var fingers = 0
    private var lastTouch = ProcessInfo.processInfo.systemUptime

    var isTouching: Bool { fingers > 0 }
    var secondsSinceTouch: TimeInterval { ProcessInfo.processInfo.systemUptime - lastTouch }

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        cancelsTouchesInView = false
        delaysTouchesEnded = false
        NotificationCenter.default.addObserver(self, selector: #selector(focusMoved), name: UIAccessibility.elementFocusedNotification, object: nil)
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        fingers += touches.count
        note()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        note()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        lifted(touches.count)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        lifted(touches.count)
    }

    override func reset() {
        super.reset()
        fingers = 0
    }

    private func lifted(_ count: Int) {
        fingers = max(0, fingers - count)
        note()
        if fingers == 0 { state = .failed }
    }

    private func note() {
        lastTouch = ProcessInfo.processInfo.systemUptime
    }

    @objc private func focusMoved() {
        note()
    }
}

private extension UIView {
    var holdsTextFocus: Bool {
        (isFirstResponder && self is UITextInput) || subviews.contains { $0.holdsTextFocus }
    }
}
