import SwiftUI

struct CardSurface: View {
    let radius: CGFloat

    static let edge = Color.primary.opacity(0.07)

    static let sheen = LinearGradient(colors: [.white.opacity(0.035), .white.opacity(0)], startPoint: .top, endPoint: .bottom)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape
            .fill(Palette.card)
            .overlay { shape.fill(Self.sheen) }
            .overlay { shape.strokeBorder(Self.edge, lineWidth: 1) }
    }
}
