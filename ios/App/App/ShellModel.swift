import Foundation
import Observation

// Which tab the native shell shows (roadmap P3-01b; docs/research/native-tasks-plan.md,
// section 1). In a file of its own, away from the plugin: the `Shell` plugin imports
// Capacitor, which has a `KeyPath` of its own, and `@Observable`'s expansion needs the
// standard library's.

/// The shell's tabs: the five of src/components/BottomNav.tsx, in its order and with its ids, as `navigate({ tab })` names them.
enum ShellTab: String, CaseIterable, Identifiable {
    case tasks
    case dailies
    case habits
    case blocker
    case settings

    var id: String { rawValue }
}

/// Which tab the shell shows. One for the app: `RootViewController` renders it and the `Shell` plugin moves it. From P3-01 on `activeTab` is the shell's; the web layer keeps a mirror of it for the tabs it renders.
@MainActor
@Observable
final class ShellModel {
    static let shared = ShellModel()

    /// The tab on screen. The web's first tab.
    var tab: ShellTab = .tasks

    /// Called after a change made here, on the bar: the plugin tells the web layer's mirror. A change the web layer asked for is not echoed back.
    var onTabChanged: ((ShellTab) -> Void)?

    /// Switches tabs. The tab that is already on screen is no change.
    func navigate(to tab: ShellTab) {
        guard tab != self.tab else { return }
        self.tab = tab
        onTabChanged?(tab)
    }
}
