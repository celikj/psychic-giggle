import Foundation

public struct DismissReasonAsked: Codable, Equatable, Hashable {
    public static let currentVersion = 1

    public var v: Int

    public init(v: Int = DismissReasonAsked.currentVersion) {
        self.v = v
    }

    public static let asked = DismissReasonAsked()

    public static func isAsked(_ text: String?) -> Bool {
        text != nil
    }
}

public struct RevenueAttributesState: Codable, Equatable {
    public static let currentVersion = 1

    public static let allowedValues: [String: [String]] = [
        "tl_onboarding": ["completed", "skipped"],
        "tl_paywall_group": ["existing", "free", "hard", "unassigned"],
        "tl_first_item": ["typed", "suggestion", "none"],
        "tl_try_now": ["started", "declined", "locked_by_item", "unavailable"],
        "tl_first_shield": ["tasks", "schedule", "focus"],
        "tl_paywall_dismiss": ["too_expensive", "maybe_later", "not_needed", "other", "skipped"],
        "tl_acquisition_channel": ["app_store", "social", "video", "friend", "search", "article", "other"],
    ]
    public static let installWeekKey = "tl_install_week"

    public var sent: [String: String]
    public var pending: [String: String]

    public init(sent: [String: String] = [:], pending: [String: String] = [:]) {
        self.sent = sent
        self.pending = pending
    }

    public static let empty = RevenueAttributesState()

    public static func isAllowed(key: String, value: String) -> Bool {
        if key == installWeekKey { return value == "pre" || isISOWeek(value) }
        return allowedValues[key]?.contains(value) ?? false
    }

    static func isISOWeek(_ text: String) -> Bool {
        let chars = Array(text)
        guard chars.count == 8, chars[4] == "-", chars[5] == "W" else { return false }
        return (chars[0..<4] + chars[6..<8]).allSatisfy { $0.isASCII && $0.isNumber }
    }

    private enum CodingKeys: String, CodingKey {
        case v, sent, pending
    }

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
        sent = try container.decode(AttributeMap.self, forKey: .sent).entries
        pending = ((try? container.decodeIfPresent(AttributeMap.self, forKey: .pending)) ?? nil)?.entries ?? [:]
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(RevenueAttributesState.currentVersion, forKey: .v)
        try container.encode(sent, forKey: .sent)
        try container.encode(pending, forKey: .pending)
    }

    public static func reading(_ text: String?) -> RevenueAttributesState {
        StoredJSON.decode(RevenueAttributesState.self, text) ?? .empty
    }
}

public struct ReviewPromptState: Codable, Equatable {
    public static let currentVersion = 1

    public var unlockDays: Int
    public var lastUnlockDay: String?
    public var lastRequestedAt: Double?
    public var lastRequestedVersion: String?
    public var lastSheetAt: Double?
    public var lastSheetVersion: String?

    public init(unlockDays: Int = 0, lastUnlockDay: String? = nil, lastRequestedAt: Double? = nil, lastRequestedVersion: String? = nil, lastSheetAt: Double? = nil, lastSheetVersion: String? = nil) {
        self.unlockDays = unlockDays
        self.lastUnlockDay = lastUnlockDay
        self.lastRequestedAt = lastRequestedAt
        self.lastRequestedVersion = lastRequestedVersion
        self.lastSheetAt = lastSheetAt
        self.lastSheetVersion = lastSheetVersion
    }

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

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(ReviewPromptState.currentVersion, forKey: .v)
        try container.encode(unlockDays, forKey: .unlockDays)
        try container.encode(lastUnlockDay, forKey: .lastUnlockDay)
        try container.encode(lastRequestedAt, forKey: .lastRequestedAt)
        try container.encode(lastRequestedVersion, forKey: .lastRequestedVersion)
        try container.encodeIfPresent(lastSheetAt, forKey: .lastSheetAt)
        try container.encodeIfPresent(lastSheetVersion, forKey: .lastSheetVersion)
    }

    public static func reading(_ text: String?) -> ReviewPromptState {
        StoredJSON.decode(ReviewPromptState.self, text) ?? .empty
    }
}
