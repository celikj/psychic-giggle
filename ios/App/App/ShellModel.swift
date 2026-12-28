import Foundation
import Observation
import TaskLockKit

@MainActor
@Observable
final class ShellModel {
    static let shared = ShellModel()

    var tab: ShellTab = ShellRules.launchTab

    var todaySection: TodaySection = ShellRules.launchSection

    var streakSaved: StreakSavedNote?

    func navigate(to tab: ShellTab) {
        self.tab = tab
    }

    func open(_ section: TodaySection) {
        todaySection = section
        tab = .today
    }
}

struct StreakSavedNote: Equatable, Identifiable {
    let id = UUID()
    let title: String
    let body: String
}
