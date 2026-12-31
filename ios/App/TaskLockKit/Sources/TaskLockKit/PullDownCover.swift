import SwiftUI
import UIKit

public protocol PullDownCover: UIViewController {}

public final class PullDownHost: UIHostingController<AnyView>, PullDownCover, UIAdaptivePresentationControllerDelegate {
    public private(set) var isPulledDown = false
    private let onPulledDown: @MainActor () -> Void

    public init(_ screen: some View, onPulledDown: @escaping @MainActor () -> Void) {
        self.onPulledDown = onPulledDown
        super.init(rootView: AnyView(screen))
        asPullDownSheet()
        presentationController?.delegate = self
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        return nil
    }

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        presentationController?.delegate = self
    }

    public func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        guard !isPulledDown else { return }
        isPulledDown = true
        onPulledDown()
    }
}

public extension UIViewController {
    func asPullDownSheet() {
        modalPresentationStyle = .pageSheet
        sheetPresentationController?.prefersGrabberVisible = true
        sheetPresentationController?.prefersEdgeAttachedInCompactHeight = true
    }

    var isUnderPullDownCover: Bool {
        var next = presentedViewController
        while let shown = next {
            if shown is any PullDownCover, !shown.isBeingDismissed { return true }
            next = shown.presentedViewController
        }
        return false
    }
}

public extension View {
    func staysASheetInLandscape() -> some View {
        presentationCompactAdaptation(horizontal: .sheet, vertical: .sheet)
    }
}

@MainActor
public final class OnceGone {
    private var work: (@MainActor () -> Void)?

    public init(_ work: @escaping @MainActor () -> Void) {
        self.work = work
    }

    public func callAsFunction() {
        let work = work
        self.work = nil
        work?()
    }
}
