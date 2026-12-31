import SwiftUI
import TaskLockKit
import UIKit

enum AppBrand { static let displayName = "Steadlock" }

@MainActor final class QuietReminder: ReminderCenter {
    func authorizationStatus() async -> TrialReminder.Permission { .prompt }
    func hasPendingReminder() async -> Bool { false }
    func cancelReminder() async {}
    func scheduleReminder(_ content: TrialReminderContent, at remindAt: Double) async -> Bool { true }
    func requestAuthorization() async -> TrialReminder.Permission? { .granted }
}

@MainActor final class Plans: PaywallStore {
    var configured = true
    var answered = true
    var isPremium = false
    var plan = "free"
    var packages: [PaywallPackage] = [
        PaywallPackage(identifier: "$rc_annual", packageType: "ANNUAL", product: PaywallProduct(identifier: "a", title: "Plan", priceString: "$29.99", price: 29.99, subscriptionPeriod: "P1Y", introPrice: PaywallIntroPrice(price: 0, priceString: "$0.00", cycles: 1, periodUnit: "DAY", periodNumberOfUnits: 7))),
        PaywallPackage(identifier: "$rc_monthly", packageType: "MONTHLY", product: PaywallProduct(identifier: "m", title: nil, priceString: "$4.99", price: 4.99, subscriptionPeriod: "P1M", introPrice: nil)),
    ]
    var missesCurrentPlans = false
    var offeringsFailed = false
    var offeringsError: String?
    var offeringsLoading = false
    var introEligibility: [String: IntroOfferEligibility] = [:]
    var subscription: TrialReminder.Subscription?
    func purchase(identifier: String) async -> PurchaseRules.PurchaseResult { PurchaseRules.PurchaseResult(outcome: .failed, code: "x") }
    func restore() async -> PurchaseRules.RestoreResult { PurchaseRules.RestoreResult(outcome: .failed, code: "x") }
    func fetchOfferings() async {}
    func refreshIntroEligibility() async {}
}

@MainActor final class Intro: OnboardingServices {
    var onClose: () -> Void = {}
    let appName = "Steadlock"
    let version = "1.3.0"
    let isMac = false
    let authorization = ScreenTimeAuthorization.approved
    let selectionCount = 2
    let taskShieldUp = false
    let paywallApplies = false
    let isSubscriber = false
    let canAskForReminders = false
    func requestAccess() async -> ScreenTimeAuthResult { ScreenTimeAuthResult(outcome: .granted) }
    func chooseApps() async -> Int { 2 }
    func showPaywall() async {}
    func restorePurchases() async -> PurchaseRules.RestoreResult { PurchaseRules.RestoreResult(outcome: .failed, code: "x") }
    func turnOnReminders() async {}
    func saveFirstItem(title: String, daily: Bool, time: String, fromSuggestion: Bool) async throws {}
    func setMilestones(_ attributes: [String: String]) {}
    func finish(_ result: FirstRunCompletion.Result) {}
    func close() { onClose() }
    func requestReview() -> Bool { false }
    func open(_ url: URL) {}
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
    private let label = UILabel()
    private var opened = false
    private var notes: [String] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemTeal
        label.frame = CGRect(x: 20, y: 100, width: 340, height: 200)
        label.numberOfLines = 0
        label.accessibilityIdentifier = "notes"
        view.addSubview(label)
        note("ready")
    }

    private func note(_ text: String) {
        notes.append(text)
        label.text = notes.joined(separator: " ")
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !opened else { return note("root-appeared") }
        opened = true
        switch ProcessInfo.processInfo.environment["COVER"] ?? "report" {
        case "report": report()
        case "paywall": paywall()
        case "scanner": scanner()
        default: intro()
        }
    }

    private func finish(_ host: PullDownHost?, gone: OnceGone) {
        guard let host, !host.isPulledDown else { return }
        note("presenting:\(host.presentingViewController != nil)")
        host.dismiss(animated: true) { gone() }
    }

    private func show(_ host: PullDownHost) {
        present(host, animated: true) { self.note("shown under:\(self.isUnderPullDownCover)") }
    }

    private func report() {
        let days = (0..<7).map { WeeklyReportRules.DayCount(date: TasksFormat.localDay(Date().addingTimeInterval(Double(-$0) * 86400)), count: 3 + $0) }
        let input = WeeklyReportRules.ReportInput(attempts: days, tasks: [], dailies: [], habits: [], plans: [], today: TasksFormat.localDay(Date()))
        let model = WeeklyReportModel(entry: .day7, input: input, isPremium: false, appName: "Steadlock")
        let gone = OnceGone { self.note("gone under:\(self.isUnderPullDownCover)") }
        let host = PullDownHost(WeeklyReportView(model: model)) { model.close(); gone() }
        model.onClose = { [weak host] in self.note("closed"); self.finish(host, gone: gone) }
        show(host)
    }

    private func paywall() {
        let store = PersistedStore.shared
        let reminders = TrialReminderScheduler(store: store, center: QuietReminder(), telemetry: .shared, now: { Date() }) { _, timeline in
            TrialReminderContent.make(timeline: timeline, premiumName: "Steadlock Premium", product: nil)
        }
        let model = PaywallModel(request: PaywallModel.Request(source: "header", trigger: "user"), store: Plans(), reminders: reminders)
        let gone = OnceGone { self.note("gone under:\(self.isUnderPullDownCover)") }
        let host = PullDownHost(PaywallScreen(model: model)) { model.pulledDown(); gone() }
        host.overrideUserInterfaceStyle = .dark
        model.onClose = { [weak host] _ in self.note("closed"); self.finish(host, gone: gone) }
        show(host)
    }

    private func scanner() {
        let model = BarcodeScannerModel(purpose: .register) { code in self.note("answer:\(code ?? "nil")") }
        let gone = OnceGone { self.note("gone") }
        let host = PullDownHost(BarcodeScannerScreen(model: model)) { model.close(); gone() }
        host.overrideUserInterfaceStyle = .dark
        model.onAnswered = { [weak host] in self.note("closed"); self.finish(host, gone: gone) }
        model.cameraBecameUnavailable()
        show(host)
    }

    private func intro() {
        let services = Intro()
        let model = OnboardingModel(mode: .replay, services: services)
        let gone = OnceGone { self.note("gone under:\(self.isUnderPullDownCover)") }
        let host = PullDownHost(OnboardingScreen(model: model)) { model.leaveReplay(); gone() }
        host.overrideUserInterfaceStyle = .dark
        services.onClose = { [weak host] in self.note("closed"); self.finish(host, gone: gone) }
        show(host)
    }
}
