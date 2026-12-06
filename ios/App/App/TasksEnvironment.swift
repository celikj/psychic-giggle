import TaskLockKit
import UIKit

// The Tasks tab's model, wired to the app around it (roadmap P3-01b). The
// model in the kit asks for three things through protocols, so it has no
// UIKit or SwiftUI: the paywall, the shell's tabs and the haptics. This is
// the App target's one implementation of each, over the native paywall of
// P2-05b (`PaywallPresenter`), the shell (`ShellModel`) and UIKit.

@MainActor
enum TasksEnvironment {
    /// The app's one model: the Tasks tab renders it, and the shell's badge reads the same lock state from it.
    static func makeModel(shell: ShellModel) -> TasksModel {
        let model = TasksModel(
            paywall: ShellPaywall(),
            shell: ShellTasksShell(shell: shell),
            haptics: UIKitHaptics(),
            isPremium: { PurchaseService.shared.isPremium },
            setupStatus: {
                #if canImport(FamilyControls)
                return TasksModel.SetupStatus(approved: ScreenTimeAccess.authorization == "approved", selectionCount: ScreenTimeAccess.mainSelectionCount)
                #else
                return TasksModel.SetupStatus(approved: false, selectionCount: 0)
                #endif
            },
            withoutLockingLabel: { TasksText.withoutLockingLabel(editing: $0) }
        )
        return model
    }
}

/// The limit's paywall: the cover of P2-05b, presented over the shell's root, as the router presents from P3-01 on.
@MainActor
private final class ShellPaywall: TasksPaywall {
    func presentLimitPaywall(trigger: TasksPaywallThrottle.Trigger, throttled: Int, sessionViews: Int, withoutLockingLabel: String?, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void) {
        // The web layer's request without its function (the payload of `Shell.present`).
        var payload: [String: Any] = [
            "source": "locking",
            "trigger": trigger.rawValue,
            "throttled": throttled,
            "sessionViews": sessionViews,
        ]
        if let withoutLockingLabel {
            payload["withoutLocking"] = ["label": withoutLockingLabel]
        }
        // The web layer's two rules about a paywall having been open (the review prompt, the dismiss-reason question, P1-17) are told, as they were of their own.
        ShellPlugin.paywallOpened(source: "locking", trigger: trigger.rawValue)
        PaywallPresenter.present(payload: payload, from: NativeRouter.shell) { resolution in
            ShellPlugin.paywallClosed(resolution)
            completion(Self.outcome(resolution))
        }
    }

    /// The resolution as the screen cares: nil when no cover appeared, which is not a close.
    private static func outcome(_ resolution: PaywallActions.Resolution) -> TasksModel.PaywallOutcome? {
        switch resolution.outcome {
        case .failed: return nil
        case .converted: return .converted
        case .dismissed: return .dismissed(resolution.via == .withoutLocking ? .withoutLocking : .close)
        }
    }
}

/// The two places the Tasks tab leaves itself, through the shell.
@MainActor
private final class ShellTasksShell: TasksShell {
    let shell: ShellModel

    init(shell: ShellModel) {
        self.shell = shell
    }

    func openBlockerTab() {
        shell.navigate(to: .blocker)
    }

    /// The web's stats live in the Settings tab until P3-03 makes them native.
    func openStats() {
        shell.navigate(to: .settings)
    }
}

/// The web's `hapticTick` and `hapticDelete` (src/lib/haptics.ts): the two Capacitor's Haptics plugin makes for `ImpactStyle.Light` and `.Medium`.
@MainActor
private final class UIKitHaptics: TasksHaptics {
    func tick() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func delete() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
}
