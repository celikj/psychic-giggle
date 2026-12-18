import Foundation

/// The one writer of the app's persisted state (roadmap P2-02b, ADR 0001
/// section 2): every `CapacitorStorage.tl_*` key in `UserDefaults.standard`.
///
/// Until P3-08 deleted it, the web layer read and wrote through the `Store`
/// plugin, which called the text methods here; native code uses the typed
/// ones and is the only reader and writer now. Both always ended in the same
/// `PreferencesStore`, so the location and the format on disk are exactly
/// what `@capacitor/preferences` used (decision D16): an install upgraded
/// from the web build reads its data with no migration, and the formats are
/// pinned by the fixtures under `src/lib/__fixtures__/`, frozen snapshots of
/// what the web build stored, which the XCTest suite alone reads.
///
/// - **No copy to go stale.** Every read goes to `UserDefaults`, which the
///   system already keeps in memory. There is nothing to hydrate, so a default
///   can never be written over data that was not read yet.
/// - **Text is stored as it is.** A value handed over as text (a backup's
///   restore, a record its own model encodes) is written unparsed, as the web
///   layer's own `JSON.stringify` output was; nothing here parses it,
///   re-encodes it or refuses it, so its semantics (defaults, repair on read,
///   an explicit full write of a list) stay the caller's.
/// - **Native writes protect what they did not read.** A list key
///   (`tl_tasks`, `tl_dailies`, `tl_habits`, `tl_schedules`) holding an element
///   this build cannot read, or text that is not a list, is never replaced by a
///   native write; an element that could not be read, and a field a model does
///   not know, are written back unchanged by any write that goes ahead.
/// - **Thread-safe.** Screens and models call from the main actor, and the
///   store does not require it: a lock keeps each write, and each
///   read-modify-write, whole. Writes are synchronous, as they were in the
///   Preferences plugin, so they reach `UserDefaults` in the order they were
///   made and nothing waits in memory for a background or a kill to lose.
///   The closures given to `update` and `updateList` run under that lock:
///   they must not block on another thread or call back into the store.
/// - **Observable.** `observe` reports every change with where it came from,
///   so the tabs' models, the shield coordinator, the reminders and the
///   automatic backup follow the store.
public final class PersistedStore: @unchecked Sendable {
    /// What every key this store owns starts with.
    public static let keyPrefix = "tl_"

    /// The store the app uses: the defaults Capacitor Preferences used.
    public static let shared = PersistedStore()

    /// Who made a change.
    public enum Origin: Equatable, Sendable {
        /// The web layer's own write, through the `Store` plugin until P3-08. Nothing writes with it any more but the tests, which put the web build's stored values in as they were.
        case web
        /// Native code. The observers follow it.
        case native
    }

    /// One key's new text (nil: removed).
    public struct Change: Equatable, Sendable {
        public let key: String
        public let text: String?
        public let origin: Origin

        public init(key: String, text: String?, origin: Origin) {
            self.key = key
            self.text = text
            self.origin = origin
        }
    }

    public enum StoreError: Error, Equatable {
        /// Only `tl_` keys are this store's.
        case notOwnedKey(String)
        /// The stored list holds elements this build cannot read, or is not a list at all: a native write would lose them.
        case listNotFullyReadable(StoredKey, unreadable: Int)
        /// The stored text does not read as the key's model: a native write would replace data it did not read.
        case valueNotReadable(StoredKey)
        /// A list key must be changed with `updateList`, which keeps what it could not read.
        case useUpdateList(StoredKey)
    }

    /// A registered observer. Keep it; `cancel()` or releasing it stops the calls.
    public final class Observation {
        private weak var store: PersistedStore?
        fileprivate let id: Int

        fileprivate init(store: PersistedStore, id: Int) {
            self.store = store
            self.id = id
        }

        public func cancel() {
            store?.removeObserver(id)
            store = nil
        }

        deinit { cancel() }
    }

    public let preferences: PreferencesStore

    private let lock = NSRecursiveLock()
    private var observers: [Int: (Change) -> Void] = [:]
    private var nextObserverId = 0

    /// `preferences` is injected so tests can use a suite of their own; the app uses `PersistedStore.shared`.
    public init(preferences: PreferencesStore = PreferencesStore()) {
        self.preferences = preferences
    }

    // MARK: Text, as the web layer stored it

    /// The stored text, exactly as written, or nil when the key is absent. Any `tl_` key, so a key a newer build adds still works.
    public func text(forKey key: String) throws -> String? {
        try requireOwned(key)
        return lock.withLock { preferences.string(forKey: key) }
    }

