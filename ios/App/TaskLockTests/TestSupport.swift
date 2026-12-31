import Foundation
import XCTest
import TaskLockKit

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

enum TaskLockFixture {
    private static let packageFolder = "ios/App/" + ["Task", "Lock", "Kit"].joined() + "/Tests/Fixtures"

    static var directory: URL {
        SharedFixture.repositoryRoot.appendingPathComponent(packageFolder)
    }

    static func text(_ name: String) throws -> String {
        var text = try String(contentsOf: directory.appendingPathComponent("\(name).json"), encoding: .utf8)
        if text.hasSuffix("\n") { text.removeLast() }
        return text
    }

    static var names: [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [])
            .filter { $0.hasSuffix(".json") }
            .map { String($0.dropLast(".json".count)) }
            .sorted()
    }

    static func key(of name: String) -> StoredKey? {
        StoredKey(rawValue: String(name.split(separator: ".").first ?? ""))
    }
}

enum TaskKitAssertions {
    static func meanTheSameJSON(_ lhs: String, _ rhs: String) -> Bool {
        guard let left = JSONValue.parse(lhs), let right = JSONValue.parse(rhs) else { return false }
        return left == right
    }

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
        case .appearance: try roundTrips(text, as: AppearanceChoice.self, file: file, line: line)
        case .notificationPrefs: try roundTrips(text, as: NotificationPreferences.self, file: file, line: line)
        case .waitingRoom: try roundTrips(text, as: WaitingRoomSettings.self, file: file, line: line)
        case .sleep: try roundTrips(text, as: SleepSettings.self, file: file, line: line)
        case .earlyStops: try roundTrips(text, as: EarlyStops.self, file: file, line: line)
        case .calendar: try roundTrips(text, as: CalendarSettings.self, file: file, line: line)
        case .milestones: try roundTrips(text, as: [String: String].self, file: file, line: line)
        case .peekHat: try roundTrips(text, as: HatSettings.self, file: file, line: line)
        case .uninstallLock: try roundTrips(text, as: Bool.self, file: file, line: line)
        case .telemetryOnce: try roundTrips(text, as: [JSONValue].self, file: file, line: line)
        case .usageStats: try roundTrips(text, as: UsageState.self, file: file, line: line)
        case .pageSession: try roundTrips(text, as: PageSessionRecord.self, file: file, line: line)
        case .firstLocking: try roundTripsNullable(text, as: FirstLockingMarker.self, file: file, line: line)
        case .paywallReasonAsked: try roundTrips(text, as: DismissReasonAsked.self, file: file, line: line)
        case .revenueAttributes: try roundTrips(text, as: RevenueAttributesState.self, file: file, line: line)
        case .reviewPrompt: try roundTrips(text, as: ReviewPromptState.self, file: file, line: line)
        case .paywallGroup: try roundTrips(text, as: AccessRecord.self, file: file, line: line)
        case .trialReminder:
            let record = try XCTUnwrap(TrialReminder.Record.parse(text), "The stored text did not read as a reminder record", file: file, line: line)
            XCTAssertEqual(record.encoded, text, "Written back, the record is not the same text.", file: file, line: line)
        case .trialReminderLead:
            try roundTrips(text, as: Int.self, file: file, line: line)
            XCTAssertTrue(TrialReminderLead.choices.contains(try XCTUnwrap(StoredJSON.decode(Int.self, text), file: file, line: line)), file: file, line: line)
        case .day7ReportShown:
            try roundTrips(text, as: Bool.self, file: file, line: line)
            XCTAssertEqual(try XCTUnwrap(StoredJSON.decode(Bool.self, text), file: file, line: line), true, file: file, line: line)
        case .ipadTipDismissed:
            try roundTrips(text, as: Bool.self, file: file, line: line)
            XCTAssertEqual(try XCTUnwrap(StoredJSON.decode(Bool.self, text), file: file, line: line), true, file: file, line: line)
        case .reminderOfferClosed:
            try roundTrips(text, as: Bool.self, file: file, line: line)
            XCTAssertEqual(try XCTUnwrap(StoredJSON.decode(Bool.self, text), file: file, line: line), true, file: file, line: line)
        case .streakIntroShown:
            try roundTrips(text, as: Bool.self, file: file, line: line)
            XCTAssertEqual(try XCTUnwrap(StoredJSON.decode(Bool.self, text), file: file, line: line), true, file: file, line: line)
        case .onboardingProgress:
            try roundTripsNullable(text, as: OnboardingProgress.self, file: file, line: line)
        case .trackAppsSelected, .trackAuthorized, .trackFirstLocking:
            try roundTrips(text, as: Bool.self, file: file, line: line)
        }
    }
}

