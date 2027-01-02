import ManagedSettings
import ManagedSettingsUI
import UIKit
import UserNotifications

class ShieldConfigurationProvider: ShieldConfigurationDataSource {

    private func shield(blockedName: String?) -> ShieldConfiguration {
        defer { TaskLockShared.recordBlockedAttempt() }
        let now = Date()
        let snapshot = TaskLockShared.loadShieldSnapshot()
        let widget = snapshot == nil ? TaskLockShared.loadWidgetState() : nil
        let reason = ShieldContent.reason(snapshot: snapshot, widget: widget, now: now)
        let name = blockedName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let offer = ShieldOffer.current(canNotify: NotificationPermission.showsBanners)
        TaskLockShared.saveShieldOffer(offer.rawValue)
        let copy = ShieldContent.copy(
            for: reason,
            snapshot: snapshot,
            blockedName: (name?.isEmpty ?? true) ? nil : name,
            offer: offer,
            now: now
        )
        let theme = ShieldTheme.named(copy.themeId)

        let icon: UIImage?
        if let mood = LockMood.shown(for: reason) {
            icon = PeekPicture.image(
                mood: mood,
                wear: .worn(
                    streak: ShieldContent.streak(in: snapshot, now: now),
                    hat: snapshot?.hat.flatMap(PeekHat.init(rawValue:)),
                    on: TaskLockShared.localDateString(now)
                ),
                colors: PeekColors(body: theme.accent),
                height: 88
            )
        } else {
            let symbol = UIImage.SymbolConfiguration(pointSize: 44, weight: .semibold)
            icon = UIImage(systemName: copy.icon, withConfiguration: symbol)?
                .withTintColor(theme.accent, renderingMode: .alwaysOriginal)
        }

        return ShieldConfiguration(
            backgroundBlurStyle: .systemThickMaterialDark,
            backgroundColor: theme.background.withAlphaComponent(0.92),
            icon: icon,
            title: ShieldConfiguration.Label(text: copy.title, color: theme.title),
            subtitle: ShieldConfiguration.Label(text: copy.subtitle, color: theme.subtitle),
            primaryButtonLabel: ShieldConfiguration.Label(text: copy.button, color: theme.buttonText),
            primaryButtonBackgroundColor: theme.accent,
            secondaryButtonLabel: copy.secondButton.map { ShieldConfiguration.Label(text: $0, color: theme.title) }
        )
    }

    override func configuration(shielding application: Application) -> ShieldConfiguration {
        shield(blockedName: application.localizedDisplayName)
    }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
        shield(blockedName: application.localizedDisplayName)
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        shield(blockedName: webDomain.domain)
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        shield(blockedName: webDomain.domain)
    }
}

private extension LockMood {
    static func shown(for reason: ShieldContent.Reason) -> LockMood? {
        switch reason {
        case let .tasks(remaining, _, strict): return strict ? .strict : .of(itemsLeft: remaining)
        case .unknown: return .locked
        case .focus, .schedule, .event: return nil
        }
    }
}

private final class NotificationPermission: @unchecked Sendable {
    private static let patience: TimeInterval = 0.5
    private var granted = false

    static func showsBanners() -> Bool {
        let permission = NotificationPermission()
        let answered = DispatchSemaphore(value: 0)
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            permission.granted = settings.authorizationStatus == .authorized && settings.alertSetting == .enabled
            answered.signal()
        }
        guard answered.wait(timeout: .now() + patience) == .success else { return false }
        return permission.granted
    }
}
