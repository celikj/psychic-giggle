import Foundation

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
    public static func freezeInventory(isPremium: Bool, freezesUsed: Int) -> FreezeInventory {
        let total = isPremium ? PaywallLimits.premiumFreezes : PaywallLimits.freeFreezes
        return FreezeInventory(used: freezesUsed, total: total, remaining: max(0, total - freezesUsed))
    }

    public enum ReminderSubtitle: Equatable {
        case blocked
        case blockedAndOff
        case on
        case off
    }

    public static func reminderSubtitle(permission: TrialReminder.Permission, enabled: Bool) -> ReminderSubtitle {
        if permission == .denied { return enabled ? .blocked : .blockedAndOff }
        return enabled ? .on : .off
    }

    public static func remindersSwitchEnabled(permission: TrialReminder.Permission) -> Bool {
        permission != .denied
    }

    public enum PickedBackup: Equatable {
        case backup(BackupArchive.Backup)
        case notABackup
    }

    public static func pickedBackup(fromFileText text: String) -> PickedBackup {
        BackupArchive.parse(text).map(PickedBackup.backup) ?? .notABackup
    }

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
