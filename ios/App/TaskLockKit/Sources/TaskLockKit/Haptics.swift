import SwiftUI
import UIKit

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
    func buttonHaptic() -> some View {
        modifier(TouchDownEffect())
    }
}

private struct TouchDownEffect: ViewModifier {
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

public struct HapticSwitchStyle: ToggleStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        Toggle(configuration)
            .toggleStyle(.switch)
            .onChange(of: configuration.isOn) { Haptic.selection() }
    }
}
