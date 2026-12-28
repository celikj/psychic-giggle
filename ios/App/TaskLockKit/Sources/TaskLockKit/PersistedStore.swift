import Foundation

public final class PersistedStore: @unchecked Sendable {
    public static let keyPrefix = "tl_"

    public static let shared = PersistedStore()

    public enum Origin: Equatable, Sendable {
        case web
        case native
    }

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
        case notOwnedKey(String)
        case listNotFullyReadable(StoredKey, unreadable: Int)
        case valueNotReadable(StoredKey)
        case useUpdateList(StoredKey)
    }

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

    public init(preferences: PreferencesStore = PreferencesStore()) {
        self.preferences = preferences
    }

    public func text(forKey key: String) throws -> String? {
        try requireOwned(key)
        return lock.withLock { preferences.string(forKey: key) }
    }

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

    public func keys() -> [String] {
        lock.withLock { preferences.keys().filter(PersistedStore.owns) }
    }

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

    public func value<T: Decodable>(_ type: T.Type, for key: StoredKey) -> T? {
        StoredJSON.decode(T.self, lock.withLock { preferences.string(forKey: key.rawKey) })
    }

    public func list<Element: Codable & Equatable>(_ type: Element.Type, for key: StoredKey) -> StoredList<Element>? {
        value(StoredList<Element>.self, for: key)
    }

    public func write<T: Encodable>(_ value: T?, for key: StoredKey) throws {
        if key.isList { throw StoreError.useUpdateList(key) }
        let text = try value.map { try StoredJSON.encode($0) } ?? "null"
        try setText(text, forKey: key.rawKey, origin: .native)
    }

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

    static func owns(_ key: String) -> Bool {
        key.hasPrefix(keyPrefix) && key.count > keyPrefix.count
    }

    private func requireOwned(_ key: String) throws {
        guard PersistedStore.owns(key) else { throw StoreError.notOwnedKey(key) }
    }
}

extension StoredKey {
    public var isList: Bool {
        switch self {
        case .tasks, .habits, .dailies, .schedules: return true
        default: return false
        }
    }
}
