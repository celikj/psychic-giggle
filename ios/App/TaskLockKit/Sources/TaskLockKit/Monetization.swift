import Foundation

// Models of the three keys P1-17 added: the paywall dismiss-reason flag
// (`src/lib/dismissReason.ts`), the RevenueCat attribute bookkeeping
// (`src/lib/revenueAttributes.ts`) and the review prompt state
// (`src/lib/reviewPrompt.ts`). All three are additive: an install that last
// ran 1.1 or earlier has none of them, and absent reads as the web layer's
// "nothing yet" for each. Each model is lenient exactly where the web layer's
// parser is.

/// `tl_paywall_reason_asked`: the paywall dismiss-reason question was shown on this install (answered or skipped), so it is never asked again.
///
/// The web layer writes `{"v":1}`, but only asks whether the key exists: any text at all, unreadable included, counts as asked (`parseAsked`), because asking twice is worse than not asking. `isAsked(_:)` is that rule; the struct is only what this build writes.
public struct DismissReasonAsked: Codable, Equatable, Hashable {
    public static let currentVersion = 1

    public var v: Int

    public init(v: Int = DismissReasonAsked.currentVersion) {
        self.v = v
    }

    /// The value written when the question is shown.
    public static let asked = DismissReasonAsked()

    /// Whether the question counts as asked, given the stored text (nil when the key is absent).
    public static func isAsked(_ text: String?) -> Bool {
        text != nil
    }
}

/// `tl_rc_attributes`: which RevenueCat subscriber attributes RevenueCat has confirmed (`sent`), and which were asked for and not confirmed yet (`pending`), so a value set offline survives a relaunch.
///
/// Lenient as `parseSent`: a record whose `v` is not 1, or whose `sent` is not an object, reads as nothing confirmed (`empty`); in `sent` and `pending`, an entry whose key is not a known attribute or whose value is not one of its allowed values is dropped. Losing an entry only means it is written to RevenueCat again, which is harmless.
public struct RevenueAttributesState: Codable, Equatable {
    public static let currentVersion = 1

    /// The attributes and their allowed values, as `RC_ATTRIBUTE_VALUES` in `src/lib/revenueAttributes.ts` lists them (the Vitest suite holds the two together). `tl_install_week` is apart: an ISO week (`2026-W49`) or `pre`.
    public static let allowedValues: [String: [String]] = [
        "tl_onboarding": ["completed", "skipped"],
        "tl_first_item": ["typed", "suggestion", "none"],
        "tl_try_now": ["started", "declined", "locked_by_item", "unavailable"],
        "tl_first_shield": ["tasks", "schedule", "focus"],
        "tl_paywall_dismiss": ["too_expensive", "maybe_later", "not_needed", "other", "skipped"],
    ]
    public static let installWeekKey = "tl_install_week"

    /// Confirmed by RevenueCat.
    public var sent: [String: String]
    /// Asked for, not confirmed yet.
    public var pending: [String: String]

    public init(sent: [String: String] = [:], pending: [String: String] = [:]) {
        self.sent = sent
        self.pending = pending
    }

    public static let empty = RevenueAttributesState()

    /// Whether the web layer keeps this attribute: a known key with an allowed value.
    public static func isAllowed(key: String, value: String) -> Bool {
        if key == installWeekKey { return value == "pre" || isISOWeek(value) }
        return allowedValues[key]?.contains(value) ?? false
    }

    /// `^\d{4}-W\d{2}$`, ASCII digits only.
    static func isISOWeek(_ text: String) -> Bool {
        let chars = Array(text)
        guard chars.count == 8, chars[4] == "-", chars[5] == "W" else { return false }
        return (chars[0..<4] + chars[6..<8]).allSatisfy { $0.isASCII && $0.isNumber }
    }

    private enum CodingKeys: String, CodingKey {
        case v, sent, pending
    }

    /// A JSON object read as text attributes, or an array (JavaScript's `typeof` calls it an object too, and keeps none of its entries).
    private enum AttributeMap: Decodable {
        case map([String: String])

        var entries: [String: String] {
            if case let .map(entries) = self { return entries }
            return [:]
        }

        init(from decoder: Decoder) throws {
            if let raw = try? decoder.singleValueContainer().decode([String: Lenient.Text].self) {
                var kept: [String: String] = [:]
                for (key, value) in raw {
                    if case let .text(text) = value, RevenueAttributesState.isAllowed(key: key, value: text) { kept[key] = text }
                }
                self = .map(kept)
            } else if (try? decoder.singleValueContainer().decode([Lenient.Text].self)) != nil {
                self = .map([:])
            } else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not an object of attributes."))
            }
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard Lenient.integer(container, .v) == RevenueAttributesState.currentVersion else {
            throw DecodingError.dataCorruptedError(forKey: .v, in: container, debugDescription: "Not an attribute record of the version this build reads.")
        }
        // `sent` must be there and be an object; `pending` may be anything, and is empty unless it is an object.
        sent = try container.decode(AttributeMap.self, forKey: .sent).entries
        pending = ((try? container.decodeIfPresent(AttributeMap.self, forKey: .pending)) ?? nil)?.entries ?? [:]
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(RevenueAttributesState.currentVersion, forKey: .v)
        try container.encode(sent, forKey: .sent)
        try container.encode(pending, forKey: .pending)
    }

