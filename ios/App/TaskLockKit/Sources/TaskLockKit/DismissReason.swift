import Foundation

// The paywall dismiss reason (roadmap P1-17), natively since P3-08: after
// the paywall is closed without buying, one optional tap on a fixed list
// says why. Enums only, never free text. Ported one to one from
// src/lib/dismissReason.ts: same decision order, same stored key and value,
// same leniency. The App target's `DismissReasonPresenter` decides after
// each native paywall close, shows the kit's sheet and reports the answer.

/// The paywall dismiss reason's pure rules, held by XCTest
/// (`ReviewPromptTests`) to the cases the web layer's Vitest suite held
/// (`dismissReason.test.ts`).
public enum DismissReasonRules {
    /// `DISMISS_REASONS`, in the order the sheet lists them.
    public static let reasons: [Reason] = [.tooExpensive, .maybeLater, .notNeeded, .other]

    /// `reason` of `paywall_dismiss_reason`.
    public enum Reason: String, Equatable, CaseIterable {
        case tooExpensive = "too_expensive"
        case maybeLater = "maybe_later"
        case notNeeded = "not_needed"
        case other

        public var asAnswer: Answer {
            Answer(rawValue: rawValue) ?? .other
        }
    }

    /// `DismissAnswer`: a reason, or `skipped` (the sheet was closed without an answer).
    public enum Answer: String, Equatable, CaseIterable {
        case tooExpensive = "too_expensive"
        case maybeLater = "maybe_later"
        case notNeeded = "not_needed"
        case other
        case skipped
    }

    /// `tl_paywall_reason_asked`'s stored value, `{"v":1}` as the web layer's `ASKED_VALUE` wrote it (`JSON.stringify({ v: 1 })`).
    public static let askedValue = "{\"v\":1}"

    /// Whether the question counts as asked, given the stored text (nil when the key is absent): anything present counts, an unreadable value included, because asking twice is worse than not asking. `loadAsked`'s rule.
    public static func isAsked(_ text: String?) -> Bool {
        DismissReasonAsked.isAsked(text)
    }

    /// `loadAsked` over the store: absent means not asked; a read that fails (unreadable storage, which couldn't be written either) means do not ask. The two are told apart the way the web's `loadAsked` did — `storage.get` answered `null` for absent and threw only on failure — because `try?` cannot.
    public static func isAsked(in store: PersistedStore) -> Bool {
        do {
            return isAsked(try store.text(forKey: StoredKey.paywallReasonAsked.rawValue))
        } catch {
            return true
        }
    }

    /// What opened the paywall (`PaywallModel.Request`'s strings), kept for the answer's properties.
    public struct AskingItem: Equatable {
        public let source: String
        public let trigger: String
        /// For `stats`: which kind of item's stats the upsell was on.
        public let itemType: String?

        public init(source: String, trigger: String, itemType: String? = nil) {
            self.source = source
            self.trigger = trigger
            self.itemType = itemType
        }
    }

    /// `AskInputs`: one reading of everything the question's rules look at, right after the paywall closed.
    /// The fields are `var` so a caller (the tests, mostly) can build one reading
    /// up from the defaults by tweaking single fields.
    public struct AskInputs: Equatable {
        /// How the paywall closed: the close button, or the limit's own way out ("Add without locking").
        public var via: PaywallActions.Via
        public var source: String
        /// How it opened, as `paywall_viewed` carries it.
        public var trigger: String
        /// Bought or restored while it was open.
        public var converted: Bool
        /// The question was already shown on this install (or its flag can't be read yet).
        public var asked: Bool
        /// Premium by now (e.g. an Ask to Buy approval that landed as it closed).
        public var isPremium: Bool
        /// A purchase or restore was still running when it closed (StoreKit's sheet can be gone while RevenueCat is still confirming), so it may yet turn into Premium.
        public var purchaseInFlight: Bool
        /// A purchase on this paywall ended pending (Ask to Buy): the user did try to buy.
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

    /// Whether to ask, right after the paywall closed:
    /// - only after the close button: "Add without locking" is already an answer to the limit, and the user is on their way to their item;
    /// - never after a `proactive` paywall, one the app opened unasked: the D11 first-unlock offer, and the day-7 weekly report's. A question after one would be the second interruption in a row. That close doesn't use up the one question, so a later paywall the user hit or opened can ask it. A `user`-triggered paywall keeps the question, also the one behind "See Premium" of a report the user opened from Settings;
    /// - never once bought, restored or Premium, never while a purchase or restore is still running, and never after a purchase ended pending (Ask to Buy): the user tried to buy, and may turn out to have;
    /// - at most once per install.
    public static func shouldAsk(_ i: AskInputs) -> Bool {
        if i.asked || i.converted || i.isPremium { return false }
        if i.purchaseInFlight || i.purchasePending { return false }
        if i.via != .close { return false }
        if i.trigger == "proactive" { return false }
        return true
    }

    /// What `answerToSend` sends: the answer with the paywall's context, exactly the properties of `paywall_dismiss_reason`.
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

    /// What to send for an answer, or nil to send nothing: no question open, or the user became Premium while it was (an Ask to Buy approval, a purchase that finished late). Then the question just goes away, unanswered and unreported; it still counts as asked.
    public static func answerToSend(_ asking: AskingItem?, _ reason: Answer, isPremium: Bool) -> AnswerProps? {
        guard let asking, !isPremium else { return nil }
        return AnswerProps(reason: reason, source: asking.source, trigger: asking.trigger, itemType: asking.itemType)
    }
}