    /// Stores the text as given. The web layer's kind of write: it is a full new value, so nothing is refused.
    public func setText(_ text: String, forKey key: String, origin: Origin) throws {
        try requireOwned(key)
        lock.withLock { preferences.set(text, forKey: key) }
        notify(Change(key: key, text: text, origin: origin))
    }

    public func removeValue(forKey key: String, origin: Origin) throws {
        try requireOwned(key)
        lock.withLock { preferences.removeValue(forKey: key) }
        notify(Change(key: key, text: nil, origin: origin))
    }

    /// Every stored `tl_` key, without Capacitor's prefix, in alphabetical order. Keys of other owners, under the same prefix or not, are left out.
    public func keys() -> [String] {
        lock.withLock { preferences.keys().filter(PersistedStore.owns) }
    }

    /// Removes every stored `tl_` key and nothing else: not RevenueCat's, PostHog's or Aptabase's storage, not the App Group, not a `CapacitorStorage.` key of another owner. What the web error screen's "Clear data" did through Preferences, and what Settings' "Reset app data" does now. Returns the keys removed.
    @discardableResult
    public func reset(origin: Origin) -> [String] {
        let removed: [String] = lock.withLock {
            let keys = preferences.keys().filter(PersistedStore.owns)
            for key in keys { preferences.removeValue(forKey: key) }
            return keys
        }
        for key in removed { notify(Change(key: key, text: nil, origin: origin)) }
        return removed
    }

    // MARK: Typed, for native code

    /// The key's value read as `T`, or nil when it is absent, `null`, or does not read as `T`. Never changes what is stored.
    public func value<T: Decodable>(_ type: T.Type, for key: StoredKey) -> T? {
        StoredJSON.decode(T.self, lock.withLock { preferences.string(forKey: key.rawKey) })
    }

    /// A list key's elements, read one by one: unreadable elements are kept in place. Nil when absent or not a list.
    public func list<Element: Codable & Equatable>(_ type: Element.Type, for key: StoredKey) -> StoredList<Element>? {
        value(StoredList<Element>.self, for: key)
    }

    /// Writes a value of a key that is not a list. `nil` is written as the text `null`, as the web layer wrote an empty `tl_focus`, `tl_emergency_pass` or `tl_last_backup`.
    public func write<T: Encodable>(_ value: T?, for key: StoredKey) throws {
        if key.isList { throw StoreError.useUpdateList(key) }
        let text = try value.map { try StoredJSON.encode($0) } ?? "null"
        try setText(text, forKey: key.rawKey, origin: .native)
    }

    /// Reads, changes and writes a key that is not a list, all under the lock, so no other write lands in between. `body` gets nil when the key is absent or `null`. Refused, with nothing written, when the stored text does not read as `T`. Unknown fields the model kept are written back.
    ///
    /// `body` runs while the store's lock is held. Keep it short and pure: it must not wait on another thread or queue (for example `DispatchQueue.main.sync` from a background thread, or awaiting work that uses the store), which can deadlock, and it must not call back into the store: the lock is recursive, so such a call would go through, and then this write would overwrite it. Compute what you need before calling, and react to the result after (or through `observe`, whose handlers run outside the lock).
    ///
    /// `replacingUnreadable`: a stored value that does not read as `T` is handed to `body` as absent instead of refusing the write. Only for a key whose value is app state with nothing of the user's in it, never for a list (refused above whatever the flag says) or anything the user typed. The keys allowed: `tl_emergency_pass` (P3-02, `ItemRules.startEmergencyPass`), the first run's flags `tl_onboarded`, `tl_starter_done` and `tl_first_unlock_paywall_shown` (P3-02b, `FirstRunFlags`), the Blocker tab's two switches and telemetry marker `tl_strict`, `tl_screentime_enabled` and `tl_focus_telemetry` (P3-04b, `BlockerWriters`), and the block screen's message `tl_shield_message` (P3-06, `ShieldSettingsRules.setMessage`: a value that does not read as text is not a message the user typed, and reads as the empty message on the web layer too). `tl_focus` and the lists are never replaced unreadable.
    public func update<T: Codable>(_ type: T.Type, for key: StoredKey, replacingUnreadable: Bool = false, _ body: (inout T?) throws -> Void) throws {
        if key.isList { throw StoreError.useUpdateList(key) }
        let text: String = try lock.withLock {
            let stored = preferences.string(forKey: key.rawKey)
            var current: T?
            if let stored, stored != "null" {
                if let decoded = StoredJSON.decode(T.self, stored) {
                    current = decoded
                } else if !replacingUnreadable {
                    throw StoreError.valueNotReadable(key)
                }
            }
            try body(&current)
            let text = try current.map { try StoredJSON.encode($0) } ?? "null"
            preferences.set(text, forKey: key.rawKey)
            return text
        }
        notify(Change(key: key.rawKey, text: text, origin: .native))
    }

