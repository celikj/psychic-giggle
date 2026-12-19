import Foundation
import Observation
import TaskLockKit

// Which tab the native shell shows (roadmap P3-01b;
// docs/research/native-tasks-plan.md, section 1). In a file of its own, away
// from the presenters: `@Observable`'s expansion needs the standard library's
// macros with nothing else in the file's imports. Until P3-08 this class also
// held `webFront` — whether the web layer had a sheet over the shell — and
// `onTabChanged`, which told the web layer's mirror; both went with the web
// layer. `ShellTab` and what follows from the tab are `ShellRules`
// (TaskLockKit).

/// Which tab the shell shows. One for the app: `RootViewController` renders it and the tab bar and the models move it.
@MainActor
@Observable
final class ShellModel {
    static let shared = ShellModel()

    /// The tab on screen: Today at launch (P3-19).
    var tab: ShellTab = ShellRules.launchTab

    /// The Today tab's list on screen: the dailies at launch.
    var todaySection: TodaySection = ShellRules.launchSection

    /// The "streak saved" note (the web's `StreakSavedToast`, P1-15), shown over every tab once when the freeze driver rescued something (P3-02). Nil when none is up.
    var streakSaved: StreakSavedNote?

    /// Switches tabs. The tab that is already on screen is no change.
    func navigate(to tab: ShellTab) {
        self.tab = tab
    }

    /// Shows one of the Today tab's lists: the tab, and the list in it.
    func open(_ section: TodaySection) {
        todaySection = section
        tab = .today
    }
}

/// One "streak saved" note: its own id, so a second note that reads the same still shows anew.
struct StreakSavedNote: Equatable, Identifiable {
    let id = UUID()
    let title: String
    let body: String
}
