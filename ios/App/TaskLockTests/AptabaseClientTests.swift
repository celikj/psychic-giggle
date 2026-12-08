import Foundation
import XCTest
import TaskLockKit

/**
 * `AptabaseClient` against a transport that only records: the request is the
 * web SDK's, with exactly the properties the web SDK sent, and nothing about
 * the device beyond the locale.
 */
final class AptabaseClientTests: XCTestCase {
    private var transport: FakeCaptureTransport!
    private var clock: ManualClock!
    /// One entry per random number asked for.
    private var ids: [Int] = []
    private let config = AptabaseClient.Config(appKey: "A-EU-0000000000", isDebug: false, appVersion: "1.1.0", locale: "en-US")

    override func setUp() {
        super.setUp()
        clock = ManualClock()
        transport = FakeCaptureTransport()
        ids = []
    }

    /// Random numbers come out as `00000000`, `00000001`, …: the client asks for one per session.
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

        // The web SDK's system properties, and no others: no OS version, no build number, no device model.
        let system = body()["systemProps"] as? [String: Any] ?? [:]
        XCTAssertEqual(Set(system.keys), ["locale", "isDebug", "appVersion", "sdkVersion"])
        XCTAssertEqual(system["locale"] as? String, "en-US")
        XCTAssertEqual(system["isDebug"] as? Bool, false)
        XCTAssertEqual(system["appVersion"] as? String, "1.1.0")
        XCTAssertEqual(system["sdkVersion"] as? String, "tasklock-swift@1.0.0")

        // The app's properties go out as they are.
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
        // Exactly an hour after the last event is still the same session, as in the web SDK.
        clock.advance(minutes: 60)
        client.track(event: "c", props: [:])
        XCTAssertEqual(sessionIds(), Array(repeating: "179655840000000000", count: 3))
        XCTAssertEqual(ids.count, 1)

        // 3,601.2 seconds after that last event: a new session, stamped with that moment.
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
        // Nothing preferred: the app's locale stands in, in the same shape.
        XCTAssertEqual(AptabaseClient.preferredLocale([], current: "de_DE"), "de-de")
        XCTAssertEqual(AptabaseClient.preferredLocale([""], current: "fr_FR"), "fr-fr")
        // Aptabase refuses a locale of more than ten characters: a calendar suffix and further parts are left off.
        XCTAssertEqual(AptabaseClient.preferredLocale([], current: "ja_JP@calendar=japanese"), "ja-jp")
        XCTAssertEqual(AptabaseClient.preferredLocale(["en-US-posix-u-va-posix"], current: "en_US"), "en-us")
        // Over ten characters with a script and a region: the script goes, the region stays.
        XCTAssertEqual(AptabaseClient.preferredLocale(["es-Latn-419"], current: "en_US"), "es-419")
        XCTAssertEqual(AptabaseClient.preferredLocale(["sr-Latn-RS"], current: "en_US"), "sr-latn-rs")
        // A three-letter language with a script and a region is over ten too (review 6209114033, finding A): `yue-hk`, which Aptabase keeps, never `yue-hant`, which it stores as no locale.
        XCTAssertEqual(AptabaseClient.preferredLocale(["yue-Hant-HK"], current: "en_US"), "yue-hk")
        // A variant is not a region: the first two parts, as before.
        XCTAssertEqual(AptabaseClient.preferredLocale([], current: "en_US_POSIX"), "en-us")
        // Still too long: the language alone, itself cut to ten characters.
        XCTAssertEqual(AptabaseClient.preferredLocale(["abcdefghi-Latn-XYZ"], current: "en_US"), "abcdefghi")
        XCTAssertEqual(AptabaseClient.preferredLocale(["abcdefghijkl"], current: "en_US"), "abcdefghij")
        for tag in ["es-Latn-419", "yue-Hant-HK", "abcdefghi-Latn-XYZ", "zh-Hans-CN", "ja_JP@calendar=japanese", "abcdefghijkl"] {
            XCTAssertLessThanOrEqual(AptabaseClient.preferredLocale([tag], current: "en_US").count, 10, tag)
        }
    }

    func testTheUserAgentNamesTheDeviceToAptabasesServerAsTheWebViewsDid() throws {
        // Aptabase's server reads the system from the User-Agent by these keys, in this order (its `UserAgentParser`).
        let systems = [("ipad", "iPadOS"), ("iphone", "iOS"), ("ios", "iOS"), ("windows nt", "Windows"), ("mac os x", "macOS"), ("macos", "macOS"), ("macintosh", "macOS")]
        func system(of userAgent: String) -> String {
            systems.first { userAgent.lowercased().contains($0.0) }?.1 ?? ""
        }
        XCTAssertEqual(system(of: TelemetryDevice.phone.userAgent), "iOS")
        XCTAssertEqual(system(of: TelemetryDevice.tablet.userAgent), "iPadOS")
        XCTAssertEqual(system(of: TelemetryDevice.mac.userAgent), "macOS")
        let userAgents = [TelemetryDevice.phone.userAgent, TelemetryDevice.tablet.userAgent, TelemetryDevice.mac.userAgent]
        for userAgent in userAgents {
            // The web view wrote the OS version with underscores; none is sent.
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
