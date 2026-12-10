import Foundation

// The first run's backup check, natively from P3-06 (roadmap P3-06; ADR
// 0001, stage 4's "iCloud backup check" and row 14): what App.tsx's launch
// effect did on iOS until now, through the hidden web page. Once per process:
// whether a new install starts the onboarding, or is offered the backup the
// app's Documents directory holds, and what each answer does.
//
// `OnboardingFlow.firstRunEntry(onboarded:backup:)` stays the one rule of the
// entry; this feeds it and never restates it. The App target presents the
// question and the onboarding (`FirstRunLaunch`, in FirstRunLaunch.swift).

/// The check's answer at one moment.
public struct FirstRunOutcome: Equatable {
    public let entry: FirstRunEntry
    /// What the check found: `.pending` while the question is up; `.none` for an install that is onboarded already (nothing was looked for) or has no backup.
    public let backup: BackupCheck

    public init(entry: FirstRunEntry, backup: BackupCheck) {
        self.entry = entry
        self.backup = backup
    }
}

/// Runs the check once, and carries out the user's answer.
@MainActor
public final class FirstRunBackupCheck {
    /// `.wait` until `start()` runs.
    public private(set) var outcome = FirstRunOutcome(entry: .wait, backup: .pending)

    private let store: PersistedStore
    private let files: any BackupFiles
    private let autoBackup: AutoBackup?
    /// How the restore's three writes are carried out; nil is `BackupArchive.restore`. A test stands a failing one in.
    private let restoreBackup: ((BackupArchive.Backup) throws -> Void)?
    private var started = false
    private var onboarded = false
    /// The backup the question is about, while it is up.
    private var question: BackupArchive.Backup?

    /// - Parameters:
    ///   - autoBackup: Armed by this check once the entry has left `.wait` (see `AutoBackup.arm()`); nil for a check that only decides.
    public init(store: PersistedStore = .shared, files: any BackupFiles, autoBackup: AutoBackup? = nil, restore: ((BackupArchive.Backup) throws -> Void)? = nil) {
        self.store = store
        self.files = files
        self.autoBackup = autoBackup
        self.restoreBackup = restore
    }

    /// Once per process; nil the second time. An install that is onboarded already is home and sees nothing of it. Otherwise the automatic backup file is read: none, or one that is not a backup, means the onboarding (`.none`); a backup means the question (`.pending`, the entry `.wait`), and nothing may start before it is answered.
    public func start() -> FirstRunOutcome? {
        guard !started else { return nil }
        started = true
        onboarded = FirstRunFlags.read(.onboarded, in: store) == true
        if !onboarded, let found = files.readAutomaticBackup().flatMap(BackupArchive.parse) {
            question = found
            return settle(.pending)
        }
        return settle(.none)
    }

    /// Restore: the three keys are written as the file holds them (`BackupArchive.restore`), then `tl_onboarded` through `FirstRunFlags`, and the app is home with no onboarding (`.restored`), as the web layer after `reloadApp('backup_restore')`. A write that failed is `.restoreFailed`: the alert, then the onboarding.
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

    /// Not now (`.declined`): the onboarding.
    public func decline() -> FirstRunOutcome {
        guard question != nil else { return outcome }
        question = nil
        return settle(.declined)
    }

    /// The entry is the rule's, from the flag and the check's answer; once it has left `.wait` the automatic backup may be armed.
    private func settle(_ backup: BackupCheck) -> FirstRunOutcome {
        let entry = OnboardingFlow.firstRunEntry(onboarded: onboarded, backup: backup)
        outcome = FirstRunOutcome(entry: entry, backup: backup)
        if entry != .wait { autoBackup?.arm() }
        return outcome
    }
}
