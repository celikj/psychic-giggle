import Foundation
import Observation
import TaskLockKit

@MainActor
@Observable
final class ShellModel {
    static let shared = ShellModel()

    var tab: ShellTab = ShellRules.launchTab

    var profileShown = false
    var showsPremium = false

    var streakSaved: StreakSavedNote?

    func navigate(to tab: ShellTab) {
        profileShown = false
        self.tab = tab
    }

    func openToday() {
        navigate(to: .today)
    }

    func openProfile() {
        profileShown = true
    }
}

struct StreakSavedNote: Equatable, Identifiable {
    let id = UUID()
    let title: String
    let body: String
}
