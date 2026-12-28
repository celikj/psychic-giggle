import SwiftUI

public enum TabsText {
    public static let blocksTitle = String(localized: "tabs.blocks.title", defaultValue: "Blocks")
    public static let statsTitle = String(localized: "tabs.stats.title", defaultValue: "Stats")
    public static let sleepTitle = String(localized: "tabs.sleep.title", defaultValue: "Sleep")
    public static let insights = String(localized: "tabs.stats.insights", defaultValue: "Insights")
}

public enum BlocksPage: Hashable {
    case focus
    case rules
    case calendarLock
    case waitingRoom
}

public struct BlocksScreen: View {
    let model: BlockerModel
    let engagement: EngagementModel?

    public init(model: BlockerModel, engagement: EngagementModel?) {
        self.model = model
        self.engagement = engagement
    }

    private var screen: BlockerScreen { BlockerScreen(model: model, engagement: engagement) }

    public var body: some View {
        NavigationStack {
            screen
                .navigationTitle(TabsText.blocksTitle)
                .navigationDestination(for: BlocksPage.self) { page in
                    destination(page)
                        .onAppear { Haptic.light() }
                }
        }
        .modifier(BlockerPresentations(model: model))
        .tint(ItemsTheme.accent)
    }

    @ViewBuilder private func destination(_ page: BlocksPage) -> some View {
        switch page {
        case .focus:
            screen.focusPage
                .navigationTitle(BlockerText.focusSession)
                .navigationBarTitleDisplayMode(.inline)
        case .rules:
            screen.rulesPage
                .navigationTitle(BlockerText.rules)
                .navigationBarTitleDisplayMode(.inline)
        case .calendarLock:
            if let engagement { CalendarLockPage(model: engagement) }
        case .waitingRoom:
            if let engagement { WaitingRoomPage(model: engagement) }
        }
    }
}

public enum StatsPage: Hashable {
    case screenTime
    case blockStats
    case milestones
}

public struct StatsTabScreen: View {
    let model: SettingsModel

    public init(model: SettingsModel) {
        self.model = model
    }

    public var body: some View {
        NavigationStack {
            Form {
                thisWeek
                insights
            }
            .scrollContentBackground(.hidden)
            .readableWidth(nil)
            .background(Palette.groupedPage)
            .navigationTitle(TabsText.statsTitle)
            .navigationDestination(for: StatsPage.self) { page in
                Group {
                    switch page {
                    case .screenTime: ScreenTimePage()
                    case .blockStats: if let engagement = model.engagement { BlockStatsPage(model: engagement) }
                    case .milestones: if let engagement = model.engagement { MilestonesPage(model: engagement) }
                    }
                }
                .onAppear { Haptic.light() }
            }
        }
        .tint(SettingsTheme.accent)
    }

    private var thisWeek: some View {
        Section {
            Button {
                model.openWeeklyReport()
            } label: {
                StatsWeeklyCard(weekly: model.weekly, today: model.today, insight: model.insight)
            }
            .buttonStyle(.plain)
            .listRowInsets(EdgeInsets())
            .accessibilityLabel(SettingsText.weeklyReportOpen)
            LabeledContent {
                Text(verbatim: "\(model.inventory.remaining) / \(model.inventory.total)")
                    .monospacedDigit()
                    .foregroundStyle(Palette.textSecondary)
            } label: {
                Label {
                    SettingsTitle(title: SettingsText.streakFreezes, detail: SettingsText.rescues)
                } icon: {
                    AppIcon.image("snowflake")
                }
            }
        } header: {
            Text(SettingsText.thisWeek).foregroundStyle(Palette.textSecondary)
        }
    }

    private var insights: some View {
        Section {
            NavigationLink(value: StatsPage.screenTime) {
                Label {
                    SettingsTitle(title: ScreenTimeText.title, detail: ScreenTimeText.detail)
                } icon: {
                    AppIcon.image("hourglass.circle")
                }
            }
            if let engagement = model.engagement {
                NavigationLink(value: StatsPage.blockStats) {
                    Label {
                        SettingsTitle(title: EngagementText.blockStats, detail: EngagementText.blockedThisWeek(engagement.stats.weekTotal))
                    } icon: {
                        AppIcon.image("chart.bar")
                    }
                }
                NavigationLink(value: StatsPage.milestones) {
                    Label {
                        SettingsTitle(title: EngagementText.milestones, detail: EngagementText.earnedOf(engagement.earnedCount, MilestoneKind.allCases.count))
                    } icon: {
                        AppIcon.image("rosette")
                    }
                }
            }
        } header: {
            Text(TabsText.insights).foregroundStyle(Palette.textSecondary)
        }
    }
}

public struct SleepScreen: View {
    let model: BlockerModel

    public init(model: BlockerModel) {
        self.model = model
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if model.onMac {
                        MacNoticeCard()
                    } else {
                        HouseLock(size: 84, mood: .asleep, playful: true)
                            .frame(maxWidth: .infinity)
                        SleepLockCard(model: model)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .readableWidth(nil)
            }
            .background(Palette.groupedPage)
            .navigationTitle(TabsText.sleepTitle)
        }
        .tint(ItemsTheme.accent)
        .blockerAlert(model)
    }
}
