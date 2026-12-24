import CryptoKit
import Foundation

// iCloud sync's rules, apart from CloudKit (the glue is CloudSync.swift), so
// every one of them runs in XCTest without an iCloud account.
//
// What syncs: the user's to-dos (`tl_tasks`), dailies (`tl_dailies`) and
// habits (`tl_habits`), item by item, each with its completion history
// (`completedDates`, `frozenDates`). Nothing else: the blocked apps (Screen
// Time tokens are per device), the blocker's switches and schedules, focus,
// the pass, appearance and every other setting stay on each device.
//
// The stored items do not change shape. Sync keeps its bookkeeping beside
// them (`SyncLedger`, in its own file): per item, the last version this
// device saw in iCloud (`base`) and the last version it saw in its own store
// (`local`). A change is found by comparing the store with `local`; a merge
// is three-way against `base`:
//
// - a field only one side changed takes that side's value;
// - a field both sides changed: the completion history is merged as sets
//   (a day added on either side is kept, a day removed on one side is
//   removed), anything else goes to the side edited last (`modifiedAt`),
//   ties to the greater JSON text so that both devices pick the same;
// - an item deleted on one side and edited on the other comes back: an edit
//   is never lost to a delete;
// - with no `base` (the first sync of a device that has data, against an
//   iCloud that has data too) nothing is deleted: the histories are united,
//   items and fields only one side has are kept, and the iCloud copy wins a plain field
//   both sides hold differently (this device's items count as edited at
//   time 0, because their age is unknown).

/// One kind of item that syncs, with the key that holds its list.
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

    /// Whether this build's model reads the element: only such elements are synced or written, so sync never makes a list unreadable.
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

/// The CloudKit record name of an item: `<kind>.<id>`, or `<kind>.h.<sha256 of id>` for an id CloudKit's names cannot carry.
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

/// The item's id, when it is an object with a text `id`.
func syncItemId(_ value: JSONValue) -> String? {
    guard case .object(let members) = value, case .string(let id)? = members["id"] else { return nil }
    return id
}

/// The three-way merge of one item.
public enum SyncMerge {
    /// The fields merged as sets of days rather than taken whole.
    public static let historyFields: Set<String> = ["completedDates", "frozenDates"]

    /// `local` and `remote` merged against `base`, the version both started from (nil: unknown, the first sync).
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
                // No base (a first sync): a field only one side has is kept, never read as removed.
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

    /// Days kept on both sides, or added on either since `base`; a day `base` had that one side removed is removed. Nil when a value is not a list of text (then the field is merged as any other).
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

    /// The side edited last; on a tie the greater JSON text, so that both devices choose the same value.
    private static func newer(_ local: JSONValue?, _ localAt: Double, _ remote: JSONValue?, _ remoteAt: Double) -> JSONValue? {
        if localAt != remoteAt { return remoteAt > localAt ? remote : local }
        return text(remote) > text(local) ? remote : local
    }

    static func text(_ value: JSONValue?) -> String {
        guard let value else { return "" }
        return (try? StoredJSON.encode(value)) ?? ""
    }
}

/// What sync knows of each item, by record name. Kept in its own file, never in a `tl_` key.
public struct SyncLedger: Codable, Equatable {
    public struct Entry: Codable, Equatable {
        public var kind: SyncItemKind
        public var id: String
        /// The item as this device last saw it in iCloud; nil while it never was there (as far as this device knows).
        public var base: JSONValue?
        public var baseModifiedAt: Double
        /// The item as this device last saw it in its own store; nil once it was deleted here.
        public var local: JSONValue?
        /// Epoch milliseconds of the last change made here (0: from before sync, age unknown).
        public var localModifiedAt: Double
        /// `local` is not in iCloud yet.
        public var pendingSave: Bool
        /// The item was deleted here and the deletion is not in iCloud yet.
        public var pendingDelete: Bool
        /// The CloudKit record's system fields (its change tag), archived.
        public var systemFields: Data?

        public init(kind: SyncItemKind, id: String, base: JSONValue? = nil, baseModifiedAt: Double = 0, local: JSONValue?, localModifiedAt: Double, pendingSave: Bool, pendingDelete: Bool = false, systemFields: Data? = nil) {
            self.kind = kind
            self.id = id
            self.base = base
            self.baseModifiedAt = baseModifiedAt
            self.local = local
            self.localModifiedAt = localModifiedAt
            self.pendingSave = pendingSave
            self.pendingDelete = pendingDelete
            self.systemFields = systemFields
        }
    }

    public var entries: [String: Entry]

    public init(entries: [String: Entry] = [:]) {
        self.entries = entries
    }
}

/// An item as iCloud holds it.
public struct SyncRemoteItem: Equatable {
    public let recordName: String
    public let kind: SyncItemKind
    public let id: String
    public let payload: [String: JSONValue]
    /// Epoch milliseconds of the change that wrote it.
    public let modifiedAt: Double
    public let systemFields: Data?

