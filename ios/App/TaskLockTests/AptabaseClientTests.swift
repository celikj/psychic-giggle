import Foundation
import XCTest
import TaskLockKit

final class AptabaseClientTests: XCTestCase {
    private var transport: FakeCaptureTransport!
    private var clock: ManualClock!
    private var ids: [Int] = []
    private let config = AptabaseClient.Config(appKey: "A-EU-0000000000", isDebug: false, appVersion: "1.1.0", locale: "en-US")

    override func setUp() {
        super.setUp()
        clock = ManualClock()
        transport = FakeCaptureTransport()
        ids = []
    }

    private func makeClient(_ config: AptabaseClient.Config? = nil) -> AptabaseClient? {
        AptabaseClient(
            config: config ?? self.config,
            transport: transport,
            now: { [self] in clock.now },
            makeId: { [self] in
                ids.append(ids.count)
                return String(format: "%08d", ids.count - 1)
            }
        )
    }

    private func body(_ index: Int = 0) -> [String: Any] {
        transport.requests[index].json
    }

    private func sessionIds() -> [String?] {
        transport.requests.map { $0.json["sessionId"] as? String }
    }

    func testAnEventIsTheWebRequestWithTheWebSdksOwnPropertiesAndNothingMore() throws {
        let client = try XCTUnwrap(makeClient())
        client.track(event: "onboarding_started", props: ["step": "goal", "count": 2, "flag": true])
        let request = try XCTUnwrap(transport.requests.first)
        XCTAssertEqual(request.url.absoluteString, "https://eu.aptabase.com/api/v0/event")
        XCTAssertEqual(request.headers, [
            "Content-Type": "application/json", "App-Key": "A-EU-0000000000", "User-Agent": TelemetryDevice.phone.userAgent,
        ])
        XCTAssertEqual(Set(body().keys), ["timestamp", "sessionId", "eventName", "systemProps", "props"])
        XCTAssertEqual(body()["timestamp"] as? String, "2026-12-06T12:00:00.000Z")
        XCTAssertEqual(body()["sessionId"] as? String, "179655840000000000")
        XCTAssertEqual(body()["eventName"] as? String, "onboarding_started")

        let system = body()["systemProps"] as? [String: Any] ?? [:]
        XCTAssertEqual(Set(system.keys), ["locale", "isDebug", "appVersion", "sdkVersion"])
        XCTAssertEqual(system["locale"] as? String, "en-US")
        XCTAssertEqual(system["isDebug"] as? Bool, false)
        XCTAssertEqual(system["appVersion"] as? String, "1.1.0")
        XCTAssertEqual(system["sdkVersion"] as? String, "tasklock-swift@1.0.0")

        let props = body()["props"] as? [String: Any] ?? [:]
        XCTAssertEqual(Set(props.keys), ["step", "count", "flag"])
        XCTAssertEqual(props["step"] as? String, "goal")
        XCTAssertEqual(props["count"] as? Double, 2)
        XCTAssertEqual(props["flag"] as? Bool, true)
    }

    func testTheDebugFlagAndTheVersionGoOutAsGiven() throws {
        let client = try XCTUnwrap(makeClient(AptabaseClient.Config(appKey: "A-EU-0000000000", isDebug: true, appVersion: "9.9.9", locale: "tr")))
        client.track(event: "addTask", props: [:])
        let system = body()["systemProps"] as? [String: Any] ?? [:]
        XCTAssertEqual(system["locale"] as? String, "tr")
        XCTAssertEqual(system["isDebug"] as? Bool, true)
        XCTAssertEqual(system["appVersion"] as? String, "9.9.9")
    }

    func testEachKnownRegionHasItsServerAndAnyOtherKeyMeansOff() throws {
        let us = try XCTUnwrap(makeClient(AptabaseClient.Config(appKey: "A-US-0000000000", isDebug: false, appVersion: "1.1.0", locale: "en")))
        us.track(event: "addTask", props: [:])
        XCTAssertEqual(transport.requests.first?.url.absoluteString, "https://us.aptabase.com/api/v0/event")
        for key in ["A-XX-0000000000", "A-0000000000", "A-0000000000-EU", "A-EU-0000000000-extra", "", "YOUR_APTABASE_APP_KEY"] {
            XCTAssertNil(makeClient(AptabaseClient.Config(appKey: key, isDebug: false, appVersion: "1.1.0", locale: "en")), key)
        }
    }

