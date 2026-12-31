import SwiftUI
import TaskLockKit

enum ShellText {
    static func label(_ tab: ShellTab) -> String {
        switch tab {
        case .today: return String(localized: "shell.tab.today", defaultValue: "Today")
        case .blocks: return String(localized: "shell.tab.blocks", defaultValue: "Blocks")
        case .stats: return String(localized: "shell.tab.stats", defaultValue: "Progress")
        }
    }

    static func badge(_ label: String, _ lockingLeft: Int) -> String {
        if lockingLeft == 1 {
            return String(localized: "shell.blocker.badge_one", defaultValue: "\(label), \(lockingLeft) locking item left")
        }
        return String(localized: "shell.blocker.badge", defaultValue: "\(label), \(lockingLeft) locking items left")
    }
}

private enum ShellTheme {
    static let accent = Palette.accent
    static let done = Palette.done

    static func tint(_ tab: ShellTab, lock: TaskRules.LockState) -> Color {
        guard tab == .blocks else { return accent }
        return lock.allLockingDone ? done : accent
    }

    static func badge(_ tab: ShellTab, lock: TaskRules.LockState) -> Int? {
        tab == .blocks && !lock.allLockingDone && lock.lockingLeft > 0 ? lock.lockingLeft : nil
    }

    static func symbol(_ tab: ShellTab) -> String {
        switch tab {
        case .today: return "checklist"
        case .blocks: return "shield"
        case .stats: return "chart.bar"
        }
    }
}

struct ShellView: View {
    let shell: ShellModel
    let models: ShellModels

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var keepsStats = false

    private static let statsAfter: TimeInterval = 2
    private static let hatMomentInterval = Duration.seconds(2)

    private var tasks: TasksModel { models.tasks }

    private var wide: Bool { DeviceKind.usesWideLayout(sizeClass) }

    private var screens: some View {
        ZStack {
            if keepsStats || content == .statsScreen {
                StatsTabScreen(model: models.settings, active: content == .statsScreen)
                    .environment(\.screenTimeReport, ScreenTimeReportProvider.builder)
                    .opacity(content == .statsScreen ? 1 : 0)
                    .allowsHitTesting(content == .statsScreen)
                    .accessibilityHidden(content != .statsScreen)
                    .transition(.opacity)
            }
            switch content {
            case .todayScreen:
                TodayScreen(tasks: tasks, dailies: models.dailies, appName: AppBrand.displayName, reminderOffer: models.reminderOffer)
                    .transition(.opacity)
            case .blocksScreen:
                BlocksScreen(model: models.blocker, engagement: models.engagement)
                    .transition(.opacity)
            case .statsScreen:
                EmptyView()
            }
        }
        .onChange(of: content, initial: true) { _, now in if now == .statsScreen { keepsStats = true } }
        .task {
            try? await Task.sleep(for: .seconds(Self.statsAfter))
            guard !Task.isCancelled, !DeviceKind.isMac, !ProcessInfo.processInfo.isLowPowerModeEnabled, ScreenTimeReportProvider.builder.isAuthorized() else { return }
            keepsStats = true
        }
    }

    private var chrome: ShellChrome {
        ShellChrome(
            showsPremium: shell.showsPremium,
            wear: models.engagement.wear,
            openPremium: { TasksEnvironment.openHeaderPaywall() },
            openProfile: { shell.openProfile() }
        )
    }

    private var content: ShellContent {
        ShellRules.content(tab: shell.tab)
    }

    var body: some View {
        ZStack {
            Group {
                if wide {
                    ShellSplitView(
                        selection: shell.tab,
                        select: { tab in
                            if tab != shell.tab { Haptic.light() }
                            shell.navigate(to: tab)
                        },
                        title: AppBrand.displayName,
                        label: ShellText.label,
                        symbol: ShellTheme.symbol,
                        tint: { ShellTheme.tint($0, lock: tasks.lock) },
                        badge: { ShellTheme.badge($0, lock: tasks.lock) ?? 0 },
                        accessibilityLabel: { tab in
                            let label = ShellText.label(tab)
                            return ShellTheme.badge(tab, lock: tasks.lock).map { ShellText.badge(label, $0) } ?? label
                        }
                    ) {
                        screens
                    }
                    .environment(\.wideLayout, true)
                } else {
                    screens
                        .shellPhoneBar {
                            ShellTabBar(
                                selection: shell.tab,
                                select: { shell.navigate(to: $0) },
                                title: ShellText.label,
                                symbol: ShellTheme.symbol,
                                activeColour: { ShellTheme.tint($0, lock: tasks.lock) },
                                badgeCount: { ShellTheme.badge($0, lock: tasks.lock) ?? 0 },
                                spokenLabel: { tab in
                                    let label = ShellText.label(tab)
                                    return ShellTheme.badge(tab, lock: tasks.lock).map { ShellText.badge(label, $0) } ?? label
                                }
                            ) {
                                AddBarButton(tasks: tasks, dailies: models.dailies) { shell.openToday() }
                            }
                        }
                }
            }
        }
        .environment(\.shellChrome, chrome)
        .environment(\.lockedApps, LockedApps.builder)
        .unlockCelebration(isShown: tasks.celebrating, wear: models.engagement.wear)
        .overlay(alignment: .bottom) {
            if let note = shell.streakSaved {
                StreakSavedToast(note: note, dismiss: { shell.streakSaved = nil })
                    .padding(.horizontal, 16)
                    .padding(.bottom, 84)
                    .transition(.move(edge: .bottom).combined(with: .opacity).orFade(reduceMotion))
                    .id(note.id)
            }
        }
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: shell.streakSaved)
        .animation(Motion.fade, value: content)
        .milestoneCelebration(models.engagement)
        .streakIntro(models.streakIntro)
        .sheet(isPresented: Binding(get: { shell.profileShown }, set: { shell.profileShown = $0 }), onDismiss: { shell.profileClosed() }) {
            SettingsScreen(model: models.settings) { shell.profileShown = false }
                .toggleStyle(HapticSwitchStyle())
                .staysASheetInLandscape()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            models.engagement.foreground()
            models.streakIntro.foreground()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            if UIApplication.shared.applicationState == .active { models.engagement.foreground() }
        }
        .task {
            if UIApplication.shared.applicationState != .background { models.engagement.foreground() }
        }
        .task(id: models.engagement.hatMomentWaits) {
            while !Task.isCancelled, models.engagement.hatMomentWaits {
                try? await Task.sleep(for: Self.hatMomentInterval)
                guard !Task.isCancelled else { return }
                models.engagement.showHatMoment()
            }
        }
        .toggleStyle(HapticSwitchStyle())
    }
}

private struct StreakSavedToast: View {
    let note: StreakSavedNote
    let dismiss: @MainActor () -> Void

    private static let sky = Palette.sky

    var body: some View {
        HStack(spacing: 12) {
            AppIcon.image("snowflake")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Self.sky)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 12).fill(Self.sky.opacity(0.15)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(note.title)
                    .font(.subheadline.weight(.semibold))
                Text(note.body)
                    .font(.caption)
                    .foregroundStyle(Palette.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .glassSurface(in: RoundedRectangle(cornerRadius: 12), interactive: true)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Self.sky.opacity(0.3)))
        .contentShape(Rectangle())
        .onTapGesture { dismiss() }
        .pullDownToDismiss { dismiss() }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .task(id: note.id) {
            let announcement = note.title + ". " + note.body
            await MainActor.run { UIAccessibility.post(notification: .announcement, argument: announcement) }
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            await MainActor.run { dismiss() }
        }
    }
}
