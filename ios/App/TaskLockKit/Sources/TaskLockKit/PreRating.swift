import Foundation
import Observation

public enum PreRatingStep: String, Equatable, CaseIterable {
    case rating
    case feedback
    case thanksRating = "thanks_rating"
    case thanksComment = "thanks_comment"
}

public enum PreRatingRules {
    public static let happyRating = 4
    public static let stars = 1...5
    public static let wordHoldSeconds: TimeInterval = 0.9

    public static let supportEmail = "celik@alifirat.xyz"
    public static let appStoreId: String? = "6792368867"

    public static func step(after rating: Int) -> PreRatingStep {
        rating >= happyRating ? .thanksRating : .feedback
    }

    public static func mood(for rating: Int) -> LockMood {
        switch rating {
        case 1: return .strict
        case 2: return .locked
        case 4: return .almost
        case 5: return .open
        default: return .started
        }
    }

    public static func writeReviewURL(appStoreId: String?) -> URL? {
        guard let id = appStoreId, !id.isEmpty, id.allSatisfy(\.isNumber) else { return nil }
        return URL(string: "https://apps.apple.com/app/id\(id)?action=write-review")
    }

    public static func mailURL(to address: String, subject: String, body: String) -> URL? {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        func escaped(_ text: String) -> String {
            text.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        }
        return URL(string: "mailto:\(address)?subject=\(escaped(subject))&body=\(escaped(body))")
    }

    public static func mailBody(feedback: String, rating: Int?, version: String) -> String {
        var lines = [feedback.trimmingCharacters(in: .whitespacesAndNewlines), ""]
        if let rating { lines.append("Rating: \(rating)/5") }
        lines.append("Version: \(version)")
        return lines.joined(separator: "\n")
    }
}

@MainActor
@Observable
public final class PreRatingModel {
    public private(set) var step: PreRatingStep = .rating
    public private(set) var rating: Int?
    public private(set) var lit = 0
    public var feedback = ""
    public private(set) var feedbackSent = false
    public private(set) var finished = false

    public let appName: String
    private let version: String
    private let telemetry: Telemetry
    private let writeReviewURL: URL?
    private let supportEmail: String
    private let requestReview: @MainActor () -> Bool
    private let openURL: @MainActor (URL) -> Void
    private let close: @MainActor () -> Void
    private let after: @MainActor (TimeInterval, @escaping @MainActor () -> Void) -> Void
    @ObservationIgnored private var resting: Int?
    @ObservationIgnored private var taps = 0
    @ObservationIgnored private var dismissReported = false

    public init(
        appName: String,
        version: String,
        telemetry: Telemetry = .shared,
        writeReviewURL: URL? = PreRatingRules.writeReviewURL(appStoreId: PreRatingRules.appStoreId),
        supportEmail: String = PreRatingRules.supportEmail,
        requestReview: @escaping @MainActor () -> Bool,
        openURL: @escaping @MainActor (URL) -> Void,
        close: @escaping @MainActor () -> Void,
        after: @escaping @MainActor (TimeInterval, @escaping @MainActor () -> Void) -> Void = ReviewPromptWatch.mainActorDelay
    ) {
        self.appName = appName
        self.version = version
        self.telemetry = telemetry
        self.writeReviewURL = writeReviewURL
        self.supportEmail = supportEmail
        self.requestReview = requestReview
        self.openURL = openURL
        self.close = close
        self.after = after
    }

    public var offersWrittenReview: Bool { writeReviewURL != nil }

    public func tap(_ stars: Int) {
        guard step == .rating, PreRatingRules.stars.contains(stars) else { return }
        lit = stars
        resting = stars
        taps += 1
        let mine = taps
        after(PreRatingRules.wordHoldSeconds) { [weak self] in
            guard let self, mine == self.taps else { return }
            self.settle()
        }
    }

    private func settle() {
        guard let stars = resting else { return }
        resting = nil
        choose(stars)
    }

    public func choose(_ stars: Int) {
        guard step == .rating, PreRatingRules.stars.contains(stars) else { return }
        rating = stars
        telemetry.track(.preratingAnswered, ["rating": .number(Double(stars))])
        step = PreRatingRules.step(after: stars)
    }

    public var canSend: Bool {
        !feedback.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func sendFeedback() {
        guard step == .feedback, canSend else { return }
        let subject = PreRatingText.mailSubject(appName)
        if let url = PreRatingRules.mailURL(to: supportEmail, subject: subject, body: PreRatingRules.mailBody(feedback: feedback, rating: rating, version: version)) {
            openURL(url)
        }
        feedbackSent = true
    }

    public func rateOnAppStore() {
        guard step == .thanksRating else { return }
        _ = requestReview()
        if offersWrittenReview {
            step = .thanksComment
        } else {
            finish()
        }
    }

    public func writeReview() {
        guard step == .thanksComment, let url = writeReviewURL else { return }
        openURL(url)
        finish()
    }

    public func finish() {
        finished = true
        close()
    }

    public func skip() {
        resting = nil
        reportDismissed()
        close()
    }

    public func sheetClosed() {
        settle()
        reportDismissed()
    }

    private func reportDismissed() {
        guard !finished, !dismissReported else { return }
        if step == .feedback, feedbackSent {
            finished = true
            return
        }
        dismissReported = true
        telemetry.track(.preratingDismissed, ["step": .string(step.rawValue), "rating": rating.map { TelemetryProp.number(Double($0)) }])
    }
}
