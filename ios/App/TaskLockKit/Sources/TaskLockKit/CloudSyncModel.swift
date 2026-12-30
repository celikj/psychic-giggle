import CryptoKit
import Foundation

public enum SyncItemKind: String, CaseIterable, Codable, Sendable {
    case todo
    case daily
    case habit

    public var key: StoredKey {
        switch self {
        case .todo: return .tasks
        case .daily: return .dailies
        case .habit: return .habits
        }
    }

    public init?(key: StoredKey) {
        guard let kind = SyncItemKind.allCases.first(where: { $0.key == key }) else { return nil }
        self = kind
    }

    public init?(rawKey: String) {
        guard let key = StoredKey(rawValue: rawKey) else { return nil }
        self.init(key: key)
    }

    public static func storedItems(_ text: String?) -> [JSONValue]? {
        guard let text, case .array(let items)? = JSONValue.parse(text) else { return nil }
        return items
    }

    public func reads(_ value: JSONValue) -> Bool {
        guard case .object = value, let data = try? JSONEncoder().encode(value) else { return false }
        let decoder = JSONDecoder()
        switch self {
        case .todo: return (try? decoder.decode(ToDo.self, from: data)) != nil
        case .daily: return (try? decoder.decode(Daily.self, from: data)) != nil
        case .habit: return (try? decoder.decode(Habit.self, from: data)) != nil
        }
    }
}

public enum SyncRecordName {
    private static let plain = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")

    public static func make(_ kind: SyncItemKind, id: String) -> String {
        if !id.isEmpty, id.count <= 200, id.unicodeScalars.allSatisfy(plain.contains) {
            return kind.rawValue + "." + id
        }
        let digest = SHA256.hash(data: Data(id.utf8)).map { String(format: "%02x", $0) }.joined()
        return kind.rawValue + ".h." + digest
    }
}

func syncItemId(_ value: JSONValue) -> String? {
    guard case .object(let members) = value, case .string(let id)? = members["id"] else { return nil }
    return id
}

public enum SyncMerge {
    public static let historyFields: Set<String> = ["completedDates", "frozenDates"]

    public static func merge(
        base: [String: JSONValue]?,
        local: [String: JSONValue],
        localModifiedAt: Double,
        remote: [String: JSONValue],
        remoteModifiedAt: Double
    ) -> [String: JSONValue] {
        var keys = Set(local.keys).union(remote.keys)
        if let base { keys.formUnion(base.keys) }
        var merged: [String: JSONValue] = [:]
        for key in keys {
            let l = local[key]
            let r = remote[key]
            let value: JSONValue?
            if l == r {
                value = l
            } else if let base, l == base[key] {
                value = r
            } else if let base, r == base[key] {
                value = l
            } else if base == nil, l == nil || r == nil {
                value = l ?? r
            } else if historyFields.contains(key), let history = mergeHistory(base: base?[key], local: l, remote: r) {
                value = history
            } else {
                value = newer(l, localModifiedAt, r, remoteModifiedAt)
            }
            if let value { merged[key] = value }
        }
        return merged
    }

    static func mergeHistory(base: JSONValue?, local: JSONValue?, remote: JSONValue?) -> JSONValue? {
        guard let b = days(base), let l = days(local), let r = days(remote) else { return nil }
        let kept = l.intersection(r).intersection(b)
        let merged = kept.union(l.subtracting(b)).union(r.subtracting(b))
        return .array(merged.sorted().map(JSONValue.string))
    }

    private static func days(_ value: JSONValue?) -> Set<String>? {
        switch value {
        case nil, .null?:
            return []
        case .array(let items)?:
            var days = Set<String>()
            for item in items {
                guard case .string(let day) = item else { return nil }
                days.insert(day)
            }
            return days
        default:
            return nil
        }
    }

    private static func newer(_ local: JSONValue?, _ localAt: Double, _ remote: JSONValue?, _ remoteAt: Double) -> JSONValue? {
        if localAt != remoteAt { return remoteAt > localAt ? remote : local }
        return text(remote) > text(local) ? remote : local
    }

    static func text(_ value: JSONValue?) -> String {
        guard let value else { return "" }
        return (try? StoredJSON.encode(value)) ?? ""
    }
}

public struct SyncLedger: Codable, Equatable {
    public struct Entry: Codable, Equatable {
        public var kind: SyncItemKind
        public var id: String
        public var base: JSONValue?
        public var baseModifiedAt: Double
        public var local: JSONValue?
        public var localModifiedAt: Double
        public var pendingSave: Bool
        public var pendingDelete: Bool
        public var systemFields: Data?
        public var sent: JSONValue?

