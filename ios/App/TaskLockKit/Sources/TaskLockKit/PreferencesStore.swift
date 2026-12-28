import Foundation

public struct PreferencesStore {
    public static let defaultPrefix = "CapacitorStorage."

    public let defaults: UserDefaults
    public let prefix: String

    public init(defaults: UserDefaults = .standard, prefix: String = PreferencesStore.defaultPrefix) {
        self.defaults = defaults
        self.prefix = prefix
    }

    public func string(forKey key: String) -> String? {
        defaults.string(forKey: storedName(key))
    }

    public func contains(_ key: String) -> Bool {
        string(forKey: key) != nil
    }

    public func set(_ value: String, forKey key: String) {
        defaults.set(value, forKey: storedName(key))
    }

    public func removeValue(forKey key: String) {
        defaults.removeObject(forKey: storedName(key))
    }

    public func keys() -> [String] {
        defaults.dictionaryRepresentation().keys
            .filter { $0.hasPrefix(prefix) }
            .map { String($0.dropFirst(prefix.count)) }
            .sorted()
    }

    public func removeAll() {
        for key in keys() {
            removeValue(forKey: key)
        }
    }

    private func storedName(_ key: String) -> String {
        prefix + key
    }
}
