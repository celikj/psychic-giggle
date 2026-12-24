import Foundation
import Observation

// The task reminders' scheduler (roadmap P3-06): the thin adapter that makes
// the device match the plan of `ReminderRules`, and carries out the switch
// (`tl_notifications_enabled`). It is here, over a protocol in front of
// `UNUserNotificationCenter`, so XCTest can run it, in the shape of
// `TrialReminderScheduler`; the App target supplies the notification center
// (`NotificationReminderCenter`, in TrialReminderCenter.swift) and the moments
// it runs on.

/// Where the user asked for the reminders (`setEnabled`'s `source`).
public enum ReminderSource: String, Equatable {
    /// The prompt after a first timed locking daily (the Dailies tab's "Remind me").
    case prompt
    /// The Settings switch.
    case settings
    /// The first run's reminders step, right after Screen Time.
    case onboarding
}

/// The notification center as the task reminders use it: the shape of `ReminderCenter`, for every request of the web layer's identifier scheme. The App target's adapter answers from `UNUserNotificationCenter`; the tests stand one in.
@MainActor
public protocol TaskReminderCenter: AnyObject {
    func authorizationStatus() async -> TrialReminder.Permission
    /// The identifiers of every pending request.
    func pendingIdentifiers() async -> [String]
    /// Removes the pending requests with these identifiers. Harmless when there is none.
    func cancelReminders(withIdentifiers identifiers: [String]) async
    /// Adds the request, replacing any other with the same identifier. False when the center refused it.
    @discardableResult
    func addReminder(identifier: String, content: ReminderContent, trigger: ReminderTrigger) async -> Bool
    /// Shows iOS's own dialog, which it does once per app. Nil when the center failed.
    func requestAuthorization() async -> TrialReminder.Permission?
}

/// Makes the device match the plan (`useNotifications`'s `resync`) and carries out the switch (`setEnabled`). A port of `src/hooks/useNotifications.ts`, which scheduled through Capacitor's Local Notifications plugin until P3-06.
@MainActor
@Observable
public final class ReminderScheduler {
    /// The keys this type writes.
    public static let writtenKeys: [StoredKey] = [.notificationsEnabled]
    /// The keys the plan reads: a change of any, from whichever layer, starts a sync.
    public static let keysRead: Set<String> = Set([StoredKey.tasks, .dailies, .emergencyPass, .notificationsEnabled, .schedules, .focus, .notificationPrefs].map(\.rawKey))

    /// The system's notification permission, as last read: at start, at every sync and at every foreground.
    public private(set) var permission: TrialReminder.Permission = .prompt
    /// What the last sync left on the device: the requests the center accepted.
    public private(set) var pending: [ReminderRequest] = []

    private let store: PersistedStore
    private let center: any TaskReminderCenter
    private let telemetry: Telemetry
    private let now: @Sendable () -> Date
    private let timeZone: @Sendable () -> TimeZone
    private let locale: @Sendable () -> Locale
    private let texts: @Sendable (ReminderMessage, Locale) -> ReminderContent
    private var syncing = false
    private var rerun = false
    @ObservationIgnored private var observation: PersistedStore.Observation?

    /// - Parameters:
    ///   - locale: The language of the reminders' text, the app's own strings' (`StatsText.locale`).
    ///   - texts: The text of a reminder. The default is the catalog's (`ReminderText.content`); a test may stand one in.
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

    /// `tl_notifications_enabled`, as the web hook's default reads it: false when absent or not a boolean.
    public var enabled: Bool {
        store.value(Bool.self, for: .notificationsEnabled) ?? false
    }

    /// At launch: the permission is read, then the device is synced now and at every change of a key the plan reads.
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

    /// The app came to the foreground, or a request was just answered: iOS Settings may have changed the permission.
    public func appBecameActive() async {
        await refreshPermission()
        await sync()
    }

    /// Reads the permission again.
    public func refreshPermission() async {
        permission = await center.authorizationStatus()
    }

    private func requestSync() {
        Task { await self.sync() }
    }

    /// Makes the device match the plan: every pending request of the web layer's scheme is cancelled first (`ReminderRules.webOwnedIdentifiers`; the day-5 reminder stays), then the plan's requests are added when the switch is on and the permission is granted.
    ///
    /// One sync at a time: a call that arrives while one is running is answered by running once more with the newest state, so the newest state always has the last word. Answers what is on the device.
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
        guard enabled, status == .granted else {
            pending = []
            return
        }
        let date = now()
        let zone = timeZone()
        // The same inputs the shield coordinator gives its snapshot: all to-dos and routines, `now`, today and the weekday.
        let tasks = store.list(ToDo.self, for: .tasks)?.items ?? []
        let dailies = store.list(Daily.self, for: .dailies)?.items ?? []
        let lock = TaskRules.lockState(
            tasks: tasks, dailies: dailies,
            today: TasksFormat.localDay(date, timeZone: zone), weekday: TasksFormat.weekday(date, timeZone: zone),
            nowMinutes: TasksFormat.minutesOfDay(date, timeZone: zone)
        )
        let plan = ReminderRules.plan(ReminderRules.Input(
            dailies: dailies, hasOpenLockTonight: !lock.allLockingDone,
            emergencyPassExpiresAt: store.value(EmergencyPass.self, for: .emergencyPass)?.expiresAt,
            now: date, timeZone: zone,
            // P3-13: the kinds the Notifications page turns on and off, and what the new ones read.
            preferences: NotificationPreferences.read(in: store),
            schedules: store.list(ScheduledBlock.self, for: .schedules)?.items ?? [],
            focus: store.value(FocusSession.self, for: .focus),
            // P3-19: the habits are no longer shown, so no reminder speaks of one.
            habits: [],
            tasks: tasks
        ))
        var added: [ReminderRequest] = []
        for request in plan {
            if await center.addReminder(identifier: request.identifier, content: texts(request.message, locale()), trigger: request.trigger) {
                added.append(request)
            }
        }
        pending = added
    }

    /// `setEnabled(value, source)`. Off: the flag is stored false. On: iOS's own dialog (once per app), then `notification_permission_result` with `result`, `prior` and `source`, exactly as the web layer sends it: `prior` is the status as last read, so only `prior = prompt` means the dialog was shown. The flag is true only when the answer was granted; an error is `result: error` with the flag false. The write starts a sync, since `tl_notifications_enabled` is a key the plan reads. Answers the permission.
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
