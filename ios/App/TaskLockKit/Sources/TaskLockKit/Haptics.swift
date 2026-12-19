import SwiftUI
import UIKit

/// The app's haptics outside the tabs' models (P3-18), matched to where the other app plays them: a light tap on
/// tabs, settings rows, the app picker, restore, the waiting room and sharing; a selection tick on switches,
/// paging and a picked answer; success when the sleep lock turns on (and on a milestone, as before); an error buzz
/// when a purchase or restore fails. The tabs' own taps stay with `TasksHaptics` and `BlockerHaptics`.
@MainActor
public enum Haptic {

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
    /// The other app's button haptic, read from its design library: a solid impact at 0.8 (0.65 in one variant).
    static let feedback = SensoryFeedback.impact(flexibility: .solid, intensity: 0.8)

    @State private var pressed = false
    @State private var touches = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(pressed && !reduceMotion ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: pressed)
            .sensoryFeedback(Self.feedback, trigger: touches)
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !pressed else { return }
                        pressed = true
                        touches += 1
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
