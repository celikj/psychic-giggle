import StoreKit
import SwiftUI
import TaskLockKit
import UIKit

@MainActor
final class ReviewPrompter {
    static let shared = ReviewPrompter()

    private lazy var watch = ReviewPromptWatch(
        store: .shared,
        telemetry: .shared,
        now: { Date() },
        version: { AppVersion.current },
        errorAt: { Telemetry.shared.lastErrorAtMs },
        readLive: { [weak self] in self?.live() ?? .empty },
        ask: { Self.requestStoreReview() },
        presentSheet: { [weak self] in self?.presentSheet() ?? false }
    )
    private weak var sheetHost: UIViewController?
    private var paywallOpen = false
    private var reportOpen = false
    private var questionOpen = false
    private var onboardingOpen = false

    private init() {}

    private var coverOpen: Bool { paywallOpen || reportOpen || questionOpen }

    private func live() -> ReviewPromptWatch.Live {
        let date = Date()
        let today = TasksFormat.localDay(date)
        let store = PersistedStore.shared
        let tasks = store.list(ToDo.self, for: .tasks)?.items ?? []
        let dailies = store.list(Daily.self, for: .dailies)?.items ?? []
        let lock = TaskRules.lockState(tasks: tasks, dailies: dailies, today: today, weekday: TasksFormat.weekday(date), nowMinutes: TasksFormat.minutesOfDay(date))
        #if canImport(FamilyControls)
        let shieldOn = !lock.allLockingDone
            || TaskLockShared.isShielding(.tasks)
            || TaskLockShared.isShielding(.schedule)
            || TaskLockShared.isShielding(.focus)
        #else
        let shieldOn = !lock.allLockingDone
        #endif
        return ReviewPromptWatch.Live(
            paywallOpen: coverOpen,
            onboardingVisible: onboardingOpen,
            shieldOn: shieldOn,
            allLockingDone: lock.allLockingDone,
            today: today
        )
    }

    var isAsking: Bool {
        coverOpen || onboardingOpen || sheetHost != nil || watch.waiting
    }

    var askedRecently: Bool {
        watch.askedRecently(at: Date())
    }

    func appDataReset() {
        watch.appDataReset()
    }

    func noteUnlock() {
        watch.noteUnlock()
    }

    func setPaywallOpen(_ open: Bool) {
        set(\.paywallOpen, open) { [watch] in watch.notePaywallClosed() }
    }

    func setReportOpen(_ open: Bool) {
        set(\.reportOpen, open) { [watch] in watch.notePaywallClosed() }
    }

    func setQuestionOpen(_ open: Bool) {
        set(\.questionOpen, open) { [watch] in watch.notePaywallClosed() }
    }

    func setOnboardingOpen(_ open: Bool) {
        set(\.onboardingOpen, open) { [watch] in watch.noteOnboardingClosed() }
    }

    func requestFromOnboarding() -> Bool {
        watch.requestFromOnboarding()
    }

    private func set(_ flag: ReferenceWritableKeyPath<ReviewPrompter, Bool>, _ open: Bool, stamp: () -> Void) {
        let was = self[keyPath: flag]
        self[keyPath: flag] = open
        if was, !open, !coverOpen {
            stamp()
        }
    }

    private func presentSheet() -> Bool {
        guard sheetHost == nil,
              let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene,
              var top = scene.windows.first(where: \.isKeyWindow)?.rootViewController else { return false }
        while let presented = top.presentedViewController { top = presented }
        guard !top.isBeingPresented, !top.isBeingDismissed else { return false }
        let model = PreRatingModel(
            appName: AppBrand.displayName,
            version: AppVersion.current,
            requestReview: { [weak self] in self?.watch.requestFromSheet() ?? false },
            openURL: { UIApplication.shared.open($0) },
            close: { [weak self] in self?.sheetHost?.dismiss(animated: true) }
        )
        let host = UIHostingController(rootView: PreRatingSheet(model: model))
        host.modalPresentationStyle = .pageSheet
        if let sheet = host.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = false
            sheet.preferredCornerRadius = 28
        }
        top.present(host, animated: true)
        sheetHost = host
        return true
    }

    static func requestStoreReview() -> Bool {
        guard let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene else {
            return false
        }
        AppStore.requestReview(in: scene)
        return true
    }
}