    /// Reads, changes and writes a list key under the lock. `body` gets the items; an absent key starts empty. Refused, with nothing written, when the stored list holds an element this build cannot read, or the text is not a list: replacing it would lose data this build cannot read.
    ///
    /// `body` runs while the store's lock is held. Keep it short and pure: it must not wait on another thread or queue (for example `DispatchQueue.main.sync` from a background thread, or awaiting work that uses the store), which can deadlock, and it must not call back into the store: the lock is recursive, so such a call would go through, and then this write would overwrite it. Compute what you need before calling, and react to the result after (or through `observe`, whose handlers run outside the lock).
    public func updateList<Element: Codable & Equatable>(_ type: Element.Type, for key: StoredKey, _ body: (inout [Element]) throws -> Void) throws {
        guard key.isList else { throw StoreError.useUpdateList(key) }
        let text: String = try lock.withLock {
            var items: [Element] = []
            if let stored = preferences.string(forKey: key.rawKey) {
                guard let list = StoredJSON.decode(StoredList<Element>.self, stored) else {
                    throw StoreError.listNotFullyReadable(key, unreadable: 0)
                }
                guard list.isFullyReadable else {
                    throw StoreError.listNotFullyReadable(key, unreadable: list.unreadableCount)
                }
                items = list.items
            }
            try body(&items)
            let text = try StoredJSON.encode(StoredList(items))
            preferences.set(text, forKey: key.rawKey)
            return text
        }
        notify(Change(key: key.rawKey, text: text, origin: .native))
    }

    /// Reads, changes and writes a list key's elements as JSON, under the lock: iCloud sync's writer (`CloudSync`), which adds, replaces and removes single items by id and must keep every other element exactly as stored, an element no model reads included. An absent key starts empty. Refused, with nothing written, when the stored text is not a JSON array. Nothing is written (and no observer is called) when `body` leaves the elements as they were.
    ///
    /// The caller writes only elements its model reads (`SyncItemKind.reads`), so this never makes a fully readable list unreadable. `body` runs under the lock, with the rules of `updateList`'s.
    public func updateJSONList(for key: StoredKey, _ body: (inout [JSONValue]) throws -> Void) throws {
        guard key.isList else { throw StoreError.useUpdateList(key) }
        let text: String? = try lock.withLock {
            var items: [JSONValue] = []
            if let stored = preferences.string(forKey: key.rawKey) {
                guard case .array(let elements)? = JSONValue.parse(stored) else {
                    throw StoreError.listNotFullyReadable(key, unreadable: 0)
                }
                items = elements
            }
            let before = items
            try body(&items)
            guard items != before else { return nil }
            let text = try StoredJSON.encode(JSONValue.array(items))
            preferences.set(text, forKey: key.rawKey)
            return text
        }
        if let text { notify(Change(key: key.rawKey, text: text, origin: .native)) }
    }

    // MARK: Observing

    /// Calls `handler` after every change, on the thread that made it, outside the lock (so a handler may read or write the store).
    public func observe(_ handler: @escaping (Change) -> Void) -> Observation {
        lock.withLock {
            nextObserverId += 1
            observers[nextObserverId] = handler
            return Observation(store: self, id: nextObserverId)
        }
    }

    private func removeObserver(_ id: Int) {
        lock.withLock { _ = observers.removeValue(forKey: id) }
    }

    private func notify(_ change: Change) {
        let handlers = lock.withLock { Array(observers.values) }
        for handler in handlers { handler(change) }
    }

    // MARK: Keys

    static func owns(_ key: String) -> Bool {
        key.hasPrefix(keyPrefix) && key.count > keyPrefix.count
    }

    private func requireOwned(_ key: String) throws {
        guard PersistedStore.owns(key) else { throw StoreError.notOwnedKey(key) }
    }
}

extension StoredKey {
    /// The four keys that hold a list of the user's items. The native side only ever changes them through `PersistedStore.updateList`.
    public var isList: Bool {
        switch self {
        case .tasks, .habits, .dailies, .schedules: return true
        default: return false
        }
    }
}
