import CloudKit
import Foundation
import Observation
import UIKit

// iCloud sync (CKSyncEngine, the private database): the CloudKit glue around
// the rules in CloudSyncModel.swift. One zone, `Items`, with one record per
// item, type `Item`:
//
//     kind        "todo" | "daily" | "habit"
//     itemId      the item's id
//     modifiedAt  when the change that wrote it was made (Date)
//     schema      1
//     payload     the item's JSON, exactly as the store holds it
//                 (encryptedValues: end-to-end encrypted when the user has
//                 Advanced Data Protection, never readable by the developer)
//
// The store stays the one source the screens, the shields and the widget
// read: sync writes into it through `PersistedStore.updateJSONList`, so every
// observer (the tabs, `ShieldCoordinator`'s App Group snapshots for the
// widget and the extensions, the automatic backup) follows a change from
// iCloud exactly as one made here. The App Group itself is never synced.
//
// Sync's own state (whether it is on, CKSyncEngine's state and the ledger)
// is a file in Application Support, never a `tl_` key: "Reset app data"
// removes the `tl_` keys and turns sync off on this device, leaving iCloud's
// copy for the other devices.

/// What the Settings row says.
public enum CloudSyncStatus: Equatable, Sendable {
    /// Sync is off on this device.
    case off
    /// A fetch or a send is running.
    case syncing
    /// Nothing is owed and the last fetch is done.
    case upToDate
    /// Changes wait for the network.
    case waiting
    /// No iCloud account, or iCloud is restricted on this device.
    case unavailable
    /// iCloud refused a save for lack of space.
    case storageFull
    /// Another Apple Account signed in on this device: sync is off until the user turns it on for that account.
    case accountChanged
}

/// Whose iCloud the items go to.
public enum SyncAccountRule {
    /// Whether `current` is another account than the one this device last synced with. An account that was never noted is the first.
    public static func isAnother(_ current: String, than previous: String?) -> Bool {
        guard let previous else { return false }
        return previous != current
    }
}

/// The two moments a restore replaces the lists (`BackupArchive.restore`), posted with the store as the object.
public enum CloudSyncNotice: String {
    case listsWillBeReplaced = "tasklock.sync.listsWillBeReplaced"
    case listsWereReplaced = "tasklock.sync.listsWereReplaced"

    public var name: Notification.Name { Notification.Name(rawValue) }

    /// In `listsWereReplaced`'s user info: whether the user picked this backup over what is there now.
    static let chosenKey = "chosen"

    public static func post(_ notice: CloudSyncNotice, store: PersistedStore, chosen: Bool = false) {
        NotificationCenter.default.post(name: notice.name, object: store, userInfo: [chosenKey: chosen])
    }

    public static func chosen(_ notification: Notification) -> Bool {
        notification.userInfo?[chosenKey] as? Bool ?? false
    }
}

/// What sync keeps on disk.
struct CloudSyncState: Codable {
    /// Nil until the user first chose: on by default.
    var enabled: Bool?
    var engineState: CKSyncEngine.State.Serialization?
    var ledger: SyncLedger
    /// The iCloud user record this device syncs with, and last did when it is signed out. Nil until known.
    var account: String?
    /// Sync went off because another account signed in.
    var accountChanged: Bool?
    /// The age the items got on this first sync when the user picked a backup (`listsReplaced`); the engine's first `signIn` asks for it again.
    var itemsAt: Double?

    static let fresh = CloudSyncState(enabled: nil, engineState: nil, ledger: SyncLedger())
}

@MainActor
@Observable
public final class CloudSync {
    public static let shared = CloudSync()

    public private(set) var isEnabled = false
    public private(set) var status: CloudSyncStatus = .off

