import Foundation

extension BlockerRules {
    @discardableResult
    public static func apply(_ action: ScheduleAction, to store: PersistedStore) throws -> ScheduleResult {
        var result = ScheduleResult(blocks: [])
        try store.updateList(ScheduledBlock.self, for: .schedules) { stored in
            result = apply(stored, action)
            stored = result.blocks
        }
        return result
    }

    @discardableResult
    public static func setStrict(_ value: Bool, in store: PersistedStore) throws -> Event? {
        var event: Event?
        try store.update(Bool.self, for: .strict, replacingUnreadable: true) { stored in
            event = strictModeEvent(before: stored ?? false, value: value)
            stored = value
        }
        return event
    }

    @discardableResult
    public static func setEnabled(_ value: Bool, source: String?, in store: PersistedStore) throws -> Event? {
        try store.update(Bool.self, for: .screenTimeEnabled, replacingUnreadable: true) { $0 = value }
        return blockingSwitchEvent(value, source: source)
    }

    @discardableResult
    public static func enableAfterFirstSelection(count: Int, hadSelection: Bool, in store: PersistedStore) throws -> Event? {
        let enabled = store.value(Bool.self, for: .screenTimeEnabled) ?? false
        guard firstSelectionEnablesBlocking(count: count, hadSelection: hadSelection, enabled: enabled, type: .tasks) else { return nil }
        try store.update(Bool.self, for: .screenTimeEnabled, replacingUnreadable: true) { $0 = true }
        return Event(event: .blockingEnabled, props: ["source": .string("auto")])
    }

    @discardableResult
    public static func enableForFirstItem(selectionCount: Int, in store: PersistedStore) throws -> Event? {
        guard selectionCount > 0, store.value(Bool.self, for: .screenTimeEnabled) == nil else { return nil }
        try store.update(Bool.self, for: .screenTimeEnabled, replacingUnreadable: true) { $0 = true }
        return Event(event: .blockingEnabled, props: ["source": .string("auto")])
    }

    public static func appsChosen(count: Int, hadSelection: Bool, source: String, type: PickerType, in store: PersistedStore) throws -> [Event] {
        var events = [appsPickerEvent(count: count, source: source, type: type)]
        if type == .tasks, let auto = try enableAfterFirstSelection(count: count, hadSelection: hadSelection, in: store) {
            events.append(auto)
        }
        return events
    }

    public static func startFocus(durationMinutes: Double, source: String?, in store: PersistedStore, now: Date, id: String) throws -> (session: FocusSession, events: [Event]) {
        let started = focusStartedEvent(durationMinutes: durationMinutes, source: source)
        let events = try reportFocusEndIfDue(in: store, now: now).map { [$0, started] } ?? [started]
        let session = createFocusSession(durationMinutes: durationMinutes, now: now, id: id)
        try store.update(FocusSession.self, for: .focus) { stored in stored = session }
        try store.update(FocusTelemetryMarker.self, for: .focusTelemetry, replacingUnreadable: true) { $0 = FocusTelemetryMarker(id: id, ended: false) }
        return (session, events)
    }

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
    public func track(_ events: [BlockerRules.Event]) {
        for event in events { track(event.event, event.props.mapValues { Optional($0) }) }
    }

    public func track(_ event: BlockerRules.Event?) {
        if let event { track(event.event, event.props.mapValues { Optional($0) }) }
    }
}
