import SwiftUI
import UIKit

public struct ShareAnchor: UIViewRepresentable {
    public private(set) static weak var view: UIView?

    public init() {}

    public func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        Self.view = view
        return view
    }

    public func updateUIView(_ view: UIView, context: Context) {}
}
