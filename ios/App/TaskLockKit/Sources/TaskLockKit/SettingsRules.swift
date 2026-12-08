import Foundation

// The Settings tab's rules (roadmap P3-06): the few decisions SettingsView.tsx
// makes in passing, made once here so `SettingsModel` and its tests share them.
// The tab's real rules live where the web layer's do: the reminders'
// (`ReminderRules`), the backup file's (`BackupArchive`), the block screen's
// (`ShieldSettingsRules`) and the first run's (`OnboardingFlow`).

/// The month's streak freezes (`computeFreezeInventory` in src/lib/streakInsurance.ts).
public struct FreezeInventory: Equatable {
    public let used: Int
    public let total: Int
    public let remaining: Int

    public init(used: Int, total: Int, remaining: Int) {
        self.used = used
        self.total = total
        self.remaining = remaining
    }
}

public enum SettingsRules {
    /// `computeFreezeInventory`: three freezes a month on Premium, one on the free tier, and never fewer than none left.
    public static func freezeInventory(isPremium: Bool, freezesUsed: Int) -> FreezeInventory {
        let total = isPremium ? PaywallLimits.premiumFreezes : PaywallLimits.freeFreezes
        return FreezeInventory(used: freezesUsed, total: total, remaining: max(0, total - freezesUsed))
    }

    /// What the Reminders row says under its title on a device (SettingsView's `notifSubtitle`; the browser's own line is not a device's).
    public enum ReminderSubtitle: Equatable {
        /// The permission is denied: how to give it.
        case blocked
        /// The reminders are on: what they do.
        case on
        /// The reminders are off.
        case off
    }

    /// `notifSubtitle` on a device: denied first, whatever the switch says, as a switch that cannot work is the thing to explain.
    public static func reminderSubtitle(permission: TrialReminder.Permission, enabled: Bool) -> ReminderSubtitle {
        if permission == .denied { return .blocked }
        return enabled ? .on : .off
    }

    /// The Reminders switch is disabled while the permission is denied: nothing it does can matter.
    public static func remindersSwitchEnabled(permission: TrialReminder.Permission) -> Bool {
        permission != .denied
    }

    /// What a picked file turns out to be, for the import (`pickAndRestoreBackup` and `restoreBackup` in src/lib/backup.ts): a backup to write, or a file that is not one (not JSON, or JSON without three lists), which the web layer refused with its own message.
    public enum PickedBackup: Equatable {
        case backup(BackupArchive.Backup)
        case notABackup
    }

    public static func pickedBackup(fromFileText text: String) -> PickedBackup {
        BackupArchive.parse(text).map(PickedBackup.backup) ?? .notABackup
    }

    /// `last.saved` with the time in the device's style (`toLocaleString(getDeviceLanguageTag(), { dateStyle: 'short', timeStyle: 'short' })`); nil when nothing was saved yet.
    public static func lastSaved(_ lastBackup: Date?, locale: Locale = StatsText.locale, timeZone: TimeZone = .current) -> String? {
        guard let lastBackup else { return nil }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter.string(from: lastBackup)
    }
}
