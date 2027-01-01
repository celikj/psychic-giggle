import Foundation
import TaskLockKit
import UIKit
import UniformTypeIdentifiers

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

@MainActor
enum SettingsBackup {
    private struct Refused: Error {}

    static func share(_ text: String, fileName: String) async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        try text.write(to: url, atomically: true, encoding: .utf8)
        let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        Haptic.light()
        if let popover = sheet.popoverPresentationController {
            if let row = ShareAnchor.view, row.window != nil {
                popover.sourceView = row
                popover.sourceRect = row.bounds
            } else if let view = NativeRouter.shell?.view {
                popover.sourceView = view
                popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
                popover.permittedArrowDirections = []
            }
        }
        let shown = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            var answered = false
            let answer: @MainActor (Bool) -> Void = { shown in
                guard !answered else { return }
                answered = true
                continuation.resume(returning: shown)
            }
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

    static func pick() async throws -> String? {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.json], asCopy: true)
        picker.modalPresentationStyle = .formSheet
        return try await withCheckedThrowingContinuation { continuation in
            let delegate = BackupPickerDelegate(continuation)
            picker.delegate = delegate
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