class AppGroupTestCase: XCTestCase {
    private static let sharedKeys = [
        BlockedAttempts.storageKey,
        WidgetCompletionQueue.storageKey,
        ShieldSnapshot.storageKey,
        TaskLockShared.widgetStateKey,
        TaskLockShared.pendingTimedDatesKey,
        TaskLockShared.accessEndKey,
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

final class ManualClock: @unchecked Sendable {
    var now = Date(timeIntervalSince1970: 1_796_558_400)

    func advance(minutes: Double) {
        now = now.addingTimeInterval(minutes * 60)
    }

    func advance(days: Double) {
        advance(minutes: days * 24 * 60)
    }
}

final class FakeCaptureTransport: CaptureTransport, @unchecked Sendable {
    enum Reply {
        case status(Int)
        case noResponse
    }

    var replies: [Reply] = []
    var holdsBack = false
    private var held: [(request: CaptureRequest, completion: (Result<Int, Error>) -> Void)] = []

    var requests: [CaptureRequest] = []

    var events: [(event: String, properties: [String: Any], distinctId: String, timestamp: String?)] {
        requests.map { request in
            let json = request.json
            return (
                json["event"] as? String ?? "",
                json["properties"] as? [String: Any] ?? [:],
                json["distinct_id"] as? String ?? "",
                json["timestamp"] as? String
            )
        }
    }

    var inFlight: Int { held.count }

    func send(_ request: CaptureRequest, completion: @escaping (Result<Int, Error>) -> Void) {
        requests.append(request)
        if holdsBack {
            held.append((request, completion))
        } else {
            completion(reply())
        }
    }

    func answerNext() {
        guard !held.isEmpty else { return }
        held.removeFirst().completion(reply())
    }

    func answerAll() {
        while !held.isEmpty { answerNext() }
    }

    private func reply() -> Result<Int, Error> {
        switch replies.isEmpty ? .status(200) : replies.removeFirst() {
        case .status(let code): return .success(code)
        case .noResponse: return .failure(URLError(.notConnectedToInternet))
        }
    }
}

final class RecordingTelemetrySink: TelemetrySink, @unchecked Sendable {
    let name: String
    var canStart = true
    var starts: [Telemetry.Config] = []
    var events: [(event: String, props: [String: TelemetryProp])] = []
    var identifications: [String] = []
    var person: [(props: [String: String], once: Bool)] = []

    init(name: String = "aptabase") {
        self.name = name
    }

    func start(_ config: Telemetry.Config) -> Bool {
        starts.append(config)
        return canStart
    }

    func track(event: String, props: [String: TelemetryProp]) {
        events.append((event, props))
    }

    @discardableResult
    func identify(id: String) -> TelemetryIdentity.Action {
        identifications.append(id)
        return .identify(id: id)
    }

    func setPersonProperties(_ props: [String: String], once: Bool) {
        person.append((props, once))
    }
}

enum TelemetryTestIds {
    static func revenueCat(_ number: Int) -> String {
        String(format: "$RCAnonymousID:%032d", number)
    }
}

enum SharedJSON {
    static func string(_ value: JSONValue?) -> String? {
        if case .string(let text)? = value { return text }
        return nil
    }

    static func number(_ value: JSONValue?) -> Double? {
        if case .number(let n)? = value { return n }
        return nil
    }

    static func bool(_ value: JSONValue?) -> Bool? {
        if case .bool(let b)? = value { return b }
        return nil
    }

    static func object(_ value: JSONValue?) -> [String: JSONValue] {
        if case .object(let members)? = value { return members }
        return [:]
    }

    static func array(_ value: JSONValue?) -> [JSONValue] {
        if case .array(let values)? = value { return values }
        return []
    }

    static func fixture(named name: String) throws -> [String: JSONValue] {
        let text = String(decoding: try SharedFixture.data(named: name), as: UTF8.self)
        return object(try XCTUnwrap(JSONValue.parse(text), "\(name) is not JSON"))
    }

    static func telemetry(store: PersistedStore, clock: ManualClock, transport: FakeCaptureTransport, sink: RecordingTelemetrySink) -> Telemetry {
        let telemetry = Telemetry(store: store, makeTransport: { transport }, now: { clock.now })
        telemetry.attach(sink)
        XCTAssertTrue(telemetry.configure(Telemetry.Config(
            aptabaseKey: "A-0000000000", isDebug: false, appVersion: "1.1.0", postHogKey: "",
            context: TelemetryContext(build: "42", iosMajor: "26", distribution: .appStore)
        )))
        telemetry.processLaunched(inForeground: true)
        sink.events = []
        return telemetry
    }
}
