import SwiftUI

// The tabs P3-19 laid out as the owner's other app lays out its own (Home,
// Blocks, Stats, Sleep, Profile): Today, Blocks, Stats, Sleep and Profile.
// The screens are the ones the app had; this file only arranges them.
//
// - Today: the dailies and the to-dos, one segment each, the dailies first.
// - Blocks: the Blocker screen, with the calendar lock and the waiting room
//   (Settings rows until now), in a navigation stack of its own.
// - Stats: the weekly card and the streak freezes (Settings' "This Week"
//   until now), and the screen time report, the block stats and the
//   milestones (Settings' "Progress and focus tools" until now).
// - Sleep: the sleep lock card (on the Blocker screen until now).
// - Profile: `SettingsScreen`, with what moved out taken out.
//
// In the kit, so it needs no project file entry; the App target's shell
// (ShellView.swift) picks the tab's screen.

// MARK: - Copy

/// The tab screens' titles and headers, by catalog key.
public enum TabsText {
    public static let blocksTitle = String(localized: "tabs.blocks.title", defaultValue: "Blocks")
    public static let statsTitle = String(localized: "tabs.stats.title", defaultValue: "Stats")
    public static let sleepTitle = String(localized: "tabs.sleep.title", defaultValue: "Sleep")
    /// The Stats tab's second group: the reports the tab opens.
    public static let insights = String(localized: "tabs.stats.insights", defaultValue: "Insights")
    /// The Today tab's segmented control, as VoiceOver names it.
    public static let todayLists = String(localized: "tabs.today.lists", defaultValue: "List")
}

// MARK: - Today

/// The Today tab: the dailies and the to-dos, switched by a segmented control at the top. The dailies are the main list and the default. Each list keeps its own screen, with its alerts, sheets and undo toast; only the one on screen is mounted.
public struct TodayScreen<Dailies: View, Tasks: View>: View {
    @Binding var section: TodaySection
    let label: (TodaySection) -> String
    let dailies: Dailies
    let tasks: Tasks
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(section: Binding<TodaySection>, label: @escaping (TodaySection) -> String, @ViewBuilder dailies: () -> Dailies, @ViewBuilder tasks: () -> Tasks) {
        _section = section
        self.label = label
        self.dailies = dailies()
        self.tasks = tasks()
    }

    public var body: some View {
        ZStack {
            switch section {
            case .dailies:
                dailies.transition(.opacity)
            case .tasks:
                tasks.transition(.opacity)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            Picker(TabsText.todayLists, selection: Binding(
                get: { section },
                set: { new in
                    // A light tap as the list changes, as a tab change gives (P3-18).
                    if new != section { MainActor.assumeIsolated { Haptic.light() } }
                    section = new
                }
            )) {
                ForEach(TodaySection.allCases) { section in
                    Text(label(section)).tag(section)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 4)
            .readableWidth(600)
            .frame(maxWidth: .infinity)
            .background(Palette.page)
        }
        .animation(Motion.adjusted(.easeInOut(duration: Motion.settleSeconds), reduceMotion: reduceMotion), value: section)
    }
}

// MARK: - Blocks

/// The pages the Blocks tab opens: the block tools that were Settings rows until P3-19.
public enum BlocksPage: Hashable {
    case calendarLock
    case waitingRoom
}

/// The Blocks tab: the Blocker screen in a navigation stack, with the calendar lock and the waiting room among its cards.
public struct BlocksScreen: View {
    let model: BlockerModel
    let engagement: EngagementModel?

    public init(model: BlockerModel, engagement: EngagementModel?) {
        self.model = model
        self.engagement = engagement
    }

    public var body: some View {
        NavigationStack {
            BlockerScreen(model: model, engagement: engagement)
                .navigationTitle(TabsText.blocksTitle)
                .navigationDestination(for: BlocksPage.self) { page in
                    Group {
                        if let engagement {
                            switch page {
                            case .calendarLock: CalendarLockPage(model: engagement)
                            case .waitingRoom: WaitingRoomPage(model: engagement)
                            }
                        }
                    }
                    // A light tap as a page opens, as the Profile tab's pages give (P3-18).
                    .onAppear { Haptic.light() }
                }
        }
        .tint(ItemsTheme.accent)
    }
}

// MARK: - Stats

/// The pages the Stats tab opens.
public enum StatsPage: Hashable {
    /// P3-15: the screen time report, drawn by the ScreenTimeReport extension.
    case screenTime
    /// P3-14: the engagement pack's pages.
    case blockStats
    case milestones
}

/// The Stats tab: this week's card (a tap opens the weekly report), the month's streak freezes, and the reports. Over the Profile tab's model, which reads the items and the freezes, and its engagement model.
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

    /// The weekly card, the way to the weekly report, and the month's streak freezes.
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
                    Image(systemName: "snowflake")
                }
            }
        } header: {
            Text(SettingsText.thisWeek).foregroundStyle(Palette.textSecondary)
        }
    }

    /// The screen time report, the block stats and the milestones.
    private var insights: some View {
        Section {
            NavigationLink(value: StatsPage.screenTime) {
                Label {
                    SettingsTitle(title: ScreenTimeText.title, detail: ScreenTimeText.detail)
                } icon: {
                    Image(systemName: "hourglass.circle")
                }
            }
            if let engagement = model.engagement {
                NavigationLink(value: StatsPage.blockStats) {
                    Label {
                        SettingsTitle(title: EngagementText.blockStats, detail: EngagementText.blockedThisWeek(engagement.stats.weekTotal))
                    } icon: {
                        Image(systemName: "chart.bar")
                    }
                }
                NavigationLink(value: StatsPage.milestones) {
                    Label {
                        SettingsTitle(title: EngagementText.milestones, detail: EngagementText.earnedOf(engagement.earnedCount, MilestoneKind.allCases.count))
                    } icon: {
                        Image(systemName: "rosette")
                    }
                }
            }
        } header: {
            Text(TabsText.insights).foregroundStyle(Palette.textSecondary)
        }
    }
}

// MARK: - Sleep

/// The Sleep tab: the sleep lock card, over the Blocker model that saves it. On a Mac, where Screen Time cannot block apps, the notice instead.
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
        // The sleep lock saves through the Blocker model: a refused save (Strict Mode, a list this build cannot read) says so here.
        .blockerAlert(model)
    }
}
