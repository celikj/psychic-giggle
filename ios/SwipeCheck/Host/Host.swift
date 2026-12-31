import SwiftUI
import TaskLockKit
import UIKit

final class QuietCenter: TaskReminderCenter {
    func authorizationStatus() async -> TrialReminder.Permission { .prompt }
    func pendingIdentifiers() async -> [String] { [] }
    func cancelReminders(withIdentifiers identifiers: [String]) async {}
    func addReminder(identifier: String, content: ReminderContent, trigger: ReminderTrigger) async -> Bool { true }
    func requestAuthorization() async -> TrialReminder.Permission? { .granted }
}

@MainActor
final class Models {
    static let shared = Models()
    let store = PersistedStore.shared
    let blocker: BlockerModel
    let engagement: EngagementModel
    let settings: SettingsModel

    init() {
        blocker = BlockerModel(store: store, appName: "App", onMac: false)
        engagement = EngagementModel(store: store)
        settings = SettingsModel(
            store: store, reminders: ReminderScheduler(store: store, center: QuietCenter(), telemetry: .shared),
            appName: "App", premiumName: "App Premium", version: "1.3.0",
            links: SettingsLinks(privacyPolicy: URL(string: "https://example.test/p")!, termsOfUse: URL(string: "https://example.test/t")!, manageSubscription: URL(string: "https://example.test/m")!),
            isPremium: { true }
        )
        settings.engagement = engagement
    }
}

@main
struct HostApp: App {
    var body: some Scene {
        WindowGroup { RootHost().ignoresSafeArea() }
    }
}

struct RootHost: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIViewController { Root() }
    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}

final class Root: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        let host = UIHostingController(rootView: ShellLike())
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }
}

struct ShellLike: View {
    @State private var tab: ShellTab = ProcessInfo.processInfo.environment["TAB"].flatMap(ShellTab.init(rawValue:)) ?? .blocks
    @State private var profile = ProcessInfo.processInfo.environment["TAB"] == "profile"

    var body: some View {
        ZStack {
            StatsTabScreen(model: Models.shared.settings, active: tab == .stats)
                .opacity(tab == .stats ? 1 : 0)
                .allowsHitTesting(tab == .stats)
                .accessibilityHidden(tab != .stats)
            if tab == .blocks {
                BlocksScreen(model: Models.shared.blocker, engagement: Models.shared.engagement)
            }
        }
        .shellPhoneBar {
            ShellTabBar(selection: tab, select: { tab = $0 }, title: { $0.rawValue }, symbol: { _ in "shield" }, activeColour: { _ in Palette.accent }, badgeCount: { _ in 0 }, spokenLabel: { "tab-" + $0.rawValue }) {
                Circle().fill(Palette.lock).frame(width: 63, height: 63)
            }
        }
        .sheet(isPresented: $profile) {
            SettingsScreen(model: Models.shared.settings) { profile = false }
        }
        .toggleStyle(HapticSwitchStyle())
    }
}
