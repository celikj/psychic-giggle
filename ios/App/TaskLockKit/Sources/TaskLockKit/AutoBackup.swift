import Foundation

public protocol BackupFiles: AnyObject {
    func readAutomaticBackup() -> String?
    func writeAutomaticBackupTemporarily(_ text: String) throws
    func installAutomaticBackup() throws
}

@MainActor
public final class AutoBackup {
    public static let delaySeconds: TimeInterval = 5
    public static let keysRead: Set<String> = Set(BackupArchive.writtenKeys.map(\.rawKey))
    public static let writtenKeys: [StoredKey] = [.lastBackup]

    public private(set) var armed = false
    public private(set) var scheduled = false
    public private(set) var lastBackup: Date?

    private let store: PersistedStore
    private let files: any BackupFiles
    private let now: @Sendable () -> Date
    private let after: @MainActor (TimeInterval, @escaping @MainActor () -> Void) -> Void
    private var generation = 0
    private var observation: PersistedStore.Observation?

    public init(
        store: PersistedStore = .shared,
        files: any BackupFiles,
        now: @escaping @Sendable () -> Date = { Date() },
        after: @escaping @MainActor (TimeInterval, @escaping @MainActor () -> Void) -> Void = AutoBackup.mainActorDelay
    ) {
        self.store = store
        self.files = files
        self.now = now
        self.after = after
        lastBackup = AutoBackup.storedLastBackup(in: store)
    }

    public static func storedLastBackup(in store: PersistedStore) -> Date? {
        guard let text = store.value(String.self, for: .lastBackup) else { return nil }
        return BlockerRules.date(fromISO: text)
    }

    public func arm() {
        guard !armed else { return }
        armed = true
        schedule()
        guard observation == nil else { return }
        observation = store.observe { [weak self] change in
            guard AutoBackup.keysRead.contains(change.key) else { return }
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.schedule() }
            } else {
                Task { @MainActor in self?.schedule() }
            }
        }
    }

    public func schedule() {
        guard armed else { return }
        generation += 1
        let mine = generation
        scheduled = true
        after(AutoBackup.delaySeconds) { [weak self] in self?.write(ifGeneration: mine) }
    }

    public func write(ifGeneration mine: Int) {
        guard mine == generation else { return }
        scheduled = false
        write()
    }

    public func write() {
        let exportedAt = BlockerRules.isoString(now())
        do {
            let text = try BackupArchive.text(from: store, exportedAt: exportedAt)
            try files.writeAutomaticBackupTemporarily(text)
            try files.installAutomaticBackup()
        } catch {
            return
        }
        let saved = now()
        try? store.write(BlockerRules.isoString(saved), for: .lastBackup)
        lastBackup = saved
    }

    public func refresh() {
        lastBackup = AutoBackup.storedLastBackup(in: store)
    }

    public static func mainActorDelay(_ delay: TimeInterval, _ work: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            work()
        }
    }
}
