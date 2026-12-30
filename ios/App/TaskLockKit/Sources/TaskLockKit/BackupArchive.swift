import Foundation

public enum BackupArchive {
    public static let version = 1
    public static let automaticFileName = "tasklock_auto_backup.json"
    public static let writtenKeys: [StoredKey] = [.tasks, .habits, .dailies]

    public struct Backup: Equatable {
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

        public var isEmpty: Bool { tasks.isEmpty && habits.isEmpty && dailies.isEmpty }

        public func fileName(appName: String) -> String {
            BackupArchive.fileName(exportedAt: exportedAt ?? "", appName: appName)
        }
    }

    public static func parse(_ text: String) -> Backup? {
        guard case .object(let members)? = JSONValue.parse(text),
              case .array(let tasks)? = members["tasks"],
              case .array(let habits)? = members["habits"],
              case .array(let dailies)? = members["dailies"] else { return nil }
        var exportedAt: String?
        if case .string(let text)? = members["exportedAt"] { exportedAt = text }
        return Backup(exportedAt: exportedAt, tasks: tasks, habits: habits, dailies: dailies)
    }

    public static func fileName(exportedAt: String, appName: String) -> String {
        appName + "-backup-" + String(exportedAt.prefix(10)) + ".json"
    }

    public static func array(_ text: String?) -> [JSONValue] {
        guard let text, case .array(let items)? = JSONValue.parse(text) else { return [] }
        return items
    }

    public static func text(from store: PersistedStore, exportedAt: String) throws -> String {
        for key in writtenKeys {
            guard let stored = try store.text(forKey: key.rawKey) else { continue }
            guard case .array? = JSONValue.parse(stored) else { throw PersistedStore.StoreError.listNotFullyReadable(key, unreadable: 0) }
        }
        return try text(
            tasks: try store.text(forKey: StoredKey.tasks.rawKey),
            habits: try store.text(forKey: StoredKey.habits.rawKey),
            dailies: try store.text(forKey: StoredKey.dailies.rawKey),
            exportedAt: exportedAt
        )
    }

    public static func text(tasks: String?, habits: String?, dailies: String?, exportedAt: String) throws -> String {
        try StoredJSON.encode(JSONValue.object([
            "version": .number(Double(version)),
            "exportedAt": .string(exportedAt),
            "tasks": .array(array(tasks)),
            "habits": .array(array(habits)),
            "dailies": .array(array(dailies)),
        ]))
    }

    public static func restore(_ backup: Backup, in store: PersistedStore, chosen: Bool = false) throws {
        CloudSyncNotice.post(.listsWillBeReplaced, store: store)
        defer { CloudSyncNotice.post(.listsWereReplaced, store: store, chosen: chosen) }
        try store.setText(StoredJSON.encode(JSONValue.array(backup.tasks)), forKey: StoredKey.tasks.rawKey, origin: .native)
        try store.setText(StoredJSON.encode(JSONValue.array(backup.habits)), forKey: StoredKey.habits.rawKey, origin: .native)
        try store.setText(StoredJSON.encode(JSONValue.array(backup.dailies)), forKey: StoredKey.dailies.rawKey, origin: .native)
    }
}

public enum BackupFailure {
    public static let errorKind = "backup"
    public static let restore = "restore_failed"
    public static let importFailed = "import_failed"

    public static func report(_ name: String, to telemetry: Telemetry) {
        telemetry.trackError(kind: errorKind, name: name)
    }
}
