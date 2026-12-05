import ManagedSettings
import ManagedSettingsUI
import UIKit

/// Draws the app's block screen in place of Apple's default "Restricted"
/// shield (roadmap P1-03).
///
/// What it says depends on why apps are locked (locking items, a focus
/// session, a scheduled block, Strict Mode), read from the snapshot the app
/// keeps in the App Group (ShieldSnapshot); ShieldContent turns that into
/// copy. Without a readable snapshot it falls back to a generic, still
/// accurate message, so it never shows anything wrong.
///
/// ShieldConfiguration only offers an icon, a title, a subtitle, up to two
/// buttons and the background; everything here fits in those.
class ShieldConfigurationProvider: ShieldConfigurationDataSource {

    private func shield(blockedName: String?) -> ShieldConfiguration {
        // One configuration request stands for one block screen shown, as far
        // as this extension can tell (P1-04); the count is approximate both
        // ways, see BlockedAttempts. It never sees which app is shielded
        // beyond the display name used for the copy, and stores none of it:
        // only the count goes to the App Group. Recorded in a defer so the
        // configuration is built first and the App Group write comes after.
        defer { TaskLockShared.recordBlockedAttempt() }
        let now = Date()
        let snapshot = TaskLockShared.loadShieldSnapshot()
        let widget = snapshot == nil ? TaskLockShared.loadWidgetState() : nil
        let reason = ShieldContent.reason(snapshot: snapshot, widget: widget, now: now)
        let name = blockedName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let copy = ShieldContent.copy(
            for: reason,
            snapshot: snapshot,
            blockedName: (name?.isEmpty ?? true) ? nil : name,
            now: now
        )
        let theme = ShieldTheme.named(copy.themeId)

        let symbol = UIImage.SymbolConfiguration(pointSize: 44, weight: .semibold)
        let icon = UIImage(systemName: copy.icon, withConfiguration: symbol)?
            .withTintColor(theme.accent, renderingMode: .alwaysOriginal)

        return ShieldConfiguration(
            backgroundBlurStyle: .systemThickMaterialDark,
            backgroundColor: theme.background.withAlphaComponent(0.92),
            icon: icon,
            title: ShieldConfiguration.Label(text: copy.title, color: theme.title),
            subtitle: ShieldConfiguration.Label(text: copy.subtitle, color: theme.subtitle),
            primaryButtonLabel: ShieldConfiguration.Label(text: copy.button, color: theme.buttonText),
            primaryButtonBackgroundColor: theme.accent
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
