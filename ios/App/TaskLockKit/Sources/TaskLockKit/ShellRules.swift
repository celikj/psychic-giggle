import Foundation

// The native shell's decisions (roadmap P3-01b; docs/research/native-tasks-plan.md,
// section 1): which content area the tab on screen maps to. Pure, so it is
// unit tested (`ShellRulesTests`, in TasksModelTests.swift); `ShellModel`,
// `ShellView` and the tab bar, in the App target, keep the state and render
// what this says. Until P3-08 the rule also knew the web layer's web front
// and the tab-change announcement to the web layer's mirror; both went with
// the web layer, and the rule is one mapping now.

/// The shell's tabs: the five of the original bottom bar, in its order and with its ids.
public enum ShellTab: String, CaseIterable, Identifiable {
    case tasks
    case dailies
    case habits
    case blocker
    case settings

    public var id: String { rawValue }
}

/// What the shell's content area shows, under the bar. Every tab is native since P3-06, and since P3-08 there is no web view behind them either; the enum stays an enum so a screen can be added per tab.
public enum ShellContent: Equatable {
    case tasksScreen
    case dailiesScreen
    case habitsScreen
    case blockerScreen
    case settingsScreen

    /// The content is a native screen.
    public var isNative: Bool { true }
}

public enum ShellRules {
    /// Which content the shell shows for the tab on screen.
    ///
    /// The native Tasks, Dailies (P3-02), Habits (P3-02), Blocker (P3-04b) and Settings (P3-06) screens, one per tab, and Tasks is the tab the app launches on.
    public static func content(tab: ShellTab) -> ShellContent {
        switch tab {
        case .tasks: return .tasksScreen
        case .dailies: return .dailiesScreen
        case .habits: return .habitsScreen
        case .blocker: return .blockerScreen
        case .settings: return .settingsScreen
        }
    }
}
