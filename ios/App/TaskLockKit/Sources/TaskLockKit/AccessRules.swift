import Foundation

public enum PaywallGroup: String, Codable, CaseIterable, Sendable {
    case existing
    case free
    case hard
    case unassigned
}

public struct AccessRecord: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var group: PaywallGroup?
    public var sandbox: Bool
    public var off: Bool
    public var closed: Bool
    public var openUntil: Double?
    public var setUpAt: Double?

    public init(group: PaywallGroup? = nil, sandbox: Bool = false, off: Bool = false, closed: Bool = false, openUntil: Double? = nil, setUpAt: Double? = nil) {
        self.group = group
        self.sandbox = sandbox
        self.off = off
        self.closed = closed
        self.openUntil = openUntil
        self.setUpAt = setUpAt
    }

    private enum CodingKeys: String, CodingKey {
        case v, group, sandbox, off, closed, openUntil, setUpAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard Lenient.integer(container, .v) == AccessRecord.currentVersion else {
            throw DecodingError.dataCorruptedError(forKey: .v, in: container, debugDescription: "Not an access record of the version this build reads.")
        }
        if let name = Lenient.string(container, .group) {
            group = PaywallGroup(rawValue: name) ?? .existing
        } else {
            group = nil
        }
        sandbox = Lenient.boolean(container, .sandbox) ?? false
        off = Lenient.boolean(container, .off) ?? false
        closed = Lenient.boolean(container, .closed) ?? false
        openUntil = Lenient.number(container, .openUntil)
        setUpAt = Lenient.number(container, .setUpAt)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(AccessRecord.currentVersion, forKey: .v)
        try container.encodeIfPresent(group, forKey: .group)
        try container.encode(sandbox, forKey: .sandbox)
        try container.encode(off, forKey: .off)
        try container.encode(closed, forKey: .closed)
        try container.encodeIfPresent(openUntil, forKey: .openUntil)
        try container.encodeIfPresent(setUpAt, forKey: .setUpAt)
    }
}

public enum AccessRules {
    public static let firstBuild = 46
    public static let metadataKey = "paywall"
    public static let decidesWithinMs: Double = 24 * 60 * 60 * 1000
    public static let continuesForMs: Double = 24 * 60 * 60 * 1000

    public enum Origin: Equatable, Sendable {
        case build(Int)
        case sandbox
        case unknown
    }

    public enum Setting: String, Equatable, Sendable {
        case free
        case hard
        case off
    }

    public struct Facts: Equatable, Sendable {
        public var configured: Bool
        public var premium: Bool
        public var confirmed: Bool
        public var plansReady: Bool
        public var setUp: Bool
        public var storeAsked: Bool

        public init(configured: Bool, premium: Bool, confirmed: Bool, plansReady: Bool, setUp: Bool, storeAsked: Bool = true) {
            self.configured = configured
            self.premium = premium
            self.confirmed = confirmed
            self.plansReady = plansReady
            self.setUp = setUp
            self.storeAsked = storeAsked
        }
    }

    public static func origin(originalVersion: String, production: Bool) -> Origin {
        guard production else { return .sandbox }
        guard let build = Int(originalVersion.trimmingCharacters(in: .whitespaces)), build > 0 else { return .unknown }
        return .build(build)
    }

    public static func setting(current: String?, all: [String?]) -> Setting {
        if all.contains(Setting.off.rawValue) || current == Setting.off.rawValue { return .off }
        return current.flatMap(Setting.init(rawValue:)) ?? .free
    }

    public static func starting(stored text: String?, otherKeys: [String]) -> AccessRecord {
        guard let text else { return AccessRecord(group: otherKeys.isEmpty ? nil : .existing) }
        return StoredJSON.decode(AccessRecord.self, text) ?? AccessRecord(group: .existing)
    }

    public static func asksOrigin(_ record: AccessRecord) -> Bool {
        record.group == nil || record.sandbox
    }

    public static func decided(_ record: AccessRecord, origin: Origin?, setting: Setting?, setUp: Bool, nowMs: Double) -> AccessRecord {
        var next = record
        if let setting { next.off = setting == .off }
        if setUp, next.setUpAt == nil { next.setUpAt = nowMs }
        if record.sandbox, case .build? = origin {
            next.sandbox = false
            next.group = nil
            next.closed = false
            next.openUntil = nil
        }
        guard next.group == nil else { return next }
        if case .build(let build)? = origin, build < firstBuild {
            next.group = .existing
            return next
        }
        if let setUpAt = next.setUpAt, abs(nowMs - setUpAt) > decidesWithinMs {
            next.group = .unassigned
            return next
        }
        guard let origin, origin != .unknown, let setting else { return next }
        switch setting {
        case .off: next.group = .unassigned
        case .free: next.group = .free
        case .hard: next.group = .hard
        }
        next.sandbox = origin == .sandbox
        return next
    }

    public static func continues(_ record: AccessRecord, nowMs: Double) -> Bool {
        guard let openUntil = record.openUntil else { return false }
        return nowMs < openUntil && openUntil - nowMs <= continuesForMs
    }

    public static func isClosed(_ record: AccessRecord, _ facts: Facts, nowMs: Double) -> Bool {
        guard record.group == .hard, !record.off, facts.configured || !facts.storeAsked, !facts.premium, facts.setUp else { return false }
        if continues(record, nowMs: nowMs) { return false }
        return record.closed || (facts.confirmed && facts.plansReady)
    }

    public static func locksEnd(_ record: AccessRecord, premium: Bool, cancelledEnd: Date?) -> Date? {
        record.group == .hard && !record.off && premium ? cancelledEnd : nil
    }
}
