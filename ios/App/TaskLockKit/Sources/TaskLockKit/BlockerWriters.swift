import Foundation

// The native writers of the Blocker tab's keys (roadmap P3-04b;
// docs/research/native-blocker-plan.md, section 4): `tl_schedules`,
// `tl_strict`, `tl_screentime_enabled`, `tl_focus` and `tl_focus_telemetry`.
// They follow the item writers (`ItemWriters.swift`) in every detail:
//
// - **From the store, never from a copy.** Each write reads the key from
//   `PersistedStore` under its lock, changes what it read and stores the
//   result in one step (`updateList` for a list, `update` for a value), so a
//   backup restore or Clear data that changed the key a moment earlier is never
//   written over from a copy a screen was holding.
// - **What could not be fully read is never replaced.** A schedule list
//   holding a block this build cannot read, or a session that does not read as
//   one: the call throws, nothing is stored, nothing is heard, and the caller
//   sends nothing. The flags and the telemetry marker are app state with
//   nothing of the user's in them: a stored value that does not read is
//   replaced by the write, as the web layer's defaults did on read.
// - **Nothing here sends telemetry.** The writers return the events the change
//   caused; `Telemetry.track(_:)` below sends them, once, from where the action
//   was carried out (the screen's model, the `Blocker` bridge, the
//   coordinator).
// - **Formats unchanged.** `ScheduledBlock`, `FocusSession` and
//   `FocusTelemetryMarker` read and write the web layer's JSON losslessly,
//   unknown fields included, an empty `tl_focus` being the text `null`; the
//   old-format fixture tests hold that, so no migration is needed.

extension BlockerRules {
    /// The one native writer of `tl_schedules` (`useStore`'s addSchedule, editSchedule, deleteSchedule and toggleSchedule). Reads the stored list, applies `action` to what it read and stores the result, all inside `PersistedStore.updateList`.
    @discardableResult
    public static func apply(_ action: ScheduleAction, to store: PersistedStore) throws -> ScheduleResult {
        var result = ScheduleResult(blocks: [])
        try store.updateList(ScheduledBlock.self, for: .schedules) { stored in
            result = apply(stored, action)
            stored = result.blocks
        }
        return result
    }

    /// `setStrict`: `useStore`'s `setStrictEnabled`. Writes `tl_strict` and answers `strict_mode_changed` when the setting really changed (absent reads as false, the web hook's default). Nil: it was already that.
    @discardableResult
    public static func setStrict(_ value: Bool, in store: PersistedStore) throws -> Event? {
        var event: Event?
        try store.update(Bool.self, for: .strict, replacingUnreadable: true) { stored in
            event = strictModeEvent(before: stored ?? false, value: value)
            stored = value
        }
        return event
    }

    /// `setEnabled`: writes `tl_screentime_enabled`, and answers `blocking_enabled` / `blocking_disabled` when the change says where it came from (`toggle`, `auto`). The release of the lock that turning it off causes is the coordinator's, as `ScreenTime.stopBlocking` was the hook's.
    @discardableResult
    public static func setEnabled(_ value: Bool, source: String?, in store: PersistedStore) throws -> Event? {
        try store.update(Bool.self, for: .screenTimeEnabled, replacingUnreadable: true) { $0 = value }
        return blockingSwitchEvent(value, source: source)
    }

    /// The first-selection rule as a write (`useScreenTime.chooseApps`'s tail): turns `tl_screentime_enabled` on when this was the first selection for the task lock and the switch is off, and answers `blocking_enabled` with `source: auto`; nil, and nothing written, when there is nothing to change. `hadSelection` is the selection count before the picker opened; the switch is read as the hook's ref was, after the pick.
    @discardableResult
    public static func enableAfterFirstSelection(count: Int, hadSelection: Bool, in store: PersistedStore) throws -> Event? {
        let enabled = store.value(Bool.self, for: .screenTimeEnabled) ?? false
        guard firstSelectionEnablesBlocking(count: count, hadSelection: hadSelection, enabled: enabled, type: .tasks) else { return nil }
        try store.update(Bool.self, for: .screenTimeEnabled, replacingUnreadable: true) { $0 = true }
        return Event(event: .blockingEnabled, props: ["source": .string("auto")])
    }

