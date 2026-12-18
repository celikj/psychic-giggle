import Foundation
import XCTest
import TaskLockKit

/**
 * `PostHogClient` against a transport that only records: what leaves the
 * device, which is PostHog's documented capture API and nothing a project
 * setting could add; the identity rules of `docs/telemetry.md`; and that a
 * failed request is retried once, in order, and then let go.
 */
final class PostHogClientTests: XCTestCase {
    private let suiteName = "test.tasklock.posthog-identity"
    private var defaults: UserDefaults!
    private var clock: ManualClock!
    private var transport: FakeCaptureTransport!
    /// The retries a test has to run itself.
    private var retries: [(delay: TimeInterval, run: () -> Void)] = []
    private var idCount = 0

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
        clock = ManualClock()
        transport = FakeCaptureTransport()
        retries = []
        idCount = 0
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    /// Random ids come out as `id-1`, `id-2`, …: `id-1` is the anonymous id the client starts with.
    private func makeClient(persist: Bool = false, osVersion: String = "26", device: TelemetryDevice = .phone) -> PostHogClient {
        let clock = self.clock!
        let transport = self.transport!
        return PostHogClient(
            config: PostHogClient.Config(apiKey: "phc_test_0001", osVersion: osVersion, device: device),
            defaults: persist ? defaults : nil,
            transport: transport,
            now: { clock.now },
            makeId: { [self] in
                idCount += 1
                return "id-\(idCount)"
            },
            makeSessionId: { [self] _ in
                idCount += 1
                return "id-\(idCount)"
            },
            after: { [self] delay, run in retries.append((delay, run)) }
        )
    }

    private func properties(_ index: Int) -> [String: Any] {
        transport.events[index].properties
    }

    private func rc(_ number: Int) -> String { TelemetryTestIds.revenueCat(number) }

    /// A nested dictionary of text, read element by element.
    private func textMap(_ key: String, _ index: Int) -> [String: String] {
        (properties(index)[key] as? [String: Any] ?? [:]).compactMapValues { $0 as? String }
    }

    /// PostHog's own properties an anonymous event carries.
    private let ownAnonymousProperties: Set<String> = [
        "$device_id", "$session_id", "$os", "$os_version", "$device_type", "$timezone", "$lib", "$lib_version",
        "$insert_id", "$is_identified", "$geoip_disable", "$process_person_profile",
    ]

    // MARK: What leaves the device

    func testAnAnonymousEventIsOneCaptureRequestWithTheEventThePropertiesAndPostHogsOwn() {
        let client = makeClient()
        client.track(event: "onboarding_started", props: ["step": "goal", "count": 2, "flag": true])

        XCTAssertEqual(transport.requests.count, 1)
        let request = transport.requests[0]
        XCTAssertEqual(request.url.absoluteString, "https://eu.i.posthog.com/i/v0/e/")
        let body = request.json
        XCTAssertEqual(body["api_key"] as? String, "phc_test_0001")
        XCTAssertEqual(body["event"] as? String, "onboarding_started")
        XCTAssertEqual(body["distinct_id"] as? String, "id-1")
        XCTAssertEqual(request.headers, ["Content-Type": "application/json", "User-Agent": TelemetryDevice.phone.userAgent])
        XCTAssertEqual(body["timestamp"] as? String, "2026-12-06T12:00:00.000Z")
        XCTAssertEqual(
            Set(properties(0).keys),
            ownAnonymousProperties.union(["step", "count", "flag"])
        )
        XCTAssertEqual(properties(0)["$device_id"] as? String, "id-1")
        XCTAssertEqual(properties(0)["$session_id"] as? String, "id-2")
        XCTAssertEqual(properties(0)["$os"] as? String, "iOS")
        XCTAssertEqual(properties(0)["$os_version"] as? String, "26")
        XCTAssertEqual(properties(0)["$device_type"] as? String, "Mobile")
        XCTAssertEqual(properties(0)["$timezone"] as? String, TimeZone.current.identifier)
        XCTAssertEqual(properties(0)["$lib"] as? String, "tasklock-swift")
        XCTAssertEqual(properties(0)["$insert_id"] as? String, "id-3")
        XCTAssertEqual(properties(0)["$is_identified"] as? Bool, false)
        XCTAssertEqual(properties(0)["$geoip_disable"] as? Bool, true)
        XCTAssertEqual(properties(0)["$process_person_profile"] as? Bool, false)
        XCTAssertEqual(properties(0)["step"] as? String, "goal")
        XCTAssertEqual(properties(0)["count"] as? Double, 2)
        XCTAssertEqual(properties(0)["flag"] as? Bool, true)
    }

