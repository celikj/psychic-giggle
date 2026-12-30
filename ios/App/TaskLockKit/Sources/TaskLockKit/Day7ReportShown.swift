import Foundation

public enum Day7ReportShown {
    public static let written = "true"

    public static func isShown(in store: PersistedStore) -> Bool {
        store.value(Bool.self, for: .day7ReportShown) == true
    }

    public static func markShown(in store: PersistedStore) throws {
        try store.write(true, for: .day7ReportShown)
    }

    public static func takeBack(in store: PersistedStore) throws {
        try store.removeValue(forKey: StoredKey.day7ReportShown.rawKey, origin: .native)
    }
}
