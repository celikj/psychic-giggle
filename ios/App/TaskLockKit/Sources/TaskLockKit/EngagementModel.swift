import Foundation
import Observation
import CoreGraphics
#if canImport(EventKit)
import EventKit
#endif

// The engagement pack's model (P3-14): milestones and their celebration, the
// streak forecast, the block statistics, the waiting room's settings and the
// calendar lock. The decisions are EngagementRules.swift; this reads the
// store, keeps the screens' state and carries out what their rows do.

// MARK: - The calendar, behind a protocol

/// Whether the app may read the calendar.
public enum CalendarAccessState: Equatable, Sendable {
    case notDetermined, granted, denied, unavailable
}

/// A calendar as the calendar page lists it.
public struct CalendarInfo: Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    /// The calendar's colour, 0 to 1 each; nil when it has none.
    public let rgb: [Double]?

    public init(id: String, title: String, rgb: [Double]? = nil) {
        self.id = id
        self.title = title
        self.rgb = rgb
    }
}

/// What the calendar lock reads: EventKit on a device, a stand-in in tests.
@MainActor
public protocol CalendarAccess: AnyObject {
    var state: CalendarAccessState { get }
    /// Asks for full access; true when it was granted.
    func request() async -> Bool
    func calendars() -> [CalendarInfo]
    /// Events between the two dates in the given calendars (nil or empty: all).
    func events(from start: Date, to end: Date, calendarIds: [String]?) -> [CalendarEventInput]
    /// Runs `handler` when the calendar database changes.
    func onChange(_ handler: @escaping @MainActor () -> Void)
}

#if canImport(EventKit)
/// The calendar through EventKit. Only the times and an identifier of each event are read.
@MainActor
public final class EventKitCalendarAccess: CalendarAccess {
    private let store = EKEventStore()
    private var token: NSObjectProtocol?

    public init() {}

    public var state: CalendarAccessState {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: return .granted
        case .notDetermined: return .notDetermined
        default: return .denied
        }
    }

    public func request() async -> Bool {
        (try? await store.requestFullAccessToEvents()) ?? false
    }

    public func calendars() -> [CalendarInfo] {
        guard state == .granted else { return [] }
        return store.calendars(for: .event)
            .map { calendar in
                let parts = calendar.cgColor.flatMap { $0.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil)?.components }
                return CalendarInfo(id: calendar.calendarIdentifier, title: calendar.title, rgb: parts.map { $0.prefix(3).map { Double($0) } })
            }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    public func events(from start: Date, to end: Date, calendarIds: [String]?) -> [CalendarEventInput] {
        guard state == .granted else { return [] }
        let wanted = Set(calendarIds ?? [])
        let calendars = wanted.isEmpty ? nil : store.calendars(for: .event).filter { wanted.contains($0.calendarIdentifier) }
        if let calendars, calendars.isEmpty { return [] }
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: calendars)
        return store.events(matching: predicate).map { event in
            CalendarEventInput(
                identifier: event.eventIdentifier ?? event.calendarItemIdentifier,
                start: event.startDate,
                end: event.endDate,
                allDay: event.isAllDay,
                declined: event.attendees?.first(where: \.isCurrentUser)?.participantStatus == .declined
            )
        }
    }

    public func onChange(_ handler: @escaping @MainActor () -> Void) {
        token = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { _ in
            MainActor.assumeIsolated { handler() }
        }
    }
}
#endif

// MARK: - The model

@MainActor
@Observable
public final class EngagementModel {
    public private(set) var tasks: [ToDo] = []
    public private(set) var dailies: [Daily] = []
    public private(set) var habits: [Habit] = []
    public private(set) var schedules: [ScheduledBlock] = []
    public private(set) var sleep: SleepSettings?
    public private(set) var calendar = CalendarSettings()
    public private(set) var waitingRoom = WaitingRoomSettings.standard
    public private(set) var record: [String: String] = [:]
    public private(set) var today = ""
    public private(set) var blockedDays: [String: Int] = [:]
    public private(set) var calendarState: CalendarAccessState = .unavailable
    public private(set) var calendarList: [CalendarInfo] = []
    /// Milestones reached and waiting to be celebrated, in page order.
    public private(set) var celebration: [MilestoneKind] = []
    /// A calendar switch is waiting on the permission prompt.
    public private(set) var askingCalendar = false

