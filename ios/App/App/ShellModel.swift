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

    private let afterProfile = AfterSheet()

    func navigate(to tab: ShellTab) {
        profileShown = false
        self.tab = tab
    }

    func openToday() {
        navigate(to: .today)
    }

    func openProfile() {
        afterProfile.opened()
        profileShown = true
    }

    func whenProfileCloses(_ work: @escaping @MainActor () -> Void) {
        afterProfile.run(closing: { profileShown = false }, work)
    }

    func profileClosed() {
        afterProfile.closed()
    }
}

struct StreakSavedNote: Equatable, Identifiable {
    let id = UUID()
    let title: String
    let body: String
}
