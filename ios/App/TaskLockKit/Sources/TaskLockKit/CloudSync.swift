import CloudKit
import Foundation
import Observation
import UIKit

public enum CloudSyncStatus: Equatable, Sendable {
    case off
    case syncing
    case upToDate
    case waiting
    case unavailable
    case storageFull
    case accountChanged
}

public enum SyncAccountRule {
    public static func isAnother(_ current: String, than previous: String?) -> Bool {
        guard let previous else { return false }
        return previous != current
    }
}

public enum SyncErrorRule {
    public static func kind(_ code: CKError.Code) -> String? {
        switch code {
        case .quotaExceeded: return "quota"
        case .notAuthenticated, .accountTemporarilyUnavailable, .managedAccountRestricted, .permissionFailure: return "account"
        case .zoneNotFound, .userDeletedZone: return "zone"
        case .networkFailure, .networkUnavailable, .zoneBusy, .serviceUnavailable, .requestRateLimited: return nil
        default: return "other"
        }
    }
}

public enum CloudSyncNotice: String {
    case listsWillBeReplaced = "tasklock.sync.listsWillBeReplaced"
    case listsWereReplaced = "tasklock.sync.listsWereReplaced"

    public var name: Notification.Name { Notification.Name(rawValue) }

    static let chosenKey = "chosen"

    public static func post(_ notice: CloudSyncNotice, store: PersistedStore, chosen: Bool = false) {
        NotificationCenter.default.post(name: notice.name, object: store, userInfo: [chosenKey: chosen])
    }

    public static func chosen(_ notification: Notification) -> Bool {
        notification.userInfo?[chosenKey] as? Bool ?? false
    }
}

struct CloudSyncState: Codable {
    var enabled: Bool?
    var engineState: CKSyncEngine.State.Serialization?
    var ledger: SyncLedger
    var account: String?
    var accountChanged: Bool?
    var itemsAt: Double?

    static let fresh = CloudSyncState(enabled: nil, engineState: nil, ledger: SyncLedger())

    private struct Choice: Decodable {
        var enabled: Bool?
        var account: String?
        var accountChanged: Bool?
    }

    static func read(_ data: Data) -> CloudSyncState {
        if let state = try? JSONDecoder().decode(CloudSyncState.self, from: data) { return state }
        guard let choice = try? JSONDecoder().decode(Choice.self, from: data) else { return .fresh }
        return CloudSyncState(enabled: choice.enabled, engineState: nil, ledger: SyncLedger(), account: choice.account, accountChanged: choice.accountChanged)
    }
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
    @ObservationIgnored private var replacing = false
    @ObservationIgnored private var observation: PersistedStore.Observation?
    @ObservationIgnored private var tokens: [NSObjectProtocol] = []
    @ObservationIgnored private var retryToken: NSObjectProtocol?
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

