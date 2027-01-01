import Foundation
import Observation

public struct FeedbackPrompt: Equatable, Sendable {
    public struct Copy: Equatable, Sendable {
        public let title: String?
        public let body: String?
    }

    public enum Gift: String, Equatable, Sendable {
        case premium
    }

    public static let flagKey = "feedback-prompt"
    static let maxTitle = 120
    static let maxBody = 400

    public let id: String
    public let gift: Gift?
    let copies: [String: Copy]

    public func canShow(giftUntil: Date?) -> Bool {
        gift == nil || giftUntil != nil
    }

    public func copy(for language: String?) -> Copy {
        let code = language.map { String($0.prefix(2)).lowercased() } ?? "en"
        return copies[code] ?? copies["en"] ?? Copy(title: nil, body: nil)
    }

    static func read(flagsResponse data: Data) -> FeedbackPrompt? {
        guard let root = object(data),
              let flags = root["flags"] as? [String: Any],
              let flag = flags[flagKey] as? [String: Any],
              flag["enabled"] as? Bool == true,
              let metadata = flag["metadata"] as? [String: Any] else { return nil }
        if let text = metadata["payload"] as? String {
            return object(Data(text.utf8)).flatMap(read(payload:))
        }
        return (metadata["payload"] as? [String: Any]).flatMap(read(payload:))
    }

    static func read(payload: [String: Any]) -> FeedbackPrompt? {
        guard let id = payload["id"] as? String, isId(id) else { return nil }
        let gift = (payload["gift"] as? String).flatMap(Gift.init)
        guard payload["gift"] == nil || gift != nil else { return nil }
        var copies: [String: Copy] = [:]
        for (language, value) in payload["text"] as? [String: Any] ?? [:] {
            guard let text = value as? [String: Any] else { continue }
            copies[language.lowercased()] = Copy(title: clean(text["title"], limit: maxTitle), body: clean(text["body"], limit: maxBody))
        }
        return FeedbackPrompt(id: id, gift: gift, copies: copies)
    }

    private static func object(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private static func isId(_ id: String) -> Bool {
        (1...40).contains(id.count) && id.allSatisfy { $0.isASCII && ($0.isLowercase || $0.isNumber || $0 == "-") }
    }

    private static func clean(_ value: Any?, limit: Int) -> String? {
        guard let text = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return String(text.prefix(limit))
    }
}

public enum FeedbackAnswer: String, Equatable, CaseIterable, Sendable {
    case worksWell = "works_well"
    case other
}

@MainActor
@Observable
public final class FeedbackPromptModel {
    public enum Step: Equatable, Sendable {
        case wrapped
        case opened
        case question
        case copy
        case sent
    }

    public private(set) var step: Step
    public private(set) var answer: FeedbackAnswer?
    public private(set) var copied = false
    public var note = ""

    public let title: String
    public let detail: String
    public let giftUntil: Date?
    let supportEmail: String
    private let promptId: String
    private let appName: String
    private let version: String
    private let telemetry: Telemetry
    private let openURL: @MainActor (URL) async -> Bool
    private let copyText: @MainActor (String) -> Void
    private let close: @MainActor () -> Void
    @ObservationIgnored private var dismissReported = false

    public init(
        prompt: FeedbackPrompt,
        giftUntil: Date? = nil,
        appName: String,
        version: String,
        language: String? = Bundle.main.preferredLocalizations.first,
        telemetry: Telemetry = .shared,
        supportEmail: String = PreRatingRules.supportEmail,
        openURL: @escaping @MainActor (URL) async -> Bool,
        copyText: @escaping @MainActor (String) -> Void,
        close: @escaping @MainActor () -> Void
    ) {
        let copy = prompt.copy(for: language)
        title = copy.title ?? PreRatingText.ratingTitle(appName)
        detail = copy.body ?? FeedbackPromptText.detail
        self.giftUntil = prompt.gift == nil ? nil : giftUntil
        step = prompt.gift == nil || giftUntil == nil ? .question : .wrapped
        promptId = prompt.id
        self.appName = appName
        self.version = version
        self.telemetry = telemetry
        self.supportEmail = supportEmail
        self.openURL = openURL
        self.copyText = copyText
        self.close = close
    }

    public var canSend: Bool {
        answer == nil && !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func shown() {
        telemetry.track(.feedbackPromptViewed, ["prompt": .string(promptId)])
    }

    public func open() {
        guard step == .wrapped else { return }
        step = .opened
    }

    public func ask() {
        guard step == .opened else { return }
        step = .question
    }

    public func worksWell() {
        guard step == .question, answer == nil else { return }
        record(.worksWell)
        step = .sent
    }

    public func send() async {
        guard step == .question, canSend else { return }
        record(.other)
        guard let url = PreRatingRules.mailURL(to: supportEmail, subject: PreRatingText.mailSubject(appName), body: mailBody) else {
            step = .copy
            return
        }
        step = await openURL(url) ? .sent : .copy
    }

    public func copyNote() {
        guard step == .copy else { return }
        copyText("\(supportEmail)\n\n\(mailBody)")
        copied = true
    }

    public func finish() {
        sheetClosed()
        close()
    }

    public func sheetClosed() {
        guard answer == nil, !dismissReported else { return }
        dismissReported = true
        telemetry.track(.feedbackPromptDismissed, ["prompt": .string(promptId)])
    }

    private var mailBody: String {
        PreRatingRules.mailBody(feedback: note, rating: nil, version: version)
    }

    private func record(_ choice: FeedbackAnswer) {
        answer = choice
        telemetry.track(.feedbackPromptAnswered, ["prompt": .string(promptId), "answer": .string(choice.rawValue)])
    }
}
