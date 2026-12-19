import Foundation
import TaskLockKit
import UIKit
import UniformTypeIdentifiers

// The backup files on disk, and the two system sheets the Settings tab uses
// (roadmap P3-06). `LocalBackupFiles` answers the kit's `BackupFiles` over the
// app's Documents directory, where the web layer's Filesystem plugin wrote the
// automatic backup; `SettingsBackup` hands the exported file to the share
// sheet and reads the file the document picker brings back. Both sheets go
// through `NativeRouter`, as every cover does, so nothing else presents over
// them and the web layer's rules about a cover being up hold.

/// `tasklock_auto_backup.json` in Documents (iCloud Drive keeps a copy when the setting is on), written in two steps: the temporary file, then moved over the old one in one step.
final class LocalBackupFiles: BackupFiles {
    private let fileManager = FileManager.default
    private let directory: URL

    init(directory: URL? = nil) {
        self.directory = directory ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private var automatic: URL { directory.appendingPathComponent(BackupArchive.automaticFileName) }
    private var temporary: URL { directory.appendingPathComponent(BackupArchive.automaticFileName + ".tmp") }

    func readAutomaticBackup() -> String? {
        try? String(contentsOf: automatic, encoding: .utf8)
    }

    func writeAutomaticBackupTemporarily(_ text: String) throws {
        try text.write(to: temporary, atomically: true, encoding: .utf8)
    }

    func installAutomaticBackup() throws {
        if fileManager.fileExists(atPath: automatic.path) {
            _ = try fileManager.replaceItemAt(automatic, withItemAt: temporary)
        } else {
            try fileManager.moveItem(at: temporary, to: automatic)
        }
    }
}

/// The Settings tab's export and import (`shareBackup`, `pickAndRestoreBackup`).
@MainActor
enum SettingsBackup {
    private struct Refused: Error {}

    /// The file, in the cache directory as the web layer wrote it, handed to the share sheet; answers when the sheet is gone. Throws when the sheet could not be shown.
    static func share(_ text: String, fileName: String) async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        try text.write(to: url, atomically: true, encoding: .utf8)
        let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        // A light tap as the share sheet opens (P3-18).
        Haptic.light()
        // On iPad the sheet is a popover and needs its anchor before it is presented.
        if let popover = sheet.popoverPresentationController, let view = NativeRouter.shell?.view {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        }
        let shown = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            var answered = false
            let answer: @MainActor (Bool) -> Void = { shown in
                guard !answered else { return }
                answered = true
                continuation.resume(returning: shown)
            }
            // Called when the sheet is dismissed, whatever way (UIKit, on the main thread).
            sheet.completionWithItemsHandler = { _, _, _, _ in
                MainActor.assumeIsolated {
                    NativeRouter.didDismiss(sheet)
                    answer(true)
                }
            }
            NativeRouter.present(sheet, from: NativeRouter.shell) { shown in
                if !shown { answer(false) }
            }
        }
        if !shown { throw Refused() }
    }

    /// A JSON file, read as a copy; nil when nothing was picked. Throws when the picker could not be shown.
    static func pick() async throws -> String? {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.json], asCopy: true)
        picker.modalPresentationStyle = .formSheet
        return try await withCheckedThrowingContinuation { continuation in
            let delegate = BackupPickerDelegate(continuation)
            picker.delegate = delegate
            // The picker holds its delegate weakly.
            BackupPickerDelegate.kept = delegate
            NativeRouter.present(picker, from: NativeRouter.shell) { shown in
                if !shown {
                    BackupPickerDelegate.kept = nil
                    continuation.resume(throwing: Refused())
                }
            }
        }
    }
}

/// The document picker's delegate: the picked file's text, then the picker gone and the router told, then the one answer. UIKit calls it on the main thread; the router is told through `assumeIsolated`.
private final class BackupPickerDelegate: NSObject, UIDocumentPickerDelegate {
    static var kept: BackupPickerDelegate?

    private let continuation: CheckedContinuation<String?, Error>
    private var finished = false

    init(_ continuation: CheckedContinuation<String?, Error>) {
        self.continuation = continuation
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        let text = urls.first.flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        finish(controller, returning: text)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        finish(controller, returning: nil)
    }

    private func finish(_ picker: UIDocumentPickerViewController, returning text: String?) {
        guard !finished else { return }
        finished = true
        let done = {
            MainActor.assumeIsolated { NativeRouter.didDismiss(picker) }
            BackupPickerDelegate.kept = nil
            self.continuation.resume(returning: text)
        }
        if picker.presentingViewController != nil {
            picker.dismiss(animated: true, completion: done)
        } else {
            done()
        }
    }
}
