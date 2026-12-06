import Foundation
#if canImport(CoreFoundation)
import CoreFoundation
#endif

/// A property value an event may carry: text, a number or a boolean, as in
/// `src/lib/telemetry.ts`. A call site writes them as literals:
/// `["step": "goal", "count": 2, "user_set": true]`.
public enum TelemetryProp: Equatable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)

    /// The longest text a property keeps, in UTF-16 units as JavaScript counts them (`MAX_STRING`).
    public static let maxStringUnits = 100

    /// The text after `String.prototype.slice(0, MAX_STRING)`.
    static func clamped(_ text: String) -> String {
        String(decoding: text.utf16.prefix(maxStringUnits), as: UTF16.self)
    }

    /// The value as a Foundation type, for an SDK that takes `[String: Any]`.
    public var anyValue: Any {
        switch self {
        case .string(let value): return value
        case .number(let value): return value
        case .bool(let value): return value
        }
    }

    /// The property a value from JavaScript makes, as the bridge hands it over: text,
    /// a number or a boolean. A boolean arrives as a number object too and is told
    /// apart by its type, so `1` stays a number and `true` stays a boolean. Nil for
    /// anything else, which makes it an absent property.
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

/// `sanitizeProps` in `src/lib/telemetry.ts`: drops absent values and numbers
/// that are not finite, and clamps text, so a stray long value can't bloat an
/// event. It does not decide what may be sent; the event tables in
/// `docs/telemetry.md` do, and a call site that puts user content in a
/// property is wrong with or without it.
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

/// The properties of one event, as the tables in `docs/telemetry.md` list them:
/// the event's own, then the cohort (`install_week`, `days_since_install`),
/// then `plan`, then the build context (`build`, `ios_major`,
/// `distribution`). A later group wins over an earlier one for the same key,
/// so nothing an event passes can overwrite the context.
public func mergedTelemetryProps(_ groups: [[String: TelemetryProp?]]) -> [String: TelemetryProp] {
    var merged: [String: TelemetryProp?] = [:]
    for group in groups {
        for (key, value) in group { merged[key] = value }
    }
    return sanitizeTelemetryProps(merged)
}

/// The subscription state that goes out as `plan` on every event (P1-17).
/// Coarse on purpose: no product, price or renewal details.
public enum TelemetryPlan: String, Sendable, Equatable {
    case free
    case trial
    case premium
    /// Until the monetization state has set it. It is on every event from the
    /// launch on, but never becomes a person property.
    case unknown
}

/// Where the app ran, as `src/native/buildInfo.ts` reports it (`distribution`).
public enum TelemetryDistribution: String, Sendable, Equatable, CaseIterable {
    case appStore = "appstore"
    case testFlight = "testflight"
    case sandbox
    case web
    case unknown

    /// The value an event carries for anything that is not one of the three.
    public static func named(_ value: String) -> TelemetryDistribution {
        TelemetryDistribution(rawValue: value) ?? .unknown
    }
}

/// `build`, `ios_major` and `distribution`: on every event (P1-11). While the
/// web layer exists it reads them (`loadBuildContext`) and hands them over
/// when it configures telemetry, so there is one place that decides them.
public struct TelemetryContext: Equatable, Sendable {
    public var build: String
    public var iosMajor: String
    public var distribution: TelemetryDistribution

    public init(build: String, iosMajor: String, distribution: TelemetryDistribution) {
        self.build = build
        self.iosMajor = iosMajor
        self.distribution = distribution
    }

    /// As event properties.
    public var props: [String: TelemetryProp] {
        [
            "build": .string(build),
            "ios_major": .string(iosMajor),
            "distribution": .string(distribution.rawValue),
        ]
    }

    /// Nothing known yet: every field reads `unknown`, as a missing value does on the web side.
    public static let nothingKnown = TelemetryContext(build: "unknown", iosMajor: "unknown", distribution: .unknown)
}
