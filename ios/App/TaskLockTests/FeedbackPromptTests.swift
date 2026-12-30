import Foundation
import XCTest
@testable import TaskLockKit

@MainActor
final class FeedbackPromptTests: XCTestCase {
    private final class FakeTransport: MessagingTransport, @unchecked Sendable {
        var requests: [URLRequest] = []
        var replies: [MessagingReply?] = []

        func send(_ request: URLRequest) async -> MessagingReply? {
            requests.append(request)
            return replies.isEmpty ? MessagingReply(status: 200) : replies.removeFirst()
        }

        func body(_ index: Int) -> [String: Any] {
            (requests[index].httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) }) as? [String: Any] ?? [:]
        }
    }

    private let suiteName = "test.tasklock.messaging"
    private var defaults: UserDefaults!
    private var transport: FakeTransport!
    private var person: String?
    private var date = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
        transport = FakeTransport()
        person = "person-1"
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func makeMessaging() -> PostHogMessaging {
        PostHogMessaging(
            config: PostHogMessaging.Config(apiKey: "phc_test", host: "https://example.com", appId: "app.id"),
            defaults: defaults,
            transport: transport,
            personId: { [self] in person },
            now: { [self] in date }
        )
    }

    private func flags(enabled: Bool = true, payload: String) throws -> Data {
        try JSONSerialization.data(withJSONObject: [
            "flags": [FeedbackPrompt.flagKey: ["enabled": enabled, "metadata": ["payload": payload]] as [String: Any]],
        ])
    }

    private let payload = #"{"id":"feedback-1","text":{"en":{"title":"Hello","body":"One tap"},"tr":{"title":"Merhaba"}}}"#

    func testAnEnabledFlagBecomesAPromptInTheRequestedLanguage() throws {
        let prompt = try XCTUnwrap(FeedbackPrompt.read(flagsResponse: flags(payload: payload)))
        XCTAssertEqual(prompt.id, "feedback-1")
        XCTAssertEqual(prompt.copy(for: "tr-TR").title, "Merhaba")
        XCTAssertNil(prompt.copy(for: "tr").body)
        XCTAssertEqual(prompt.copy(for: "ja").title, "Hello")
        XCTAssertEqual(prompt.copy(for: nil).body, "One tap")
    }

    func testAFlagThatIsOffOrHasABadPayloadShowsNothing() throws {
        XCTAssertNil(FeedbackPrompt.read(flagsResponse: try flags(enabled: false, payload: payload)))
        XCTAssertNil(FeedbackPrompt.read(flagsResponse: try flags(payload: "not json")))
        XCTAssertNil(FeedbackPrompt.read(flagsResponse: try flags(payload: #"{"id":"Has Spaces"}"#)))
        XCTAssertNil(FeedbackPrompt.read(flagsResponse: Data()))
    }

    func testAPromptIsAskedForByPersonAndOfferedUntilItWasSeen() async throws {
        let messaging = makeMessaging()
        let reply = MessagingReply(status: 200, body: try flags(payload: payload))
        transport.replies = [reply, reply]
        let first = await messaging.askForPrompt()
        guard case let .prompt(prompt) = first else { return XCTFail("The prompt was not offered: \(first)") }
        XCTAssertEqual(prompt.id, "feedback-1")
        XCTAssertEqual(transport.requests[0].url?.absoluteString, "https://example.com/flags/?v=2")
        XCTAssertEqual(transport.body(0)["distinct_id"] as? String, "person-1")
        messaging.markSeen("feedback-1")
        let second = await messaging.askForPrompt()
        XCTAssertEqual(second, .nothing)
    }

    func testAnOpeningAsksOnceAndKeepsAPromptThatCouldNotBeShown() async throws {
        let messaging = makeMessaging()
        let question = FeedbackQuestion(messaging: messaging)
        transport.replies = [MessagingReply(status: 200, body: try flags(payload: payload))]
        await question.askOnce()
        await question.askOnce()
        XCTAssertEqual(transport.requests.count, 1)
        XCTAssertEqual(question.waiting?.id, "feedback-1")
        question.shown()
        XCTAssertNil(question.waiting)
        XCTAssertTrue(messaging.hasSeen("feedback-1"))
        await question.askOnce()
        XCTAssertEqual(transport.requests.count, 1)
    }

    func testTheNextOpeningAsksAgainAndItsAnswerReplacesTheWaitingPrompt() async throws {
        let question = FeedbackQuestion(messaging: makeMessaging())
        transport.replies = [MessagingReply(status: 200, body: try flags(payload: payload)), nil, MessagingReply(status: 200, body: try flags(enabled: false, payload: payload))]
        await question.askOnce()
        question.appOpened()
        await question.askOnce()
        XCTAssertEqual(question.waiting?.id, "feedback-1")
        question.appOpened()
        await question.askOnce()
        XCTAssertNil(question.waiting)
        XCTAssertEqual(transport.requests.count, 3)
    }

    func testTheQuestionWaitsForAQuietMoment() {
        let calm = FeedbackMoment.Signals(
            firstRunDone: true, covered: false, editing: false, touching: false,
            secondsSinceTouch: FeedbackMoment.quietSeconds, locked: false, askedRecently: false, invited: false
        )
        func isRight(_ change: (inout FeedbackMoment.Signals) -> Void) -> Bool {
            var signals = calm
            change(&signals)
            return FeedbackMoment.isRight(signals)
        }
        XCTAssertTrue(FeedbackMoment.isRight(calm))
        XCTAssertFalse(isRight { $0.firstRunDone = false })
        XCTAssertFalse(isRight { $0.covered = true })
        XCTAssertFalse(isRight { $0.editing = true })
        XCTAssertFalse(isRight { $0.touching = true })
        XCTAssertFalse(isRight { $0.secondsSinceTouch = FeedbackMoment.quietSeconds - 1 })
        XCTAssertFalse(isRight { $0.locked = true })
        XCTAssertFalse(isRight { $0.askedRecently = true })
    }

    func testATappedNotificationShowsTheQuestionDuringALockButNeverOverSomethingElse() {
        let invited = FeedbackMoment.Signals(
            firstRunDone: true, covered: false, editing: false, touching: false,
            secondsSinceTouch: FeedbackMoment.invitedQuietSeconds, locked: true, askedRecently: true, invited: true
        )
        XCTAssertTrue(FeedbackMoment.isRight(invited))
        var covered = invited
        covered.covered = true
        XCTAssertFalse(FeedbackMoment.isRight(covered))
        var touching = invited
        touching.touching = true
        XCTAssertFalse(FeedbackMoment.isRight(touching))
    }

    func testNothingIsAskedBeforeThePersonIsKnown() async {
        person = nil
        let messaging = makeMessaging()
        let answer = await messaging.askForPrompt()
        XCTAssertEqual(answer, .noAnswer)
        await messaging.syncPush(token: "t1", allowed: true)
        XCTAssertTrue(transport.requests.isEmpty)
    }

    func testATokenIsSentOnceAndAgainAfterAWeek() async {
        let messaging = makeMessaging()
        await messaging.syncPush(token: "t1", allowed: true)
        await messaging.syncPush(token: "t1", allowed: true)
        XCTAssertEqual(transport.requests.map(\.httpMethod), ["POST"])
        XCTAssertEqual(transport.requests[0].url?.absoluteString, "https://example.com/api/push_subscriptions/")
        XCTAssertEqual(transport.body(0) as? [String: String], [
            "api_key": "phc_test", "distinct_id": "person-1", "device_token": "t1", "platform": "ios", "app_id": "app.id",
        ])
        date += PostHogMessaging.refreshAfter
        await messaging.syncPush(token: "t1", allowed: true)
        XCTAssertEqual(transport.requests.map(\.httpMethod), ["POST", "POST"])
    }

    func testATokenIsNotSentWithoutPermissionAndIsRemovedWhenPermissionGoes() async {
        let messaging = makeMessaging()
        await messaging.syncPush(token: "t1", allowed: false)
        XCTAssertTrue(transport.requests.isEmpty)
        await messaging.syncPush(token: "t1", allowed: true)
        await messaging.syncPush(token: "t1", allowed: false)
        XCTAssertEqual(transport.requests.map(\.httpMethod), ["POST", "DELETE"])
        XCTAssertNil(messaging.pushRecord)
    }

    func testAnotherPersonTakesTheTokenOver() async {
        let messaging = makeMessaging()
        await messaging.syncPush(token: "t1", allowed: true)
        person = "person-2"
        await messaging.syncPush(token: "t1", allowed: true)
        XCTAssertEqual(transport.requests.map(\.httpMethod), ["POST", "DELETE", "POST"])
        XCTAssertEqual(transport.body(1)["distinct_id"] as? String, "person-1")
        XCTAssertEqual(transport.body(2)["distinct_id"] as? String, "person-2")
    }

    func testAFailedRequestIsTriedAgainAtTheNextOpening() async {
        let messaging = makeMessaging()
        transport.replies = [nil, MessagingReply(status: 503)]
        await messaging.syncPush(token: "t1", allowed: true)
        await messaging.syncPush(token: "t1", allowed: true)
        XCTAssertNil(messaging.pushRecord)
        await messaging.syncPush(token: "t1", allowed: true)
        XCTAssertEqual(messaging.pushRecord?.token, "t1")
    }

    func testARefusedTokenWaitsADayBeforeItIsSentAgain() async {
        transport.replies = [MessagingReply(status: 400), MessagingReply(status: 400)]
        await makeMessaging().syncPush(token: "t1", allowed: true)
        await makeMessaging().syncPush(token: "t1", allowed: true)
        date += PostHogMessaging.retryRefusedAfter - 1
        await makeMessaging().syncPush(token: "t1", allowed: true)
        XCTAssertEqual(transport.requests.count, 1)
        date += 1
        await makeMessaging().syncPush(token: "t1", allowed: true)
        XCTAssertEqual(transport.requests.count, 2)
        XCTAssertNil(makeMessaging().pushRecord)
        date += PostHogMessaging.retryRefusedAfter
        await makeMessaging().syncPush(token: "t1", allowed: true)
        XCTAssertEqual(makeMessaging().pushRecord?.token, "t1")
        XCTAssertNil(makeMessaging().pushRefusal)
    }

    func testARefusalHoldsBackOnlyThatTokenAndPerson() async {
        let messaging = makeMessaging()
        transport.replies = [MessagingReply(status: 400), MessagingReply(status: 400)]
        await messaging.syncPush(token: "t1", allowed: true)
        await messaging.syncPush(token: "t2", allowed: true)
        person = "person-2"
        await messaging.syncPush(token: "t2", allowed: true)
        XCTAssertEqual(transport.requests.count, 3)
        XCTAssertEqual(messaging.pushRecord?.personId, "person-2")
    }

    func testARefusedWeeklyRefreshKeepsTheTokenRemovable() async {
        let messaging = makeMessaging()
        await messaging.syncPush(token: "t1", allowed: true)
        date += PostHogMessaging.refreshAfter
        transport.replies = [MessagingReply(status: 400)]
        await messaging.syncPush(token: "t1", allowed: true)
        await messaging.syncPush(token: "t1", allowed: true)
        XCTAssertEqual(transport.requests.map(\.httpMethod), ["POST", "POST"])
        await messaging.syncPush(token: "t1", allowed: false)
        XCTAssertEqual(transport.requests.map(\.httpMethod), ["POST", "POST", "DELETE"])
        XCTAssertNil(messaging.pushRecord)
    }

    func testARecordFromBeforeRefusalsWereStoredStillCounts() async throws {
        let old = #"{"token":"t1","personId":"person-1","sentAt":\#(date.timeIntervalSinceReferenceDate)}"#
        defaults.set(Data(old.utf8), forKey: PostHogMessaging.recordDefaultsKey)
        let messaging = makeMessaging()
        XCTAssertNil(messaging.pushRefusal)
        await messaging.syncPush(token: "t1", allowed: true)
        XCTAssertTrue(transport.requests.isEmpty)
        await messaging.syncPush(token: "t1", allowed: false)
        XCTAssertEqual(transport.requests.map(\.httpMethod), ["DELETE"])
    }

    func testAnUnreadableRefusalIsIgnored() async {
        defaults.set(Data("not json".utf8), forKey: PostHogMessaging.refusalDefaultsKey)
        await makeMessaging().syncPush(token: "t1", allowed: true)
        XCTAssertEqual(makeMessaging().pushRecord?.token, "t1")
    }

    func testTheNoteGoesToMailAndTheSheetEndsAfterAnAnswer() throws {
        let prompt = try XCTUnwrap(FeedbackPrompt.read(flagsResponse: flags(payload: payload)))
        var opened: [URL] = []
        var closed = 0
        let model = FeedbackPromptModel(
            prompt: prompt, appName: "TheApp", version: "1.3.0", language: "en", supportEmail: "support@example.com",
            openURL: { opened.append($0) }, close: { closed += 1 }
        )
        XCTAssertEqual(model.title, "Hello")
        model.choose(.notBlocking)
        model.choose(.other)
        XCTAssertEqual(model.answer, .notBlocking)
        model.send()
        XCTAssertTrue(opened.isEmpty)
        model.note = "It stops at night"
        model.send()
        XCTAssertEqual(opened.count, 1)
        XCTAssertEqual(opened.first?.scheme, "mailto")
        XCTAssertEqual(model.step, .sent)
        model.finish()
        XCTAssertEqual(closed, 1)
    }

    func testATokenIsWrittenInHex() {
        XCTAssertEqual(PostHogMessaging.hexToken(Data([0x00, 0x0f, 0xff])), "000fff")
    }
}
