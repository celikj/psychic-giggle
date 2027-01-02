import Foundation
import XCTest
@testable import TaskLockKit

@MainActor
final class AdMeasurementTests: XCTestCase {
    private final class FakeTransport: MessagingTransport, @unchecked Sendable {
        var requests: [URLRequest] = []
        var replies: [MessagingReply?] = []

        func send(_ request: URLRequest) async -> MessagingReply? {
            requests.append(request)
            return replies.isEmpty ? MessagingReply(status: 200, body: Data(#"{"code":200}"#.utf8)) : replies.removeFirst()
        }

        var forms: [[String: String]] {
            requests.map { request in
                var form = URLComponents()
                form.percentEncodedQuery = request.httpBody.flatMap { String(data: $0, encoding: .utf8) }
                return Dictionary(uniqueKeysWithValues: (form.queryItems ?? []).map { ($0.name, $0.value ?? "") })
            }
        }

        var events: [String] { forms.map { $0["event"] ?? ($0["product_id"] == nil ? "install" : "purchase") } }
    }

    private let suiteName = "test.tasklock.ads"
    private let key = "ABCDEFGH12345678ABCDEFGH12345678"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var transport: FakeTransport!
    private var permission = AdMeasurement.Permission.undecided
    private var posted: [AdConversion] = []
    private var postbackWorks = true
    private let installDay = Date(timeIntervalSince1970: 1_800_000_000)
    private var date = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        transport = FakeTransport()
        permission = .undecided
        posted = []
        postbackWorks = true
        date = installDay
        try installed(on: installDay)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func installed(on day: Date) throws {
        try store.setText(StoredJSON.encode(TelemetryBuckets.localDay(day)), forKey: StoredKey.installDate.rawKey, origin: .native)
    }

    private func makeMeasurement() throws -> AdMeasurement {
        let partner = try XCTUnwrap(AdPartnerClient(sdkKey: key, bundleId: "app.id", osVersion: "26.1", transport: transport))
        return AdMeasurement(
            partner: partner,
            defaults: defaults,
            store: store,
            permission: { [self] in permission },
            device: { AdDevice(advertisingId: "AD-ID", vendorId: "VENDOR-ID") },
            postback: { [self] conversion in
                if postbackWorks { posted.append(conversion) }
                return postbackWorks
            },
            now: { [self] in date }
        )
    }

    func testItIsOffWithoutAKey() {
        for unusable in [nil, "", "short", "with spaces in the key"] as [String?] {
            XCTAssertNil(AdPartnerClient(sdkKey: unusable, bundleId: "app.id", osVersion: "26.1", transport: transport))
        }
    }

    func testOnlyFourEventsExist() {
        XCTAssertEqual(AdConversion.allCases.map(\.rawValue), ["install", "setup_finished", "trial_started", "purchase"])
        XCTAssertEqual(AdConversion.allCases.map(\.postbackValue), [0, 1, 2, 3])
        XCTAssertEqual(AdConversion.allCases.map(\.coarse), [.low, .low, .medium, .high])
    }

    func testEveryRequestHoldsTheseFieldsAndNoOther() async throws {
        permission = .allowed
        let measurement = try makeMeasurement()
        await measurement.launched()
        for conversion in AdConversion.allCases { await measurement.reached(conversion) }
        XCTAssertEqual(transport.events, ["install", "setup_finished", "trial_started", "purchase"])
        let id = try XCTUnwrap(measurement.record?.installationId)
        XCTAssertNotNil(id.range(of: "^[0-9a-f]{32}$", options: .regularExpression))
        let common = [
            "api_key": key, "analytics_installation_id": id, "advertising_id": "AD-ID", "developer_device_id": "VENDOR-ID",
            "bundle_id": "app.id", "platform": "ios", "os_version": "26.1", "sdk_version": "server",
        ]
        XCTAssertEqual(transport.forms[0], common)
        for (index, event) in ["setup_finished", "trial_started", "purchase"].enumerated() {
            XCTAssertEqual(transport.forms[index + 1], common.merging(["event": event, "tracking_status": "3"]) { _, new in new })
        }
        for form in transport.forms {
            XCTAssertTrue(Set(form.keys).isSubset(of: AdPartnerClient.allowedFields))
        }
        XCTAssertTrue(transport.requests.allSatisfy { $0.url == AdPartnerClient.endpoint && $0.httpMethod == "POST" })
    }

    private func yearly() throws -> AdPurchase {
        try XCTUnwrap(AdPurchase(productId: "premium.yearly", price: Decimal(string: "39.99")!, currency: "USD", sandbox: false))
    }

    func testAPurchaseGoesOutOnceWithItsProductAndPrice() async throws {
        permission = .allowed
        let measurement = try makeMeasurement()
        await measurement.launched()
        await measurement.reached(.purchase, buying: try yearly())
        await measurement.reached(.purchase, buying: try yearly())
        XCTAssertEqual(transport.requests.map(\.url), [AdPartnerClient.endpoint, AdPartnerClient.purchaseEndpoint])
        let id = try XCTUnwrap(measurement.record?.installationId)
        XCTAssertEqual(transport.forms[1], [
            "api_key": key, "analytics_installation_id": id, "advertising_id": "AD-ID", "developer_device_id": "VENDOR-ID",
            "bundle_id": "app.id", "platform": "ios", "os_version": "26.1", "sdk_version": "server", "tracking_status": "3",
            "product_id": "premium.yearly", "price": "39.99", "currency": "USD", "quantity": "1",
        ])
        XCTAssertTrue(Set(transport.forms[1].keys).isSubset(of: AdPartnerClient.allowedFields))
    }

    func testATrialSendsNoPriceUntilItIsPaid() async throws {
        permission = .allowed
        let measurement = try makeMeasurement()
        await measurement.launched()
        await measurement.reached(.trialStarted, buying: try yearly())
        XCTAssertEqual(transport.events, ["install", "trial_started"])
        XCTAssertNil(transport.forms[1]["price"])
        let relaunched = try makeMeasurement()
        await relaunched.trialBecamePaid()
        XCTAssertEqual(transport.events, ["install", "trial_started", "purchase"])
        XCTAssertEqual(transport.forms[2]["price"], "39.99")
    }

    func testAPriceStaysOnTheDeviceWithoutPermission() async throws {
        permission = .refused
        let measurement = try makeMeasurement()
        await measurement.launched()
        await measurement.reached(.purchase, buying: try yearly())
        XCTAssertTrue(transport.requests.isEmpty)
    }

    func testOnlyARealPurchaseHasAPrice() {
        XCTAssertNil(AdPurchase(productId: "premium.yearly", price: 39.99, currency: "USD", sandbox: true))
        XCTAssertNil(AdPurchase(productId: "premium.yearly", price: 0, currency: "USD", sandbox: false))
        XCTAssertNil(AdPurchase(productId: "premium.yearly", price: 39.99, currency: nil, sandbox: false))
        XCTAssertNil(AdPurchase(productId: "", price: 39.99, currency: "USD", sandbox: false))
        XCTAssertEqual(AdPurchase(productId: "premium.life", price: Decimal(string: "8999.99")!, currency: "TRY", sandbox: false)?.price, "8999.99")
    }

    func testARecordFromAnEarlierVersionIsKept() async throws {
        let old = #"{"newcomer":true,"installationId":"0123456789abcdef0123456789abcdef","reached":["install"],"posted":"install","sent":["install"]}"#
        defaults.set(Data(old.utf8), forKey: AdMeasurement.defaultsKey)
        permission = .allowed
        let measurement = try makeMeasurement()
        await measurement.launched()
        await measurement.reached(.purchase, buying: try yearly())
        XCTAssertEqual(transport.events, ["purchase"])
        XCTAssertEqual(transport.forms[0]["analytics_installation_id"], "0123456789abcdef0123456789abcdef")
    }

    func testNothingLeavesTheDeviceWithoutPermission() async throws {
        for refused in [AdMeasurement.Permission.undecided, .refused] {
            permission = refused
            let measurement = try makeMeasurement()
            await measurement.launched()
            for conversion in AdConversion.allCases { await measurement.reached(conversion) }
            XCTAssertTrue(transport.requests.isEmpty)
        }
        XCTAssertEqual(posted, [.install, .setupFinished, .trialStarted, .purchase])
    }

    func testAPermissionGivenLaterSendsWhatWasReachedOnce() async throws {
        let measurement = try makeMeasurement()
        await measurement.launched()
        await measurement.reached(.setupFinished)
        permission = .allowed
        await measurement.deliver()
        await measurement.deliver()
        await measurement.reached(.setupFinished)
        XCTAssertEqual(transport.events, ["install", "setup_finished"])
        let relaunched = try makeMeasurement()
        await relaunched.launched()
        XCTAssertEqual(transport.events, ["install", "setup_finished"])
    }

    func testAPermissionTakenBackStopsTheSending() async throws {
        permission = .allowed
        let measurement = try makeMeasurement()
        await measurement.launched()
        permission = .refused
        await measurement.reached(.purchase)
        XCTAssertEqual(transport.events, ["install"])
    }

    func testAFailedRequestIsSentAgainAndHoldsBackTheNext() async throws {
        permission = .allowed
        let measurement = try makeMeasurement()
        transport.replies = [nil, MessagingReply(status: 500), MessagingReply(status: 200, body: Data(#"{"code":401}"#.utf8))]
        await measurement.launched()
        await measurement.reached(.setupFinished)
        await measurement.deliver()
        XCTAssertEqual(transport.events, ["install", "install", "install"])
        await measurement.deliver()
        XCTAssertEqual(transport.events.suffix(2), ["install", "setup_finished"])
    }

    func testThePostbackOnlyMovesForwardAndIsRetried() async throws {
        let measurement = try makeMeasurement()
        postbackWorks = false
        await measurement.launched()
        postbackWorks = true
        await measurement.deliver()
        await measurement.reached(.purchase)
        await measurement.reached(.trialStarted)
        await measurement.deliver()
        XCTAssertEqual(posted, [.install, .purchase])
    }

    func testAnInstallFromBeforeIsNeitherCountedNorAsked() async throws {
        date = installDay.addingTimeInterval(24 * 60 * 60)
        permission = .allowed
        let measurement = try makeMeasurement()
        await measurement.launched()
        await measurement.reached(.purchase)
        XCTAssertTrue(transport.requests.isEmpty)
        XCTAssertTrue(posted.isEmpty)
        permission = .undecided
        XCTAssertFalse(measurement.wantsToAsk)
    }

    func testATrialThatBecomesPaidIsAPurchaseOnlyWhenThisInstallStartedIt() async throws {
        let measurement = try makeMeasurement()
        await measurement.launched()
        await measurement.trialBecamePaid()
        XCTAssertEqual(posted, [.install])
        await measurement.reached(.trialStarted)
        await measurement.trialBecamePaid()
        await measurement.trialBecamePaid()
        XCTAssertEqual(posted, [.install, .trialStarted, .purchase])
    }

    func testItAsksFromTheFirstLaunchWithinAWeekAndNeverTwice() async throws {
        let measurement = try makeMeasurement()
        XCTAssertFalse(measurement.wantsToAsk)
        await measurement.launched()
        XCTAssertTrue(measurement.wantsToAsk)
        date = installDay.addingTimeInterval(7 * 24 * 60 * 60)
        XCTAssertTrue(measurement.wantsToAsk)
        date = installDay.addingTimeInterval(9 * 24 * 60 * 60)
        XCTAssertFalse(measurement.wantsToAsk)
        date = installDay
        permission = .refused
        XCTAssertFalse(measurement.wantsToAsk)
        permission = .allowed
        XCTAssertFalse(measurement.wantsToAsk)
    }

    func testADeviceWithoutAnAdvertisingIdIsNotADevice() {
        XCTAssertNil(AdDevice(advertisingId: AdDevice.noAdvertisingId, vendorId: "VENDOR-ID"))
        XCTAssertNil(AdDevice(advertisingId: "AD-ID", vendorId: nil))
    }
}
