import Foundation
#if canImport(CoreFoundation)
import CoreFoundation
#endif

public enum TelemetryProp: Equatable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)

    public static let maxStringUnits = 100

    static func clamped(_ text: String) -> String {
        String(decoding: text.utf16.prefix(maxStringUnits), as: UTF16.self)
    }

    public var anyValue: Any {
        switch self {
        case .string(let value): return value
        case .number(let value): return value
        case .bool(let value): return value
        }
    }

    public init?(_ value: Any) {
        switch value {
        case let number as NSNumber:
            if CFGetTypeID(number) == CFBooleanGetTypeID() { self = .bool(number.boolValue) } else { self = .number(number.doubleValue) }
        case let text as String:
            self = .string(text)
        default:
            return nil
        }
    }
}

extension TelemetryProp: ExpressibleByStringLiteral, ExpressibleByIntegerLiteral, ExpressibleByBooleanLiteral, ExpressibleByFloatLiteral {
    public init(stringLiteral value: String) { self = .string(value) }
    public init(integerLiteral value: Int) { self = .number(Double(value)) }
    public init(booleanLiteral value: Bool) { self = .bool(value) }
    public init(floatLiteral value: Double) { self = .number(value) }
}

public func sanitizeTelemetryProps(_ props: [String: TelemetryProp?]) -> [String: TelemetryProp] {
    var out: [String: TelemetryProp] = [:]
    for (key, value) in props {
        guard let value else { continue }
        switch value {
        case .string(let text): out[key] = .string(TelemetryProp.clamped(text))
        case .number(let number): if number.isFinite { out[key] = .number(number) }
        case .bool(let flag): out[key] = .bool(flag)
        }
    }
    return out
}

public func mergedTelemetryProps(_ groups: [[String: TelemetryProp?]]) -> [String: TelemetryProp] {
    var merged: [String: TelemetryProp?] = [:]
    for group in groups {
        for (key, value) in group { merged[key] = value }
    }
    return sanitizeTelemetryProps(merged)
}

public enum TelemetryPlan: String, Sendable, Equatable {
    case free
    case trial
    case premium
    case unknown
}

public enum TelemetryDistribution: String, Sendable, Equatable, CaseIterable {
    case appStore = "appstore"
    case testFlight = "testflight"
    case sandbox
    case web
    case unknown

    public static func named(_ value: String) -> TelemetryDistribution {
        TelemetryDistribution(rawValue: value) ?? .unknown
    }
}

public struct TelemetryContext: Equatable, Sendable {
    public var build: String
    public var iosMajor: String
    public var distribution: TelemetryDistribution

    public init(build: String, iosMajor: String, distribution: TelemetryDistribution) {
        self.build = build
        self.iosMajor = iosMajor
        self.distribution = distribution
    }

    public var props: [String: TelemetryProp] {
        [
            "build": .string(build),
            "ios_major": .string(iosMajor),
            "distribution": .string(distribution.rawValue),
        ]
    }

    public static let nothingKnown = TelemetryContext(build: "unknown", iosMajor: "unknown", distribution: .unknown)
}