    /// Nil for a payload that is not an item with a text id, or whose record name is not the one its kind and id make.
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

/// A change this device owes iCloud.
public enum SyncPending: Equatable, Hashable {
    case save(String)
    case delete(String)
}

/// What a record to send holds.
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

/// The rules, over the ledger: what a change in the store owes iCloud, and what a change from iCloud does to the store.
public struct SyncReconciler: Equatable {
    public var ledger: SyncLedger

    public init(ledger: SyncLedger = SyncLedger()) {
        self.ledger = ledger
    }

    // MARK: Changes made here

    /// The list as the store holds it now: every item that differs from what the ledger last saw is a save, and every item the ledger knows that is gone is a delete. `now` stamps the changes (0 for a device's first sync, whose items' age is unknown). Elements the model cannot read are neither sent nor counted as deleted.
    @discardableResult
    public mutating func noteLocal(_ kind: SyncItemKind, items: [JSONValue], now: Double) -> [SyncPending] {
        var pending: [SyncPending] = []
        var present = Set<String>()
        for item in items {
            guard let id = syncItemId(item) else { continue }
            let name = SyncRecordName.make(kind, id: id)
            guard present.insert(name).inserted else { continue }
            // The comparison first: `reads` decodes the item, and most are unchanged.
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
            if entry.base == nil {
                // Never reached iCloud: nothing to delete there.
                ledger.entries[name] = nil
                continue
            }
            var deleted = entry
            deleted.local = nil
            deleted.localModifiedAt = now
            deleted.pendingSave = false
            deleted.pendingDelete = true
            ledger.entries[name] = deleted
            pending.append(.delete(name))
        }
        return pending
    }

    /// Everything still owed, as it would be queued again after a restart.
    public var allPending: [SyncPending] {
        ledger.entries.sorted { $0.key < $1.key }.compactMap { name, entry in
            if entry.pendingDelete { return .delete(name) }
            if entry.pendingSave { return .save(name) }
            return nil
        }
    }

    /// The record to send for a pending save; nil when nothing is owed for it any more.
    public func outgoing(_ recordName: String) -> SyncOutgoing? {
        guard let entry = ledger.entries[recordName], entry.pendingSave, let local = entry.local,
              let text = try? StoredJSON.encode(local) else { return nil }
        return SyncOutgoing(kind: entry.kind, id: entry.id, payloadText: text, modifiedAt: entry.localModifiedAt, systemFields: entry.systemFields)
    }

    /// Whether a pending delete is still owed.
    public func owesDelete(_ recordName: String) -> Bool {
        ledger.entries[recordName]?.pendingDelete == true
    }

    // MARK: Changes from iCloud

    /// One item from iCloud, applied to its list. Returns whether this device still owes iCloud a save of it (the merge kept something of this device's).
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
                // An element this build cannot read keeps its place untouched.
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
            // Deleted here, unchanged there: the deletion stands and is still owed.
            var kept = entry
            kept.systemFields = remote.systemFields ?? entry.systemFields
            ledger.entries[name] = kept
            return false
        } else {
            // New there, or edited there after it was deleted here: an edit is never lost to a delete.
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

    /// An item deleted in iCloud. It goes from the list, unless this device edited it since it last saw iCloud's version: then it stays, and is owed as a save again (returns true).
    @discardableResult
    public mutating func applyRemoteDeletion(recordName: String, to items: inout [JSONValue]) -> Bool {
        guard var entry = ledger.entries[recordName] else { return false }
        if entry.pendingSave, entry.local != nil {
            entry.base = nil
            entry.systemFields = nil
            ledger.entries[recordName] = entry
            return true
        }
        let id = entry.id
        items.removeAll { syncItemId($0) == id }
        ledger.entries[recordName] = nil
        return false
    }

    // MARK: What iCloud answered

    /// A save went through. Returns whether the item is still owed (it changed here while the save was on its way).
    @discardableResult
    public mutating func didSave(recordName: String, payload: JSONValue, modifiedAt: Double, systemFields: Data?) -> Bool {
        guard var entry = ledger.entries[recordName] else { return false }
        entry.base = payload
        entry.baseModifiedAt = modifiedAt
        entry.systemFields = systemFields
        if entry.local == payload { entry.pendingSave = false }
        ledger.entries[recordName] = entry
        return entry.pendingSave || entry.pendingDelete
    }

    /// A delete went through (or the record was gone already).
    public mutating func didDelete(recordName: String) {
        guard let entry = ledger.entries[recordName], entry.pendingDelete else { return }
        ledger.entries[recordName] = nil
    }

    /// iCloud no longer has the record this device last saw (the save was refused as unknown): the next save creates it again.
    public mutating func recordWasMissing(_ recordName: String) {
        guard var entry = ledger.entries[recordName] else { return }
        entry.base = nil
        entry.systemFields = nil
        ledger.entries[recordName] = entry
    }

    /// iCloud lost everything this device knew it held (its zone was deleted, or encrypted data was reset): every item here is owed again, nothing is deleted anywhere.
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
            owed.systemFields = nil
            owed.pendingSave = true
            owed.pendingDelete = false
            ledger.entries[name] = owed
            pending.append(.save(name))
        }
        return pending.sorted { "\($0)" < "\($1)" }
    }
}
