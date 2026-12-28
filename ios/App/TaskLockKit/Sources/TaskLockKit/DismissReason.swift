import Foundation

public enum DismissReasonRules {
    public static let reasons: [Reason] = [.tooExpensive, .maybeLater, .notNeeded, .other]

    public enum Reason: String, Equatable, CaseIterable {
        case tooExpensive = "too_expensive"
        case maybeLater = "maybe_later"
        case notNeeded = "not_needed"
        case other

        public var asAnswer: Answer {
            Answer(rawValue: rawValue) ?? .other
        }
    }

    public enum Answer: String, Equatable, CaseIterable {
        case tooExpensive = "too_expensive"
        case maybeLater = "maybe_later"
        case notNeeded = "not_needed"
        case other
        case skipped
    }

    public static let askedValue = "{\"v\":1}"

    public static func isAsked(_ text: String?) -> Bool {
        DismissReasonAsked.isAsked(text)
    }

    public static func isAsked(in store: PersistedStore) -> Bool {
        do {
            return isAsked(try store.text(forKey: StoredKey.paywallReasonAsked.rawValue))
        } catch {
            return true
        }
    }

    public struct AskingItem: Equatable {
        public let source: String
        public let trigger: String
        public let itemType: String?

        public init(source: String, trigger: String, itemType: String? = nil) {
            self.source = source
            self.trigger = trigger
            self.itemType = itemType
        }
    }

    public struct AskInputs: Equatable {
        public var via: PaywallActions.Via
        public var source: String
        public var trigger: String
        public var converted: Bool
        public var asked: Bool
        public var isPremium: Bool
        public var purchaseInFlight: Bool
        public var purchasePending: Bool

        public init(via: PaywallActions.Via, source: String, trigger: String, converted: Bool, asked: Bool, isPremium: Bool, purchaseInFlight: Bool, purchasePending: Bool) {
            self.via = via
            self.source = source
            self.trigger = trigger
            self.converted = converted
            self.asked = asked
            self.isPremium = isPremium
            self.purchaseInFlight = purchaseInFlight
            self.purchasePending = purchasePending
        }
    }

    public static func shouldAsk(_ i: AskInputs) -> Bool {
        if i.asked || i.converted || i.isPremium { return false }
        if i.purchaseInFlight || i.purchasePending { return false }
        if i.via != .close { return false }
        if i.trigger == "proactive" { return false }
        return true
    }

    public struct AnswerProps: Equatable {
        public let reason: Answer
        public let source: String
        public let trigger: String
        public let itemType: String?

        public init(reason: Answer, source: String, trigger: String, itemType: String?) {
            self.reason = reason
            self.source = source
            self.trigger = trigger
            self.itemType = itemType
        }
    }

    public static func answerToSend(_ asking: AskingItem?, _ reason: Answer, isPremium: Bool) -> AnswerProps? {
        guard let asking, !isPremium else { return nil }
        return AnswerProps(reason: reason, source: asking.source, trigger: asking.trigger, itemType: asking.itemType)
    }
}
