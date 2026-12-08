import SwiftUI
import TaskLockKit

// The shell (roadmap P3-01b; docs/research/native-tasks-plan.md, section 1;
// ADR 0001, section 1, option B): a native tab bar with the five tabs of
// src/components/BottomNav.tsx, in its order and with its ids, under a
// content area that shows a native tab (Tasks; Dailies and Habits from
// P3-02; Blocker from P3-04b) or the web view. Which tab
// is on screen is the shell's from now on: the web layer keeps a mirror for
// the tabs it renders, and the `Shell` plugin's `navigate` moves it from
// either side.
//
// Nothing here waits for the web view: the store is read synchronously at
// launch, so the Tasks tab renders before the web boots.

// `ShellModel` is in ShellModel.swift, with the reason it is there; `ShellTab` and what follows from the tab are `ShellRules` (TaskLockKit).

/// The shell's copy, by catalog key: BottomNav.tsx's labels, verbatim.
enum ShellText {
    static func label(_ tab: ShellTab) -> String {
        switch tab {
        case .tasks: return String(localized: "shell.tab.tasks", defaultValue: "To-Dos")
        case .dailies: return String(localized: "shell.tab.dailies", defaultValue: "Dailies")
        case .habits: return String(localized: "shell.tab.habits", defaultValue: "Habits")
        case .blocker: return String(localized: "shell.tab.blocker", defaultValue: "Blocker")
        case .settings: return String(localized: "shell.tab.settings", defaultValue: "Settings")
        }
    }

    /// The Blocker tab's badge, as VoiceOver reads it (the web's `pluralMessage('locking.item.left', …)`; the one and the other read the same).
    static func badge(_ label: String, _ lockingLeft: Int) -> String {
        String(localized: "shell.blocker.badge", defaultValue: "\(label), \(lockingLeft) locking items left")
    }

    /// The unlock celebration (App.tsx), which the native tab covers: the web's two lines.
    static let celebrationTitle = String(localized: "shell.celebration.title", defaultValue: "Apps Unlocked!")
    static let celebrationSubtitle = String(localized: "shell.celebration.subtitle", defaultValue: "All locking tasks done")
}

/// The web screen's palette (BottomNav.tsx, App.tsx) over the system colours.
private enum ShellTheme {
    /// `#FF6B35`.
    static let accent = Color(red: 255 / 255, green: 107 / 255, blue: 53 / 255)
    /// `#34D399`: unlocked.
    static let done = Color(red: 52 / 255, green: 211 / 255, blue: 153 / 255)
    /// `#EF4444`: still locking.
    static let danger = Color(red: 239 / 255, green: 68 / 255, blue: 68 / 255)

    /// The web bar's icons (lucide's CheckSquare, Repeat, Target, Shield, Settings), as SF Symbols.
    static func symbol(_ tab: ShellTab) -> String {
        switch tab {
        case .tasks: return "checkmark.square"
        case .dailies: return "repeat"
        case .habits: return "target"
        case .blocker: return "shield"
        case .settings: return "gearshape"
        }
    }
}

/// The root the hosting controller shows: the content in front, and the bar.
struct ShellView: View {
    let shell: ShellModel
    /// The native tabs' models. The bar reads the badge from the Tasks model: the same lock state the web computes, over the same store.
    let models: ShellModels
    /// The Capacitor view controller, for the tabs that are still web.
    let web: UIViewController

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var tasks: TasksModel { models.tasks }

