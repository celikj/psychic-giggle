import Foundation

public enum ItemsBridge {
    public enum Request: Equatable {
        case daily(ItemRules.DailyAction)
        case habit(ItemRules.HabitAction)
        case emergencyPass
    }

    public enum BridgeError: Error, Equatable {
        case invalidRequest(String)
    }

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
