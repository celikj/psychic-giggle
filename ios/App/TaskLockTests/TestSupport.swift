import Foundation
import XCTest

/// The fixtures under `src/lib/__fixtures__/`, which the Vitest suites read
/// as well: both test layers decode the same bytes (ADR 0001, section 8).
/// The repository is located from this file's own path, known at compile
/// time, so nothing is copied into the test bundle.
enum SharedFixture {
    static let repositoryRoot: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    static func data(named name: String) throws -> Data {
        try Data(contentsOf: repositoryRoot.appendingPathComponent("src/lib/__fixtures__/\(name)"))
    }
}

/// For tests that go through the App Group store the shared code uses. A
/// simulator does not check the group's entitlement. The keys the shared code
/// owns are removed before and after every test, so nothing carries over from
/// one test to the next, or out of the suite.
class AppGroupTestCase: XCTestCase {
    private static let sharedKeys = [
        BlockedAttempts.storageKey,
        WidgetCompletionQueue.storageKey,
        ShieldSnapshot.storageKey,
        TaskLockShared.widgetStateKey,
        TaskLockShared.pendingTimedDatesKey,
    ]

    override func setUp() {
        super.setUp()
        AppGroupTestCase.clearSharedKeys()
    }

    override func tearDown() {
        AppGroupTestCase.clearSharedKeys()
        super.tearDown()
    }

    private static func clearSharedKeys() {
        guard let store = TaskLockShared.defaults else { return }
        for key in sharedKeys { store.removeObject(forKey: key) }
    }
}
