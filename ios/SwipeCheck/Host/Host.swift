@testable import TaskLockKit
import Observation
import SwiftUI
import UIKit

@MainActor @Observable
final class Log {
    static let shared = Log()
    var text = "log:"
    func add(_ line: String) { text += " " + line }
}

final class QuietCenter: TaskReminderCenter {
    func authorizationStatus() async -> TrialReminder.Permission { .prompt }
    func pendingIdentifiers() async -> [String] { [] }
    func cancelReminders(withIdentifiers identifiers: [String]) async {}
    func addReminder(identifier: String, content: ReminderContent, trigger: ReminderTrigger) async -> Bool { true }
    func requestAuthorization() async -> TrialReminder.Permission? { .granted }
}

final class FakeScreenTime: BlockerScreenTime {
    func status() -> ShieldSync.Status {
        ShieldSync.Status(authorization: .approved, selectionCount: 9, tasksBlocking: true, scheduleBlocking: false, focusBlocking: false)
    }
    func requestAccess(completion: @escaping @MainActor (BlockerAuthAnswer) -> Void) {}
    func chooseApps(type: BlockerRules.PickerType, addsOnly: Bool, completion: @escaping @MainActor (Int) -> Void) {}
    func setEnabled(_ value: Bool) {}
    func startEmergencyPass(minutes: Int) { Log.shared.add("pass-started") }
    func startFocus(id: String, endsAt: String, tryNow: Bool) -> BlockerFocusStart { .needsApps }
    func cancelFocus(id: String) {}
}

@MainActor
enum NativeRouter {
    private static weak var current: UIViewController?
    static weak var shell: UIViewController?

    static func present(_ host: UIViewController, from presenter: UIViewController?, onShown: @escaping @MainActor (Bool) -> Void) {
        guard current == nil, let presenter else { onShown(false); return }
        current = host
        var top = presenter
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        var answered = false
        let answer: (Bool) -> Void = { shown in
            guard !answered else { return }
            answered = true
            Log.shared.add("\(type(of: host))=\(shown)")
            if !shown { current = nil }
            onShown(shown)
        }
        top.present(host, animated: true) { answer(host.presentingViewController != nil) }
        Log.shared.add("top=\(type(of: top)) got=\(top.presentedViewController.map { String(describing: type(of: $0)) } ?? "nil") from=\(host.presentingViewController.map { String(describing: type(of: $0)) } ?? "nil") shell=\(presenter.presentedViewController.map { String(describing: type(of: $0)) } ?? "nil")")
        if top.presentedViewController !== host { answer(false) }
    }

    static func didDismiss(_ host: UIViewController) {
        if current === host { current = nil }
    }
}

@MainActor
final class Models {
    static let shared = Models()
    let store = PersistedStore.shared
    let blocker: BlockerModel
    let engagement: EngagementModel
    let settings: SettingsModel
    let tasks: TasksModel
    let dailies: DailiesModel

    init() {
        store.reset(origin: .native)
        let day = TasksFormat.localDay(Date())
        try! store.setText(StoredJSON.encode([
            ToDo(id: "t1", title: "Finish the notes", completed: false, date: day, priority: .medium, isLocking: true),
            ToDo(id: "t2", title: "Call the dentist", completed: false, date: day, priority: .medium, isLocking: true),
            ToDo(id: "t3", title: "Pay the bill", completed: false, date: day, priority: .medium, isLocking: true),
            ToDo(id: "t4", title: "Water the plants", completed: false, date: day, priority: .medium, isLocking: true),
        ]), forKey: StoredKey.tasks.rawValue, origin: .web)
        try! store.setText(StoredJSON.encode([
            ScheduledBlock(id: "b1", label: "Work", startTime: "03:00", endTime: "03:30", days: [1], enabled: true),
            ScheduledBlock(id: "b2", label: "Study", startTime: "04:00", endTime: "04:30", days: [1], enabled: true),
            ScheduledBlock(id: "b3", label: "Dinner", startTime: "05:00", endTime: "05:30", days: [1], enabled: true),
        ]), forKey: StoredKey.schedules.rawValue, origin: .web)
        try! store.write(true, for: .screenTimeEnabled)
        try! store.write(WaitingRoomSettings(enabled: ProcessInfo.processInfo.environment["ROOM"] == "1", seconds: 10), for: .waitingRoom)
        blocker = BlockerModel(store: store, screenTime: FakeScreenTime(), appName: "App", onMac: false)
        engagement = EngagementModel(store: store)
        tasks = TasksModel(store: store, setupStatus: { TasksModel.SetupStatus(approved: true, selectionCount: 1) })
        dailies = DailiesModel(store: store)
        settings = SettingsModel(
            store: store, reminders: ReminderScheduler(store: store, center: QuietCenter(), telemetry: .shared),
            appName: "App", premiumName: "App Premium", version: "1.3.0",
            links: SettingsLinks(privacyPolicy: URL(string: "https://example.test/p")!, termsOfUse: URL(string: "https://example.test/t")!, manageSubscription: URL(string: "https://example.test/m")!),
            isPremium: { true },
            onReset: { Log.shared.add("reset-done") },
            export: { text, name in try await SettingsBackup.share(text, fileName: name) },
            pickBackup: { try? await SettingsBackup.pick() }
        )
        settings.engagement = engagement
    }
}

@main
final class HostApp: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = Root()
        window.makeKeyAndVisible()
        self.window = window
        return true
    }
}

final class Root: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        let host = UIHostingController(rootView: Shell())
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
        NativeRouter.shell = self
    }
}

struct LogLine: View {
    var body: some View {
        Text(Log.shared.text).font(.system(size: 8)).accessibilityIdentifier("log").allowsHitTesting(false)
    }
}

struct Shell: View {
    private let tab = ProcessInfo.processInfo.environment["TAB"] ?? ""
    @State private var profile = ProcessInfo.processInfo.environment["TAB"] == "backup"

    var body: some View {
        ZStack {
            switch tab {
            case "today": TodayScreen(tasks: Models.shared.tasks, dailies: Models.shared.dailies, appName: "App")
            case "blocks": BlocksScreen(model: Models.shared.blocker, engagement: Models.shared.engagement)
            default: Palette.groupedPage
            }
        }
        .overlay(alignment: .bottom) { LogLine() }
        .sheet(isPresented: $profile) {
            NavigationStack { SettingsBackupPage(model: Models.shared.settings) }
                .overlay(alignment: .bottom) { LogLine() }
        }
        .toggleStyle(HapticSwitchStyle())
    }
}
