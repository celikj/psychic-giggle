import SwiftUI
import TaskLockKit

enum ShellText {
    static func label(_ tab: ShellTab) -> String {
        switch tab {
        case .today: return String(localized: "shell.tab.today", defaultValue: "Today")
        case .blocks: return String(localized: "shell.tab.blocks", defaultValue: "Blocks")
        case .stats: return String(localized: "shell.tab.stats", defaultValue: "Stats")
        case .sleep: return String(localized: "shell.tab.sleep", defaultValue: "Sleep")
        case .profile: return String(localized: "shell.tab.profile", defaultValue: "Profile")
        }
    }

    static func section(_ section: TodaySection) -> String {
        switch section {
        case .dailies: return String(localized: "shell.tab.dailies", defaultValue: "Dailies")
        case .tasks: return String(localized: "shell.tab.tasks", defaultValue: "To-Dos")
        }
    }

    static func badge(_ label: String, _ lockingLeft: Int) -> String {
        String(localized: "shell.blocker.badge", defaultValue: "\(label), \(lockingLeft) locking items left")
    }

    static let celebrationTitle = String(localized: "shell.celebration.title", defaultValue: "Apps Unlocked!")
    static let celebrationSubtitle = String(localized: "shell.celebration.subtitle", defaultValue: "All locking tasks done")
}

private enum ShellTheme {
    static let accent = Palette.accent
    static let done = Palette.done
    static let danger = Palette.danger

    static func tint(_ tab: ShellTab, lock: TaskRules.LockState) -> Color {
        guard tab == .blocks else { return accent }
        return lock.allLockingDone ? done : danger
    }

    static func badge(_ tab: ShellTab, lock: TaskRules.LockState) -> Int? {
        tab == .blocks && !lock.allLockingDone && lock.lockingLeft > 0 ? lock.lockingLeft : nil
    }

    static func symbol(_ tab: ShellTab) -> String {
        switch tab {
        case .today: return "checklist"
        case .blocks: return "shield"
        case .stats: return "chart.bar"
        case .sleep: return "moon.zzz"
        case .profile: return "person.crop.circle"
        }
    }
}

struct ShellView: View {
    let shell: ShellModel
    let models: ShellModels

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var tasks: TasksModel { models.tasks }

    private var wide: Bool { DeviceKind.usesWideLayout(sizeClass) }

    private var screens: some View {
        ZStack {
            switch content {
            case .todayScreen:
                TodayScreen(
                    section: Binding(get: { shell.todaySection }, set: { shell.todaySection = $0 }),
                    label: ShellText.section
                ) {
                    DailiesScreen(model: models.dailies, appName: AppBrand.displayName)
                } tasks: {
                    TasksScreen(model: tasks)
                }
                .transition(.opacity)
            case .blocksScreen:
                BlocksScreen(model: models.blocker, engagement: models.engagement)
                    .transition(.opacity)
            case .statsScreen:
                StatsTabScreen(model: models.settings)
                    .environment(\.screenTimeReport, ScreenTimeReportProvider.builder)
                    .transition(.opacity)
            case .sleepScreen:
                SleepScreen(model: models.blocker)
                    .transition(.opacity)
            case .profileScreen:
                SettingsScreen(model: models.settings)
                    .transition(.opacity)
            }
        }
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
                            )
                        }
                }
            }
            if tasks.celebrating {
                UnlockCelebration()
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        .overlay(alignment: .bottom) {
            if let note = shell.streakSaved {
                StreakSavedToast(note: note, dismiss: { shell.streakSaved = nil })
                    .padding(.horizontal, 16)
                    .padding(.bottom, 84)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .id(note.id)
            }
        }
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: shell.streakSaved)
        .animation(Motion.adjusted(.easeInOut(duration: Motion.settleSeconds), reduceMotion: reduceMotion), value: content)
        .animation(Motion.adjusted(tasks.celebrating ? Motion.unlock : .easeInOut(duration: Motion.settleSeconds), reduceMotion: reduceMotion), value: tasks.celebrating)
        .milestoneCelebration(models.engagement)
        .streakIntro(models.streakIntro)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            models.engagement.foreground()
            models.streakIntro.foreground()
        }
        .toggleStyle(HapticSwitchStyle())
    }
}

private struct UnlockCelebration: View {
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            VStack(spacing: 10) {
                HouseLock(size: 52, lit: open ? 1 : 0, open: open)
                Text(ShellText.celebrationTitle)
                    .font(.title2.weight(.bold))
                Text(ShellText.celebrationSubtitle)
                    .font(.subheadline)
                    .foregroundStyle(ShellTheme.done)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 32)
            .padding(.vertical, 28)
            .glassSurface(in: RoundedRectangle(cornerRadius: 24), fallback: .ultraThinMaterial)
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(ShellTheme.done.opacity(0.4)))
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .task {
            if !reduceMotion {
                try? await Task.sleep(for: .seconds(Motion.unlockOpenSeconds))
                guard !Task.isCancelled else { return }
            }
            open = true
            Haptic.light()
        }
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
