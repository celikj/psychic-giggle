import SwiftUI

/// iCloud sync's copy: native, the web layer never synced. Translations in scripts/native-strings/sync.json.
public enum CloudSyncText {
    public static let title = String(localized: "settings.sync.title", defaultValue: "iCloud Sync")
    public static let footer = String(localized: "settings.sync.footer", defaultValue: "Keeps your tasks and dailies, with their streaks, the same on your iPhone and iPad through your own iCloud account. Blocked apps and Screen Time settings stay on each device.")
    /// Under the import's question while sync is on: what "replaces" cannot promise then.
    public static let importNote = String(localized: "settings.sync.import_note", defaultValue: "iCloud Sync is on, so items that are in iCloud but not in the backup will come back.")
    public static let off = String(localized: "settings.sync.status.off", defaultValue: "Off")
    public static let syncing = String(localized: "settings.sync.status.syncing", defaultValue: "Syncing")
    public static let upToDate = String(localized: "settings.sync.status.uptodate", defaultValue: "Up to date")
    public static let waiting = String(localized: "settings.sync.status.waiting", defaultValue: "Waiting to sync")
    public static let unavailable = String(localized: "settings.sync.status.unavailable", defaultValue: "iCloud unavailable")
    public static let accountChanged = String(localized: "settings.sync.status.account_changed", defaultValue: "Off, because the Apple Account changed. Turn it on to add the items on this device to the new account's iCloud.")
    public static let storageFull = String(localized: "settings.sync.status.full", defaultValue: "iCloud storage is full")

    /// The About page's note on where the data is, now that it can be in the user's iCloud too.
    public static let aboutTitle = String(localized: "settings.about.data.title", defaultValue: "Your data stays yours")
    public static let aboutBody = String(localized: "settings.about.data.body", defaultValue: "Tasks, dailies, and streaks are stored on your device. With iCloud Sync on, they are also kept in your own iCloud account so your devices stay in step. We cannot read them. Your blocked apps never leave this device.")

    public static func status(_ status: CloudSyncStatus) -> String {
        switch status {
        case .off: off
        case .syncing: syncing
        case .upToDate: upToDate
        case .waiting: waiting
        case .unavailable: unavailable
        case .storageFull: storageFull
        case .accountChanged: accountChanged
        }
    }
}

/// The iCloud Sync switch and its status line, at the top of Settings' Backup & Data page.
public struct CloudSyncSection: View {
    let sync: CloudSync

    @MainActor
    public init(sync: CloudSync = .shared) {
        self.sync = sync
    }

    public var body: some View {
        Section {
            Toggle(isOn: Binding(get: { sync.isEnabled }, set: { sync.setEnabled($0) })) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(CloudSyncText.title)
                        Text(CloudSyncText.status(sync.status))
                            .font(.caption)
                            .foregroundStyle(Palette.textSecondary)
                    }
                } icon: {
                    AppIcon.image("arrow.triangle.2.circlepath.icloud")
                }
            }
        } footer: {
            Text(CloudSyncText.footer).foregroundStyle(Palette.textSecondary)
        }
    }
}
