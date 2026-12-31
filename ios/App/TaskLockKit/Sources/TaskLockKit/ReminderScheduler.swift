import Foundation
import Observation

public enum ReminderSource: String, Equatable {
    case prompt
    case today
    case settings
    case onboarding
}

@MainActor
public protocol TaskReminderCenter: AnyObject {
    func authorizationStatus() async -> TrialReminder.Permission
    func pendingIdentifiers() async -> [String]
    func cancelReminders(withIdentifiers identifiers: [String]) async
    @discardableResult
    func addReminder(identifier: String, content: ReminderContent, trigger: ReminderTrigger) async -> Bool
    func requestAuthorization() async -> TrialReminder.Permission?
}

@MainActor
@Observable
public final class ReminderScheduler {
    public static let writtenKeys: [StoredKey] = [.notificationsEnabled]
    public static let keysRead: Set<String> = Set([StoredKey.tasks, .dailies, .emergencyPass, .notificationsEnabled, .schedules, .focus, .notificationPrefs].map(\.rawKey))

    public private(set) var permission: TrialReminder.Permission = .prompt
    public private(set) var permissionKnown = false
    public private(set) var pending: [ReminderRequest] = []

    private let store: PersistedStore
    private let center: any TaskReminderCenter
    private let telemetry: Telemetry
    private let now: @Sendable () -> Date
    private let timeZone: @Sendable () -> TimeZone
    private let locale: @Sendable () -> Locale
    private let texts: @Sendable (ReminderMessage, Locale) -> ReminderContent
    @ObservationIgnored public var isPaused: @MainActor () -> Bool = { false }
    private var syncing = false
    private var rerun = false
    @ObservationIgnored private var observation: PersistedStore.Observation?

    public init(
        store: PersistedStore = .shared,
        center: any TaskReminderCenter,
        telemetry: Telemetry = .shared,
        now: @escaping @Sendable () -> Date = { Date() },
        timeZone: @escaping @Sendable () -> TimeZone = { .current },
        locale: @escaping @Sendable () -> Locale = { StatsText.locale },
        texts: @escaping @Sendable (ReminderMessage, Locale) -> ReminderContent = { ReminderText.content($0, locale: $1) }
    ) {
        self.store = store
        self.center = center
        self.telemetry = telemetry
        self.now = now
        self.timeZone = timeZone
        self.locale = locale
        self.texts = texts
    }

    public var enabled: Bool {
        store.value(Bool.self, for: .notificationsEnabled) ?? false
    }

    public func start() {
        Task {
            await self.refreshPermission()
            await self.sync()
        }
        guard observation == nil else { return }
        observation = store.observe { [weak self] change in
            guard Self.keysRead.contains(change.key) else { return }
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.requestSync() }
            } else {
                Task { @MainActor in self?.requestSync() }
            }
        }
    }

    public func appBecameActive() async {
        await refreshPermission()
        await sync()
    }

    public func refreshPermission() async {
        permission = await center.authorizationStatus()
        permissionKnown = true
    }

    private func requestSync() {
        Task { await self.sync() }
    }

    @discardableResult
    public func sync() async -> [ReminderRequest] {
        if syncing {
            rerun = true
            return pending
        }
        syncing = true
        defer { syncing = false }
        repeat {
            rerun = false
            await runSync()
        } while rerun
        return pending
    }

    private func runSync() async {
        let status = await center.authorizationStatus()
        permission = status
        let pendingIdentifiers = await center.pendingIdentifiers()
        let ours = ReminderRules.webOwnedIdentifiers(pendingIdentifiers)
        if !ours.isEmpty {
            await center.cancelReminders(withIdentifiers: ours)
        }
        guard enabled, status == .granted, !isPaused() else {
            pending = []
            return
        }
        let date = now()
        let zone = timeZone()
        let tasks = store.list(ToDo.self, for: .tasks)?.items ?? []
        let dailies = store.list(Daily.self, for: .dailies)?.items ?? []
        let today = TasksFormat.localDay(date, timeZone: zone)
        let weekday = TasksFormat.weekday(date, timeZone: zone)
        let evening = TaskRules.lockState(
            tasks: tasks, dailies: dailies, today: today, weekday: weekday,
            nowMinutes: ReminderRules.eveningNudgeHour * 60
        )
        let plan = ReminderRules.plan(ReminderRules.Input(
            dailies: dailies, hasOpenLockTonight: !evening.allLockingDone,
            emergencyPassExpiresAt: store.value(EmergencyPass.self, for: .emergencyPass)?.expiresAt,
            now: date, timeZone: zone,
            preferences: NotificationPreferences.read(in: store),
            schedules: store.list(ScheduledBlock.self, for: .schedules)?.items ?? [],
            focus: store.value(FocusSession.self, for: .focus),
            habits: [],
            tasks: tasks,
            hasOpenLockNextEvening: ReminderRules.hasOpenLockNextEvening(tasks: tasks, dailies: dailies, today: today, weekday: weekday)
        ))
        var added: [ReminderRequest] = []
        for request in plan {
            if await center.addReminder(identifier: request.identifier, content: texts(request.message, locale()), trigger: request.trigger) {
                added.append(request)
            }
        }
        pending = added
    }

    @discardableResult
    public func setEnabled(_ value: Bool, source: ReminderSource) async -> TrialReminder.Permission {
        guard value else {
            try? store.write(false, for: .notificationsEnabled)
            return permission
        }
        let prior = await center.authorizationStatus()
        permission = prior
        guard let result = await center.requestAuthorization() else {
            trackPermission(result: "error", prior: prior, source: source)
            try? store.write(false, for: .notificationsEnabled)
            return prior
        }
        permission = result
        trackPermission(result: result.rawValue, prior: prior, source: source)
        try? store.write(result == .granted, for: .notificationsEnabled)
        return result
    }

    private func trackPermission(result: String, prior: TrialReminder.Permission, source: ReminderSource) {
        telemetry.track(.notificationPermissionResult, [
            "result": .string(result),
            "prior": .string(prior.rawValue),
            "source": .string(source.rawValue),
        ])
    }
}
