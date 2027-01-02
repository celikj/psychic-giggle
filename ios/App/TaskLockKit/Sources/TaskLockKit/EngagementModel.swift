import Foundation
import Observation
import CoreGraphics
#if canImport(EventKit)
import EventKit
#endif

public enum CalendarAccessState: Equatable, Sendable {
    case notDetermined, granted, denied, unavailable
}

public struct CalendarInfo: Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let rgb: [Double]?

    public init(id: String, title: String, rgb: [Double]? = nil) {
        self.id = id
        self.title = title
        self.rgb = rgb
    }
}

@MainActor
public protocol CalendarAccess: AnyObject {
    var state: CalendarAccessState { get }
    func request() async -> Bool
    func calendars() -> [CalendarInfo]
    func events(from start: Date, to end: Date, calendarIds: [String]?) -> [CalendarEventInput]
    func onChange(_ handler: @escaping @MainActor () -> Void)
}

#if canImport(EventKit)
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
                title: event.title ?? "",
                calendarId: event.calendar?.calendarIdentifier ?? "",
                start: event.startDate,
                end: event.endDate,
                allDay: event.isAllDay,
                declined: event.attendees?.first(where: \.isCurrentUser)?.participantStatus == .declined,
                free: event.availability == .free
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

@MainActor
@Observable
public final class EngagementModel {
    public private(set) var tasks: [ToDo] = []
    public private(set) var dailies: [Daily] = []
    public private(set) var schedules: [ScheduledBlock] = []
    public private(set) var sleep: SleepSettings?
    public private(set) var calendar = CalendarSettings()
    public private(set) var waitingRoom = WaitingRoomSettings.standard
    public private(set) var record: [String: String] = [:]
    public private(set) var hatSettings = HatSettings()
    public private(set) var onboarded = false
    public private(set) var today = ""
    public private(set) var blockedDays: [String: Int] = [:]
    public private(set) var calendarState: CalendarAccessState = .unavailable
    public private(set) var calendarList: [CalendarInfo] = []
    public private(set) var calendarEvents: [CalendarLockEvent] = []
    public private(set) var celebration: [MilestoneKind] = []
    public private(set) var askingCalendar = false

    private let store: PersistedStore
    private let telemetry: Telemetry
    private let calendarAccess: (any CalendarAccess)?
    private let readBlockedDays: @MainActor () -> [String: Int]
    private let canCelebrate: @MainActor () -> Bool
    private let isQuiet: @MainActor () -> Bool
    private let openSystemSettings: @MainActor () -> Void
    private let now: @Sendable () -> Date
    private let timeZone: @Sendable () -> TimeZone
    @ObservationIgnored private var observation: PersistedStore.Observation?
    @ObservationIgnored private var waiting: [MilestoneKind] = []
    @ObservationIgnored private var openedOn: String?

    private static let keysRead: Set<String> = Set([
        StoredKey.tasks, .dailies, .schedules, .sleep, .calendar, .waitingRoom, .milestones, .onboarded, .peekHat,
    ].map(\.rawValue))

    public init(
        store: PersistedStore = .shared,
        telemetry: Telemetry = .shared,
        calendarAccess: (any CalendarAccess)? = nil,
        readBlockedDays: @escaping @MainActor () -> [String: Int] = { [:] },
        canCelebrate: @escaping @MainActor () -> Bool = { true },
        isQuiet: @escaping @MainActor () -> Bool = { true },
        openSystemSettings: @escaping @MainActor () -> Void = {},
        now: @escaping @Sendable () -> Date = { Date() },
        timeZone: @escaping @Sendable () -> TimeZone = { .current }
    ) {
        self.store = store
        self.telemetry = telemetry
        self.calendarAccess = calendarAccess
        self.readBlockedDays = readBlockedDays
        self.canCelebrate = canCelebrate
        self.isQuiet = isQuiet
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
        schedules = store.list(ScheduledBlock.self, for: .schedules)?.items ?? []
        sleep = store.value(SleepSettings.self, for: .sleep)
        calendar = CalendarSettings.read(in: store)
        waitingRoom = WaitingRoomSettings.read(in: store)
        record = MilestoneRules.read(in: store)
        hatSettings = HatSettings.read(in: store)
        onboarded = FirstRunFlags.read(.onboarded, in: store) == true
        today = TasksFormat.localDay(now(), timeZone: timeZone())
    }

    private func storeChanged() {
        readStore()
        checkMilestones()
    }

    public func foreground() {
        readStore()
        openedOn = today
        blockedDays = readBlockedDays()
        refreshCalendar()
        checkMilestones()
    }

    public var milestoneInput: MilestoneInput {
        MilestoneRules.input(tasks: tasks, dailies: dailies, habits: [], schedules: schedules, sleep: sleep, calendar: calendar, today: today, openedOn: openedOn)
    }

    public var milestones: [MilestoneProgress] { MilestoneRules.progress(milestoneInput, record: record) }
    public var earnedCount: Int { milestones.filter(\.earned).count }

    public func checkMilestones() {
        let firstCheck = store.value([String: String].self, for: .milestones) == nil
        let reached = MilestoneRules.newlyEarned(milestoneInput, record: record)
        if !reached.isEmpty {
            let next = MilestoneRules.recording(reached, today: today, in: record)
            guard (try? store.write(next, for: .milestones)) != nil else { return }
            record = next
            for kind in reached { telemetry.track(.milestoneEarned, ["milestone": .string(kind.rawValue)]) }
            if !firstCheck { waiting += reached.filter { $0 != .dayOne && $0 != .januaryHat } }
        }
        if !waiting.isEmpty, celebration.isEmpty, canCelebrate() {
            celebration = waiting
            waiting = []
        }
    }

