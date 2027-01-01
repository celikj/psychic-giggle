import FamilyControls
import PhotosUI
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
        let host = ProcessInfo.processInfo.environment["TAB"] == "control" ? UIHostingController(rootView: AnyView(SystemPages())) : ProcessInfo.processInfo.environment["TAB"] == "sheet" ? UIHostingController(rootView: AnyView(Color.gray)) : UIHostingController(rootView: AnyView(ShellLike()))
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }

    private var presented = false

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard ProcessInfo.processInfo.environment["TAB"] == "sheet", !presented else { return }
        presented = true
        let bare = ProcessInfo.processInfo.environment["BARE"] == "1"
        let list = bare ? AnyView(NavigationStack { HStack(spacing: 0) { Color.white.frame(width: 20); Photos() }.navigationTitle("Bare").navigationBarTitleDisplayMode(.inline) }) : AnyView(AppListScreen(title: "Apps", items: [], suggestions: [], startsInCatalog: true, add: { _ in }, remove: { _ in }, cancel: {}, save: {}, catalogOpened: {}) { Photos() })
        let sheet = UIHostingController(rootView: list)
        sheet.modalPresentationStyle = .formSheet
        sheet.sheetPresentationController?.detents = [.medium(), .large()]
        sheet.sheetPresentationController?.selectedDetentIdentifier = .large
        sheet.sheetPresentationController?.prefersGrabberVisible = true
        present(sheet, animated: false)
    }
}

struct ShellLike: View {
    @State private var tab: ShellTab = ProcessInfo.processInfo.environment["TAB"].flatMap(ShellTab.init(rawValue:)) ?? .blocks
    @State private var profile = ProcessInfo.processInfo.environment["TAB"] == "profile"

    var body: some View {
        ZStack {
            StatsTabScreen(model: Models.shared.settings, active: tab == .stats)
                .environment(\.screenTimeReport, ScreenTimeReportBuilder(isAuthorized: { true }, report: { _, _ in AnyView(Photos()) }, card: { _ in AnyView(Color.gray) }))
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

struct Control: View {
    var body: some View {
        NavigationStack {
            VStack(spacing: 30) {
                ForEach(["List", "Scroll", "Short", "Cards"], id: \.self) { name in
                    NavigationLink("Open " + name, value: name)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { name in
                Group {
                    switch name {
                    case "List": List(0..<40, id: \.self) { Text("Row \($0)") }
                    case "Scroll": ScrollView { VStack { ForEach(0..<40, id: \.self) { Text("Row \($0)").frame(maxWidth: .infinity, minHeight: 50) } } }
                    case "Short": ScrollView { Text("Short").frame(maxWidth: .infinity) }
                    default: ScrollView { VStack(spacing: 14) { ForEach(0..<4, id: \.self) { Button("Card \($0)") {}.frame(maxWidth: .infinity, minHeight: 160).background(.gray) } } }
                    }
                }
                .navigationTitle(name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(.visible, for: .navigationBar)
            }
        }
    }
}

struct Photos: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIViewController { PHPickerViewController(configuration: PHPickerConfiguration()) }
    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}

struct Family: View {
    @State private var selection = FamilyActivitySelection()
    var body: some View { FamilyActivityPicker(selection: $selection) }
}

struct SystemPages: View {
    var body: some View {
        NavigationStack {
            VStack(spacing: 30) {
                ForEach(["BarePhotos", "KeptPhotos", "BareFamily", "KeptFamily"], id: \.self) { name in
                    NavigationLink("Open " + name, value: name)
                }
            }
            .navigationDestination(for: String.self) { name in
                Group {
                    switch name {
                    case "BarePhotos": Photos()
                    case "KeptPhotos": Photos().keepsBackSwipeOverSystemView()
                    case "BareFamily": Family()
                    default: Family().keepsBackSwipeOverSystemView()
                    }
                }
                .navigationTitle(name)
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }
}
