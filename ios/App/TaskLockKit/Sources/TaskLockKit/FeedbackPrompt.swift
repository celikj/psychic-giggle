import Foundation
import Observation

public struct FeedbackPrompt: Equatable, Sendable {
    public struct Copy: Equatable, Sendable {
        public let title: String?
        public let body: String?
    }

    public static let flagKey = "feedback-prompt"
    static let maxTitle = 120
    static let maxBody = 400

    public let id: String
    let copies: [String: Copy]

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
        var copies: [String: Copy] = [:]
        for (language, value) in payload["text"] as? [String: Any] ?? [:] {
            guard let text = value as? [String: Any] else { continue }
            copies[language.lowercased()] = Copy(title: clean(text["title"], limit: maxTitle), body: clean(text["body"], limit: maxBody))
        }
        return FeedbackPrompt(id: id, copies: copies)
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
    case hardToUse = "hard_to_use"
    case notBlocking = "not_blocking"
    case missingFeature = "missing_feature"
    case other
}

@MainActor
@Observable
public final class FeedbackPromptModel {
    public enum Step: Equatable, Sendable {
        case question
        case note
        case sent
    }

    public private(set) var step: Step = .question
    public private(set) var answer: FeedbackAnswer?
    public var note = ""

    public let title: String
    public let detail: String
    private let promptId: String
    private let appName: String
    private let version: String
    private let telemetry: Telemetry
    private let supportEmail: String
    private let openURL: @MainActor (URL) -> Void
    private let close: @MainActor () -> Void
    @ObservationIgnored private var dismissReported = false

    public init(
        prompt: FeedbackPrompt,
        appName: String,
        version: String,
        language: String? = Bundle.main.preferredLocalizations.first,
        telemetry: Telemetry = .shared,
        supportEmail: String = PreRatingRules.supportEmail,
        openURL: @escaping @MainActor (URL) -> Void,
        close: @escaping @MainActor () -> Void
    ) {
        let copy = prompt.copy(for: language)
        title = copy.title ?? PreRatingText.ratingTitle(appName)
        detail = copy.body ?? FeedbackPromptText.detail
        promptId = prompt.id
        self.appName = appName
        self.version = version
        self.telemetry = telemetry
        self.supportEmail = supportEmail
        self.openURL = openURL
        self.close = close
    }

    public var canSend: Bool {
        !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func shown() {
        telemetry.track(.feedbackPromptViewed, ["prompt": .string(promptId)])
    }

    public func choose(_ choice: FeedbackAnswer) {
        guard step == .question else { return }
        answer = choice
        telemetry.track(.feedbackPromptAnswered, ["prompt": .string(promptId), "answer": .string(choice.rawValue)])
        step = .note
    }

    public func send() {
        guard step == .note, canSend else { return }
        let subject = PreRatingText.mailSubject(appName)
        if let url = PreRatingRules.mailURL(to: supportEmail, subject: subject, body: PreRatingRules.mailBody(feedback: note, rating: nil, version: version)) {
            openURL(url)
        }
        step = .sent
    }

    public func finish() {
        sheetClosed()
        close()
    }

    public func sheetClosed() {
        guard step == .question, !dismissReported else { return }
        dismissReported = true
        telemetry.track(.feedbackPromptDismissed, ["prompt": .string(promptId)])
    }
}
