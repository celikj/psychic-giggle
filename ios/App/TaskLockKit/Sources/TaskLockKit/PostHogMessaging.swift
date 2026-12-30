import Foundation

public struct MessagingReply: Equatable, Sendable {
    public let status: Int
    public let body: Data

    public init(status: Int, body: Data = Data()) {
        self.status = status
        self.body = body
    }

    var accepted: Bool { (200...299).contains(status) }
    var worthRetrying: Bool { status == 429 || (500...599).contains(status) }
}

public protocol MessagingTransport: AnyObject, Sendable {
    func send(_ request: URLRequest) async -> MessagingReply?
}

public final class MessagingURLTransport: MessagingTransport, @unchecked Sendable {
    private let session: URLSession

    public init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 15
        session = URLSession(configuration: configuration)
    }

    public func send(_ request: URLRequest) async -> MessagingReply? {
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse else { return nil }
        return MessagingReply(status: http.statusCode, body: data)
    }
}

@MainActor
public final class PostHogMessaging {
    public struct Config: Equatable, Sendable {
        public var apiKey: String
        public var host: String
        public var appId: String

        public init(apiKey: String, host: String = PostHogClient.defaultHost, appId: String) {
            self.apiKey = apiKey
            self.host = host
            self.appId = appId
        }
    }

    public struct PushRecord: Codable, Equatable, Sendable {
        public var token: String
        public var personId: String
        public var sentAt: Date
    }

    public struct PushRefusal: Codable, Equatable, Sendable {
        public var token: String
        public var personId: String
        public var refusedAt: Date
    }

    public enum PromptAnswer: Equatable, Sendable {
        case prompt(FeedbackPrompt)
        case nothing
        case noAnswer
    }

    public static let recordDefaultsKey = "tasklock.messaging.push"
    public static let refusalDefaultsKey = "tasklock.messaging.refused"
    public static let seenDefaultsKey = "tasklock.messaging.seen"
    public static let refreshAfter: TimeInterval = 7 * 24 * 60 * 60
    public static let retryRefusedAfter: TimeInterval = 24 * 60 * 60
    static let maxSeen = 50

    private let config: Config
    private let defaults: UserDefaults
    private let transport: MessagingTransport
    private let personId: @MainActor () -> String?
    private let now: @MainActor () -> Date
    private var syncing = false

    public init(
        config: Config,
        defaults: UserDefaults,
        transport: MessagingTransport,
        personId: @escaping @MainActor () -> String?,
        now: @escaping @MainActor () -> Date = { Date() }
    ) {
        self.config = config
        self.defaults = defaults
        self.transport = transport
        self.personId = personId
        self.now = now
    }

    public func askForPrompt() async -> PromptAnswer {
        guard let person = personId() else { return .noAnswer }
        let body: [String: Any] = [
            "api_key": config.apiKey,
            "distinct_id": person,
            "geoip_disable": true,
            "flag_keys_to_evaluate": [FeedbackPrompt.flagKey],
        ]
        guard let request = request("POST", "/flags/?v=2", body),
              let reply = await transport.send(request), reply.accepted,
              personId() == person else { return .noAnswer }
        guard let prompt = FeedbackPrompt.read(flagsResponse: reply.body), !hasSeen(prompt.id) else { return .nothing }
        return .prompt(prompt)
    }

    public func hasSeen(_ id: String) -> Bool {
        (defaults.stringArray(forKey: Self.seenDefaultsKey) ?? []).contains(id)
    }

    public func markSeen(_ id: String) {
        guard !hasSeen(id) else { return }
        let seen = (defaults.stringArray(forKey: Self.seenDefaultsKey) ?? []) + [id]
        defaults.set(Array(seen.suffix(Self.maxSeen)), forKey: Self.seenDefaultsKey)
    }

    public var pushRecord: PushRecord? {
        defaults.data(forKey: Self.recordDefaultsKey).flatMap { try? JSONDecoder().decode(PushRecord.self, from: $0) }
    }

    public var pushRefusal: PushRefusal? {
        defaults.data(forKey: Self.refusalDefaultsKey).flatMap { try? JSONDecoder().decode(PushRefusal.self, from: $0) }
    }

    public func syncPush(token: String?, allowed: Bool) async {
        guard !syncing else { return }
        syncing = true
        defer { syncing = false }
        let person = personId()
        if let record = pushRecord {
            let stale = !allowed
                || (person != nil && record.personId != person)
                || (token != nil && record.token != token)
            if stale {
                guard let reply = await sendPush("DELETE", token: record.token, person: record.personId), !reply.worthRetrying else { return }
                defaults.removeObject(forKey: Self.recordDefaultsKey)
            } else if now().timeIntervalSince(record.sentAt) < Self.refreshAfter {
                return
            }
        }
        guard allowed, let token, !token.isEmpty, let person else { return }
        guard !wasJustRefused(token: token, person: person), let reply = await sendPush("POST", token: token, person: person) else { return }
        if reply.accepted {
            let record = PushRecord(token: token, personId: person, sentAt: now())
            defaults.set(try? JSONEncoder().encode(record), forKey: Self.recordDefaultsKey)
            defaults.removeObject(forKey: Self.refusalDefaultsKey)
        } else if !reply.worthRetrying {
            let refusal = PushRefusal(token: token, personId: person, refusedAt: now())
            defaults.set(try? JSONEncoder().encode(refusal), forKey: Self.refusalDefaultsKey)
        }
    }

    private func wasJustRefused(token: String, person: String) -> Bool {
        guard let refusal = pushRefusal, refusal.token == token, refusal.personId == person else { return false }
        let since = now().timeIntervalSince(refusal.refusedAt)
        return since >= 0 && since < Self.retryRefusedAfter
    }

    public static func hexToken(_ data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }

    private func sendPush(_ method: String, token: String, person: String) async -> MessagingReply? {
        guard let request = request(method, "/api/push_subscriptions/", [
            "api_key": config.apiKey,
            "distinct_id": person,
            "device_token": token,
            "platform": "ios",
            "app_id": config.appId,
        ]) else { return nil }
        return await transport.send(request)
    }

    private func request(_ method: String, _ path: String, _ body: [String: Any]) -> URLRequest? {
        guard let url = URL(string: config.host + path),
              let data = try? JSONSerialization.data(withJSONObject: body, options: [.sortedKeys]) else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = data
        return request
    }
}
