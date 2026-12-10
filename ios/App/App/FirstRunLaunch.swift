import Foundation
import TaskLockKit
import UIKit

// The first run's backup check, natively from P3-06: what App.tsx's launch
// effect did once `onboardedReady`, once per process when the shell's view is
// on screen (`RootViewController.viewDidAppear`). The decision is the kit's
// (`FirstRunBackupCheck` over `OnboardingFlow.firstRunEntry`); this asks the
// question and shows a failed restore's alert with UIKit, over the shell's
// root, and presents the native onboarding (`NativeOnboardingPresenter`), as
// the web layer asked it to through `NativeOnboarding.present`.
@MainActor
enum FirstRunLaunch {
    private static var ran = false
    private static var check: FirstRunBackupCheck?
    private static var autoBackup: AutoBackup?
    /// The onboarding is still owed: its presentation was refused (a cover was up). Due again at the next foreground.
    private static var onboardingDue = false
    /// The question is still owed for the same reason: asked again at the next foreground.
    private static var questionDue = false

    /// Once per process. The automatic backup (`AutoBackup` over `LocalBackupFiles`) is the app's one, kept here, and is armed by the check once the entry has left `.wait`.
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

    /// At the next foreground: a question or an onboarding that could not be shown yet.
    ///
    /// The question goes first, also after "Reset app data" (`presentOnboardingAfterReset`): a question iOS refused at launch is then asked about the backup file before the onboarding. That is on purpose (review 6265802443, finding 2): the check is still waiting for its answer, and only an answer lets the automatic backup arm, which writes the emptied store over that file five seconds later. An emptied install launched afresh asks the same question about the same file; Cancel shows the onboarding.
    static func presentDueOnboarding(from presenter: UIViewController) {
        if questionDue {
            questionDue = false
            ask(from: presenter)
        } else if onboardingDue {
            presentOnboarding(from: presenter)
        }
    }

    /// After "Reset app data" in Settings (what the web error screen's "Clear data" was): the store is empty, and the app stands where a fresh launch of an empty install stands — the first run's onboarding, shown now. The row's confirmation dialog is usually still on its way out when its button's action runs: the onboarding follows that dismissal; a cover that is up for good has it wait for the next foreground, as a first run's does.
    static func presentOnboardingAfterReset(from presenter: UIViewController) {
        onboardingDue = true
        if let going = presenter.presentedViewController {
            if going.isBeingDismissed, let coordinator = going.transitionCoordinator {
                _ = coordinator.animate(alongsideTransition: nil) { _ in
                    MainActor.assumeIsolated { presentDueOnboarding(from: presenter) }
                }
            } else {
                // Shown and not yet leaving (a dialog closes by itself once its button ran): a moment later there is room.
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
            // The restored data is the user's own: no onboarding over it. A launch whose question was refused and then answered OK after "Reset app data" had `onboardingDue` set by the reset; without this the onboarding showed at the next foreground (review 6266586452, finding 1).
            onboardingDue = false
        case .declined:
            break
        case .restoreFailed:
            // A failed restore used to leave a brand-new user with no intro at all (P1-13): the note, then the onboarding. The failure is reported as `app_error` (`BackupFailure`), as a Settings import's is.
            BackupFailure.report(BackupFailure.restore, to: Telemetry.shared)
            let alert = UIAlertController(title: nil, message: SettingsText.couldNotRestore(AppBrand.displayName), preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: SettingsText.ok, style: .default) { _ in
                MainActor.assumeIsolated {
                    afterAlert(alert) { presentOnboarding(from: presenter) }
                }
            })
            NativeRouter.present(alert, from: presenter) { shown in
                // Refused (a cover is up): the onboarding is still owed, at the next foreground.
                if !shown { onboardingDue = true }
            }
        case .none:
            if outcome.entry == .onboarding { presentOnboarding(from: presenter) }
        }
    }

    /// "Found an existing backup in iCloud! Would you like to restore it?" (`window.confirm`): OK restores, Cancel is Not now.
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
            // Refused (a cover is up): asked again at the next foreground; the check stays pending until then.
            if !shown { questionDue = true }
        }
    }

    /// UIKit dismisses an alert when an action runs; the next thing waits for that, and the router is told the cover is gone.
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
        NativeOnboardingPresenter.present(mode: .firstRun, from: presenter) { shown in
            guard !shown else { return }
            Task { @MainActor in onboardingDue = true }
        }
    }
}
