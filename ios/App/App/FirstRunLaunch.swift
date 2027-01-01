import Foundation
import TaskLockKit
import UIKit

@MainActor
enum FirstRunLaunch {
    private static var ran = false
    private static var check: FirstRunBackupCheck?
    private static var autoBackup: AutoBackup?
    private static var onboardingDue = false
    private static var questionDue = false

    static func run(from presenter: UIViewController) {
        guard !ran else { return }
        ran = true
        let autoBackup = AutoBackup(files: LocalBackupFiles())
        self.autoBackup = autoBackup
        let check = FirstRunBackupCheck(files: LocalBackupFiles(), autoBackup: autoBackup)
        self.check = check
        guard let outcome = check.start() else { return }
        handle(outcome, from: presenter)
    }

    static func presentDueOnboarding(from presenter: UIViewController) {
        if questionDue {
            questionDue = false
            ask(from: presenter)
        } else if onboardingDue {
            presentOnboarding(from: presenter)
        }
    }

    static func presentOnboardingAfterReset(from presenter: UIViewController) {
        onboardingDue = true
        if let going = presenter.presentedViewController {
            if going.isBeingDismissed, let coordinator = going.transitionCoordinator {
                _ = coordinator.animate(alongsideTransition: nil) { _ in
                    MainActor.assumeIsolated { presentDueOnboarding(from: presenter) }
                }
            } else {
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(0.6))
                    presentDueOnboarding(from: presenter)
                }
            }
            return
        }
        presentDueOnboarding(from: presenter)
    }

    private static func handle(_ outcome: FirstRunOutcome, from presenter: UIViewController) {
        switch outcome.backup {
        case .pending:
            ask(from: presenter)
        case .restored:
            onboardingDue = false
        case .declined:
            break
        case .restoreFailed:
            BackupFailure.report(BackupFailure.restore, to: Telemetry.shared)
            let alert = UIAlertController(title: nil, message: SettingsText.couldNotRestore(AppBrand.displayName), preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: SettingsText.ok, style: .default) { _ in
                MainActor.assumeIsolated {
                    afterAlert(alert) { presentOnboarding(from: presenter) }
                }
            })
            NativeRouter.present(alert, from: presenter) { shown in
                if !shown { onboardingDue = true }
            }
        case .none:
            if outcome.entry == .onboarding { presentOnboarding(from: presenter) }
        }
    }

    private static func ask(from presenter: UIViewController) {
        let alert = UIAlertController(title: nil, message: SettingsText.foundBackup(AppBrand.displayName), preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: SettingsText.ok, style: .default) { _ in
            MainActor.assumeIsolated {
                let outcome = check?.restore() ?? FirstRunOutcome(entry: .onboarding, backup: .restoreFailed)
                afterAlert(alert) { handle(outcome, from: presenter) }
            }
        })
        alert.addAction(UIAlertAction(title: SettingsText.cancel, style: .cancel) { _ in
            MainActor.assumeIsolated {
                _ = check?.decline()
                afterAlert(alert) { presentOnboarding(from: presenter) }
            }
        })
        NativeRouter.present(alert, from: presenter) { shown in
            if !shown { questionDue = true }
        }
    }

    private static func afterAlert(_ alert: UIAlertController, _ next: @escaping @MainActor () -> Void) {
        if alert.presentingViewController != nil {
            alert.dismiss(animated: true) {
                MainActor.assumeIsolated {
                    NativeRouter.didDismiss(alert)
                    next()
                }
            }
        } else {
            NativeRouter.didDismiss(alert)
            next()
        }
    }

    private static func presentOnboarding(from presenter: UIViewController) {
        onboardingDue = false
        NativeOnboardingPresenter.present(mode: .firstRun, from: presenter, completion: { shown in
            guard !shown else { return }
            Task { @MainActor in onboardingDue = true }
        })
    }
}
