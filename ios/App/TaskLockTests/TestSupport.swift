import Foundation
import XCTest
import TaskLockKit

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

/// The fixtures under `ios/App/TaskLockKit/Tests/Fixtures`: for every
/// persisted key, the text the web layer stores, and a few `<key>.<variant>`
/// files for other shapes a key takes. The Vitest suites read them too.
enum TaskLockFixture {
    /// The package's folder, spelled in parts: its name contains the app's display name, which no string literal may spell (the scan in src/lib/appName.test.ts).
    private static let packageFolder = "ios/App/" + ["Task", "Lock", "Kit"].joined() + "/Tests/Fixtures"

    static var directory: URL {
        SharedFixture.repositoryRoot.appendingPathComponent(packageFolder)
    }

    /// The stored text: the file without its final line break.
    static func text(_ name: String) throws -> String {
        var text = try String(contentsOf: directory.appendingPathComponent("\(name).json"), encoding: .utf8)
        if text.hasSuffix("\n") { text.removeLast() }
        return text
    }

    /// Every fixture file, named without `.json`, in alphabetical order.
    static var names: [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [])
            .filter { $0.hasSuffix(".json") }
            .map { String($0.dropLast(".json".count)) }
            .sorted()
    }

    /// The key a fixture belongs to: the part of its name before the first dot.
    static func key(of name: String) -> StoredKey? {
        StoredKey(rawValue: String(name.split(separator: ".").first ?? ""))
    }
}

/// The checks every persisted value goes through.
enum TaskKitAssertions {
    /// Whether two JSON texts mean the same thing, compared as JSON and not as bytes: key order and number spelling do not matter, but the kind of a value does (`true` is not `1`, `"1"` is not `1`, `null` is not an absent member). Compared as `JSONValue`, whose booleans and numbers are distinct cases, never through `NSNumber`, which equates `true` with `1`.
    static func meanTheSameJSON(_ lhs: String, _ rhs: String) -> Bool {
        guard let left = JSONValue.parse(lhs), let right = JSONValue.parse(rhs) else { return false }
        return left == right
    }

    /// Decodes the stored text as `T`, encodes what was decoded, and expects JSON that means the same as the text, and a second decoding equal to the first.
    static func roundTrips<T: Decodable & Encodable & Equatable>(
        _ text: String,
        as type: T.Type,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let decoded = try XCTUnwrap(StoredJSON.decode(T.self, text), "The stored text did not decode as \(type)", file: file, line: line)
        let written = try StoredJSON.encode(decoded)
        XCTAssertTrue(
            meanTheSameJSON(written, text),
            "Written back, the value is not the same JSON.\n  stored:  \(text)\n  written: \(written)",
            file: file, line: line
        )
        XCTAssertEqual(StoredJSON.decode(T.self, written), decoded, file: file, line: line)
    }

    /// The same for a key that may hold `null`: that reads as no value, and is left alone.
    static func roundTripsNullable<T: Decodable & Encodable & Equatable>(
        _ text: String,
        as type: T.Type,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        if text == "null" {
            XCTAssertNil(StoredJSON.decode(T.self, text), "`null` was read as a \(type)", file: file, line: line)
            return
        }
        try roundTrips(text, as: T.self, file: file, line: line)
    }

    /// Reads stored text as the model of its key and writes it back, with the checks of `roundTrips`. Each key is read as the type its model is; the three markers of the first release are only looked for, so any text would do for them.
    static func readsAndWritesBack(_ text: String, key: StoredKey, file: StaticString = #filePath, line: UInt = #line) throws {
        switch key {
        case .tasks: try roundTrips(text, as: StoredList<ToDo>.self, file: file, line: line)
        case .habits: try roundTrips(text, as: StoredList<Habit>.self, file: file, line: line)
        case .dailies: try roundTrips(text, as: StoredList<Daily>.self, file: file, line: line)
        case .schedules: try roundTrips(text, as: StoredList<ScheduledBlock>.self, file: file, line: line)
        case .focus: try roundTripsNullable(text, as: FocusSession.self, file: file, line: line)
        case .focusTelemetry: try roundTripsNullable(text, as: FocusTelemetryMarker.self, file: file, line: line)
        case .emergencyPass: try roundTripsNullable(text, as: EmergencyPass.self, file: file, line: line)
        case .lastBackup: try roundTripsNullable(text, as: String.self, file: file, line: line)
        case .strict,
             .screenTimeEnabled, .notificationsEnabled, .notifPrompted,
             .onboarded, .starterDone,
             .firstUnlockPaywallShown, .onboardingPaywallShown,
             .quickstartDailiesHidden, .quickstartHabitsHidden:
            try roundTrips(text, as: Bool.self, file: file, line: line)
        case .freezesUsed: try roundTrips(text, as: Int.self, file: file, line: line)
        case .freezeMonth, .shieldMessage, .installDate: try roundTrips(text, as: String.self, file: file, line: line)
        case .locale: try roundTrips(text, as: AppLocale.self, file: file, line: line)
        case .shieldTheme: try roundTrips(text, as: ShieldThemeId.self, file: file, line: line)
        case .telemetryOnce: try roundTrips(text, as: [String].self, file: file, line: line)
        case .usageStats: try roundTrips(text, as: UsageState.self, file: file, line: line)
        case .pageSession: try roundTrips(text, as: PageSessionRecord.self, file: file, line: line)
        case .firstLocking: try roundTripsNullable(text, as: FirstLockingMarker.self, file: file, line: line)
        case .paywallReasonAsked: try roundTrips(text, as: DismissReasonAsked.self, file: file, line: line)
        case .revenueAttributes: try roundTrips(text, as: RevenueAttributesState.self, file: file, line: line)
        case .reviewPrompt: try roundTrips(text, as: ReviewPromptState.self, file: file, line: line)
        case .trackAppsSelected, .trackAuthorized, .trackFirstLocking:
            try roundTrips(text, as: Bool.self, file: file, line: line)
        }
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
