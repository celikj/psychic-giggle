import Foundation

// The automatic backup (roadmap P3-06): the web layer's effect in
// `src/hooks/useStore.ts`, which wrote the archive to the app's Documents
// directory through Capacitor's Filesystem plugin until P3-06. The driver is
// here, over a protocol in front of the file system, so XCTest can run it; the
// App target supplies the files (`LocalBackupFiles`, in BackupFiles.swift).

/// Where the backup files live, as the driver uses them. The App target answers over the file system; the tests stand one in.
public protocol BackupFiles: AnyObject {
    /// The text of the automatic backup file (`Documents/tasklock_auto_backup.json`); nil when there is none or it cannot be read.
    func readAutomaticBackup() -> String?
    /// Writes `text` to a temporary file beside the automatic backup; the next `installAutomaticBackup` puts it in place. Throws when nothing was written.
    func writeAutomaticBackupTemporarily(_ text: String) throws
    /// Moves the temporary file over the automatic backup file, in one step, so a write cut short never leaves the last good backup damaged. Throws when it could not: the previous file then stays as it was.
    func installAutomaticBackup() throws
}

/// 5 seconds after it is armed, and 5 seconds after every change of the three item keys, the archive (`BackupArchive`) is written to `Documents/tasklock_auto_backup.json`; only when the write succeeded does `tl_last_backup` get the time of that moment, in the web layer's format (the JSON text of an ISO 8601 string with milliseconds). A failure writes no key. Several quick changes make one write: each restarts the delay.
@MainActor
public final class AutoBackup {
    /// The web effect's debounce.
    public static let delaySeconds: TimeInterval = 5
    /// A change of any of these keys schedules a write.
    public static let keysRead: Set<String> = Set(BackupArchive.writtenKeys.map(\.rawKey))
    /// The key this type writes.
    public static let writtenKeys: [StoredKey] = [.lastBackup]

    /// Whether `arm()` ran. It runs only once the first run's entry has left `.wait`.
    public private(set) var armed = false
    /// A write is waiting for its delay.
    public private(set) var scheduled = false
    /// The time of the last backup that was written, as stored: nil until one was.
    public private(set) var lastBackup: Date?

    private let store: PersistedStore
    private let files: any BackupFiles
    private let now: @Sendable () -> Date
    private let after: @MainActor (TimeInterval, @escaping @MainActor () -> Void) -> Void
    /// Counts the delays asked for, so a write that a newer change moved is not carried out twice.
    private var generation = 0
    private var observation: PersistedStore.Observation?

    /// - Parameters:
    ///   - after: Runs work after a delay (the app: a main-actor sleep; tests run it by hand).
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

    /// `tl_last_backup` as read: the JSON text of an ISO 8601 string, or absent, or `null`: nil.
    public static func storedLastBackup(in store: PersistedStore) -> Date? {
        guard let text = store.value(String.self, for: .lastBackup) else { return nil }
        return BlockerRules.date(fromISO: text)
    }

    /// Arms the driver, once the first run's entry has left `.wait` (`OnboardingFlow.firstRunEntry`), never before: the first item would start the backup, which overwrites the backup the user was about to restore. The first write is 5 seconds later, then 5 seconds after every change of the three keys, from whichever layer. Idempotent.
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

    /// A write in 5 seconds, restarting the delay of one still waiting.
    public func schedule() {
        guard armed else { return }
        generation += 1
        let mine = generation
        scheduled = true
        after(AutoBackup.delaySeconds) { [weak self] in self?.write(ifGeneration: mine) }
    }

    /// The delayed write, unless a change moved it: that change's own write follows.
    public func write(ifGeneration mine: Int) {
        guard mine == generation else { return }
        scheduled = false
        write()
    }

    /// Writes the archive now: the three keys as they are stored, then the time. The time is stored only when the file was written whole.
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

    /// Reads `tl_last_backup` again (a restore, Clear data, the web layer's last write of it).
    public func refresh() {
        lastBackup = AutoBackup.storedLastBackup(in: store)
    }

    /// Runs `work` on the main actor after `delay` seconds.
    public static func mainActorDelay(_ delay: TimeInterval, _ work: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            work()
        }
    }
}
