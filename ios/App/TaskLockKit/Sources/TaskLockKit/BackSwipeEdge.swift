import SwiftUI
import UIKit

final class BackSwipeEdgeView: UIView {
    static let width: CGFloat = 20
    static let faintest: CGFloat = 0.005

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(white: 1, alpha: Self.faintest)
        isAccessibilityElement = false
        accessibilityElementsHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        return nil
    }
}

private struct BackSwipeEdge: UIViewRepresentable {
    func makeUIView(context: Context) -> BackSwipeEdgeView { BackSwipeEdgeView() }
    func updateUIView(_ view: BackSwipeEdgeView, context: Context) {}
}

public extension View {
    func keepsBackSwipeOverSystemView() -> some View {
        overlay(alignment: .leading) {
            BackSwipeEdge()
                .frame(width: BackSwipeEdgeView.width)
                .frame(maxHeight: .infinity)
                .accessibilityHidden(true)
        }
    }
}
