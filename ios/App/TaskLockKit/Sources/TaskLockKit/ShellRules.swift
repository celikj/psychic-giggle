import Foundation

// The native shell's decisions (roadmap P3-01b; docs/research/native-tasks-plan.md,
// section 1): what the content area shows, and whose tab changes the web
// layer is told of. Pure, so they are unit tested (`ShellRulesTests`, in
// TasksModelTests.swift); `ShellModel`, `ShellView` and the `Shell` plugin,
// in the App target, keep the state and render what these say.

/// The shell's tabs: the five of src/components/BottomNav.tsx, in its order and with its ids, as `navigate({ tab })` names them.
public enum ShellTab: String, CaseIterable, Identifiable {
    case tasks
    case dailies
    case habits
    case blocker
    case settings

    public var id: String { rawValue }
}

/// What the shell's content area shows, under the bar.
public enum ShellContent: Equatable {
    /// The native Tasks screen, over the web view.
    case tasksScreen
    /// The native Dailies screen (P3-02), over the web view.
    case dailiesScreen
    /// The native Habits screen (P3-02), over the web view.
    case habitsScreen
    /// The native Blocker screen (P3-04b), over the web view.
    case blockerScreen
    /// The native Settings screen (P3-06), over the web view.
    case settingsScreen
    /// The web view: a tab that is still web, or a native tab while the web layer has a sheet up.
    case web

    /// A native screen covers the web view.
    public var isNative: Bool { self != .web }
}

/// Who switched the shell's tab.
public enum ShellTabChange: Equatable {
    /// The native bar, or a native screen.
    case native
    /// The web layer, through `Shell.navigate`.
    case web
}

/// A switch of the shell's tab that took place.
public struct ShellTabStep: Equatable {
    /// The tab on screen now.
    public let tab: ShellTab
    /// Whether the web layer is told, through the plugin's `navigate` event.
    public let announce: Bool

    public init(tab: ShellTab, announce: Bool) {
        self.tab = tab
        self.announce = announce
    }
}

public enum ShellRules {
    /// Which content the shell shows for the tab on screen.
    ///
    /// The native Tasks, Dailies (P3-02), Habits (P3-02), Blocker (P3-04b) and Settings (P3-06) screens are opaque and cover the web view, and Tasks is the tab the app launches on. Inside that web view the web layer shows sheets that are not a tab's content: the React intro, when the native onboarding cannot present; the first-run starter questions; the paywall dismiss-reason question (P1-17), which follows a paywall a native tab opened itself; the barcode scanner and the item stats a native tab asked the web layer for; and the crash screen. While one is up (`webFront`, which the web layer tells through `Shell.setWebFront`) a native tab shows the web view instead: the native screen leaves the hierarchy, and the web view under it is on screen, as on a web tab. The bar stays. No tab is the web layer's any more from P3-06 on.
    public static func content(tab: ShellTab, webFront: Bool) -> ShellContent {
        if webFront { return .web }
        switch tab {
        case .tasks: return .tasksScreen
        case .dailies: return .dailiesScreen
        case .habits: return .habitsScreen
        case .blocker: return .blockerScreen
        case .settings: return .settingsScreen
        }
    }

    /// A switch of the tab from `current` to the one asked for: nil when that is the tab already on screen.
    ///
    /// A change made on the bar, or by a native screen, is announced to the web layer, whose mirror renders the web tabs by it. One the web layer asked for is not: its mirror made the change itself, and an echo could only do harm. Two asks in a row (a reload's restore, then a landing tab) would come back as two events, and between them the mirror would show a tab the shell has already left.
    public static func tabChange(from current: ShellTab, to requested: ShellTab, by change: ShellTabChange) -> ShellTabStep? {
        guard current != requested else { return nil }
        return ShellTabStep(tab: requested, announce: change == .native)
    }
}
