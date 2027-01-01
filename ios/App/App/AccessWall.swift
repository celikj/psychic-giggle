import Foundation
import StoreKit
import TaskLockKit
import UIKit

extension AccessGate {
    static let shared = AccessGate(
        facts: {
            let purchases = PurchaseService.shared
            return AccessRules.Facts(
                configured: purchases.configured,
                premium: purchases.isPremium,
                confirmed: purchases.infoConfirmed,
                plansReady: !purchases.packages.isEmpty,
                setUp: FirstRunFlags.read(.onboarded, in: .shared) == true,
                storeAsked: purchases.configureAsked
            )
        },
        origin: {
            guard let result = try? await AppTransaction.shared, case .verified(let transaction) = result else { return .unknown }
            return AccessRules.origin(originalVersion: transaction.originalAppVersion, production: transaction.environment == .production)
        }
    )
}

@MainActor
enum AccessWall {
    private static let retryDelay = Duration.seconds(0.7)

    static func start() {
        let gate = AccessGate.shared
        gate.onChange = { changed() }
        gate.onGroup = { group in
            RevenueAttributes.set(["tl_paywall_group": group.rawValue])
            if group == .hard { Task { await PurchaseService.shared.refresh() } }
        }
        ShellReminders.scheduler.isPaused = { AccessGate.shared.closed }
        gate.start()
    }

    private static func changed() {
        ShieldCoordinator.shared.accessChanged()
        Task { await ShellReminders.scheduler.sync() }
        presentIfDue()
    }

    static func presentIfDue() {
        guard AccessGate.shared.closed else {
            PaywallPresenter.releaseRequired()
            return
        }
        guard UIApplication.shared.applicationState == .active, let shell = NativeRouter.shell, shell.viewIfLoaded?.window != nil,
              !NativeRouter.isPresented, !NativeOnboardingPresenter.isPresented else { return }
        PaywallPresenter.present(payload: payload(PaywallStructure.onOpen), from: shell, onGone: {
            MainActor.assumeIsolated {
                StarterPresenter.presentIfDue()
                presentIfDue()
            }
        }) { settled($0) }
    }

    static func presentSoon() {
        guard AccessGate.shared.closed else { return }
        Task { @MainActor in
            try? await Task.sleep(for: retryDelay)
            presentIfDue()
        }
    }

    static func presentAfterSetup(over onboarding: UIViewController, then: @escaping @MainActor () -> Void) {
        var left = false
        let leave: @MainActor () -> Void = {
            guard !left else { return }
            left = true
            then()
        }
        PaywallPresenter.presentOverReport(payload: payload(PaywallStructure.afterSetup), from: onboarding, onGone: {
            MainActor.assumeIsolated { leave() }
        }) { resolution in
            settled(resolution)
            if resolution.outcome == .failed { leave() }
        }
    }

    private static func settled(_ resolution: PaywallActions.Resolution) {
        if resolution.outcome == .dismissed, resolution.via == .continueForNow { AccessGate.shared.continueForNow() }
    }

    private static func payload(_ trigger: String) -> [String: Any] {
        ["source": PaywallStructure.requiredSource, "trigger": trigger, "throttled": 0, "required": true]
    }
}
