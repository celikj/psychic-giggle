import SwiftUI

// Liquid Glass on iOS 26, and the look the app had before everywhere else.
//
// The app supports iOS 17, so every glass API sits behind an availability
// check, and the fallback is exactly what each call site drew before: a
// material fill, or the bordered button styles. Built with the iOS 26 SDK,
// the system's own controls (menus, sheets, alerts, toggles) already take
// the new look; these helpers cover what the app draws itself: the tab bar,
// the floating cards and the buttons.

public extension View {
    /// A glass surface in the given shape on iOS 26; on earlier systems the material the call site used before.
    @ViewBuilder
    func glassSurface<S: Shape>(in shape: S, fallback: Material = .regularMaterial, interactive: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            self.background(shape.fill(fallback))
        }
    }

    /// The prominent (filled, accent) button: glass on iOS 26, `.borderedProminent` before.
    @ViewBuilder
    func prominentButtonStyle() -> some View {
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glassProminent)
        } else {
            self.buttonStyle(.borderedProminent)
        }
    }

    /// The secondary button: clear glass on iOS 26, `.bordered` before.
    @ViewBuilder
    func secondaryButtonStyle() -> some View {
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glass)
        } else {
            self.buttonStyle(.bordered)
        }
    }
}
