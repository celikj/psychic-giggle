import Foundation

/// Everything of the `Blocker` bridge (docs/research/native-blocker-plan.md,
/// section 7) but the Capacitor glue: the App target's `BlockerPlugin` is a
/// thin adapter that hands `apply({ kind, ... })` here and resolves or rejects
/// with what comes back, as `ItemsPlugin` does with `ItemsBridge`.
///
/// `start_focus`, `cancel_focus` and `apps_chosen` carry out, on iOS, the
/// onboarding channel's three handlers (`App.tsx`'s `useOnboardingBridge`
/// deps) and the React intro's fallback, which keep their contract with the
/// native onboarding (#96) and decide nothing themselves. The request is
/// decoded from the JSON the web layer sends (a kind or a member this build
/// does not know is refused, nothing written), applied through the one writer
/// of its key, the focus shield goes through `BlockerFocusShield` to the
/// coordinator, and the events are sent once through `Telemetry`, here and
/// never by the web layer.
public enum BlockerBridge {
    public enum Request: Equatable {
        /// `start_focus`: a session of `minutes`. `tryNow` is the first run's one-off lock (P1-14), reported with `source: try_now`.
        case startFocus(minutes: Double, tryNow: Bool)
        /// `cancel_focus`: `cancelled` by the user, or `start_failed` when native refused a start.
        case cancelFocus(reason: BlockerRules.FocusEndReason)
        /// `apps_chosen`: Apple's picker closed with `count` selected; `hadSelection` says whether the main selection had anything before it opened.
        case appsChosen(count: Int, hadSelection: Bool)
    }

    public enum BridgeError: Error, Equatable {
        /// Not a request this build could read: `INVALID_REQUEST`.
        case invalidRequest(String)
    }

    /// What `apply` resolves with.
    public enum Outcome: Equatable {
        /// `start_focus`: whether native started the focus shield (`{ started }`).
        case started(Bool)
        /// Anything else: `{}`.
        case done
    }

    /// The request's `kind`, with its members as the JSON object the web layer sent. A member that is missing or of the wrong type is an error, so the caller refuses the call and nothing is stored. What is extra is ignored, as a newer web layer's field would be.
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

    /// Carries one request out, as the web handlers did, action for action. Throws, with nothing stored and nothing sent, when a stored value could not be fully read.
    ///
    /// Main actor: `Telemetry` is main thread only, and the coordinator's shield calls are main actor.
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
            // A start for a session that is running answers `started: true` and writes nothing: the channel redelivers what it holds after a reload (plan section 3), as the handler was idempotent.
            if let running = store.value(FocusSession.self, for: .focus), BlockerRules.isFocusActive(running, now: now) {
                return .started(true)
            }
            // The session (`store.startFocus(minutes, 'try_now')`), then the shield; refused (no focus apps chosen): the timer must not run with nothing blocked.
            let started = try BlockerRules.startFocus(durationMinutes: minutes, source: tryNow ? "try_now" : nil, in: store, now: now, id: newId())
            telemetry.track(started.events)
            let ok = shield.startFocus(id: started.session.id, endsAt: started.session.endsAt, tryNow: tryNow)
            if !ok { telemetry.track(try BlockerRules.cancelFocus(reason: .startFailed, in: store, now: now)) }
            return .started(ok)
        case let .cancelFocus(reason):
            // The shield first, then the record, as the handlers did (`st.cancelFocus(s.id)`, then `store.cancelFocus()`).
            if let session = store.value(FocusSession.self, for: .focus) { shield.cancelFocus(id: session.id) }
            telemetry.track(try BlockerRules.cancelFocus(reason: reason, in: store, now: now))
            return .done
        case let .appsChosen(count, hadSelection):
            // The pick itself was reported by whoever opened the picker (the native onboarding, with its own source); the first-selection rule is the bridge's, as it was the web handler's.
            telemetry.track(try BlockerRules.enableAfterFirstSelection(count: count, hadSelection: hadSelection, in: store))
            return .done
        }
    }
}