    func testAnAppPropertyCannotStandInForOneOfPostHogsOwn() {
        let client = makeClient()
        client.track(event: "a", props: ["$set": "x", "$geoip_disable": false, "$is_identified": true, "$anon_distinct_id": "x", "$session_id": "x"])
        XCTAssertEqual(
            Set(properties(0).keys),
            ownAnonymousProperties,
            "Nothing the event passed under a PostHog name is kept"
        )
        XCTAssertEqual(properties(0)["$geoip_disable"] as? Bool, true)
        XCTAssertEqual(properties(0)["$is_identified"] as? Bool, false)
        XCTAssertEqual(properties(0)["$session_id"] as? String, "id-2")
    }

    func testAnUnknownSystemVersionIsLeftOut() {
        makeClient(osVersion: "unknown").track(event: "a", props: [:])
        XCTAssertNil(properties(0)["$os_version"])
        XCTAssertEqual(properties(0)["$os"] as? String, "iOS")
    }

    func testTheDeviceIsNamedAsItsWebSdkReadItFromTheWebViewsUserAgent() {
        let expected: [(TelemetryDevice, String, String)] = [(.phone, "iOS", "Mobile"), (.tablet, "iOS", "Tablet"), (.mac, "Mac OS X", "Desktop")]
        for (device, os, deviceType) in expected {
            makeClient(device: device).track(event: "a", props: [:])
            let last = transport.requests.count - 1
            XCTAssertEqual(transport.requests[last].headers["User-Agent"], device.userAgent)
            XCTAssertEqual(properties(last)["$os"] as? String, os)
            XCTAssertEqual(properties(last)["$device_type"] as? String, deviceType)
        }
    }

    // MARK: Identity

    func testIdentifySendsTheAnonymousIdWhoseEventsJoinThePersonAndEventsThenGoUnderTheRevenueCatId() {
        let client = makeClient()
        client.track(event: "before", props: [:])
        XCTAssertEqual(client.identify(id: rc(7)), .identify(id: rc(7)))

        XCTAssertEqual(transport.events[1].event, "$identify")
        XCTAssertEqual(transport.events[1].distinctId, rc(7))
        XCTAssertEqual(properties(1)["$anon_distinct_id"] as? String, "id-1")
        XCTAssertEqual(properties(1)["$device_id"] as? String, "id-1")
        XCTAssertEqual(properties(1)["$is_identified"] as? Bool, true)
        XCTAssertEqual(properties(1)["$session_id"] as? String, "id-2")
        XCTAssertNil(properties(1)["$process_person_profile"])

        client.track(event: "after", props: [:])
        XCTAssertEqual(transport.events[2].distinctId, rc(7))
        XCTAssertEqual(properties(2)["$is_identified"] as? Bool, true)
        XCTAssertNil(properties(2)["$process_person_profile"])
        XCTAssertNil(properties(2)["$anon_distinct_id"])
        XCTAssertEqual(properties(2)["$device_id"] as? String, "id-1")
    }

    func testTheSameIdAgainDoesNothing() {
        let client = makeClient()
        client.identify(id: rc(7))
        XCTAssertEqual(client.identify(id: rc(7)), .none)
        XCTAssertEqual(transport.events.map(\.event), ["$identify"])
    }

    func testOnlyARevenueCatAnonymousIdIsEverUsed() {
        let client = makeClient()
        for other in ["someone@example.com", "user-123", "", "$RCAnonymousID:short"] {
            XCTAssertEqual(client.identify(id: other), .none, other)
        }
        XCTAssertTrue(transport.requests.isEmpty)
        client.track(event: "a", props: [:])
        XCTAssertEqual(transport.events[0].distinctId, "id-1")
    }