    public func start() {
        guard !started else { return }
        guard load() else {
            retryAtForeground()
            return
        }
        started = true
        if let retryToken { NotificationCenter.default.removeObserver(retryToken) }
        retryToken = nil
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

    private func retryAtForeground() {
        guard retryToken == nil else { return }
        retryToken = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.start() }
        }
    }

    public func setEnabled(_ on: Bool) {
        guard started, on != isEnabled else { return }
        if on {
            if state.accountChanged == true { forgetHistory(keepingAccount: false) }
            state.enabled = true
            isEnabled = true
            save()
            startEngine()
            telemetry.track(.syncEnabled)
        } else {
            pause()
            telemetry.track(.syncDisabled)
        }
        refreshStatus()
    }

    private func pause() {
        stopEngine()
        state.enabled = false
        isEnabled = false
        storageFull = false
        save()
    }

    private func turnOff() {
        forgetHistory(keepingAccount: false)
        pause()
    }

    private func forgetHistory(keepingAccount: Bool) {
        state = CloudSyncState(enabled: state.enabled, engineState: nil, ledger: SyncLedger(), account: keepingAccount ? state.account : nil)
        reconciler = SyncReconciler()
    }

    public func fetchLatest(within seconds: Double) async {
        guard isEnabled, accountAvailable != false, let engine else { return }
        await BoundedWait.run(seconds: seconds) { try? await engine.fetchChanges() }
    }

    private func startEngine(itemsAt: Double = 0) {
        guard engine == nil else { return }
        if itemsAt > 0 { state.itemsAt = itemsAt }
        let firstSync = state.engineState == nil && reconciler.ledger.entries.isEmpty
        let now = firstSync ? itemsAt : Date().timeIntervalSince1970 * 1000
        for kind in SyncItemKind.allCases {
            guard let items = currentItems(kind) else { continue }
            reconciler.noteLocal(kind, items: items, now: now)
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

    private func storeChanged(_ change: PersistedStore.Change) {
        guard !replacing, let kind = SyncItemKind(rawKey: change.key) else { return }
        guard isEnabled else {
            if change.text == nil { forgetHistoryWhileOff() }
            return
        }
        if change.text == nil {
            turnOff()
            refreshStatus()
            return
        }
        guard let items = currentItems(kind) else { return }
        let pending = reconciler.noteLocal(kind, items: items, now: Date().timeIntervalSince1970 * 1000)
        guard !pending.isEmpty else { return }
        queue(pending)
        save()
        refreshStatus()
    }

    private func listsReplaced(chosen: Bool) {
        replacing = false
        guard isEnabled else {
            forgetHistoryWhileOff()
            return
        }
        stopEngine()
        forgetHistory(keepingAccount: true)
        save()
        startEngine(itemsAt: chosen ? Date().timeIntervalSince1970 * 1000 : 0)
        refreshStatus()
    }

    private func forgetHistoryWhileOff() {
        let accountChanged = state.accountChanged
        forgetHistory(keepingAccount: true)
        state.accountChanged = accountChanged
        save()
    }

    private func currentItems(_ kind: SyncItemKind) -> [JSONValue]? {
        SyncItemKind.storedItems(try? store.text(forKey: kind.key.rawKey))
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
            guard !SyncAccountRule.isAnother(current.recordName, than: state.account) else {
                pauseForAnotherAccount()
                return
            }
            let returning = state.account != nil && reconciler.hasHistory
            state.account = current.recordName
            if returning {
                reconciler.sendEverythingAgain()
            } else {
                reconciler = SyncReconciler()
            }
            let now = returning ? Date().timeIntervalSince1970 * 1000 : state.itemsAt ?? 0
            for kind in SyncItemKind.allCases {
                guard let items = currentItems(kind) else { continue }
                reconciler.noteLocal(kind, items: items, now: now)
            }
            engine?.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: CloudSyncRecords.zoneID))])
            queue(reconciler.allPending)
            accountAvailable = true
        case .signOut(let previous):
            state.account = previous.recordName
            state.itemsAt = nil
            accountAvailable = false
        @unknown default:
            break
        }
        state.ledger = reconciler.ledger
        save()
    }

    private func pauseForAnotherAccount() {
        turnOff()
        state.accountChanged = true
        save()
    }

    private func zoneDeleted(_ reason: CKDatabase.DatabaseChange.Deletion.Reason) {
        switch reason {
        case .purged:
            turnOff()
        default:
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
                try store.updateJSONList(for: kind.key) { list in
                    for item in mine {
                        if self.reconciler.applyRemote(item, to: &list) { owed.append(.save(item.recordName)) }
                    }
                    for name in gone {
                        if self.reconciler.applyRemoteDeletion(recordName: name, to: &list) { owed.append(.save(name)) }
                    }
                }
            } catch {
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
                report(failure.error)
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
        for id in records.keys { reconciler.willSend(id.recordName) }
        if !records.isEmpty { save() }
        let built = records
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: kept) { built[$0] }
    }

    private func record(for id: CKRecord.ID) -> CKRecord? {
        reconciler.outgoing(id.recordName).map { CloudSyncRecords.record($0, recordName: id.recordName) }
    }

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
        } else if reconciler.owesAnything {
            next = .waiting
        } else if let engine, !engine.state.pendingRecordZoneChanges.isEmpty || !engine.state.pendingDatabaseChanges.isEmpty {
            next = .waiting
        } else {
            next = .upToDate
        }
        if next != status { status = next }
    }

    private func report(_ error: CKError) {
        if error.code == .quotaExceeded { storageFull = true }
        guard let kind = SyncErrorRule.kind(error.code) else { return }
        trackError(kind, code: error.code)
    }

    private func trackError(_ kind: String, code: CKError.Code? = nil) {
        let number = code.map { String($0.rawValue) }
        guard reportedErrors.insert("\(kind).\(number ?? "")").inserted else { return }
        telemetry.track(.syncError, ["kind": .string(kind), "code": number.map(TelemetryProp.string)])
    }

    private func load() -> Bool {
        if let data = try? Data(contentsOf: stateURL) {
            state = CloudSyncState.read(data)
        } else if FileManager.default.fileExists(atPath: stateURL.path) {
            return false
        } else {
            state = .fresh
        }
        reconciler = SyncReconciler(ledger: state.ledger)
        return true
    }

    private func save() {
        state.ledger = reconciler.ledger
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? FileManager.default.createDirectory(at: stateURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: stateURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

public enum CloudSyncRecords {
    public static let containerIdentifier = "iCloud.com.celikj.tasklock"
    public static let zoneName = "Items"
    public static let recordType = "Item"
    public static let schemaVersion = 1

    public static var zoneID: CKRecordZone.ID { CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName) }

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
