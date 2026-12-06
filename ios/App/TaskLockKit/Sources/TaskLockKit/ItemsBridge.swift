import Foundation

/// Everything of the `Items` bridge (src/native/items.ts, roadmap P3-02) but
/// the Capacitor glue: the App target's `ItemsPlugin` is a thin adapter that
/// hands `apply(request)` here and resolves or rejects with what comes back.
///
/// `apply({ kind: 'daily', action })`, `apply({ kind: 'habit', action })` and
/// `apply({ kind: 'emergency_pass' })` carry out one of the web store's
/// forwarded requests on iOS, where native code is the only writer of
/// `tl_dailies`, `tl_habits` and `tl_emergency_pass`. The request is decoded
/// from the JSON the web layer sends (a kind, a type or a member this build
/// does not know is refused), applied through the one writer of its key, and
/// the events it causes are sent once through `Telemetry`, here and never by
/// the web layer.
public enum ItemsBridge {
    public enum Request: Equatable {
        case daily(ItemRules.DailyAction)
        case habit(ItemRules.HabitAction)
        case emergencyPass
    }

    public enum BridgeError: Error, Equatable {
        /// Not a request this build could read: `INVALID_ACTION`.
        case invalidRequest(String)
    }

    /// The request's `kind`, and its `action` as JSON (nil when absent).
    public static func request(kind: String?, action: Data?) throws -> Request {
        switch kind {
        case "daily":
            guard let action else { throw BridgeError.invalidRequest("a daily request needs an action") }
            return .daily(try JSONDecoder().decode(ItemRules.DailyAction.self, from: action))
        case "habit":
            guard let action else { throw BridgeError.invalidRequest("a habit request needs an action") }
            return .habit(try JSONDecoder().decode(ItemRules.HabitAction.self, from: action))
        case "emergency_pass":
            return .emergencyPass
        default:
            throw BridgeError.invalidRequest("not a kind of request this build knows")
        }
    }

    /// Carries one request out through the one writer of its key and sends what it caused. Throws, with nothing stored and nothing sent, when the stored value could not be fully read.
    ///
    /// Main actor: `Telemetry` is main thread only, and the screens' models that show the change are main actor.
    @MainActor
    public static func carryOut(_ request: Request, store: PersistedStore = .shared, telemetry: Telemetry = .shared, now: Date = Date(), timeZone: TimeZone = .current) throws {
        switch request {
        case .daily(let action):
            telemetry.track(try ItemRules.apply(action, to: store))
        case .habit(let action):
            telemetry.track(try ItemRules.apply(action, to: store))
        case .emergencyPass:
            let strict = store.value(Bool.self, for: .strict) ?? false
            let today = TasksFormat.localDay(now, timeZone: timeZone)
            let result = try ItemRules.startEmergencyPass(in: store, today: today, now: now.timeIntervalSince1970 * 1000, strictEnabled: strict)
            telemetry.track(result.events)
        }
    }
}