    func testAnotherRevenueCatIdStartsANewPersonThatNothingJoinsToTheOldOne() {
        let client = makeClient()
        client.setPersonProperties(["install_week": "2026-W49"], once: false)
        client.setPersonProperties(["onboarding": "completed"], once: true)
        client.setPersonProperties(["onboarding": "skipped"], once: true)
        client.identify(id: rc(1))
        client.track(event: "under-the-first", props: [:])
        let idsSeenSoFar = Set(transport.events.map(\.distinctId))
        XCTAssertEqual(idsSeenSoFar, [rc(1)])

        XCTAssertEqual(client.identify(id: rc(2)), .switchPerson(id: rc(2)))
        let secondIdentify = transport.events[2]
        XCTAssertEqual(secondIdentify.event, "$identify")
        XCTAssertEqual(secondIdentify.distinctId, rc(2))
        // The anonymous id named is a fresh one: the first person's id is not merged into the second person.
        let merged = properties(2)["$anon_distinct_id"] as? String
        XCTAssertNotNil(merged)
        XCTAssertNotEqual(merged, rc(1))
        XCTAssertFalse(idsSeenSoFar.contains(merged ?? ""))
        // The person properties describe the install, so the new person gets them; the first value of a `once` still wins.
        XCTAssertEqual(textMap("$set", 2), ["install_week": "2026-W49"])
        XCTAssertEqual(textMap("$set_once", 2), ["onboarding": "completed"])
        XCTAssertEqual(properties(2)["$device_id"] as? String, "id-1")

        client.track(event: "under-the-second", props: [:])
        XCTAssertEqual(transport.events[3].distinctId, rc(2))
        XCTAssertEqual(properties(3)["$device_id"] as? String, "id-1")
    }

    func testTheIdentityOutlivesTheClient() {
        makeClient(persist: true).identify(id: rc(5))

        let later = makeClient(persist: true)
        later.track(event: "a", props: [:])
        XCTAssertEqual(transport.events.map(\.event), ["$identify", "a"])
        XCTAssertEqual(transport.events[1].distinctId, rc(5))
        XCTAssertEqual(later.identify(id: rc(5)), .none)
        XCTAssertEqual(properties(1)["$device_id"] as? String, "id-1")
    }

    func testAStoredIdentityThatIsNotOneThisClientWroteStartsOverAnonymous() throws {
        let notWrittenByThisClient = [
            "not json",
            #"{"deviceId":"","distinctId":"","identified":false}"#,
            #"{"deviceId":"id-1","distinctId":"anyone@example.com","identified":true}"#,
            #"{"deviceId":"id-1","distinctId":"$RCAnonymousID:short","identified":true}"#,
        ]
        for text in notWrittenByThisClient {
            idCount = 0
            defaults.set(text.data(using: .utf8), forKey: PostHogClient.identityDefaultsKey)
            let client = makeClient(persist: true)
            client.track(event: "a", props: [:])
            XCTAssertEqual(transport.events.last?.distinctId, "id-1", text)
            XCTAssertEqual(transport.events.last?.properties["$is_identified"] as? Bool, false, text)
            XCTAssertEqual(client.identify(id: rc(1)), .identify(id: rc(1)), text)
        }

        // What is stored afterwards is an identity of this client's own.
        let stored = try JSONDecoder().decode(
            PostHogClient.Identity.self,
            from: try XCTUnwrap(defaults.data(forKey: PostHogClient.identityDefaultsKey))
        )
        XCTAssertEqual(stored, PostHogClient.Identity(deviceId: "id-1", distinctId: rc(1), identified: true))
    }

    // MARK: Person properties

    func testPersonPropertiesGoOnlyToAnIdentifiedPersonAndOnlyOnce() {
        let client = makeClient()
        client.setPersonProperties(["plan": "free"], once: false)
        client.setPersonProperties(["onboarding": "completed"], once: true)
        client.track(event: "anonymous", props: [:])
        XCTAssertNil(properties(0)["$set"])
        XCTAssertNil(properties(0)["$set_once"])

        client.identify(id: rc(1))
        XCTAssertEqual(textMap("$set", 1), ["plan": "free"])
        XCTAssertEqual(textMap("$set_once", 1), ["onboarding": "completed"])

        client.track(event: "identified", props: [:])
        XCTAssertNil(properties(2)["$set"])
        XCTAssertNil(properties(2)["$set_once"])
    }

