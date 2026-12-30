import Foundation
import UIKit

@MainActor
public final class StorageGate {
    public static let shared = StorageGate()

    public private(set) var isOpen = false

    private let isReadable: @MainActor () -> Bool
    private var waiting: [@MainActor () -> Void] = []
    private var tokens: [NSObjectProtocol] = []

    public init(center: NotificationCenter = .default, isReadable: @escaping @MainActor () -> Bool = StorageGate.deviceWasUnlocked) {
        self.isReadable = isReadable
        guard !check() else { return }
        for name in [UIApplication.protectedDataDidBecomeAvailableNotification, UIApplication.willEnterForegroundNotification, UIApplication.didBecomeActiveNotification] {
            tokens.append(center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated { _ = self?.check() }
            })
        }
    }

    public func whenOpen(_ work: @escaping @MainActor () -> Void) {
        if check() { work() } else { waiting.append(work) }
    }

    @discardableResult
    public func check() -> Bool {
        if isOpen { return true }
        guard isReadable() else { return false }
        isOpen = true
        while !waiting.isEmpty { waiting.removeFirst()() }
        return true
    }

    public static func deviceWasUnlocked() -> Bool {
        UIApplication.shared.isProtectedDataAvailable || canWriteProtectedFile()
    }

    private static func canWriteProtectedFile() -> Bool {
        let probe = FileManager.default.temporaryDirectory.appendingPathComponent("storage-probe")
        do {
            try Data([1]).write(to: probe, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return try Data(contentsOf: probe) == Data([1])
        } catch {
            return false
        }
    }
}
