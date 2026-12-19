import Foundation

// The native shell's decisions (roadmap P3-01b; docs/research/native-tasks-plan.md,
// section 1): which content area the tab on screen maps to. Pure, so it is
// unit tested (`ShellRulesTests`, in TasksModelTests.swift); `ShellModel`,
// `ShellView` and the tab bar, in the App target, keep the state and render
// what this says.
//
// P3-19 replaced the original bar (To-Dos, Dailies, Habits, Blocker,
// Settings) with five tabs laid out as the owner's other app lays out its
// own: Today (dailies and to-dos together), Blocks, Stats, Sleep and
// Profile. Habits went entirely; their stored data stays untouched.

/// The shell's tabs, in the bar's order.
public enum ShellTab: String, CaseIterable, Identifiable {
    /// The dailies and the to-dos, one segment each (`TodaySection`).
    case today
    /// The blocker: the lock state, the app list, focus, the calendar lock and the waiting room.
    case blocks
    /// The weekly card, the streak freezes, the screen time report, the block stats and the milestones.
    case stats
    /// The sleep lock.
    case sleep
    /// The subscription, the preferences, iCloud and the backup, About and the reset.
    case profile

    public var id: String { rawValue }
}

/// The Today tab's two lists. The raw values are the list names the widget drain and the first run land on (`tasks`, `dailies`), so a landing names its section directly.
public enum TodaySection: String, CaseIterable, Identifiable {
    /// The dailies: the main list, shown first.
    case dailies
    /// The to-dos.
    case tasks

    public var id: String { rawValue }
}

/// What the shell's content area shows, under the bar.
public enum ShellContent: Equatable {
    case todayScreen
    case blocksScreen
    case statsScreen
    case sleepScreen
    case profileScreen

    /// The content is a native screen.
    public var isNative: Bool { true }
}

public enum ShellRules {
    /// The tab the app launches on.
    public static let launchTab: ShellTab = .today
    /// The Today tab's section at launch: the dailies.
    public static let launchSection: TodaySection = .dailies

    /// Which content the shell shows for the tab on screen.
    public static func content(tab: ShellTab) -> ShellContent {
        switch tab {
        case .today: return .todayScreen
        case .blocks: return .blocksScreen
        case .stats: return .statsScreen
        case .sleep: return .sleepScreen
        case .profile: return .profileScreen
        }
    }
}