    func testOnlyAllowedPersonPropertiesAreKept() {
        let client = makeClient()
        client.setPersonProperties(["plan": "unknown", "install_week": "2026-W49", "email": "someone@example.com"], once: false)
        client.identify(id: rc(1))
        XCTAssertEqual(textMap("$set", 0), ["install_week": "2026-W49"])
    }

    // MARK: Sessions

    func testASessionLastsThirtyMinutesAfterTheLastEvent() {
        let client = makeClient()
        client.track(event: "a", props: [:])
        clock.advance(minutes: 29)
        client.track(event: "b", props: [:])
        clock.advance(minutes: 30.5)
        client.track(event: "c", props: [:])
        XCTAssertEqual(
            transport.events.map { $0.properties["$session_id"] as? String },
            ["id-2", "id-2", "id-5"]
        )
    }

    func testASessionIdIsAVersion7UUIDThatStartsWithTheEventsTime() {
        let clock = self.clock!
        let transport = self.transport!
        let client = PostHogClient(
            config: PostHogClient.Config(apiKey: "phc_test_0001", osVersion: "26"),
            transport: transport,
            now: { clock.now },
            after: { _, _ in }
        )
        client.track(event: "a", props: [:])
        let id = properties(0)["$session_id"] as? String ?? ""
        let parts = id.split(separator: "-").map(String.init)
        XCTAssertEqual(parts.map(\.count), [8, 4, 4, 4, 12])
        XCTAssertEqual(id, id.lowercased())
        XCTAssertEqual(parts[2].first, "7")
        XCTAssertTrue(["8", "9", "a", "b"].contains(parts[3].first))
        let millis = UInt64(parts[0] + parts[1], radix: 16)
        XCTAssertEqual(millis, UInt64(clock.now.timeIntervalSince1970 * 1000))
    }

    // MARK: Country

    func testTheDevicesRegionGoesOutAsATwoLetterCountry() {
        let client = PostHogClient(
            config: PostHogClient.Config(apiKey: "phc_test_0001", osVersion: "26", country: "de"),
            transport: transport,
            after: { _, _ in }
        )
        client.track(event: "a", props: ["country": "XX"])
        XCTAssertEqual(properties(0)["country"] as? String, "DE")
    }

    func testARegionThatIsNoCountryIsLeftOut() {
        XCTAssertNil(PostHogClient.Config(apiKey: "k", osVersion: "26", country: "150").country)
        XCTAssertNil(PostHogClient.Config(apiKey: "k", osVersion: "26", country: "DEU").country)
        XCTAssertEqual(PostHogClient.deviceCountry(Locale(identifier: "tr_TR")), "TR")
        XCTAssertNil(PostHogClient.deviceCountry(Locale(identifier: "en_150")))
        // No region known: no `country` at all, as the other tests' events show.
        let client = makeClient()
        client.track(event: "a", props: [:])
        XCTAssertNil(properties(0)["country"])
    }

    // MARK: Screen views

    func testAnAppOpenIsFollowedByOneScreenViewInTheSameSessionWithTheSameProperties() {
        let client = makeClient()
        client.track(event: "app_open", props: ["plan": "free"])
        client.track(event: "addTask", props: [:])

        XCTAssertEqual(transport.events.map(\.event), ["app_open", "$screen", "addTask"])
        XCTAssertEqual(properties(1)["$screen_name"] as? String, "app")
        XCTAssertEqual(properties(1)["plan"] as? String, "free")
        XCTAssertEqual(properties(1)["$session_id"] as? String, properties(0)["$session_id"] as? String)
        XCTAssertEqual(Set(properties(1).keys), ownAnonymousProperties.union(["plan", "$screen_name"]))
        XCTAssertNotEqual(properties(1)["$insert_id"] as? String, properties(0)["$insert_id"] as? String)
    }