    /// What the web layer makes of the stored text: the record, or an empty one for anything it cannot use.
    public static func reading(_ text: String?) -> RevenueAttributesState {
        StoredJSON.decode(RevenueAttributesState.self, text) ?? .empty
    }
}

/// `tl_review_prompt`: how many distinct days had an unlock (counted from the build that added it), and when and in which app version the App Store review prompt was last requested.
///
/// Lenient field by field as `parseReviewState`: a record whose `v` is not 1 reads as `empty`; a count that is not a whole number of zero or more reads as 0; a day that is not `YYYY-MM-DD`, a time that is not a finite number and a version that is not text read as nothing. Reading a value as nothing only delays a request. The web layer writes every field, `null` included, and so does this model.
public struct ReviewPromptState: Codable, Equatable {
    public static let currentVersion = 1

    /// Distinct local days with an unlock.
    public var unlockDays: Int
    /// Local `YYYY-MM-DD` of the latest counted unlock.
    public var lastUnlockDay: String?
    /// Epoch milliseconds of the latest request.
    public var lastRequestedAt: Double?
    /// App version of the latest request, e.g. `1.1.0`.
    public var lastRequestedVersion: String?
    /// Epoch milliseconds the rating sheet (P3-20) was last shown. Absent on every record before P3-20, and then not written, so an older record reads and writes back unchanged.
    public var lastSheetAt: Double?
    /// App version the rating sheet was last shown on.
    public var lastSheetVersion: String?

    public init(unlockDays: Int = 0, lastUnlockDay: String? = nil, lastRequestedAt: Double? = nil, lastRequestedVersion: String? = nil, lastSheetAt: Double? = nil, lastSheetVersion: String? = nil) {
        self.unlockDays = unlockDays
        self.lastUnlockDay = lastUnlockDay
        self.lastRequestedAt = lastRequestedAt
        self.lastRequestedVersion = lastRequestedVersion
        self.lastSheetAt = lastSheetAt
        self.lastSheetVersion = lastSheetVersion
    }

    /// `EMPTY_REVIEW_STATE`: no unlock days yet, never asked.
    public static let empty = ReviewPromptState()

    private enum CodingKeys: String, CodingKey {
        case v, unlockDays, lastUnlockDay, lastRequestedAt, lastRequestedVersion, lastSheetAt, lastSheetVersion
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard Lenient.integer(container, .v) == ReviewPromptState.currentVersion else {
            throw DecodingError.dataCorruptedError(forKey: .v, in: container, debugDescription: "Not a review prompt record of the version this build reads.")
        }
        unlockDays = max(0, Lenient.integer(container, .unlockDays) ?? 0)
        lastUnlockDay = Lenient.string(container, .lastUnlockDay).flatMap { Lenient.isLocalDate($0) ? $0 : nil }
        lastRequestedAt = Lenient.number(container, .lastRequestedAt).flatMap { $0.isFinite ? $0 : nil }
        lastRequestedVersion = Lenient.string(container, .lastRequestedVersion)
        lastSheetAt = Lenient.number(container, .lastSheetAt).flatMap { $0.isFinite ? $0 : nil }
        lastSheetVersion = Lenient.string(container, .lastSheetVersion)
    }

    /// Every field is written, a missing one as `null`, the way `JSON.stringify` writes the web layer's record.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(ReviewPromptState.currentVersion, forKey: .v)
        try container.encode(unlockDays, forKey: .unlockDays)
        try container.encode(lastUnlockDay, forKey: .lastUnlockDay)
        try container.encode(lastRequestedAt, forKey: .lastRequestedAt)
        try container.encode(lastRequestedVersion, forKey: .lastRequestedVersion)
        // P3-20's two fields only once the sheet was shown: a record from before stays the text it was.
        try container.encodeIfPresent(lastSheetAt, forKey: .lastSheetAt)
        try container.encodeIfPresent(lastSheetVersion, forKey: .lastSheetVersion)
    }

    /// What the web layer makes of the stored text: the record, or an empty one for anything it cannot use.
    public static func reading(_ text: String?) -> ReviewPromptState {
        StoredJSON.decode(ReviewPromptState.self, text) ?? .empty
    }
}