        public init(kind: SyncItemKind, id: String, base: JSONValue? = nil, baseModifiedAt: Double = 0, local: JSONValue?, localModifiedAt: Double, pendingSave: Bool, pendingDelete: Bool = false, systemFields: Data? = nil, sent: JSONValue? = nil) {
            self.kind = kind
            self.id = id
            self.base = base
            self.baseModifiedAt = baseModifiedAt
            self.local = local
            self.localModifiedAt = localModifiedAt
            self.pendingSave = pendingSave
            self.pendingDelete = pendingDelete
            self.systemFields = systemFields
            self.sent = sent
        }
    }

    public static let currentVersion = 2

    public private(set) var version: Int?
    public var entries: [String: Entry]

    public init(entries: [String: Entry] = [:]) {
        version = SyncLedger.currentVersion
        self.entries = entries
    }

    public mutating func upgrade() {
        guard version == nil else { return }
        for (name, entry) in entries where entry.base == nil && entry.pendingSave {
            entries[name]?.sent = entry.local
        }
        version = SyncLedger.currentVersion
    }
}

public struct SyncRemoteItem: Equatable {
    public let recordName: String
    public let kind: SyncItemKind
    public let id: String
    public let payload: [String: JSONValue]
    public let modifiedAt: Double
    public let systemFields: Data?

    public init?(recordName: String, kind: SyncItemKind, payload: JSONValue, modifiedAt: Double, systemFields: Data?) {
        guard case .object(let members) = payload, let id = syncItemId(payload), SyncRecordName.make(kind, id: id) == recordName else { return nil }
        self.recordName = recordName
        self.kind = kind
        self.id = id
        self.payload = members
        self.modifiedAt = modifiedAt
        self.systemFields = systemFields
    }
}

public enum SyncPending: Equatable, Hashable {
    case save(String)
    case delete(String)
}

public struct SyncOutgoing: Equatable {
    public let kind: SyncItemKind
    public let id: String
    public let payloadText: String
    public let modifiedAt: Double
    public let systemFields: Data?

    public init(kind: SyncItemKind, id: String, payloadText: String, modifiedAt: Double, systemFields: Data?) {
        self.kind = kind
        self.id = id
        self.payloadText = payloadText
        self.modifiedAt = modifiedAt
        self.systemFields = systemFields
    }
}

public struct SyncReconciler: Equatable {
    public var ledger: SyncLedger

    public init(ledger: SyncLedger = SyncLedger()) {
        self.ledger = ledger
        self.ledger.upgrade()
    }

    public var hasHistory: Bool {
        ledger.entries.values.contains { $0.base != nil }
    }

    public mutating func willSend(_ recordName: String) {
        guard let entry = ledger.entries[recordName], entry.pendingSave, entry.base == nil else { return }
        ledger.entries[recordName]?.sent = entry.local
    }

    public mutating func sendEverythingAgain() {
        for (name, entry) in ledger.entries where entry.local != nil {
            ledger.entries[name]?.pendingSave = true
        }
    }

    @discardableResult
    public mutating func noteLocal(_ kind: SyncItemKind, items: [JSONValue], now: Double) -> [SyncPending] {
        var pending: [SyncPending] = []
        var present = Set<String>()
        for item in items {
            guard let id = syncItemId(item) else { continue }
            let name = SyncRecordName.make(kind, id: id)
            guard present.insert(name).inserted else { continue }
            if let entry = ledger.entries[name], entry.local == item { continue }
            guard kind.reads(item) else { continue }
            if var entry = ledger.entries[name] {
                entry.local = item
                entry.localModifiedAt = now
                entry.pendingSave = true
                entry.pendingDelete = false
                ledger.entries[name] = entry
            } else {
                ledger.entries[name] = SyncLedger.Entry(kind: kind, id: id, local: item, localModifiedAt: now, pendingSave: true)
            }
            pending.append(.save(name))
        }
        for (name, entry) in ledger.entries where entry.kind == kind && !present.contains(name) && entry.local != nil {
            guard let known = entry.base ?? entry.sent else {
                ledger.entries[name] = nil
                continue
            }
            var deleted = entry
            deleted.base = known
            deleted.sent = nil
            deleted.local = nil
            deleted.localModifiedAt = now
            deleted.pendingSave = false
            deleted.pendingDelete = true
            ledger.entries[name] = deleted
            pending.append(.delete(name))
        }
        return pending
    }

    public var allPending: [SyncPending] {
        ledger.entries.sorted { $0.key < $1.key }.compactMap { name, entry in
            if entry.pendingDelete { return .delete(name) }
            if entry.pendingSave { return .save(name) }
            return nil
        }
    }

