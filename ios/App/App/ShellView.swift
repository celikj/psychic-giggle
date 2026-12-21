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

    /// The sidebar's icon colour: the accent, except Blocks, which is green once everything is done and red while something is locking (the bar's active colours).
    static func tint(_ tab: ShellTab, lock: TaskRules.LockState) -> Color {
        guard tab == .blocks else { return accent }
        return lock.allLockingDone ? done : danger
    }

    /// The Blocks tab's count of locking items left, when the bar shows one; nil otherwise.
    static func badge(_ tab: ShellTab, lock: TaskRules.LockState) -> Int? {
        tab == .blocks && !lock.allLockingDone && lock.lockingLeft > 0 ? lock.lockingLeft : nil
    }

    /// The room under the last row of a tab's scroll, past the bar.
    static let scrollEndRoom: CGFloat = 40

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
                    screens
                        // Room under the last row of every tab: on iOS 26 the glass bar's soft edge fades what scrolls under it, so a list's end stopped right at the bar and its last row could not be read (Ali, 2026-12-21: Stats, Profile, Blocks).
                        .contentMargins(.bottom, ShellTheme.scrollEndRoom, for: .scrollContent)
                        // The bar sits in the bottom safe area inset: on iOS 26 it floats as glass over the content, which scrolls under it; before, it is the same solid bar as ever.
                        .safeAreaInset(edge: .bottom, spacing: 0) {
                            TabBar(shell: shell, lock: tasks.lock)
                        }
                }
            }
            // The "Apps Unlocked!" celebration card, over the blur: the web's overlay, native since P3-01b, shown while the tab celebrates.
            if tasks.celebrating {
                UnlockCelebration()
                    .transition(.opacity)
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
        .animation(Motion.adjusted(Motion.press, reduceMotion: reduceMotion), value: tasks.celebrating)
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

/// The five tabs. The badge is on the Blocks tab: the number of locking items left.
///
/// A tap selects a tab, as it always did. Pressing on the bar and sliding sideways moves the highlight with the finger (the tab under it, with a selection tick each time it changes) and selects that tab on release, through the same `navigate` as a tap; a release above or below the bar selects nothing. VoiceOver activates the buttons as before; with Reduce Motion the highlight moves without a spring or a lift.
private struct TabBar: View {
    let shell: ShellModel
    let lock: TaskRules.LockState

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var pill
    /// The row's size, for the tab under the finger.
    @State private var rowSize: CGSize = .zero
    /// The tab under the finger while sliding; nil when no slide is under way (a tap, or nothing).
    @State private var hovered: ShellTab?
    /// Bumped each time the hovered tab changes: the selection tick.
    @State private var ticks = 0
    /// When the last slide ended. A button under the finger may report its own tap around the same moment; the slide's choice stands.
    @State private var slideEnded: Date = .distantPast

    /// How far the finger moves sideways before a press becomes a slide; less is a tap, left to the button.
    private static let slideThreshold: CGFloat = 8
    /// How far above or below the bar a release still counts.
    private static let releaseSlack: CGFloat = 12

    /// The tab the bar shows as active: the hovered one while sliding, else the shell's.
    private var shown: ShellTab { hovered ?? shell.tab }

    var body: some View {
        if #available(iOS 26.0, *) {
            // Liquid Glass: a floating capsule over the content, as the system tab bar is on iOS 26.
            row
                .padding(.horizontal, 6)
                .padding(.vertical, 6)
                .glassEffect(.regular.interactive(), in: .capsule)
                .padding(.horizontal, 12)
                .padding(.bottom, 2)
        } else {
            row
                .padding(.horizontal, 4)
                .padding(.top, 10)
                .padding(.bottom, 4)
                .frame(maxWidth: .infinity)
                .background(.bar)
                .overlay(alignment: .top) { Divider() }
        }
    }

    private var row: some View {
        HStack(spacing: 0) {
            ForEach(ShellTab.allCases) { tab in
                button(tab)
            }
        }
        // The bar's text stops growing at xxxLarge, as UIKit's own tab bar's does, so five labels keep their cells at the largest sizes (the final audit's F19).
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { rowSize = proxy.size }
                    .onChange(of: proxy.size) { _, size in rowSize = size }
            }
        }
        // Alongside the buttons, not instead of them: a tap is still the button's.
        .simultaneousGesture(slide)
        .sensoryFeedback(.selection, trigger: ticks)
        .animation(hovered == nil ? nil : Motion.adjusted(Motion.press, reduceMotion: reduceMotion), value: shown)
    }

    /// The tab under a point of the row; nil outside its width.
    private func tab(at x: CGFloat) -> ShellTab? {
        let tabs = ShellTab.allCases
        guard rowSize.width > 0, x >= 0, x < rowSize.width else { return nil }
        let index = min(tabs.count - 1, Int(x / (rowSize.width / CGFloat(tabs.count))))
        return tabs[index]
    }

    /// Whether a point is on the bar, give or take `releaseSlack` above and below.
    private func onBar(_ y: CGFloat) -> Bool {
        y >= -Self.releaseSlack && y <= rowSize.height + Self.releaseSlack
    }

    private var slide: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                // A press that has not moved sideways yet is a tap in the making: the button's.
                guard hovered != nil || abs(value.translation.width) >= Self.slideThreshold else { return }
                // Off the bar, above or below: the highlight goes back to the current tab, and a release there selects nothing.
                let next = onBar(value.location.y) ? (tab(at: min(max(value.location.x, 0), rowSize.width - 1)) ?? shell.tab) : shell.tab
                if next != hovered {
                    if hovered != nil || next != shell.tab { ticks += 1 }
                    hovered = next
                }
            }
            .onEnded { value in
                guard hovered != nil else { return }
                hovered = nil
                slideEnded = Date()
                guard onBar(value.location.y), let target = tab(at: min(max(value.location.x, 0), rowSize.width - 1)) else { return }
                // The same path as a tap.
                shell.navigate(to: target)
            }
    }

    private func button(_ tab: ShellTab) -> some View {
        let active = shown == tab
        let lifted = hovered == tab && !reduceMotion
        let label = ShellText.label(tab)
        let badge = tab == .blocks && !lock.allLockingDone && lock.lockingLeft > 0
        return Button {
            // A tap, or VoiceOver's activation. Not the release of a slide, which selects the tab under the finger itself.
            guard hovered == nil, Date().timeIntervalSince(slideEnded) > 0.3 else { return }
            if tab != shell.tab { Haptic.light() }
            shell.navigate(to: tab)
        } label: {
            VStack(spacing: 3) {
                Image(systemName: ShellTheme.symbol(tab))
                    .font(.system(size: 22))
                    .overlay(alignment: .topTrailing) {
                        if badge {
                            Text(verbatim: String(lock.lockingLeft))
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(Palette.onAccent)
                                .padding(4)
                                .background(Circle().fill(ShellTheme.danger))
                                .offset(x: 7, y: -7)
                                .accessibilityHidden(true)
                        }
                    }
                Text(label)
                    .font(.caption2.weight(.semibold))
                    // Two lines, centred, as the web bar's labels wrapped (BottomNav.tsx): French "Tâches quotidiennes" needs more than its cell on a 393 pt phone even at 70 % (the final audit's F19).
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(colour(tab, active: active))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .background {
                // The active pill: on iOS 26 always, before only while sliding. One pill, matched across the cells, so it travels with the finger.
                if active, glassBar || hovered != nil {
                    Capsule()
                        .fill(colour(tab, active: true).opacity(0.14))
                        .matchedGeometryEffect(id: "pill", in: pill)
                }
            }
            .scaleEffect(lifted && glassBar ? 1.08 : 1)
            .offset(y: lifted && glassBar ? -2 : 0)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(badge ? ShellText.badge(label, lock.lockingLeft) : label)
        .accessibilityAddTraits(shell.tab == tab ? [.isSelected] : [])
    }

    /// The iOS 26 glass bar, whose active tab always has its pill.
    private var glassBar: Bool {
        if #available(iOS 26.0, *) { return true }
        return false
    }

    /// The active tab is the accent, except Blocks, which is green once everything is done and red while something is locking; the others are dimmed.
    private func colour(_ tab: ShellTab, active: Bool) -> Color {
        guard active else { return .secondary }
        if tab == .blocks { return lock.allLockingDone ? ShellTheme.done : ShellTheme.danger }
        return ShellTheme.accent
    }
}

/// App.tsx's celebration card: two lines over a blur, nothing to touch.
private struct UnlockCelebration: View {
    var body: some View {
        ZStack {
            VStack(spacing: 10) {
                Image(systemName: "party.popper")
                    .font(.system(size: 52))
                    .accessibilityHidden(true)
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
            Image(systemName: "snowflake")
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