    private let store: PersistedStore
    private let telemetry: Telemetry
    private let calendarAccess: (any CalendarAccess)?
    private let readBlockedDays: @MainActor () -> [String: Int]
    private let canCelebrate: @MainActor () -> Bool
    private let openSystemSettings: @MainActor () -> Void
    private let now: @Sendable () -> Date
    private let timeZone: @Sendable () -> TimeZone
    @ObservationIgnored private var observation: PersistedStore.Observation?
    /// Reached while something else was on screen (the onboarding, a cover): shown at the next chance.
    @ObservationIgnored private var waiting: [MilestoneKind] = []

    private static let keysRead: Set<String> = Set([
        StoredKey.tasks, .dailies, .habits, .schedules, .sleep, .calendar, .waitingRoom, .milestones, .onboarded,
    ].map(\.rawValue))

    /// - Parameters:
    ///   - readBlockedDays: The shield's day counts (`BlockedAttempts.days` in the App Group).
    ///   - canCelebrate: Whether a sheet may appear now (no onboarding, no cover).
    public init(
        store: PersistedStore = .shared,
        telemetry: Telemetry = .shared,
        calendarAccess: (any CalendarAccess)? = nil,
        readBlockedDays: @escaping @MainActor () -> [String: Int] = { [:] },
        canCelebrate: @escaping @MainActor () -> Bool = { true },
        openSystemSettings: @escaping @MainActor () -> Void = {},
        now: @escaping @Sendable () -> Date = { Date() },
        timeZone: @escaping @Sendable () -> TimeZone = { .current }
    ) {
        self.store = store
        self.telemetry = telemetry
        self.calendarAccess = calendarAccess
        self.readBlockedDays = readBlockedDays
        self.canCelebrate = canCelebrate
        self.openSystemSettings = openSystemSettings
        self.now = now
        self.timeZone = timeZone
        readStore()
        blockedDays = readBlockedDays()
        calendarState = calendarAccess?.state ?? .unavailable
        observation = store.observe { [weak self] change in
            guard Self.keysRead.contains(change.key) else { return }
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.storeChanged() }
            } else {
                Task { @MainActor in self?.storeChanged() }
            }
        }
        calendarAccess?.onChange { [weak self] in self?.refreshCalendar() }
        checkMilestones()
    }

    private func readStore() {
        tasks = store.list(ToDo.self, for: .tasks)?.items ?? []
        dailies = store.list(Daily.self, for: .dailies)?.items ?? []
        habits = store.list(Habit.self, for: .habits)?.items ?? []
        schedules = store.list(ScheduledBlock.self, for: .schedules)?.items ?? []
        sleep = store.value(SleepSettings.self, for: .sleep)
        calendar = CalendarSettings.read(in: store)
        waitingRoom = WaitingRoomSettings.read(in: store)
        record = MilestoneRules.read(in: store)
        today = TasksFormat.localDay(now(), timeZone: timeZone())
    }

    private func storeChanged() {
        readStore()
        checkMilestones()
    }

    /// The app came to the foreground: the day, the shield's counts and the calendar are read again, and a celebration that waited may show.
    public func foreground() {
        readStore()
        blockedDays = readBlockedDays()
        refreshCalendar()
        checkMilestones()
    }

    // MARK: Milestones

    public var milestoneInput: MilestoneInput {
        MilestoneRules.input(tasks: tasks, dailies: dailies, habits: habits, schedules: schedules, sleep: sleep, calendar: calendar, today: today)
    }

    public var milestones: [MilestoneProgress] { MilestoneRules.progress(milestoneInput, record: record) }
    public var earnedCount: Int { milestones.filter(\.earned).count }

    /// Records what was reached, one `milestone_earned` each. The very first check of an install (no record yet) records quietly: an update does not open with a pile of old achievements, and a new install's "Day one" is the onboarding's to show.
    public func checkMilestones() {
        let firstCheck = store.value([String: String].self, for: .milestones) == nil
        let reached = MilestoneRules.newlyEarned(milestoneInput, record: record)
        if !reached.isEmpty {
            let next = MilestoneRules.recording(reached, today: today, in: record)
            guard (try? store.write(next, for: .milestones)) != nil else { return }
            record = next
            for kind in reached { telemetry.track(.milestoneEarned, ["milestone": .string(kind.rawValue)]) }
            if !firstCheck { waiting += reached.filter { $0 != .dayOne } }
        }
        if !waiting.isEmpty, celebration.isEmpty, canCelebrate() {
            celebration = waiting
            waiting = []
        }
    }

    public func dismissCelebration() { celebration = [] }

    // MARK: Streak forecast

    public var streakNow: (streak: Int, keptToday: Bool) { StreakForecast.current(dailies: dailies, habits: habits, today: today) }
    public var forecast: StreakForecast.Next? {
        let now = streakNow
        return StreakForecast.next(streak: now.streak, keptToday: now.keptToday, today: today)
    }

    // MARK: Block statistics

    public var stats: BlockStats.Summary { BlockStats.summary(days: blockedDays, schedules: schedules, today: today) }

    // MARK: The waiting room

    public func setWaitingRoom(enabled: Bool) {
        var next = waitingRoom
        next.enabled = enabled
        write(next)
    }

    public func setWaitingSeconds(_ seconds: Int) {
        var next = waitingRoom
        next.seconds = seconds
        write(next)
    }

    private func write(_ settings: WaitingRoomSettings) {
        guard settings != waitingRoom else { return }
        try? store.write(settings, for: .waitingRoom)
        waitingRoom = WaitingRoomSettings.read(in: store)
    }

    // MARK: The calendar lock

    /// The switch. On asks for access the first time; refused, the switch stays off and the page offers iOS Settings.
    public func setCalendarLock(_ on: Bool) async {
        guard let access = calendarAccess, on != calendar.enabled, !askingCalendar else { return }
        if on {
            if access.state == .notDetermined {
                askingCalendar = true
                _ = await access.request()
                askingCalendar = false
            }
            calendarState = access.state
            guard calendarState == .granted else {
                telemetry.track(.calendarLockChanged, ["action": .string("enabled"), "calendars": .string(Self.calendarsBucket(calendar.calendarIds)), "access": .string("denied")])
                return
            }
        }
        var next = calendar
        next.enabled = on
        if !on { next.windows = [] }
        try? store.write(next, for: .calendar)
        calendar = CalendarSettings.read(in: store)
        var props: [String: TelemetryProp?] = ["action": .string(on ? "enabled" : "disabled"), "calendars": .string(Self.calendarsBucket(calendar.calendarIds))]
        if on { props["access"] = .string("granted") }
        telemetry.track(.calendarLockChanged, props)
        refreshCalendar()
    }

    /// Whether a calendar is followed: all are while none is picked.
    public func follows(_ id: String) -> Bool {
        guard let ids = calendar.calendarIds, !ids.isEmpty else { return true }
        return ids.contains(id)
    }

    /// A calendar's row: followed or not. The last one followed stays.
    public func toggleCalendar(_ id: String) {
        let all = calendarList.map(\.id)
        var chosen = Set(calendar.calendarIds?.isEmpty == false ? calendar.calendarIds! : all)
        if chosen.contains(id) {
            guard chosen.count > 1 else { return }
            chosen.remove(id)
        } else {
            chosen.insert(id)
        }
        var next = calendar
        next.calendarIds = chosen.isSuperset(of: all) ? nil : all.filter { chosen.contains($0) }
        try? store.write(next, for: .calendar)
        calendar = CalendarSettings.read(in: store)
        telemetry.track(.calendarLockChanged, ["action": .string("calendars"), "calendars": .string(Self.calendarsBucket(calendar.calendarIds))])
        refreshCalendar()
    }

    /// Reads the calendars and the next events again, and stores the windows to arm when they changed.
    public func refreshCalendar() {
        guard let access = calendarAccess else { return }
        calendarState = access.state
        calendarList = calendarState == .granted ? access.calendars() : []
        let date = now()
        let windows: [CalendarWindow]
        if calendar.enabled, calendarState == .granted {
            let events = access.events(from: date, to: date.addingTimeInterval(CalendarRules.lookAheadHours * 3600), calendarIds: calendar.calendarIds)
            windows = CalendarRules.windows(events, now: date)
        } else {
            windows = []
        }
        guard windows != calendar.windows else { return }
        var next = calendar
        next.windows = windows
        try? store.write(next, for: .calendar)
        calendar = CalendarSettings.read(in: store)
    }

    public func openSettings() { openSystemSettings() }

    /// `calendars`: `0` for all, else the count, small.
    static func calendarsBucket(_ ids: [String]?) -> String {
        guard let ids, !ids.isEmpty else { return "0" }
        return TelemetryBuckets.smallCount(Double(ids.count))
    }
}