    public func dismissCelebration() { celebration = [] }

    public var hasHat: Bool { HatRules.isEarned(record) }
    public var hat: PeekHat? { HatRules.hat(record: record, choice: hatSettings.choice) }
    public var wearsHat: Bool { hat?.isWorn(on: today) == true }
    public var wear: LockWear { .worn(streak: streakNow.streak, hat: hat, on: today) }

    public func setWearsHat(_ on: Bool) {
        guard hasHat, on != wearsHat else { return }
        var next = hatSettings
        next.choice = HatRules.choice(wearsHat: on, on: today)
        try? store.write(next, for: .peekHat)
        hatSettings = HatSettings.read(in: store)
    }

    public var hatMomentWaits: Bool {
        HatRules.momentWaits(record: record, settings: hatSettings, onboarded: onboarded, today: today)
    }

    public func showHatMoment() {
        guard hatMomentWaits, celebration.isEmpty, waiting.isEmpty, canCelebrate(), isQuiet() else { return }
        var next = hatSettings
        next.celebrated = true
        guard (try? store.write(next, for: .peekHat)) != nil else { return }
        hatSettings = next
        celebration = [.januaryHat]
    }

    public var streakNow: (streak: Int, keptToday: Bool) { StreakForecast.current(dailies: dailies, habits: [], today: today) }
    public var forecast: StreakForecast.Next? {
        let now = streakNow
        return StreakForecast.next(streak: now.streak, keptToday: now.keptToday, today: today)
    }

    public var stats: BlockStats.Summary { BlockStats.summary(days: blockedDays, schedules: schedules, today: today) }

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

    public func setCalendarLock(_ on: Bool, source: String = "blocks") async {
        guard let access = calendarAccess, on != calendar.enabled, !askingCalendar else { return }
        if on {
            if access.state == .notDetermined {
                askingCalendar = true
                _ = await access.request()
                askingCalendar = false
            }
            calendarState = access.state
            guard calendarState == .granted else {
                telemetry.track(.calendarLockChanged, ["action": .string("enabled"), "calendars": .string(Self.calendarsBucket(calendar.calendarIds)), "access": .string("denied"), "source": .string(source)])
                return
            }
        }
        var next = calendar
        next.enabled = on
        if !on {
            next.windows = []
            next.skipped = []
        }
        try? store.write(next, for: .calendar)
        calendar = CalendarSettings.read(in: store)
        var props: [String: TelemetryProp?] = ["action": .string(on ? "enabled" : "disabled"), "calendars": .string(Self.calendarsBucket(calendar.calendarIds)), "source": .string(source)]
        if on { props["access"] = .string("granted") }
        telemetry.track(.calendarLockChanged, props)
        refreshCalendar()
    }

    public func follows(_ id: String) -> Bool {
        guard let ids = calendar.calendarIds, !ids.isEmpty else { return true }
        return ids.contains(id)
    }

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

    public func toggleEvent(_ id: String) {
        guard calendar.enabled, let event = calendarEvents.first(where: { $0.id == id }) else { return }
        var next = calendar
        next.skipped = event.skipped ? next.skipped.filter { $0 != id } : next.skipped + [id]
        guard (try? store.write(next, for: .calendar)) != nil else { return }
        calendar = CalendarSettings.read(in: store)
        telemetry.track(.calendarLockChanged, ["action": .string(event.skipped ? "event_restored" : "event_skipped"), "calendars": .string(Self.calendarsBucket(calendar.calendarIds))])
        refreshCalendar()
    }

    public var nextCalendarEvent: CalendarLockEvent? { calendarEvents.first { !$0.skipped } }

    public func holdsNow(calendar id: String) -> Bool {
        let date = now()
        return calendarEvents.contains { $0.calendarId == id && $0.isRunning(at: date) }
    }

    public func holdsNow(event id: String) -> Bool {
        calendarEvents.first { $0.id == id }?.isRunning(at: now()) ?? false
    }

    public func refreshCalendar() {
        guard let access = calendarAccess else { return }
        calendarState = access.state
        calendarList = calendarState == .granted ? access.calendars() : []
        let date = now()
        var next = calendar
        if calendar.enabled, calendarState == .granted {
            let found = access.events(from: date.addingTimeInterval(-CalendarRules.minimumMinutes * 60), to: CalendarRules.horizon(from: date), calendarIds: calendar.calendarIds)
            calendarEvents = CalendarRules.upcoming(found, skipped: calendar.skipped, now: date)
            next.skipped = calendarEvents.filter(\.skipped).map(\.id)
        } else {
            calendarEvents = []
        }
        next.windows = CalendarRules.windows(calendarEvents)
        guard next != calendar else { return }
        try? store.write(next, for: .calendar)
        calendar = CalendarSettings.read(in: store)
    }

    public func openSettings() { openSystemSettings() }

    static func calendarsBucket(_ ids: [String]?) -> String {
        guard let ids, !ids.isEmpty else { return "0" }
        return TelemetryBuckets.smallCount(Double(ids.count))
    }
}
