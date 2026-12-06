import SwiftUI
import TaskLockKit
import UIKit

// The shell (roadmap P3-01b; docs/research/native-tasks-plan.md, section 1;
// ADR 0001, section 1, option B): a native tab bar with the five tabs of
// src/components/BottomNav.tsx, in its order and with its ids, under a
// content area that shows the native Tasks tab or the web view. Which tab
// is on screen is the shell's from now on: the web layer keeps a mirror for
// the tabs it renders, and the `Shell` plugin's `navigate` moves it from
// either side.
//
// Nothing here waits for the web view: the store is read synchronously at
// launch, so the Tasks tab renders before the web boots.

/// The shell's tabs: BottomNav.tsx's five, in its order, named as `navigate({ tab })` names them.
enum ShellTab: String, CaseIterable, Identifiable {
    case tasks
    case dailies
    case habits
    case blocker
    case settings

    var id: String { rawValue }
}

/// Which tab the shell shows. One for the app: `RootViewController` renders it and the `Shell` plugin moves it.
@MainActor
@Observable
final class ShellModel {
    static let shared = ShellModel()

    /// The tab on screen. The web's first tab, where a returning user left off being their own business.
    var tab: ShellTab = .tasks

    /// Called after a change made here (the bar), for the web layer's mirror of the tab: the `Shell` plugin's `navigate` event. A change the web asked for is not echoed.
    var onTabChanged: ((ShellTab) -> Void)?

    /// Switches tabs. The tab that is already on screen is no change.
    func navigate(to tab: ShellTab) {
        guard tab != self.tab else { return }
        self.tab = tab
        onTabChanged?(tab)
    }
}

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

/// The root the hosting controller shows: the tab in front, and the bar.
struct ShellView: View {
    let shell: ShellModel
    /// The Tasks tab's model. The bar reads the badge from it: the same lock state the web computes, over the same store.
    let tasks: TasksModel
    /// The Capacitor view controller, for the four tabs that are still web.
    let web: UIViewController

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                ZStack {
                    // The web view stays in the hierarchy under every tab, as under a cover: a tab switch must not detach it.
                    WebTabContainer(controller: web)
                        // The page lays its own top inset out (`ios.contentInset: 'always'`), from the safe area it now reaches.
                        .ignoresSafeArea(.container, edges: .top)
                        // WebKit brings its own keyboard avoidance; a second one would lift the page twice.
                        .ignoresSafeArea(.keyboard)
                    if shell.tab == .tasks {
                        TasksScreen(model: tasks)
                            .transition(.opacity)
                    }
                }
                TabBar(shell: shell, lock: tasks.lock)
            }
            // The web's "Apps Unlocked!" overlay lives in the web view, which the native tab covers: shown here for as long as it does, and only then.
            if shell.tab == .tasks, tasks.celebrating {
                UnlockCelebration()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: shell.tab)
        .animation(.easeInOut(duration: 0.3), value: tasks.celebrating)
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
