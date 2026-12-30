import Foundation

public struct FirstRunOutcome: Equatable {
    public let entry: FirstRunEntry
    public let backup: BackupCheck

    public init(entry: FirstRunEntry, backup: BackupCheck) {
        self.entry = entry
        self.backup = backup
    }
}

@MainActor
public final class FirstRunBackupCheck {
    public private(set) var outcome = FirstRunOutcome(entry: .wait, backup: .pending)

    private let store: PersistedStore
    private let files: any BackupFiles
    private let autoBackup: AutoBackup?
    private let restoreBackup: ((BackupArchive.Backup) throws -> Void)?
    private var started = false
    private var onboarded = false
    private var question: BackupArchive.Backup?

    public init(store: PersistedStore = .shared, files: any BackupFiles, autoBackup: AutoBackup? = nil, restore: ((BackupArchive.Backup) throws -> Void)? = nil) {
        self.store = store
        self.files = files
        self.autoBackup = autoBackup
        self.restoreBackup = restore
    }

    public func start() -> FirstRunOutcome? {
        guard !started else { return nil }
        started = true
        onboarded = FirstRunFlags.read(.onboarded, in: store) == true
        if !onboarded, let found = files.readAutomaticBackup().flatMap(BackupArchive.parse), !found.isEmpty {
            question = found
            return settle(.pending)
        }
        return settle(.none)
    }

    public func restore() -> FirstRunOutcome {
        guard let backup = question else { return outcome }
        question = nil
        do {
            if let restoreBackup {
                try restoreBackup(backup)
            } else {
                try BackupArchive.restore(backup, in: store)
            }
            try FirstRunFlags.set(.onboarded, in: store)
            return settle(.restored)
        } catch {
            return settle(.restoreFailed)
        }
    }

    public func decline() -> FirstRunOutcome {
        guard question != nil else { return outcome }
        question = nil
        return settle(.declined)
    }

    private func settle(_ backup: BackupCheck) -> FirstRunOutcome {
        let entry = OnboardingFlow.firstRunEntry(onboarded: onboarded, backup: backup)
        outcome = FirstRunOutcome(entry: entry, backup: backup)
        if entry != .wait { autoBackup?.arm() }
        return outcome
    }
}
