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

    @State private var press: PressTouch?
    @State private var size = CGSize.zero
    @State private var touches = 0
    @GestureState private var touching = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var sinks: Bool { press?.sinks == true }

    func body(content: Content) -> some View {
        content
            .scaleEffect(sinks && !reduceMotion ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: sinks)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                if size != frame.size { size = frame.size }
                if press != nil { press?.scroll() }
            }
            .sensoryFeedback(Self.feedback, trigger: touches)
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .updating($touching) { _, down, _ in down = true }
                    .onChanged { value in
                        if press == nil { press = PressTouch() }
                        press?.move(to: value.location, translation: value.translation, size: size)
                    }
                    .onEnded { _ in
                        if press?.feelsLifted() == true { touches += 1 }
                        press = nil
                    }
            )
            .task(id: touching) {
                guard touching else {
                    press = nil
                    return
                }
                try? await Task.sleep(for: .seconds(PressTouch.feelDelay))
                guard !Task.isCancelled else { return }
                if press?.feelsHeld() == true { touches += 1 }
            }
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
