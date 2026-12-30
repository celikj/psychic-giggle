import Foundation

public enum FeedbackMoment {
    public static let quietSeconds: TimeInterval = 4
    public static let invitedQuietSeconds: TimeInterval = 1

    public struct Signals: Equatable {
        public var firstRunDone: Bool
        public var covered: Bool
        public var editing: Bool
        public var touching: Bool
        public var secondsSinceTouch: TimeInterval
        public var locked: Bool
        public var askedRecently: Bool
        public var invited: Bool

        public init(firstRunDone: Bool, covered: Bool, editing: Bool, touching: Bool, secondsSinceTouch: TimeInterval, locked: Bool, askedRecently: Bool, invited: Bool) {
            self.firstRunDone = firstRunDone
            self.covered = covered
            self.editing = editing
            self.touching = touching
            self.secondsSinceTouch = secondsSinceTouch
            self.locked = locked
            self.askedRecently = askedRecently
            self.invited = invited
        }
    }

    public static func isRight(_ signals: Signals) -> Bool {
        guard signals.firstRunDone, !signals.covered, !signals.editing, !signals.touching else { return false }
        if signals.invited { return signals.secondsSinceTouch >= invitedQuietSeconds }
        return !signals.locked && !signals.askedRecently && signals.secondsSinceTouch >= quietSeconds
    }
}

@MainActor
public final class FeedbackQuestion {
    public private(set) var waiting: FeedbackPrompt?

    private let messaging: PostHogMessaging
    private var asked = false

    public init(messaging: PostHogMessaging) {
        self.messaging = messaging
    }

    public func appOpened() {
        asked = false
    }

    public func askOnce() async {
        guard !asked else { return }
        asked = true
        switch await messaging.askForPrompt() {
        case let .prompt(prompt): waiting = prompt
        case .nothing: waiting = nil
        case .noAnswer: break
        }
    }

    public func shown() {
        guard let prompt = waiting else { return }
        messaging.markSeen(prompt.id)
        waiting = nil
    }
}

extension ReviewPromptWatch {
    public func askedRecently(at date: Date) -> Bool {
        let nowMs = date.timeIntervalSince1970 * 1000
        return [paywallClosedAtMs, onboardingClosedAtMs, state.lastSheetAt, state.lastRequestedAt]
            .compactMap { $0 }
            .contains { nowMs >= $0 && nowMs - $0 < ReviewPromptRules.quietSeconds * 1000 }
    }
}
