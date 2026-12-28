import Foundation

public enum ShellTab: String, CaseIterable, Identifiable {
    case today
    case blocks
    case stats
    case sleep
    case profile

    public var id: String { rawValue }
}

public enum TodaySection: String, CaseIterable, Identifiable {
    case dailies
    case tasks

    public var id: String { rawValue }
}

public enum ShellContent: Equatable {
    case todayScreen
    case blocksScreen
    case statsScreen
    case sleepScreen
    case profileScreen

    public var isNative: Bool { true }
}

public enum ShellRules {
    public static let launchTab: ShellTab = .today
    public static let launchSection: TodaySection = .dailies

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
