import Foundation

public enum BlockerBridge {
    public enum Request: Equatable {
        case startFocus(minutes: Double, tryNow: Bool)
        case cancelFocus(reason: BlockerRules.FocusEndReason)
        case appsChosen(count: Int, hadSelection: Bool)
    }

    public enum BridgeError: Error, Equatable {
        case invalidRequest(String)
    }

    public enum Outcome: Equatable {
        case started(Bool)
        case done
    }

    public static func request(kind: String?, fields: Data?) throws -> Request {
        guard let kind else { throw BridgeError.invalidRequest("a blocker request needs a kind") }
        let members = try JSONDecoder().decode(Members.self, from: fields ?? Data("{}".utf8))
        switch kind {
        case "start_focus":
            guard let minutes = members.minutes, minutes.isFinite, minutes > 0 else { throw BridgeError.invalidRequest("a start_focus request needs minutes") }
            return .startFocus(minutes: minutes, tryNow: members.tryNow ?? false)
        case "cancel_focus":
            guard let reason = BlockerRules.FocusEndReason(rawValue: members.reason ?? "cancelled"), reason != .completed else {
                throw BridgeError.invalidRequest("a cancel_focus request needs a reason this build knows")
            }
            return .cancelFocus(reason: reason)
        case "apps_chosen":
            guard let count = members.count, count.isFinite, count >= 0, count.rounded(.down) == count, let hadSelection = members.hadSelection else {
                throw BridgeError.invalidRequest("an apps_chosen request needs a count and hadSelection")
            }
            return .appsChosen(count: Int(count), hadSelection: hadSelection)
        default:
            throw BridgeError.invalidRequest("not a kind of request this build knows")
        }
    }

    private struct Members: Decodable {
        var minutes: Double?
        var tryNow: Bool?
        var reason: String?
        var count: Double?
        var hadSelection: Bool?

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: AnyKey.self)
            minutes = try c.optional("minutes")
            tryNow = try c.optional("tryNow")
            reason = try c.optional("reason")
            count = try c.optional("count")
            hadSelection = try c.optional("hadSelection")
        }
    }

    @MainActor
    public static func carryOut(
        _ request: Request,
        shield: any BlockerFocusShield,
        store: PersistedStore = .shared,
        telemetry: Telemetry = .shared,
        now: Date = Date(),
        newId: () -> String = { UUID().uuidString.lowercased() }
    ) throws -> Outcome {
        switch request {
        case let .startFocus(minutes, tryNow):
            if let running = store.value(FocusSession.self, for: .focus), BlockerRules.isFocusActive(running, now: now) {
                return .started(true)
            }
            let started = try BlockerRules.startFocus(durationMinutes: minutes, source: tryNow ? "try_now" : nil, in: store, now: now, id: newId())
            telemetry.track(started.events)
            let ok = shield.startFocus(id: started.session.id, endsAt: started.session.endsAt, tryNow: tryNow) == .started
            if !ok { telemetry.track(try BlockerRules.cancelFocus(reason: .startFailed, in: store, now: now)) }
            return .started(ok)
        case let .cancelFocus(reason):
            if let session = store.value(FocusSession.self, for: .focus) { shield.cancelFocus(id: session.id) }
            telemetry.track(try BlockerRules.cancelFocus(reason: reason, in: store, now: now))
            return .done
        case let .appsChosen(count, hadSelection):
            telemetry.track(try BlockerRules.enableAfterFirstSelection(count: count, hadSelection: hadSelection, in: store))
            return .done
        }
    }
}
