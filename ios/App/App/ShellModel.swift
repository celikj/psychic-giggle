import Foundation
import Observation
import TaskLockKit

@MainActor
@Observable
final class ShellModel {
    static let shared = ShellModel()

    var tab: ShellTab = ShellRules.launchTab

    var streakSaved: StreakSavedNote?

    func navigate(to tab: ShellTab) {
        self.tab = tab
    }

    func openToday() {
        tab = .today
    }
}

struct StreakSavedNote: Equatable, Identifiable {
    let id = UUID()
    let title: String
    let body: String
}