    func testAScreenViewCarriesNoPersonPropertiesTheAppOpenAlreadySent() {
        let client = makeClient()
        client.identify(id: rc(1))
        client.setPersonProperties(["install_week": "2026-W49"], once: false)
        client.track(event: "app_open", props: [:])

        XCTAssertEqual(transport.events.map(\.event), ["$identify", "app_open", "$screen"])
        XCTAssertEqual(textMap("$set", 1), ["install_week": "2026-W49"])
        XCTAssertNil(properties(2)["$set"])
    }

    // MARK: Sending

    func testARequestThatGotNoAnswerIsSentAgainOnceAndNothingOvertakesIt() {
        let client = makeClient()
        transport.replies = [.noResponse]
        client.track(event: "a", props: [:])
        client.track(event: "b", props: [:])
        XCTAssertEqual(transport.events.map(\.event), ["a"])
        XCTAssertEqual(retries.map(\.delay), [2])

        retries.removeFirst().run()
        XCTAssertEqual(transport.events.map(\.event), ["a", "a", "b"])
        // The retry is the same request.
        XCTAssertEqual(transport.requests[0], transport.requests[1])
        XCTAssertTrue(retries.isEmpty)
    }

    func testARefusedRequestIsNotSentAgain() {
        let client = makeClient()
        transport.replies = [.status(400), .status(401)]
        client.track(event: "a", props: [:])
        client.track(event: "b", props: [:])
        XCTAssertEqual(transport.events.map(\.event), ["a", "b"])
        XCTAssertTrue(retries.isEmpty)
    }

    func testARequestThatFailsTwiceIsLetGoOf() {
        let client = makeClient()
        transport.replies = [.status(503), .noResponse]
        client.track(event: "a", props: [:])
        client.track(event: "b", props: [:])
        XCTAssertEqual(transport.events.map(\.event), ["a"])
        XCTAssertEqual(retries.map(\.delay), [2])

        retries.removeFirst().run()
        XCTAssertEqual(transport.events.map(\.event), ["a", "a", "b"])
        XCTAssertTrue(retries.isEmpty)
    }

    func testOneRequestAtATimeInOrder() {
        let client = makeClient()
        transport.holdsBack = true
        client.track(event: "a", props: [:])
        client.track(event: "b", props: [:])
        XCTAssertEqual(transport.inFlight, 1)
        XCTAssertEqual(transport.events.map(\.event), ["a"])

        transport.answerNext()
        XCTAssertEqual(transport.events.map(\.event), ["a", "b"])
        transport.answerNext()
        XCTAssertEqual(transport.inFlight, 0)
    }

    func testAtMostAHundredEventsWaitForTheirTurn() {
        let client = makeClient()
        transport.holdsBack = true
        for index in 0..<(PostHogClient.maxQueued + 5) {
            client.track(event: "event-\(index)", props: [:])
        }
        // The first is in flight, a hundred wait, the rest are dropped.
        XCTAssertEqual(transport.requests.count, 1)
        transport.answerAll()
        XCTAssertEqual(transport.requests.count, 1 + PostHogClient.maxQueued)
        XCTAssertEqual(transport.events.last?.event, "event-\(PostHogClient.maxQueued)")
    }

    func testAHostThatDoesNotMakeAURLFallsBackToPostHogsOwn() {
        let client = PostHogClient(
            config: PostHogClient.Config(apiKey: "phc_test_0001", host: "https://eu i posthog com", osVersion: "26"),
            transport: transport
        )
        client.track(event: "a", props: [:])
        XCTAssertEqual(transport.requests.first?.url.absoluteString, "https://eu.i.posthog.com/i/v0/e/")
    }

    func testAFreshAnonymousIdentityIsSavedAsSoonAsItIsCreated() throws {
        makeClient(persist: true).track(event: "a", props: [:])
        let stored = try JSONDecoder().decode(
            PostHogClient.Identity.self,
            from: XCTUnwrap(defaults.data(forKey: PostHogClient.identityDefaultsKey))
        )
        XCTAssertEqual(stored, PostHogClient.Identity(deviceId: "id-1", distinctId: "id-1", identified: false))
        // The next launch finds it, instead of starting under another anonymous id.
        XCTAssertEqual(makeClient(persist: true).identify(id: rc(1)), .identify(id: rc(1)))
        XCTAssertEqual(properties(1)["$anon_distinct_id"] as? String, "id-1")
    }
}
