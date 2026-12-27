import SwiftUI
import TaskLockKit

// The shell (roadmap P3-01b; docs/research/native-tasks-plan.md, section 1;
// ADR 0001, section 1, option B): a native tab bar over a content area that
// shows the tab's native screen. Since P3-19 the five tabs are laid out as
// the owner's other app lays out its own: Today (the dailies and the to-dos,
// one segment each), Blocks, Stats, Sleep and Profile. Habits went.
//
// Nothing here waits for anything: the store is read synchronously at
// launch, so the Today tab renders at once.

// `ShellModel` is in ShellModel.swift, with the reason it is there; `ShellTab` and what follows from the tab are `ShellRules` (TaskLockKit).

/// The shell's copy, by catalog key.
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

    /// The Today tab's two segments: the old bar's labels for the two lists.
    static func section(_ section: TodaySection) -> String {
        switch section {
        case .dailies: return String(localized: "shell.tab.dailies", defaultValue: "Dailies")
        case .tasks: return String(localized: "shell.tab.tasks", defaultValue: "To-Dos")
        }
    }

    /// The Blocks tab's badge, as VoiceOver reads it (what the web bar's `pluralMessage('locking.item.left', …)` read; the one and the other read the same).
    static func badge(_ label: String, _ lockingLeft: Int) -> String {
        String(localized: "shell.blocker.badge", defaultValue: "\(label), \(lockingLeft) locking items left")
    }

    /// The unlock celebration (App.tsx's card, native since P3-01b): the same two lines.
    static let celebrationTitle = String(localized: "shell.celebration.title", defaultValue: "Apps Unlocked!")
    static let celebrationSubtitle = String(localized: "shell.celebration.subtitle", defaultValue: "All locking tasks done")
}

/// The web screen's palette (BottomNav.tsx, App.tsx), from the kit's one palette (P3-10).
private enum ShellTheme {
    /// `#FF6B35`.
    static let accent = Palette.accent
    /// `#34D399`: unlocked.
    static let done = Palette.done
    /// `#EF4444`: still locking.
    static let danger = Palette.danger

    /// The sidebar's icon colour and the bar's active colour: the accent, except Blocks, which is green once everything is done and red while something is locking (the bar's active colours).
    static func tint(_ tab: ShellTab, lock: TaskRules.LockState) -> Color {
        guard tab == .blocks else { return accent }
        return lock.allLockingDone ? done : danger
    }

    /// The Blocks tab's count of locking items left, when the bar shows one; nil otherwise.
    static func badge(_ tab: ShellTab, lock: TaskRules.LockState) -> Int? {
        tab == .blocks && !lock.allLockingDone && lock.lockingLeft > 0 ? lock.lockingLeft : nil
    }

    /// The bar's icons, as SF Symbols.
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

/// The root the hosting controller shows: the content in front, and the bar.
struct ShellView: View {
    let shell: ShellModel
    /// The native tabs' models. The bar reads the badge from the to-dos' model: the same lock state over the same store.
    let models: ShellModels

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var tasks: TasksModel { models.tasks }

    /// A regular width on an iPad (or the iPad app on a Mac): the sidebar instead of the bar. Every iPhone, and an iPad in Slide Over or a narrow split, keeps the bar.
    private var wide: Bool { DeviceKind.usesWideLayout(sizeClass) }

    /// The tab's screen, the same in both layouts.
    private var screens: some View {
        ZStack {
            switch content {
            case .todayScreen:
                // The dailies first, the to-dos beside them (P3-19).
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
                    // P3-15: the screen time page embeds the report extension's view.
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

    /// What the content area shows (`ShellRules.content`): the tab's native screen.
    private var content: ShellContent {
        ShellRules.content(tab: shell.tab)
    }

    var body: some View {
        ZStack {
            Group {
                if wide {
                    // An iPad in full screen or a large split (and the iPad app on a Mac): the tabs in a sidebar, the screen beside it, and the screens use more of the width. Same selection, same `navigate`.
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
                    // The bar and where it sits are the kit's (`ShellTabBar`, `shellPhoneBar`), so the tests draw the same thing.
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
            // The "Apps Unlocked!" celebration card, over the blur: the web's overlay, native since P3-01b, shown while the tab celebrates.
            if tasks.celebrating {
                UnlockCelebration()
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        // The "streak saved" note (the web layer's StreakSavedToast until P3-02), over every tab and above the bar.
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
        // P3-14: a milestone reached, over every tab; the day, the shield's counts and the calendar read again at each foreground.
        .milestoneCelebration(models.engagement)
        // P3-21: the one-time streak introduction, full screen over every tab; a foreground gives it its chance with a streak already running.
        .streakIntro(models.streakIntro)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            models.engagement.foreground()
            models.streakIntro.foreground()
        }
        // Every switch ticks when it flips (P3-18).
        .toggleStyle(HapticSwitchStyle())
    }
}

/// The celebration card: the app's padlock, which opens once the card has landed, and two lines over a blur. Nothing to touch.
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
                // Unchecked meanwhile: the apps are locked again, so nothing opens.
                guard !Task.isCancelled else { return }
            }
            open = true
            Haptic.light()
        }
    }
}

/// StreakSavedToast.tsx: a snowflake, the title and the body; it goes away on its own after four seconds (`STREAK_SAVED_TOAST_MS`), or at a tap.
private struct StreakSavedToast: View {
    let note: StreakSavedNote
    let dismiss: @MainActor () -> Void

    /// `#38BDF8`, the web palette's sky-400.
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
