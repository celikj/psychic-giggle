import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct CaptureRequest: Equatable, Sendable {
    public let url: URL
    public let headers: [String: String]
    public let body: Data

    public init(url: URL, headers: [String: String] = [:], body: Data) {
        self.url = url
        self.headers = headers
        self.body = body
    }

    public var json: [String: Any] {
        (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
    }
}

public protocol CaptureTransport: AnyObject, Sendable {
    func send(_ request: CaptureRequest, completion: @escaping (Result<Int, Error>) -> Void)
}

public final class CaptureURLTransport: CaptureTransport, @unchecked Sendable {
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

    public func send(_ request: CaptureRequest, completion: @escaping (Result<Int, Error>) -> Void) {
        var urlRequest = URLRequest(url: request.url)
        urlRequest.httpMethod = "POST"
        for (field, value) in request.headers { urlRequest.setValue(value, forHTTPHeaderField: field) }
        urlRequest.httpBody = request.body
        session.dataTask(with: urlRequest) { _, response, error in
            if let error {
                completion(.failure(error))
            } else if let http = response as? HTTPURLResponse {
                completion(.success(http.statusCode))
            } else {
                completion(.failure(URLError(.badServerResponse)))
            }
        }.resume()
    }
}

enum CaptureTimestamp {
    private static let formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()

    static func string(from date: Date) -> String {
        formatter.string(from: date)
    }
}

final class RequestQueue {
    static let maxQueued = 100
    static let maxAttempts = 2
    static let retryDelay: TimeInterval = 2

    private let transport: CaptureTransport
    private let after: @Sendable (TimeInterval, @escaping @Sendable () -> Void) -> Void
    private let lock = NSRecursiveLock()
    private var queue: [CaptureRequest] = []
    private var inFlight = false

    init(
        transport: CaptureTransport,
        after: @escaping @Sendable (TimeInterval, @escaping @Sendable () -> Void) -> Void = { delay, run in
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + delay, execute: run)
        }
    ) {
        self.transport = transport
        self.after = after
    }

    func enqueue(_ request: CaptureRequest) {
        lock.withLock {
            guard queue.count < Self.maxQueued else { return }
            queue.append(request)
            pump()
        }
    }

    private func pump() {
        guard !inFlight, !queue.isEmpty else { return }
        let request = queue.removeFirst()
        inFlight = true
        transport.send(request) { [weak self] result in
            self?.delivered(request, attempt: 1, result: result)
        }
    }

    private func delivered(_ request: CaptureRequest, attempt: Int, result: Result<Int, Error>) {
        lock.withLock {
            let retryable: Bool
            switch result {
            case .failure: retryable = true
            case .success(let code): retryable = (500...599).contains(code)
            }
            if retryable, attempt < Self.maxAttempts {
                after(Self.retryDelay * Double(attempt)) { [weak self] in
                    guard let self else { return }
                    self.lock.withLock { self.sendAgain(request, attempt: attempt + 1) }
                }
                return
            }
            inFlight = false
            pump()
        }
    }

    private func sendAgain(_ request: CaptureRequest, attempt: Int) {
        transport.send(request) { [weak self] result in
            self?.delivered(request, attempt: attempt, result: result)
        }
    }
}