    public var owesAnything: Bool {
        ledger.entries.values.contains { $0.pendingSave || $0.pendingDelete }
    }

    public func outgoing(_ recordName: String) -> SyncOutgoing? {
        guard let entry = ledger.entries[recordName], entry.pendingSave, let local = entry.local,
              let text = try? StoredJSON.encode(local) else { return nil }
        return SyncOutgoing(kind: entry.kind, id: entry.id, payloadText: text, modifiedAt: entry.localModifiedAt, systemFields: entry.systemFields)
    }

    public func owesDelete(_ recordName: String) -> Bool {
        ledger.entries[recordName]?.pendingDelete == true
    }

    @discardableResult
    public mutating func applyRemote(_ remote: SyncRemoteItem, to items: inout [JSONValue]) -> Bool {
        guard remote.kind.reads(.object(remote.payload)) else { return false }
        let name = remote.recordName
        let entry = ledger.entries[name]
        let index = items.firstIndex { syncItemId($0) == remote.id }
        let remoteValue = JSONValue.object(remote.payload)
        let baseMembers: [String: JSONValue]? = { if case .object(let m)? = entry?.base { return m } else { return nil } }()

        let stored: JSONValue
        if let index {
            guard case .object(let localMembers) = items[index], remote.kind.reads(items[index]) else {
                return false
            }
            let merged = JSONValue.object(SyncMerge.merge(
                base: baseMembers,
                local: localMembers,
                localModifiedAt: entry?.localModifiedAt ?? 0,
                remote: remote.payload,
                remoteModifiedAt: remote.modifiedAt
            ))
            stored = remote.kind.reads(merged) ? merged : remoteValue
            if stored != items[index] { items[index] = stored }
        } else if let entry, entry.pendingDelete, entry.base == remoteValue {
            var kept = entry
            kept.systemFields = remote.systemFields ?? entry.systemFields
            ledger.entries[name] = kept
            return false
        } else {
            stored = remoteValue
            items.append(stored)
        }

        let owes = stored != remoteValue
        ledger.entries[name] = SyncLedger.Entry(
            kind: remote.kind,
            id: remote.id,
            base: remoteValue,
            baseModifiedAt: remote.modifiedAt,
            local: stored,
            localModifiedAt: owes ? max(entry?.localModifiedAt ?? 0, remote.modifiedAt) : remote.modifiedAt,
            pendingSave: owes,
            pendingDelete: false,
            systemFields: remote.systemFields
        )
        return owes
    }

    @discardableResult
    public mutating func applyRemoteDeletion(recordName: String, to items: inout [JSONValue]) -> Bool {
        guard var entry = ledger.entries[recordName] else { return false }
        if entry.pendingSave, entry.local != nil {
            entry.base = nil
            entry.sent = nil
            entry.systemFields = nil
            ledger.entries[recordName] = entry
            return true
        }
        let id = entry.id
        items.removeAll { syncItemId($0) == id }
        ledger.entries[recordName] = nil
        return false
    }

    @discardableResult
    public mutating func didSave(recordName: String, payload: JSONValue, modifiedAt: Double, systemFields: Data?) -> Bool {
        guard var entry = ledger.entries[recordName] else { return false }
        entry.base = payload
        entry.baseModifiedAt = modifiedAt
        entry.systemFields = systemFields
        entry.sent = nil
        if entry.local == payload { entry.pendingSave = false }
        ledger.entries[recordName] = entry
        return entry.pendingSave || entry.pendingDelete
    }

    public mutating func didDelete(recordName: String) {
        guard let entry = ledger.entries[recordName], entry.pendingDelete else { return }
        ledger.entries[recordName] = nil
    }

    public mutating func recordWasMissing(_ recordName: String) {
        guard var entry = ledger.entries[recordName] else { return }
        entry.base = nil
        entry.sent = nil
        entry.systemFields = nil
        ledger.entries[recordName] = entry
    }

    @discardableResult
    public mutating func rebaseAll() -> [SyncPending] {
        var pending: [SyncPending] = []
        for (name, entry) in ledger.entries {
            guard entry.local != nil else {
                ledger.entries[name] = nil
                continue
            }
            var owed = entry
            owed.base = nil
            owed.sent = nil
            owed.systemFields = nil
            owed.pendingSave = true
            owed.pendingDelete = false
            ledger.entries[name] = owed
            pending.append(.save(name))
        }
        return pending.sorted { "\($0)" < "\($1)" }
    }
}
