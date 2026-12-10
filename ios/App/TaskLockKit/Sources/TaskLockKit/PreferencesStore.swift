import Foundation

/// Where the app's persisted state lives on iOS: the store Capacitor
/// Preferences uses, reproduced so that Swift and the web layer see one set of
/// data (ADR 0001, section 3).
///
/// `@capacitor/preferences` 8.0.1 stores in `UserDefaults.standard`, prefixes
/// every key with `CapacitorStorage.`, and keeps each value as a string that
/// holds the web layer's `JSON.stringify`. The app never changes that
/// configuration. So the web key `tl_tasks` is the defaults key
/// `CapacitorStorage.tl_tasks`, and its value is text such as `[]` or
/// `[{"id":…}]`.
///
/// This type only moves text. What the text means is the models' business
/// (`StoredJSON`, and one model per key); and writing is `PersistedStore`'s, so
/// that every `tl_*` key keeps a single writer.
public struct PreferencesStore {
    /// The prefix Capacitor's default configuration puts in front of every key.
    public static let defaultPrefix = "CapacitorStorage."

    public let defaults: UserDefaults
    public let prefix: String

    /// `defaults` is injected so tests can use a suite of their own; the app passes nothing and gets the store Capacitor writes to.
    public init(defaults: UserDefaults = .standard, prefix: String = PreferencesStore.defaultPrefix) {
        self.defaults = defaults
        self.prefix = prefix
    }

    /// The text stored for a key, exactly as written, or nil when the key is absent. Asked for the way Capacitor's getter asks, so the two never disagree; a number stored by something else comes back as its text, as it does there.
    public func string(forKey key: String) -> String? {
        defaults.string(forKey: storedName(key))
    }

    /// Whether the key holds text. For keys that only record that they exist (the 1.0.0 once-markers), this is the whole question.
    public func contains(_ key: String) -> Bool {
        string(forKey: key) != nil
    }

    public func set(_ value: String, forKey key: String) {
        defaults.set(value, forKey: storedName(key))
    }

    public func removeValue(forKey key: String) {
        defaults.removeObject(forKey: storedName(key))
    }

    /// Every key under the prefix, with the prefix removed, in alphabetical order. Keys of other owners in the same defaults are left out.
    public func keys() -> [String] {
        defaults.dictionaryRepresentation().keys
            .filter { $0.hasPrefix(prefix) }
            .map { String($0.dropFirst(prefix.count)) }
            .sorted()
    }

    /// Removes every key under the prefix, and nothing else.
    public func removeAll() {
        for key in keys() {
            removeValue(forKey: key)
        }
    }

    private func storedName(_ key: String) -> String {
        prefix + key
    }
}
