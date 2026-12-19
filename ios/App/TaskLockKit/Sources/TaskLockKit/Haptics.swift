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

/// The system switch with a selection tick when it flips, as the other app's switches have. Set once at the root.
public struct HapticSwitchStyle: ToggleStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        Toggle(configuration)
            .toggleStyle(.switch)
            .onChange(of: configuration.isOn) { Haptic.selection() }
    }
}
