import SwiftUI

public enum TabsText {
    public static let blocksTitle = String(localized: "tabs.blocks.title", defaultValue: "Blocks")
    public static let statsTitle = String(localized: "tabs.stats.title", defaultValue: "Progress")
    public static func heldBack(_ count: Int) -> String {
        count == 1
            ? String(localized: "tabs.progress.held_back_one", defaultValue: "time Peek held you back this week")
            : String(localized: "tabs.progress.held_back", defaultValue: "times Peek held you back this week")
    }
    public static let earned = String(localized: "tabs.progress.earned", defaultValue: "milestones earned")
    public static func wearDays(_ count: Int) -> String {
        String(localized: "tabs.progress.wear_days", defaultValue: "\(count) days")
    }
    public static func nextWear(_ count: Int) -> String {
        String(localized: "tabs.progress.next_wear", defaultValue: "Days until Peek's next outfit: \(count)")
    }
    public static let allWears = String(localized: "tabs.progress.all_wears", defaultValue: "Peek has every outfit.")
}

public enum BlocksPage: Hashable {
    case focus
    case sleep
    case schedules
    case strict
    case calendarLock
    case waitingRoom
    case passcode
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
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: BlocksPage.self) { page in
                    destination(page)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar(.visible, for: .navigationBar)
                        .onAppear { Haptic.light() }
                }
        }
        .modifier(BlockerPresentations(model: model))
        .modifier(BlockerSpoken(model: model))
        .tint(ItemsTheme.accent)
    }

    @ViewBuilder private func destination(_ page: BlocksPage) -> some View {
        switch page {
        case .focus:
            screen.focusPage
                .navigationTitle(BlockerText.focusSession)
        case .sleep:
            SleepScreen(model: model)
        case .schedules:
            screen.schedulesPage
                .navigationTitle(BlockerText.scheduledBlocks)
        case .strict:
            screen.strictPage
                .navigationTitle(BlockerText.strictMode)
        case .calendarLock:
            if let engagement { CalendarLockPage(model: engagement, blocker: model) }
        case .waitingRoom:
            if let engagement { WaitingRoomPage(model: engagement) }
        case .passcode:
            ScreenTimePasscodePage()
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
    let active: Bool
    @State private var collapsed = false
    @State private var asOf = Date.now
    @Environment(\.barState) private var bar
    @Environment(\.screenTimeReport) private var screenTime
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(model: SettingsModel, active: Bool = true) {
        self.model = model
        self.active = active
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ScreenHeader(title: TabsText.statsTitle, collapsed: $collapsed)
                    if !DeviceKind.isMac {
                        screenTimeCard
                    }
                    if let engagement = model.engagement {
                        HStack(spacing: 12) {
                            figure(.blockStats, value: String(engagement.stats.weekTotal), label: TabsText.heldBack(engagement.stats.weekTotal))
                            figure(.milestones, value: "\(engagement.earnedCount)/\(engagement.milestones.count)", label: TabsText.earned)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        NavigationLink(value: StatsPage.milestones) {
                            WardrobeCard(streak: engagement.streakNow.streak)
                        }
                        .buttonStyle(.plain)
                    }
                    Button {
                        model.openWeeklyReport()
                    } label: {
                        StatsWeeklyCard(weekly: model.weekly, today: model.today, insight: model.insight)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(SettingsText.weeklyReportOpen)
                    .accessibilityValue(StatsWeeklyCard.spoken(model.weekly, insight: model.insight))
                    freezes
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .readableWidth(nil)
            }
            .background(Palette.groupedPage)
            .compactBar(TabsText.statsTitle, shown: collapsed)
            .navigationTitle(TabsText.statsTitle)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: StatsPage.self) { page in
                Group {
                    switch page {
                    case .screenTime: ScreenTimePage(active: active)
                    case .blockStats: if let engagement = model.engagement { BlockStatsPage(model: engagement, daysUnlocked: model.hasPremiumExtras) { model.showPaywall() } }
                    case .milestones: if let engagement = model.engagement { MilestonesPage(model: engagement) }
                    }
                }
                .toolbar(.visible, for: .navigationBar)
                .onAppear { Haptic.light() }
            }
        }
        .tint(SettingsTheme.accent)
        .environment(\.barState, active ? bar : nil)
        .environment(\.tabVisible, active)
        .keepsFresh($asOf, active: active)
        .onChange(of: active) { _, now in if !now { bar?.grow() } }
    }

    private var reportHeight: CGFloat {
        ScreenTimeReportBuilder.cardHeight * (typeSize > .large ? 1.12 : 1)
    }

    private var screenTimeCard: some View {
        NavigationLink(value: StatsPage.screenTime) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(ScreenTimeText.title)
                        .font(.subheadline.weight(.semibold))
                    AppIcon.image("chevron.right")
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(Palette.textSecondary)
                if let screenTime, screenTime.isAuthorized() {
                    screenTime.card(asOf)
                        .background { ScreenTimeCardSketch() }
                        .frame(height: reportHeight)
                        .allowsHitTesting(false)
                } else {
                    Text(ScreenTimeText.detail)
                        .font(.footnote)
                        .foregroundStyle(Palette.textSecondary)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(CardSurface(radius: 24))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func figure(_ page: StatsPage, value: String, label: String) -> some View {
        NavigationLink(value: page) {
            VStack(alignment: .leading, spacing: 4) {
                Text(value)
                    .font(.largeTitle.weight(.bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(label)
                    .font(.footnote)
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(16)
            .background(CardSurface(radius: 20))
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }

    private var freezes: some View {
        HStack(spacing: 12) {
            AppIcon.image("snowflake")
                .font(.title3)
                .foregroundStyle(Palette.sky)
                .frame(width: 28)
                .accessibilityHidden(true)
            SettingsTitle(title: SettingsText.streakFreezes, detail: SettingsText.rescues)
            Spacer(minLength: 8)
            Text(verbatim: "\(model.inventory.remaining) / \(model.inventory.total)")
                .monospacedDigit()
                .foregroundStyle(Palette.textSecondary)
        }
        .padding(16)
        .background(CardSurface(radius: 20))
        .accessibilityElement(children: .combine)
    }
}

struct WardrobeCard: View {
    let streak: Int

    private var line: String {
        LockWear.daysToNext(streak: streak).map(TabsText.nextWear) ?? TabsText.allWears
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(EngagementText.currentStreak(streak))
                    .font(.headline)
                Text(line)
                    .font(.footnote)
                    .foregroundStyle(Palette.textSecondary)
            }
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(LockWear.forStreaks, id: \.self) { wear in
                    let earned = streak >= wear.streakNeeded
                    VStack(spacing: 6) {
                        HouseLock(size: 64, mood: earned ? .open : .asleep, wear: wear)
                            .opacity(earned ? 1 : 0.4)
                        Text(TabsText.wearDays(wear.streakNeeded))
                            .font(.footnote)
                            .foregroundStyle(Palette.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
        }
        .padding(16)
        .background(CardSurface(radius: 20))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

public struct SleepScreen: View {
    let model: BlockerModel
    @Environment(\.shellChrome) private var chrome

    public init(model: BlockerModel) {
        self.model = model
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if model.onMac {
                    MacNoticeCard()
                } else {
                    HouseLock(size: 84, mood: .asleep, wear: chrome?.wear ?? .nothing, playful: true)
                        .withHeadroom()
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
        .navigationTitle(EngagementText.sleepTitle)
        .navigationBarTitleDisplayMode(.inline)
    }
}
