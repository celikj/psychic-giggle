import SwiftUI

public extension View {
    @ViewBuilder
    func glassSurface<S: Shape>(in shape: S, fallback: Material = .regularMaterial, interactive: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            self.background(shape.fill(fallback))
        }
    }

    func prominentButtonStyle(tint: Color = Palette.lock) -> some View {
        prominentLook().tint(tint).buttonHaptic()
    }

    func onAccentLabel() -> some View {
        modifier(OnAccentLabel())
    }

    @ViewBuilder
    private func prominentLook() -> some View {
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glassProminent)
        } else {
            self.buttonStyle(.borderedProminent)
        }
    }

    func secondaryButtonStyle() -> some View {
        secondaryLook().buttonHaptic()
    }

    @ViewBuilder
    private func secondaryLook() -> some View {
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glass)
        } else {
            self.buttonStyle(.bordered)
        }
    }
}

private struct OnAccentLabel: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        if isEnabled {
            content.foregroundStyle(Palette.onAccent)
        } else {
            content
        }
    }
}
