import Foundation
import Observation

// The rating sheet in front of the App Store review request (roadmap P3-20),
// as the owner's other app has it: a star question first; four or five stars
// thank the user and offer the App Store's own rating prompt, then (when the
// app's App Store id is known) a written review; one to three stars ask what
// could be better and hand the answer to the mail app, addressed to support.
// Closing it at any step is fine. The watch that decides when it opens is
// `ReviewPromptWatch`; the App target presents `PreRatingSheet` and hands it
// the request (`ReviewPromptWatch.requestFromSheet`) and the URL opener, so the
// kit needs no StoreKit.

/// The sheet's steps, in the order they can come.
public enum PreRatingStep: String, Equatable, CaseIterable {
    /// One to five stars.
    case rating
    /// One to three stars: what could be better, sent by mail.
    case feedback
    /// Four or five stars: thanks, and "Rate on the App Store".
    case thanksRating = "thanks_rating"
    /// After the App Store request: "Write a review", when the app's App Store id is known.
    case thanksComment = "thanks_comment"
}

public enum PreRatingRules {
    /// The fewest stars that lead on to the App Store.
    public static let happyRating = 4
    public static let stars = 1...5

    /// The support address the privacy policy and the App Store page give (roadmap D8).
    public static let supportEmail = "celik@alifirat.xyz"
    /// The app's numeric App Store id, for the written review's link. Not in the repository yet: with none, the sheet ends after the App Store request and offers no written review. Fill it in (App Store Connect, App Information, Apple ID) to turn the last step on.
    public static let appStoreId: String? = nil

    /// The step a rating leads to.
    public static func step(after rating: Int) -> PreRatingStep {
        rating >= happyRating ? .thanksRating : .feedback
    }

    /// The App Store's "write a review" page for an app id; nil without one.
    public static func writeReviewURL(appStoreId: String?) -> URL? {
        guard let id = appStoreId, !id.isEmpty, id.allSatisfy(\.isNumber) else { return nil }
        return URL(string: "https://apps.apple.com/app/id\(id)?action=write-review")
    }

    /// A `mailto:` link with the subject and body filled in, every character outside the unreserved set escaped (so an `&` or `=` in the text cannot end the field).
    public static func mailURL(to address: String, subject: String, body: String) -> URL? {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        func escaped(_ text: String) -> String {
            text.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        }
        return URL(string: "mailto:\(address)?subject=\(escaped(subject))&body=\(escaped(body))")
    }

    /// The mail's body: what the user wrote, then the rating and the version, so a reply has the context.
    public static func mailBody(feedback: String, rating: Int?, version: String) -> String {
        var lines = [feedback.trimmingCharacters(in: .whitespacesAndNewlines), ""]
        if let rating { lines.append("Rating: \(rating)/5") }
        lines.append("Version: \(version)")
        return lines.joined(separator: "\n")
    }
}

/// The sheet's state and actions (the other app's `onDismiss(rating:)`, `onComplete(rating:)` and `onSkip`).
@MainActor
@Observable
public final class PreRatingModel {
    public private(set) var step: PreRatingStep = .rating
    /// The stars chosen; nil until the first tap.
    public private(set) var rating: Int?
    /// The feedback being written.
    public var feedback = ""
    /// The mail app was handed the feedback: the step shows its thanks.
    public private(set) var feedbackSent = false
    /// The sheet ran to its end (no `prerating_dismissed` then).
    public private(set) var finished = false

    public let appName: String
    private let version: String
    private let telemetry: Telemetry
    private let writeReviewURL: URL?
    private let supportEmail: String
    private let requestReview: @MainActor () -> Bool
    private let openURL: @MainActor (URL) -> Void
    private let close: @MainActor () -> Void
    /// `prerating_dismissed` went out (once per sheet).
    @ObservationIgnored private var dismissReported = false

    /// - Parameters:
    ///   - requestReview: Asks iOS for its rating prompt (the watch's `requestFromSheet`); answers whether the request was made.
    ///   - openURL: Opens the mail link or the App Store's review page.
    ///   - close: Takes the sheet down.
    public init(
        appName: String,
        version: String,
        telemetry: Telemetry = .shared,
        writeReviewURL: URL? = PreRatingRules.writeReviewURL(appStoreId: PreRatingRules.appStoreId),
        supportEmail: String = PreRatingRules.supportEmail,
        requestReview: @escaping @MainActor () -> Bool,
        openURL: @escaping @MainActor (URL) -> Void,
        close: @escaping @MainActor () -> Void
    ) {
        self.appName = appName
        self.version = version
        self.telemetry = telemetry
        self.writeReviewURL = writeReviewURL
        self.supportEmail = supportEmail
        self.requestReview = requestReview
        self.openURL = openURL
        self.close = close
    }

    /// Whether the written review's step can come (the app's App Store id is known).
    public var offersWrittenReview: Bool { writeReviewURL != nil }

    /// A star was tapped: the rating is kept and reported once, and the sheet moves on to the step it leads to.
    public func choose(_ stars: Int) {
        guard step == .rating, PreRatingRules.stars.contains(stars) else { return }
        rating = stars
        telemetry.track(.preratingAnswered, ["rating": .number(Double(stars))])
        step = PreRatingRules.step(after: stars)
    }

    /// Whether the feedback can be sent: something written.
    public var canSend: Bool {
        !feedback.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// "Send": the mail app opens with the feedback, addressed to support; the step shows its thanks.
    public func sendFeedback() {
        guard step == .feedback, canSend else { return }
        let subject = String(localized: "prerating.mail.subject", defaultValue: "Feedback on \(appName)")
        if let url = PreRatingRules.mailURL(to: supportEmail, subject: subject, body: PreRatingRules.mailBody(feedback: feedback, rating: rating, version: version)) {
            openURL(url)
        }
        feedbackSent = true
    }

    /// "Rate on the App Store": iOS is asked for its prompt; then the written review's step, or the end when there is none.
    public func rateOnAppStore() {
        guard step == .thanksRating else { return }
        _ = requestReview()
        if offersWrittenReview {
            step = .thanksComment
        } else {
            finish()
        }
    }

    /// "Write a review": the App Store's review page, and the end.
    public func writeReview() {
        guard step == .thanksComment, let url = writeReviewURL else { return }
        openURL(url)
        finish()
    }

    /// The last step's "Done".
    public func finish() {
        finished = true
        close()
    }

    /// "Not now", at any step before the end: `prerating_dismissed`, and the sheet goes.
    public func skip() {
        reportDismissed()
        close()
    }

    /// The sheet is gone, however it went (a swipe down included): `prerating_dismissed` unless it ran to its end or was already reported.
    public func sheetClosed() {
        reportDismissed()
    }

    private func reportDismissed() {
        guard !finished, !dismissReported else { return }
        // After the feedback went to the mail app the sheet has done its job: closing it is its end.
        if step == .feedback, feedbackSent {
            finished = true
            return
        }
        dismissReported = true
        telemetry.track(.preratingDismissed, ["step": .string(step.rawValue), "rating": rating.map { TelemetryProp.number(Double($0)) }])
    }
}