    func testEventsShareOneSessionUntilMoreThanAnHourPassesWithoutOne() throws {
        let client = try XCTUnwrap(makeClient())
        client.track(event: "a", props: [:])
        clock.advance(minutes: 59)
        client.track(event: "b", props: [:])
        clock.advance(minutes: 60)
        client.track(event: "c", props: [:])
        XCTAssertEqual(sessionIds(), Array(repeating: "179655840000000000", count: 3))
        XCTAssertEqual(ids.count, 1)

        clock.advance(minutes: 60.02)
        client.track(event: "d", props: [:])
        XCTAssertEqual(sessionIds().last, "179656914100000001")
        XCTAssertEqual(ids.count, 2)
    }

    func testTheLocaleIsTheUsersFirstPreferredLanguageInTheFormAptabaseKeeps() {
        XCTAssertEqual(AptabaseClient.preferredLocale(["tr-TR", "en-GB"], current: "en_US"), "tr-tr")
        XCTAssertEqual(AptabaseClient.preferredLocale(["zh-Hans-CN"], current: "en_US"), "zh-hans-cn")
        XCTAssertEqual(AptabaseClient.preferredLocale(["nl_NL"], current: "en_US"), "nl-nl")
        XCTAssertEqual(AptabaseClient.preferredLocale(["ru"], current: "en_US"), "ru")
        XCTAssertEqual(AptabaseClient.preferredLocale([], current: "de_DE"), "de-de")
        XCTAssertEqual(AptabaseClient.preferredLocale([""], current: "fr_FR"), "fr-fr")
        XCTAssertEqual(AptabaseClient.preferredLocale([], current: "ja_JP@calendar=japanese"), "ja-jp")
        XCTAssertEqual(AptabaseClient.preferredLocale(["en-US-posix-u-va-posix"], current: "en_US"), "en-us")
        XCTAssertEqual(AptabaseClient.preferredLocale(["es-Latn-419"], current: "en_US"), "es-419")
        XCTAssertEqual(AptabaseClient.preferredLocale(["sr-Latn-RS"], current: "en_US"), "sr-latn-rs")
        XCTAssertEqual(AptabaseClient.preferredLocale(["yue-Hant-HK"], current: "en_US"), "yue-hk")
        XCTAssertEqual(AptabaseClient.preferredLocale([], current: "en_US_POSIX"), "en-us")
        XCTAssertEqual(AptabaseClient.preferredLocale(["abcdefghi-Latn-XYZ"], current: "en_US"), "abcdefghi")
        XCTAssertEqual(AptabaseClient.preferredLocale(["abcdefghijkl"], current: "en_US"), "abcdefghij")
        for tag in ["es-Latn-419", "yue-Hant-HK", "abcdefghi-Latn-XYZ", "zh-Hans-CN", "ja_JP@calendar=japanese", "abcdefghijkl"] {
            XCTAssertLessThanOrEqual(AptabaseClient.preferredLocale([tag], current: "en_US").count, 10, tag)
        }
    }

    func testTheUserAgentNamesTheDeviceToAptabasesServer() throws {
        let systems = [("ipad", "iPadOS"), ("iphone", "iOS"), ("ios", "iOS"), ("windows nt", "Windows"), ("mac os x", "macOS"), ("macos", "macOS"), ("macintosh", "macOS")]
        func system(of userAgent: String) -> String {
            systems.first { userAgent.lowercased().contains($0.0) }?.1 ?? ""
        }
        XCTAssertEqual(system(of: TelemetryDevice.phone.userAgent), "iOS")
        XCTAssertEqual(system(of: TelemetryDevice.tablet.userAgent), "iPadOS")
        XCTAssertEqual(system(of: TelemetryDevice.mac.userAgent), "macOS")
        let userAgents = [TelemetryDevice.phone.userAgent, TelemetryDevice.tablet.userAgent, TelemetryDevice.mac.userAgent]
        for userAgent in userAgents {
            XCTAssertFalse(userAgent.contains("_"), userAgent)
        }

        for device in [TelemetryDevice.phone, .tablet, .mac] {
            let client = try XCTUnwrap(makeClient(AptabaseClient.Config(
                appKey: "A-EU-0000000000", isDebug: false, appVersion: "1.1.0", locale: "en-US", device: device
            )))
            client.track(event: "appLaunched", props: [:])
            XCTAssertEqual(transport.requests.last?.headers["User-Agent"], device.userAgent)
        }
    }

    func testItKeepsNoPerson() throws {
        let client = try XCTUnwrap(makeClient())
        XCTAssertEqual(client.identify(id: "$RCAnonymousID:0123456789abcdef0123456789abcdef"), .none)
        client.setPersonProperties(["plan": "free"], once: false)
        XCTAssertTrue(transport.requests.isEmpty)
    }
}