    /// What the Blocker tab's own picker close does (`useScreenTime.chooseApps`, once Apple's picker answered `count`): reports the pick, then the first-selection rule for the main selection. The focus selection and an empty pick never turn the switch on.
    public static func appsChosen(count: Int, hadSelection: Bool, source: String, type: PickerType, in store: PersistedStore) throws -> [Event] {
        var events = [appsPickerEvent(count: count, source: source, type: type)]
        if type == .tasks, let auto = try enableAfterFirstSelection(count: count, hadSelection: hadSelection, in: store) {
            events.append(auto)
        }
        return events
    }

    /// `startFocus`: `tl_focus` holds the session and `tl_focus_telemetry` names it as the one this build reported as started (the web hook wrote the marker first; the session is written first here, so a session that does not read is refused with nothing stored, as the lists are). `id` is the session's (the caller's `uid()`), as the web hook's `createFocusSession` made one. The start's `focus_started` is returned, not sent.
    ///
    /// A stored session that ran its full length and was not reported yet is reported first (`reportFocusEndIfDue`: its `focus_ended` with `completed`, before this start's `focus_started`), whatever the coordinator's timer did: a start that comes before the timer got to the runout would otherwise write over the session and leave the marker naming one that is no longer stored, and that end was never reported (review of #98). Once, through the marker, whichever of the timer and this comes first; both callers, the screen's model and the `Blocker` bridge, get it here.
    public static func startFocus(durationMinutes: Double, source: String?, in store: PersistedStore, now: Date, id: String) throws -> (session: FocusSession, events: [Event]) {
        let started = focusStartedEvent(durationMinutes: durationMinutes, source: source)
        let events = try reportFocusEndIfDue(in: store, now: now).map { [$0, started] } ?? [started]
        let session = createFocusSession(durationMinutes: durationMinutes, now: now, id: id)
        try store.update(FocusSession.self, for: .focus) { stored in stored = session }
        try store.update(FocusTelemetryMarker.self, for: .focusTelemetry, replacingUnreadable: true) { $0 = FocusTelemetryMarker(id: id, ended: false) }
        return (session, events)
    }

    /// `cancelFocus`: ends the running session early (cancelled by the user, or refused by native: `start_failed`). `focus_ended` with the time in foreground, the marker set to ended, and the session stored as `completed: true` (which is how the web hook stores a cancel too, review 6216022617). No session: the key stays as it is (`null`), nothing to report.
    @discardableResult
    public static func cancelFocus(reason: FocusEndReason, in store: PersistedStore, now: Date) throws -> [Event] {
        var events: [Event] = []
        var ended: FocusTelemetryMarker?
        try store.update(FocusSession.self, for: .focus) { stored in
            guard let session = stored else { return }
            if !session.completed, let event = focusEndedEarlyEvent(session, reason: reason, nowMs: milliseconds(now)) {
                events.append(event)
                ended = FocusTelemetryMarker(id: session.id, ended: true)
            }
            var copy = session
            copy.completed = true
            stored = copy
        }
        if let ended { try store.write(ended, for: .focusTelemetry) }
        return events
    }

    /// The end report of `useStore`'s effect, for a session that ran its full length and is over: `focus_ended` with `completed`, once, then the marker says it was reported. Nil when there is nothing to report: no session, one cancelled, one an older build started, one already reported, or one still running. The coordinator asks when its timer fires at the end (at the second, with the app open), at start, at the foreground and at every tick (the next launch, otherwise), and `startFocus` asks before another session is written.
    @discardableResult
    public static func reportFocusEndIfDue(in store: PersistedStore, now: Date) throws -> Event? {
        let session = store.value(FocusSession.self, for: .focus)
        let marker = store.value(FocusTelemetryMarker.self, for: .focusTelemetry)
        guard shouldReportFocusEnd(marker: marker, session: session), let session, let end = date(fromISO: session.endsAt), milliseconds(end) - milliseconds(now) <= 0 else { return nil }
        try store.write(FocusTelemetryMarker(id: session.id, ended: true), for: .focusTelemetry)
        return focusEndedCompletedEvent(session)
    }
}

extension Telemetry {
    /// Sends blocker events (a schedule change's, Strict Mode's, the switch's, a focus session's), once each, from where the action was carried out and never from a view body.
    public func track(_ events: [BlockerRules.Event]) {
        for event in events { track(event.event, event.props.mapValues { Optional($0) }) }
    }

    /// Sends one blocker event, when there is one.
    public func track(_ event: BlockerRules.Event?) {
        if let event { track(event.event, event.props.mapValues { Optional($0) }) }
    }
}
