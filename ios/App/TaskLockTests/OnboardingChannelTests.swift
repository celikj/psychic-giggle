import Foundation
import XCTest
import TaskLockKit

/// The native onboarding's outbox (roadmap P2-04b2): nothing is lost when the
/// web view reloads, nothing arrives out of order, and every reply reaches
/// the screen that asked.
final class OnboardingChannelTests: XCTestCase {

    func testMessagesWaitForAPageAndArriveInOrder() {
        let channel = OnboardingChannel()
        channel.send("visibility", ["visible": .bool(true)])
        channel.send("create_first_item", ["id": .string("a"), "title": .string("Homework")])

        var delivered: [Int] = []
        let pending = channel.pageReady { delivered.append($0.seq) }
        XCTAssertEqual(pending.map(\.seq), [1, 2])
        XCTAssertEqual(pending.map(\.type), ["visibility", "create_first_item"])
        XCTAssertTrue(delivered.isEmpty, "pending messages are returned, not delivered twice")

        channel.send("end_focus")
        XCTAssertEqual(delivered, [3])
    }

    func testTheJSONCarriesSeqAndType() {
        let channel = OnboardingChannel()
        channel.send("start_focus", ["minutes": .number(30)])
        let message = channel.pageReady(deliver: { _ in })[0]
        XCTAssertEqual(message.json, ["seq": .number(1), "type": .string("start_focus"), "minutes": .number(30)])
    }

    func testAReplyReachesItsSenderOnceAndLeavesTheOutbox() {
        let channel = OnboardingChannel()
        var replies: [OnboardingChannel.Reply] = []
        let seq = channel.send("start_focus", ["minutes": .number(45)]) { replies.append($0) }
        channel.send("end_focus")

        channel.reply(seq: seq, OnboardingChannel.Reply(ok: true, started: true))
        channel.reply(seq: seq, OnboardingChannel.Reply(ok: false, error: "failed"))
        XCTAssertEqual(replies, [OnboardingChannel.Reply(ok: true, started: true)])
        XCTAssertEqual(channel.unanswered.map(\.seq), [2])

        // A number never sent is ignored.
        channel.reply(seq: 99, OnboardingChannel.Reply(ok: true))
        XCTAssertEqual(channel.unanswered.map(\.seq), [2])
    }

    func testAReloadRedeliversWhatWasNotAnswered() {
        let channel = OnboardingChannel()
        var firstPage: [Int] = []
        _ = channel.pageReady { firstPage.append($0.seq) }
        channel.send("create_first_item", ["id": .string("a")])
        channel.send("finish")
        XCTAssertEqual(firstPage, [1, 2])
        channel.reply(seq: 1, OnboardingChannel.Reply(ok: true))

        // The reload cut off the reply to 2; meanwhile 3 was sent with no page listening.
        channel.pageGone()
        channel.send("visibility", ["visible": .bool(false)])
        XCTAssertEqual(firstPage, [1, 2])

        var secondPage: [Int] = []
        let pending = channel.pageReady { secondPage.append($0.seq) }
        XCTAssertEqual(pending.map(\.seq), [2, 3])
        channel.send("end_focus")
        XCTAssertEqual(secondPage, [4])
    }

    func testSendsFromSeveralThreadsGetDistinctNumbers() {
        let channel = OnboardingChannel()
        DispatchQueue.concurrentPerform(iterations: 200) { _ in
            channel.send("visibility", ["visible": .bool(true)])
        }
        let numbers = channel.unanswered.map(\.seq)
        XCTAssertEqual(numbers.count, 200)
        XCTAssertEqual(Set(numbers).count, 200)
        XCTAssertEqual(numbers, numbers.sorted())
    }
}