    @ObservationIgnored private let store: PersistedStore
    @ObservationIgnored private let telemetry: Telemetry
    @ObservationIgnored private let stateURL: URL
    @ObservationIgnored private var state = CloudSyncState.fresh
    @ObservationIgnored private var reconciler = SyncReconciler()
    @ObservationIgnored private var engine: CKSyncEngine?
    @ObservationIgnored private var bridge: CloudSyncBridge?
    @ObservationIgnored private var started = false
    /// A restore is writing the lists: its writes are not changes to send.
    @ObservationIgnored private var replacing = false
    @ObservationIgnored private var observation: PersistedStore.Observation?
    @ObservationIgnored private var tokens: [NSObjectProtocol] = []
    @ObservationIgnored private var operations = 0
    @ObservationIgnored private var accountAvailable: Bool?
    @ObservationIgnored private var storageFull = false
    @ObservationIgnored private var reportedErrors = Set<String>()

    public init(store: PersistedStore = .shared, telemetry: Telemetry = .shared, stateURL: URL? = nil) {
        self.store = store
        self.telemetry = telemetry
        self.stateURL = stateURL ?? CloudSync.defaultStateURL
    }

    private static var defaultStateURL: URL {
        let folder = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        return folder.appendingPathComponent("CloudSync", isDirectory: true).appendingPathComponent("state.json")
    }

    // MARK: Starting

