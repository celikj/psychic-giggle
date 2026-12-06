import Foundation
import Observation
import TaskLockKit

// Which tab the native shell shows, and what the web layer has over it
// (roadmap P3-01b; docs/research/native-tasks-plan.md, section 1). In a file
// of its own, away from the plugin: the `Shell` plugin imports Capacitor,
// which has a `KeyPath` of its own, and `@Observable`'s expansion needs the
// standard library's. `ShellTab` and what follows from the tab are
// `ShellRules` (TaskLockKit).

/// Which tab the shell shows. One for the app: `RootViewController` renders it and the `Shell` plugin moves it. From P3-01 on `activeTab` is the shell's; the web layer keeps a mirror of it for the tabs it renders.
@MainActor
@Observable
final class ShellModel {
    static let shared = ShellModel()

    /// The tab on screen. The web's first tab.
    var tab: ShellTab = .tasks

    /// Whether the web layer has a sheet or full-screen flow on screen that is not a tab's content (the React intro, the starter questions, the dismiss-reason question). The native Tasks screen is opaque and covers the web view, so while one is up the Tasks tab shows the web view (`ShellRules.content`). The web layer tells, through the plugin's `setWebFront`. False at first, and a page says its first value when it starts, so after a web view reload no older sheet is kept.
    var webFront = false

    /// The "streak saved" note (the web's `StreakSavedToast`, P1-15), shown over every tab once when the freeze driver rescued something (P3-02). Nil when none is up.
    var streakSaved: StreakSavedNote?

    /// Called after a tab change made here, on the bar or by a native screen: the plugin tells the web layer's mirror. A change the web layer asked for is not echoed back.
    var onTabChanged: ((ShellTab) -> Void)?

    /// Switches tabs. The tab that is already on screen is no change. `change` says who asked: the bar or a native screen (the default), which the web layer is told through `onTabChanged`; or the web layer itself (the plugin's `navigate`), which is not.
    func navigate(to tab: ShellTab, by change: ShellTabChange = .native) {
        guard let step = ShellRules.tabChange(from: self.tab, to: tab, by: change) else { return }
        self.tab = step.tab
        if step.announce { onTabChanged?(step.tab) }
    }

    /// The web layer says whether it has a sheet up (`Shell.setWebFront`). The value already held is no change.
    func setWebFront(_ front: Bool) {
        guard front != webFront else { return }
        webFront = front
    }
}

/// One "streak saved" note: its own id, so a second note that reads the same still shows anew.
struct StreakSavedNote: Equatable, Identifiable {
    let id = UUID()
    let title: String
    let body: String
}
