import Foundation

/// The native half of the onboarding bridge (roadmap P2-04b2). The SwiftUI
/// onboarding writes no persisted key: it sends messages that the web layer
/// carries out with its own code (`src/lib/onboardingBridge.ts`), and gets
/// the web layer's reply.
///
/// Delivery:
/// - Every message gets the next sequence number and stays in the outbox
///   until the web layer replies to it.
/// - While a page is listening, a message is handed to `deliver` as soon as
///   it is sent. A page load calls `pageReady()`, which returns everything
///   still unanswered, in order. So a message whose reply a web view reload
///   cut off arrives again; the web side's effects are idempotent for that.
/// - `pageGone()` stops the immediate hand-over until the next page is ready.
///
/// Thread-safe: plugin calls come from Capacitor's bridge queue, sends from
/// the main thread. Callbacks run outside the lock, on the caller's thread of
/// `reply` (the plugin hops to the main thread).
public final class OnboardingChannel: @unchecked Sendable {
    public struct Message: Equatable {
        public let seq: Int
        public let type: String
        public let payload: [String: JSONValue]

        /// What the web layer receives: the payload with `seq` and `type`.
        public var json: [String: JSONValue] {
            var members = payload
            members["seq"] = .number(Double(seq))
            members["type"] = .string(type)
            return members
        }
    }

    /// The web layer's answer: `ok`, `started` for a Try Now start, `state` for the Try Now eligibility.
    public struct Reply: Equatable {
        public let ok: Bool
        public let started: Bool?
        public let state: String?
        public let error: String?

        public init(ok: Bool, started: Bool? = nil, state: String? = nil, error: String? = nil) {
            self.ok = ok
            self.started = started
            self.state = state
            self.error = error
        }
    }

    public static let shared = OnboardingChannel()

    private let lock = NSLock()
    private var nextSeq = 1
    private var outbox: [Message] = []
    private var waiting: [Int: (Reply) -> Void] = [:]
    private var deliver: ((Message) -> Void)?

    public init() {}

    /// Queues a message and hands it over now if a page is listening. `completion` gets the web layer's reply.
    @discardableResult
    public func send(_ type: String, _ payload: [String: JSONValue] = [:], completion: ((Reply) -> Void)? = nil) -> Int {
        let (message, handOver): (Message, ((Message) -> Void)?) = lock.withLock {
            let message = Message(seq: nextSeq, type: type, payload: payload)
            nextSeq += 1
            outbox.append(message)
            if let completion { waiting[message.seq] = completion }
            return (message, deliver)
        }
        handOver?(message)
        return message.seq
    }

    /// A page is listening: from now on messages go to `deliver`. Returns what is still unanswered, oldest first.
    public func pageReady(deliver: @escaping (Message) -> Void) -> [Message] {
        lock.withLock {
            self.deliver = deliver
            return outbox
        }
    }

    /// The page went away (reload, termination): hold messages until the next `pageReady`.
    public func pageGone() {
        lock.withLock { deliver = nil }
    }

    /// The web layer's reply to `seq`. A number no longer waiting (answered already) is ignored.
    public func reply(seq: Int, _ reply: Reply) {
        let completion: ((Reply) -> Void)?? = lock.withLock {
            guard let index = outbox.firstIndex(where: { $0.seq == seq }) else { return nil }
            outbox.remove(at: index)
            return .some(waiting.removeValue(forKey: seq))
        }
        if case .some(let callback?) = completion { callback(reply) }
    }

    /// Messages still waiting for a reply, oldest first.
    public var unanswered: [Message] {
        lock.withLock { outbox }
    }
}
