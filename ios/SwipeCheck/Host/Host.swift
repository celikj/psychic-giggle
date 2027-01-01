@testable import TaskLockKit
import Observation
import SwiftUI
import UIKit
import UniformTypeIdentifiers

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
        let fixed = ProcessInfo.processInfo.environment["FIX"] == "1"
        if let picker = host as? UIDocumentPickerViewController { picker.directoryURL = Models.documents }
        top.present(host, animated: true) { answer(host.presentingViewController != nil) }
        guard fixed else {
            if top.presentedViewController !== host { answer(false) }
            return
        }
        guard top.presentedViewController !== host else { return }
        guard host is UIActivityViewController || host is UIDocumentPickerViewController else { return answer(false) }
        Task {
            try? await Task.sleep(for: .seconds(5))
            if host.presentingViewController == nil { answer(false) }
        }
    }

    static func didDismiss(_ host: UIViewController) {
        if current === host { current = nil }
    }
}

@MainActor
final class Models {
    static let shared = Models()
    static let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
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
        try! store.setText(StoredJSON.encode([
            Daily(id: "d1", title: "Read ten pages", emoji: "B", targetDays: [0, 1, 2, 3, 4, 5, 6], isLocking: true, completedDates: []),
            Daily(id: "d2", title: "Make the bed", emoji: "M", targetDays: [0, 1, 2, 3, 4, 5, 6], isLocking: true, completedDates: []),
        ]), forKey: StoredKey.dailies.rawValue, origin: .web)
        if ProcessInfo.processInfo.environment["ONLY"] == "1" { try! store.setText("[]", forKey: StoredKey.tasks.rawValue, origin: .web) }
        if ProcessInfo.processInfo.environment["EMPTY"] == "1" {
            try! BackupArchive.text(from: store, exportedAt: BlockerRules.isoString(Date())).write(to: Self.documents.appendingPathComponent("zz-test-backup.json"), atomically: true, encoding: .utf8)
            try! store.setText("[]", forKey: StoredKey.tasks.rawValue, origin: .web)
        }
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
            pickBackup: {
                let text = try? await SettingsBackup.pick()
                Log.shared.add("picked:\(text.map { String($0.count) } ?? "nil")")
                return text
            }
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
        Text(Log.shared.text + " tasks:\(Models.shared.tasks.tasks.count) dailies:\(Models.shared.dailies.dailies.count)").font(.system(size: 8)).accessibilityIdentifier("log").allowsHitTesting(false)
    }
}

struct Shell: View {
    private let tab = ProcessInfo.processInfo.environment["TAB"] ?? ""
    @State private var profile = ProcessInfo.processInfo.environment["TAB"] == "backup" || ProcessInfo.processInfo.environment["TAB"] == "probesheet"

    var body: some View {
        ZStack {
            switch tab {
            case "probe", "probesheet": Probe()
            case "today": TodayScreen(tasks: Models.shared.tasks, dailies: Models.shared.dailies, appName: "App")
            case "blocks": BlocksScreen(model: Models.shared.blocker, engagement: Models.shared.engagement)
            default: Palette.groupedPage
            }
        }
        .overlay(alignment: .bottom) { LogLine() }
        .sheet(isPresented: $profile) {
            NavigationStack { if tab == "probesheet" { Probe() } else { SettingsBackupPage(model: Models.shared.settings) } }
                .overlay(alignment: .bottom) { LogLine() }
        }
        .toggleStyle(HapticSwitchStyle())
    }
}

struct Probe: View {
    private func go(_ host: UIViewController) { NativeRouter.present(host, from: NativeRouter.shell) { _ in } }
    var body: some View {
        VStack(spacing: 20) {
            Button("P-plain") { let c = UIViewController(); c.view.backgroundColor = .systemTeal; c.modalPresentationStyle = .pageSheet; go(c) }
            Button("P-pull") { go(PullDownHost(Color.yellow) {}) }
            Button("P-share") {
                let c = UIActivityViewController(activityItems: [URL(string: "https://example.test")!], applicationActivities: nil)
                c.popoverPresentationController?.sourceView = NativeRouter.shell?.view
                go(c)
            }
            Button("P-pick") { go(UIDocumentPickerViewController(forOpeningContentTypes: [.json], asCopy: true)) }
        }
    }
}