    /// What the content area shows (`ShellRules.content`): a native screen, or the web view. A sheet the web layer has up over a native tab counts as the web view: the screen leaves the hierarchy, and the web view under it is on screen.
    private var content: ShellContent {
        ShellRules.content(tab: shell.tab, webFront: shell.webFront)
    }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                ZStack {
                    // The web view stays in the hierarchy under every tab, as under a cover: a tab switch must not detach it, and a sheet the web layer shows needs it on screen at once.
                    WebTabContainer(controller: web)
                        // The page lays its own top inset out (`ios.contentInset: 'always'`), from the safe area it now reaches.
                        .ignoresSafeArea(.container, edges: .top)
                        // WebKit brings its own keyboard avoidance; a second one would lift the page twice.
                        .ignoresSafeArea(.keyboard)
                    switch content {
                    case .tasksScreen:
                        TasksScreen(model: tasks)
                            .transition(.opacity)
                    case .dailiesScreen:
                        DailiesScreen(model: models.dailies, appName: AppBrand.displayName)
                            .transition(.opacity)
                    case .habitsScreen:
                        HabitsScreen(model: models.habits)
                            .transition(.opacity)
                    case .blockerScreen:
                        BlockerScreen(model: models.blocker)
                            .transition(.opacity)
                    case .settingsScreen:
                        SettingsScreen(model: models.settings)
                            .transition(.opacity)
                    case .web:
                        EmptyView()
                    }
                }
                TabBar(shell: shell, lock: tasks.lock)
            }
            // The web's "Apps Unlocked!" overlay lives in the web view, which a native tab covers: shown here for as long as one does, and only then. Not while a web sheet is up: the web view is in front then, and a card over the sheet would be in its way.
            if content.isNative, tasks.celebrating {
                UnlockCelebration()
                    .transition(.opacity)
            }
        }
        // The "streak saved" note (StreakSavedToast.tsx), over every tab and above the bar: on iOS the web layer does not show its own (P3-02).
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
        // The tabs' root: numbers and titles read rounded on every tab, the celebration card and the toast included (P3-07).
        .fontDesign(.rounded)
    }
}

/// Keeps the Capacitor view controller in the SwiftUI hierarchy. SwiftUI adds it as a child of the hosting controller, so its appearance callbacks, its status bar and its presentations are UIKit's as before.
private struct WebTabContainer: UIViewControllerRepresentable {
    let controller: UIViewController

    func makeUIViewController(context: Context) -> UIViewController {
        controller
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}

/// The five tabs. The badge stays where the web bar has it: on the Blocker tab, the number of locking items left.
private struct TabBar: View {
    let shell: ShellModel
    let lock: TaskRules.LockState

    var body: some View {
        HStack(spacing: 0) {
            ForEach(ShellTab.allCases) { tab in
                button(tab)
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 10)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    private func button(_ tab: ShellTab) -> some View {
        let active = shell.tab == tab
        let label = ShellText.label(tab)
        let badge = tab == .blocker && !lock.allLockingDone && lock.lockingLeft > 0
        return Button {
            shell.navigate(to: tab)
        } label: {
            VStack(spacing: 3) {
                Image(systemName: ShellTheme.symbol(tab))
                    .font(.system(size: 22))
                    .overlay(alignment: .topTrailing) {
                        if badge {
                            Text(verbatim: String(lock.lockingLeft))
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(4)
                                .background(Circle().fill(ShellTheme.danger))
                                .offset(x: 7, y: -7)
                                .accessibilityHidden(true)
                        }
                    }
                Text(label)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(colour(tab, active: active))
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(badge ? ShellText.badge(label, lock.lockingLeft) : label)
        .accessibilityAddTraits(active ? [.isSelected] : [])
    }

    /// As the web bar: the active tab is the accent, except the Blocker, which is green once everything is done and red while something is locking; the others are dimmed.
    private func colour(_ tab: ShellTab, active: Bool) -> Color {
        guard active else { return .secondary }
        if tab == .blocker { return lock.allLockingDone ? ShellTheme.done : ShellTheme.danger }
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
            .background(RoundedRectangle(cornerRadius: 24).fill(.ultraThinMaterial))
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

    /// `#38BDF8`, the web's sky-400.
    private static let sky = Color(red: 56 / 255, green: 189 / 255, blue: 248 / 255)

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
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(.regularMaterial))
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
