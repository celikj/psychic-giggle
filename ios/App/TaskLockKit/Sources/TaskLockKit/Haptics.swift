import SwiftUI
import UIKit

/// The app's haptics outside the tabs' models (P3-18), matched to where the other app plays them: a light tap on
/// tabs, settings rows, the app picker, restore, the waiting room and sharing; a selection tick on switches,
/// paging and a picked answer; success when the sleep lock turns on (and on a milestone, as before); an error buzz
/// when a purchase or restore fails. The tabs' own taps stay with `TasksHaptics` and `BlockerHaptics`.
@MainActor
public enum Haptic {
    /// A button's tap: a solid impact, the kind the other app's button styles play (its strength is not readable from the analysis, so a middle one).
    public static func button() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.7)
    }

    public static func light() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    public static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    public static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    public static func error() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}

public extension View {
    /// The other app's touch-down button (P3-18): the haptic the moment a finger lands, and the button sinks a
    /// little while it is held. Read alongside the button's own action, so its look and its tap are unchanged.
    /// A disabled button takes no touches, so it stays silent and still.
    func buttonHaptic() -> some View {
        modifier(TouchDownEffect())
    }
}

private struct TouchDownEffect: ViewModifier {
    @State private var pressed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(pressed && !reduceMotion ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: pressed)
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !pressed else { return }
                        pressed = true
                        Haptic.button()
                    }
                    .onEnded { _ in pressed = false }
            )
    }
}

/// The system switch with a selection tick when it flips, as the other app's switches have. Set once at the root.
public struct HapticSwitchStyle: ToggleStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        Toggle(configuration)
            .toggleStyle(.switch)
            .onChange(of: configuration.isOn) { Haptic.selection() }
    }
}
