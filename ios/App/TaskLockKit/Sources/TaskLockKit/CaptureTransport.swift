import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// One request to an analytics capture API: where to, with which headers, and
/// the JSON body.
public struct CaptureRequest: Equatable, Sendable {
    /// The `User-Agent` both clients send: the web view's string, without the OS
    /// version. Left to URLSession, the header would name the app, and its
    /// `Darwin/…` part could file the events under another system.
    public static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS like Mac OS X) "
        + "AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148"

    public let url: URL
    public let headers: [String: String]
    /// The JSON body.
    public let body: Data

    public init(url: URL, headers: [String: String] = [:], body: Data) {
        self.url = url
        self.headers = headers
        self.body = body
    }

    /// The body read back as JSON.
    public var json: [String: Any] {
        (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
    }
}

/// Carries requests to an analytics service. The app uses `CaptureURLTransport`;
/// tests use a stand-in that answers without a network.
public protocol CaptureTransport: AnyObject, Sendable {
    /// Reports the HTTP status code, or an error when no response arrived.
    func send(_ request: CaptureRequest, completion: @escaping (Result<Int, Error>) -> Void)
}

/// Sends capture requests with a session that keeps no cookies and no cache.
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

/// A timestamp as JavaScript's `toISOString()` writes it, `2026-12-06T12:00:00.000Z`,
/// which both capture APIs take.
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

/// The sending discipline of both clients: one request at a time and in order,
/// so an event never overtakes what was tracked before it; a bounded queue; and
/// one more try for a request that got no answer or a 5xx. A 4xx is dropped at
/// once: sending it again cannot help. Best effort, as the web SDKs are:
/// nothing is kept on disk.
///
/// Thread-safe: the transport answers on its own thread.
final class RequestQueue {
    /// Requests waiting to be sent. Bounded: past this, a new one is dropped.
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
                // Later requests wait: nothing may overtake this one.
                after(Self.retryDelay * Double(attempt)) { [weak self] in
                    guard let self else { return }
                    self.lock.withLock { self.sendAgain(request, attempt: attempt + 1) }
                }
                return
            }
            // Delivered, refused for good, or given up on.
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
