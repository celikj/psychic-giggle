import Foundation

// The backup file (`src/lib/backup.ts`), built, read and restored natively
// from P3-06 (roadmap P3-06; ADR 0001 row 14): the same file the web layer
// wrote and read, in the same shape and under the same rule, so a file the old
// version exported restores here and one this version exports restores there.
//
//     { "version": 1, "exportedAt": "<ISO-8601 with milliseconds, UTC>",
//       "tasks": [...], "habits": [...], "dailies": [...] }
//
// A backup is valid when its `tasks`, `habits` and `dailies` are arrays, and
// nothing else is checked (`isBackupData`): a check on `version` would refuse
// a file the web accepted. Nothing is decoded into a model on the way: a
// backup may hold anything the web layer accepted, and it comes back as it
// was. The lists are compared as JSON, never as bytes (`meanTheSameJSON`).
//
// `src/lib/__fixtures__/settings.json` (`backupValidity`) is generated from
// the TypeScript, and `StoredValueLeniencyTests` holds this reading to it.

/// The one native writer of the three content keys on a restore, and the reader of the file.
public enum BackupArchive {
    public static let version = 1
    /// `AUTO_BACKUP_FILENAME`, in the app's Documents directory (`BackupFiles`).
    public static let automaticFileName = "tasklock_auto_backup.json"
    /// The keys a restore writes, in the order it writes them.
    public static let writtenKeys: [StoredKey] = [.tasks, .habits, .dailies]

    /// A backup as the file holds it: the three lists as they were read, nothing decoded into a model.
    public struct Backup: Equatable {
        /// `exportedAt` when it is text.
        public let exportedAt: String?
        public let tasks: [JSONValue]
        public let habits: [JSONValue]
        public let dailies: [JSONValue]

        public init(exportedAt: String?, tasks: [JSONValue], habits: [JSONValue], dailies: [JSONValue]) {
            self.exportedAt = exportedAt
            self.tasks = tasks
            self.habits = habits
            self.dailies = dailies
        }

        /// The name the share sheet gives this backup: `<appName>-backup-YYYY-MM-DD.json` (`fileName(exportedAt:appName:)`).
        public func fileName(appName: String) -> String {
            BackupArchive.fileName(exportedAt: exportedAt ?? "", appName: appName)
        }
    }

    /// `isBackupData`: nil for anything that is not JSON, not an object, or whose `tasks`, `habits` or `dailies` is missing or not an array.
    public static func parse(_ text: String) -> Backup? {
        guard case .object(let members)? = JSONValue.parse(text),
              case .array(let tasks)? = members["tasks"],
              case .array(let habits)? = members["habits"],
              case .array(let dailies)? = members["dailies"] else { return nil }
        var exportedAt: String?
        if case .string(let text)? = members["exportedAt"] { exportedAt = text }
        return Backup(exportedAt: exportedAt, tasks: tasks, habits: habits, dailies: dailies)
    }

    /// The exported file's name: `<appName>-backup-YYYY-MM-DD.json`, the date being the first ten characters of `exportedAt` (a UTC date). `appName` is the display name (`AppBrand.displayName` in the App target, decision D7), so after the rename to Steadlock a new export is `Steadlock-backup-<date>.json`; the web layer's `backupFilename` wrote `tasklock-backup-<date>.json`. A restore never reads the name: the picker hands over the file's text only (`SettingsModel`'s `pickBackup`), so a file under either name restores. The automatic backup keeps its own fixed name (`automaticFileName`), because existing backups are found by it.
    public static func fileName(exportedAt: String, appName: String) -> String {
        appName + "-backup-" + String(exportedAt.prefix(10)) + ".json"
    }

    /// `readArray`: the elements a stored key holds; `[]` when the text is absent, not JSON or not an array.
    public static func array(_ text: String?) -> [JSONValue] {
        guard let text, case .array(let items)? = JSONValue.parse(text) else { return [] }
        return items
    }

    /// `buildBackup`: the file's text from the store's three keys. Each is kept as the JSON it means, never re-encoded through a model.
    public static func text(from store: PersistedStore, exportedAt: String) throws -> String {
        try text(
            tasks: try store.text(forKey: StoredKey.tasks.rawKey),
            habits: try store.text(forKey: StoredKey.habits.rawKey),
            dailies: try store.text(forKey: StoredKey.dailies.rawKey),
            exportedAt: exportedAt
        )
    }

    /// The file's text from the three keys' stored texts.
    public static func text(tasks: String?, habits: String?, dailies: String?, exportedAt: String) throws -> String {
        try StoredJSON.encode(JSONValue.object([
            "version": .number(Double(version)),
            "exportedAt": .string(exportedAt),
            "tasks": .array(array(tasks)),
            "habits": .array(array(habits)),
            "dailies": .array(array(dailies)),
        ]))
    }

    /// `restoreBackup`: writes `tl_tasks`, `tl_habits` and `tl_dailies`, origin native, each as the JSON of the array the file holds (the web layer wrote `JSON.stringify` of each), in that order. The lists are whole new values, so nothing read is replaced through the typed writers: a backup may hold items this build cannot read, and they come back as they were.
    ///
    /// All three or none is the goal: the writes go one after the other, and the first that throws stops the rest. A stored write does not fail (`UserDefaults.set`), so in practice only an encoding failure can throw, and that is before the write it was for: a throw after the first write would leave that key written and the two after it as they were, which the caller reports as a failed restore. Throws for a key this type does not write (never: the three are `writtenKeys`).
    ///
    /// iCloud sync is told before and after (`CloudSyncNotice`): a restore replaces this device's lists, and must not reach the other devices as deletions of everything the backup does not hold. Sync merges the restored lists with iCloud afresh instead; `chosen` is whether the user picked this backup in Settings, whose fields then win that merge.
    public static func restore(_ backup: Backup, in store: PersistedStore, chosen: Bool = false) throws {
        CloudSyncNotice.post(.listsWillBeReplaced, store: store)
        defer { CloudSyncNotice.post(.listsWereReplaced, store: store, chosen: chosen) }
        try store.setText(StoredJSON.encode(JSONValue.array(backup.tasks)), forKey: StoredKey.tasks.rawKey, origin: .native)
        try store.setText(StoredJSON.encode(JSONValue.array(backup.habits)), forKey: StoredKey.habits.rawKey, origin: .native)
        try store.setText(StoredJSON.encode(JSONValue.array(backup.dailies)), forKey: StoredKey.dailies.rawKey, origin: .native)
    }
}

/// `app_error` for a restore that failed (a follow-up of the final migration
/// audit): `Telemetry.trackError(kind:name:)` with these, once per name per
/// session. A file that is not a backup is the user's pick, not an error, and
/// is never reported; neither is a file's content.
public enum BackupFailure {
    /// `app_error`'s `kind`.
    public static let errorKind = "backup"
    /// The first run's restore of the automatic backup (`FirstRunBackupCheck.restore`).
    public static let restore = "restore_failed"
    /// The Settings tab's import (`SettingsModel.importData`).
    public static let importFailed = "import_failed"

    /// Reports one through `telemetry`.
    public static func report(_ name: String, to telemetry: Telemetry) {
        telemetry.trackError(kind: errorKind, name: name)
    }
}