    /// Once, at launch: reads sync's state, follows the store, and starts the engine when sync is on.
    public func start() {
        guard !started else { return }
        started = true
        load()
        isEnabled = state.enabled ?? true
        observation = store.observe { [weak self] change in
            guard SyncItemKind(rawKey: change.key) != nil else { return }
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.storeChanged(change) }
            } else {
                Task { @MainActor in self?.storeChanged(change) }
            }
        }
        let center = NotificationCenter.default
        // A restore runs on the main actor (Settings' import, the first run's question), so these arrive synchronously around its writes.
        tokens.append(center.addObserver(forName: CloudSyncNotice.listsWillBeReplaced.name, object: store, queue: nil) { [weak self] _ in
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.replacing = true }
            } else {
                Task { @MainActor in self?.replacing = true }
            }
        })
        tokens.append(center.addObserver(forName: CloudSyncNotice.listsWereReplaced.name, object: store, queue: nil) { [weak self] notification in
            let chosen = CloudSyncNotice.chosen(notification)
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.listsReplaced(chosen: chosen) }
            } else {
                Task { @MainActor in self?.listsReplaced(chosen: chosen) }
            }
        })
        tokens.append(center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.fetchNow() }
        })
        tokens.append(center.addObserver(forName: .CKAccountChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkAccount() }
        })
        if isEnabled { startEngine() }
        refreshStatus()
    }

    /// The Settings switch.
    public func setEnabled(_ on: Bool) {
        guard on != isEnabled else { return }
        if on {
            state = CloudSyncState(enabled: true, engineState: nil, ledger: SyncLedger())
            reconciler = SyncReconciler()
            isEnabled = true
            save()
            startEngine()
            telemetry.track(.syncEnabled)
        } else {
            turnOff()
            telemetry.track(.syncDisabled)
        }
        refreshStatus()
    }

    /// Off on this device: the engine stops, its state and the ledger go. iCloud's copy and this device's data stay.
    private func turnOff() {
        stopEngine()
        state = CloudSyncState(enabled: false, engineState: nil, ledger: SyncLedger())
        reconciler = SyncReconciler()
        isEnabled = false
        storageFull = false
        save()
    }

    /// `itemsAt`: the age the items here get on a first sync, 0 when it is unknown.
    private func startEngine(itemsAt: Double = 0) {
        guard engine == nil else { return }
        // What changed while sync was not looking (a first sync: everything, of unknown age).
        if itemsAt > 0 { state.itemsAt = itemsAt }
        let firstSync = state.engineState == nil && reconciler.ledger.entries.isEmpty
        let now = firstSync ? itemsAt : Date().timeIntervalSince1970 * 1000
        for kind in SyncItemKind.allCases {
            reconciler.noteLocal(kind, items: currentItems(kind), now: now)
        }
        let bridge = CloudSyncBridge(owner: self)
        let container = CKContainer(identifier: CloudSyncRecords.containerIdentifier)
        let configuration = CKSyncEngine.Configuration(database: container.privateCloudDatabase, stateSerialization: state.engineState, delegate: bridge)
        let engine = CKSyncEngine(configuration)
        self.bridge = bridge
        self.engine = engine
        if state.engineState == nil {
            engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: CloudSyncRecords.zoneID))])
        }
        queue(reconciler.allPending)
        save()
        checkAccount()
    }

    private func stopEngine() {
        if let engine { Task { await engine.cancelOperations() } }
        engine = nil
        bridge = nil
        operations = 0
    }

    private func fetchNow() {
        guard let engine else { return }
        Task { try? await engine.fetchChanges() }
    }

    private func checkAccount() {
        guard isEnabled else { return }
        Task { @MainActor in
            let status = try? await CKContainer(identifier: CloudSyncRecords.containerIdentifier).accountStatus()
            self.accountAvailable = status == .available
            self.refreshStatus()
        }
    }

    // MARK: Changes made here

    private func storeChanged(_ change: PersistedStore.Change) {
        guard isEnabled, !replacing, let kind = SyncItemKind(rawKey: change.key) else { return }
        if change.text == nil {
            // "Reset app data" removed the lists: sync goes off here, iCloud keeps its copy for the other devices.
            turnOff()
            refreshStatus()
            return
        }
        let pending = reconciler.noteLocal(kind, items: currentItems(kind), now: Date().timeIntervalSince1970 * 1000)
        guard !pending.isEmpty else { return }
        queue(pending)
        save()
        refreshStatus()
    }

    /// A restore wrote the lists: this device's ledger no longer says what was deleted here, so sync starts over with a first sync, which merges and never deletes. A backup the user picked in Settings (`chosen`) counts as edited now, so its fields win over iCloud's; items only iCloud has come back, and the import's question says so. The first run's automatic backup is of unknown age, and iCloud's fields win.
    private func listsReplaced(chosen: Bool) {
        replacing = false
        guard isEnabled else { return }
        stopEngine()
        state = CloudSyncState(enabled: true, engineState: nil, ledger: SyncLedger(), account: state.account)
        reconciler = SyncReconciler()
        save()
        startEngine(itemsAt: chosen ? Date().timeIntervalSince1970 * 1000 : 0)
        refreshStatus()
    }

    private func currentItems(_ kind: SyncItemKind) -> [JSONValue] {
        BackupArchive.array(try? store.text(forKey: kind.key.rawKey))
    }

    private func queue(_ pending: [SyncPending]) {
        guard let engine, !pending.isEmpty else { return }
        let existing = Set(engine.state.pendingRecordZoneChanges)
        let changes: [CKSyncEngine.PendingRecordZoneChange] = pending.map { change in
            switch change {
            case .save(let name): return .saveRecord(CKRecord.ID(recordName: name, zoneID: CloudSyncRecords.zoneID))
            case .delete(let name): return .deleteRecord(CKRecord.ID(recordName: name, zoneID: CloudSyncRecords.zoneID))
            }
        }.filter { !existing.contains($0) }
        if !changes.isEmpty { engine.state.add(pendingRecordZoneChanges: changes) }
    }

    // MARK: The engine's events

    fileprivate func handle(_ event: CKSyncEngine.Event, from source: CKSyncEngine) {
        guard source === engine else { return }
        switch event {
        case .stateUpdate(let update):
            state.engineState = update.stateSerialization
            save()
        case .accountChange(let change):
            accountChanged(change)
        case .fetchedDatabaseChanges(let changes):
            for deletion in changes.deletions where deletion.zoneID == CloudSyncRecords.zoneID {
                zoneDeleted(deletion.reason)
            }
        case .fetchedRecordZoneChanges(let changes):
            let items = changes.modifications.compactMap { CloudSyncRecords.remoteItem($0.record) }
            applyRemote(items, deletions: changes.deletions.map(\.recordID.recordName))
        case .sentDatabaseChanges(let sent):
            for failure in sent.failedZoneSaves {
                report(failure.error)
            }
        case .sentRecordZoneChanges(let sent):
            sentRecords(sent)
        case .willFetchChanges, .willSendChanges:
            operations += 1
        case .didFetchChanges, .didSendChanges:
            operations = max(0, operations - 1)
        case .willFetchRecordZoneChanges, .didFetchRecordZoneChanges:
            break
        @unknown default:
            break
        }
        refreshStatus()
    }

    private func accountChanged(_ change: CKSyncEngine.Event.AccountChange) {
        switch change.changeType {
        case .switchAccounts:
            pauseForAnotherAccount()
            return
        case .signIn(let current):
            // Another account's iCloud does not get this device's items without a word: the previous owner's tasks would turn up on every device of the new one.
            guard !SyncAccountRule.isAnother(current.recordName, than: state.account) else {
                pauseForAnotherAccount()
                return
            }
            state.account = current.recordName
            // A first account, or the same one again: this device merges into it as at a first sync. Nothing is deleted here.
            reconciler = SyncReconciler()
            for kind in SyncItemKind.allCases {
                reconciler.noteLocal(kind, items: currentItems(kind), now: state.itemsAt ?? 0)
            }
            engine?.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: CloudSyncRecords.zoneID))])
            queue(reconciler.allPending)
            accountAvailable = true
        case .signOut(let previous):
            state.account = previous.recordName
            state.itemsAt = nil
            // Signed out: the data stays on this device and the app works as before; sync waits for an account.
            reconciler = SyncReconciler()
            accountAvailable = false
        @unknown default:
            break
        }
        state.ledger = reconciler.ledger
        save()
    }

    /// Off on this device, with its items and the earlier account's iCloud as they are. Turning the switch on merges the items into the account signed in now.
    private func pauseForAnotherAccount() {
        turnOff()
        state.accountChanged = true
        save()
    }

    private func zoneDeleted(_ reason: CKDatabase.DatabaseChange.Deletion.Reason) {
        switch reason {
        case .purged:
            // The user deleted the app's iCloud data in iOS Settings: sync goes off here; this device's data stays.
            turnOff()
        default:
            // Deleted, or encrypted data reset: this device sends everything again. Nothing is deleted here.
            engine?.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: CloudSyncRecords.zoneID))])
            queue(reconciler.rebaseAll())
            save()
        }
    }

    private func applyRemote(_ items: [SyncRemoteItem], deletions: [String]) {
        var owed: [SyncPending] = []
        for kind in SyncItemKind.allCases {
            let mine = items.filter { $0.kind == kind }
            let gone = deletions.filter { reconciler.ledger.entries[$0]?.kind == kind }
            guard !mine.isEmpty || !gone.isEmpty else { continue }
            do {
                // The ledger changes inside the write, before the store's observers run: they compare the list with it, so this write reads as no change made here.
                try store.updateJSONList(for: kind.key) { list in
                    for item in mine {
                        if self.reconciler.applyRemote(item, to: &list) { owed.append(.save(item.recordName)) }
                    }
                    for name in gone {
                        if self.reconciler.applyRemoteDeletion(recordName: name, to: &list) { owed.append(.save(name)) }
                    }
                }
            } catch {
                // The stored list is not a list (the store refused): nothing was written, the ledger is as it was.
                trackError("write")
            }
        }
        queue(owed)
        save()
    }

    private func sentRecords(_ sent: CKSyncEngine.Event.SentRecordZoneChanges) {
        var owed: [SyncPending] = []
        for record in sent.savedRecords {
            guard let item = CloudSyncRecords.remoteItem(record) else { continue }
            if reconciler.didSave(recordName: item.recordName, payload: .object(item.payload), modifiedAt: item.modifiedAt, systemFields: item.systemFields) {
                owed.append(reconciler.owesDelete(item.recordName) ? .delete(item.recordName) : .save(item.recordName))
            }
        }
        for failure in sent.failedRecordSaves {
            let name = failure.record.recordID.recordName
            switch failure.error.code {
            case .serverRecordChanged:
                if let server = failure.error.serverRecord, let item = CloudSyncRecords.remoteItem(server) {
                    applyRemote([item], deletions: [])
                }
                if reconciler.outgoing(name) != nil { owed.append(.save(name)) }
            case .zoneNotFound, .userDeletedZone:
                engine?.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: CloudSyncRecords.zoneID))])
                reconciler.recordWasMissing(name)
                owed.append(.save(name))
            case .unknownItem:
                reconciler.recordWasMissing(name)
                owed.append(.save(name))
            case .quotaExceeded:
                storageFull = true
                trackError("quota")
                owed.append(.save(name))
            case .networkFailure, .networkUnavailable, .zoneBusy, .serviceUnavailable, .requestRateLimited, .notAuthenticated, .accountTemporarilyUnavailable:
                owed.append(.save(name))
            default:
                report(failure.error)
            }
        }
        for id in sent.deletedRecordIDs {
            reconciler.didDelete(recordName: id.recordName)
        }
        for (id, error) in sent.failedRecordDeletes where error.code == .unknownItem {
            reconciler.didDelete(recordName: id.recordName)
        }
        if !sent.savedRecords.isEmpty { storageFull = false }
        queue(owed)
        save()
    }

    /// The batch to send: records built from the ledger; a change no longer owed is dropped.
    fileprivate func nextBatch(_ context: CKSyncEngine.SendChangesContext, from source: CKSyncEngine) async -> CKSyncEngine.RecordZoneChangeBatch? {
        guard source === engine else { return nil }
        let scope = context.options.scope
        let changes = source.state.pendingRecordZoneChanges.filter { scope.contains($0) }
        var records: [CKRecord.ID: CKRecord] = [:]
        var dropped: [CKSyncEngine.PendingRecordZoneChange] = []
        for change in changes {
            switch change {
            case .saveRecord(let id):
                if let record = record(for: id) { records[id] = record } else { dropped.append(change) }
            case .deleteRecord(let id):
                if !reconciler.owesDelete(id.recordName) { dropped.append(change) }
            @unknown default:
                dropped.append(change)
            }
        }
        if !dropped.isEmpty { source.state.remove(pendingRecordZoneChanges: dropped) }
        let kept = changes.filter { !dropped.contains($0) }
        guard !kept.isEmpty else { return nil }
        let built = records
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: kept) { built[$0] }
    }

    private func record(for id: CKRecord.ID) -> CKRecord? {
        reconciler.outgoing(id.recordName).map { CloudSyncRecords.record($0, recordName: id.recordName) }
    }

    // MARK: Status, errors, the file

    private func refreshStatus() {
        let next: CloudSyncStatus
        if !isEnabled {
            next = state.accountChanged == true ? .accountChanged : .off
        } else if accountAvailable == false {
            next = .unavailable
        } else if storageFull {
            next = .storageFull
        } else if operations > 0 || accountAvailable == nil {
            next = .syncing
        } else if let engine, !engine.state.pendingRecordZoneChanges.isEmpty || !engine.state.pendingDatabaseChanges.isEmpty {
            next = .waiting
        } else {
            next = .upToDate
        }
        if next != status { status = next }
    }

    private func report(_ error: CKError) {
        switch error.code {
        case .quotaExceeded: storageFull = true; trackError("quota")
        case .notAuthenticated, .accountTemporarilyUnavailable, .managedAccountRestricted, .permissionFailure: trackError("account")
        case .zoneNotFound, .userDeletedZone: trackError("zone")
        default: trackError("other")
        }
    }

    /// `sync_error`, once per kind per session. The kind only: never a message, a record or an item.
    private func trackError(_ kind: String) {
        guard reportedErrors.insert(kind).inserted else { return }
        telemetry.track(.syncError, ["kind": .string(kind)])
    }

    private func load() {
        guard let data = try? Data(contentsOf: stateURL), let loaded = try? JSONDecoder().decode(CloudSyncState.self, from: data) else {
            state = .fresh
            reconciler = SyncReconciler()
            return
        }
        state = loaded
        reconciler = SyncReconciler(ledger: loaded.ledger)
    }

    private func save() {
        state.ledger = reconciler.ledger
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? FileManager.default.createDirectory(at: stateURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: stateURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

/// The records: how an item is written into one, and read back. Apart from `CloudSync` so that tests build and read them on any thread.
public enum CloudSyncRecords {
    /// The container (`com.apple.developer.icloud-container-identifiers` in App.entitlements).
    public static let containerIdentifier = "iCloud.com.celikj.tasklock"
    public static let zoneName = "Items"
    public static let recordType = "Item"
    public static let schemaVersion = 1

    public static var zoneID: CKRecordZone.ID { CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName) }

    /// The record that carries an item: on top of the record iCloud last returned (its change tag), or a new one.
    public static func record(_ outgoing: SyncOutgoing, recordName: String) -> CKRecord {
        let id = CKRecord.ID(recordName: recordName, zoneID: zoneID)
        let built: CKRecord
        if let data = outgoing.systemFields, let previous = record(fromSystemFields: data), previous.recordID == id {
            built = previous
        } else {
            built = CKRecord(recordType: recordType, recordID: id)
        }
        built["kind"] = outgoing.kind.rawValue as NSString
        built["itemId"] = outgoing.id as NSString
        built["modifiedAt"] = Date(timeIntervalSince1970: outgoing.modifiedAt / 1000) as NSDate
        built["schema"] = schemaVersion as NSNumber
        built.encryptedValues["payload"] = outgoing.payloadText
        return built
    }

    /// An item as a record holds it; nil for a record that is not one.
    public static func remoteItem(_ record: CKRecord) -> SyncRemoteItem? {
        guard record.recordType == recordType,
              let kindText = record["kind"] as? String, let kind = SyncItemKind(rawValue: kindText),
              let text = record.encryptedValues["payload"] as? String,
              let payload = JSONValue.parse(text) else { return nil }
        let modifiedAt = ((record["modifiedAt"] as? Date)?.timeIntervalSince1970 ?? 0) * 1000
        return SyncRemoteItem(recordName: record.recordID.recordName, kind: kind, payload: payload, modifiedAt: modifiedAt, systemFields: systemFields(of: record))
    }

    public static func systemFields(of record: CKRecord) -> Data {
        let coder = NSKeyedArchiver(requiringSecureCoding: true)
        record.encodeSystemFields(with: coder)
        coder.finishEncoding()
        return coder.encodedData
    }

    public static func record(fromSystemFields data: Data) -> CKRecord? {
        guard let coder = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        coder.requiresSecureCoding = true
        defer { coder.finishDecoding() }
        return CKRecord(coder: coder)
    }
}

/// CKSyncEngine's delegate: hands every call to `CloudSync` on the main actor.
final class CloudSyncBridge: CKSyncEngineDelegate, @unchecked Sendable {
    private weak var owner: CloudSync?

    init(owner: CloudSync) {
        self.owner = owner
    }

    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        guard let owner else { return }
        await owner.handle(event, from: syncEngine)
    }

    func nextRecordZoneChangeBatch(_ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine) async -> CKSyncEngine.RecordZoneChangeBatch? {
        guard let owner else { return nil }
        return await owner.nextBatch(context, from: syncEngine)
    }
}
