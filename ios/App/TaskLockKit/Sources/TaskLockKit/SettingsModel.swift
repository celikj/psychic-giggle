import Foundation
import Observation

public struct SettingsLinks: Equatable, Sendable {
    public let privacyPolicy: URL
    public let termsOfUse: URL
    public let manageSubscription: URL
    public let updatePayment: URL

    public init(privacyPolicy: URL, termsOfUse: URL, manageSubscription: URL, updatePayment: URL = SettingsLinks.applePaymentMethod) {
        self.privacyPolicy = privacyPolicy
        self.termsOfUse = termsOfUse
        self.manageSubscription = manageSubscription
        self.updatePayment = updatePayment
    }

    public static let applePaymentMethod = URL(string: "https://apps.apple.com/account/billing")!
}

public enum SettingsFailure: Equatable {
    case couldNotExport
    case notABackup
    case couldNotImport
}

@MainActor
@Observable
public final class SettingsModel {
    public enum Busy: Equatable {
        case export
        case importFile
    }

    public private(set) var tasks: [ToDo] = []
    public private(set) var dailies: [Daily] = []
    public private(set) var freezesUsed = 0
    public private(set) var lastBackup: Date?
    public private(set) var prefs = ShieldSettingsRules.defaultPrefs
    public private(set) var appearance = AppearanceChoice.fallback
    public private(set) var notificationPrefs = NotificationPreferences.allOn
    public var engagement: EngagementModel?
    public var uninstallLock: UninstallLockModel?
    @ObservationIgnored public var accessGate: AccessGate?
    public private(set) var today = ""

    public let reminders: ReminderScheduler
    public var draft = ""
    public private(set) var busy: Busy?
    public private(set) var failure: SettingsFailure?
    public var confirmImport = false
    public var confirmReset = false

    public let appName: String
    public let premiumName: String
    public let version: String
    public let links: SettingsLinks

    private let store: PersistedStore
    private let telemetry: Telemetry
    private let isPremium: @MainActor () -> Bool
    private let billingIssue: @MainActor () -> BillingIssueState
    private let premiumSourceNow: @MainActor () -> PremiumSource
    @ObservationIgnored private var billingIssueViewSent = false
    private let now: @Sendable () -> Date
    private let timeZone: @Sendable () -> TimeZone
    private let onShowPaywall: @MainActor () -> Void
    private let onShowIntro: @MainActor () -> Void
    private let onOpenWeeklyReport: @MainActor () -> Void
    private let onReset: @MainActor () -> Void
    private let openURL: @MainActor (URL) -> Void
    private let export: @MainActor (_ text: String, _ fileName: String) async throws -> Void
    private let pickBackup: @MainActor () async -> String?
    private let restore: @MainActor (BackupArchive.Backup, PersistedStore) throws -> Void
    @ObservationIgnored private var observation: PersistedStore.Observation?

    private static let keysRead: Set<String> = Set([
        StoredKey.tasks, .dailies, .freezesUsed, .lastBackup, .shieldTheme, .shieldMessage, .appearance, .notificationPrefs,
    ].map(\.rawValue))

    public init(
        store: PersistedStore = .shared,
        reminders: ReminderScheduler,
        telemetry: Telemetry = .shared,
        appName: String,
        premiumName: String,
        version: String,
        links: SettingsLinks,
        isPremium: @escaping @MainActor () -> Bool,
        billingIssue: @escaping @MainActor () -> BillingIssueState = { .none },
        premiumSource: @escaping @MainActor () -> PremiumSource = { .subscription },
        now: @escaping @Sendable () -> Date = { Date() },
        timeZone: @escaping @Sendable () -> TimeZone = { .current },
        onShowPaywall: @escaping @MainActor () -> Void = {},
        onShowIntro: @escaping @MainActor () -> Void = {},
        onOpenWeeklyReport: @escaping @MainActor () -> Void = {},
        onReset: @escaping @MainActor () -> Void = {},
        openURL: @escaping @MainActor (URL) -> Void = { _ in },
        export: @escaping @MainActor (_ text: String, _ fileName: String) async throws -> Void = { _, _ in },
        pickBackup: @escaping @MainActor () async -> String? = { nil },
        restore: @escaping @MainActor (BackupArchive.Backup, PersistedStore) throws -> Void = { try BackupArchive.restore($0, in: $1, chosen: true) }
    ) {
        self.store = store
        self.reminders = reminders
        self.telemetry = telemetry
        self.appName = appName
        self.premiumName = premiumName
        self.version = version
        self.links = links
        self.isPremium = isPremium
        self.billingIssue = billingIssue
        premiumSourceNow = premiumSource
        self.now = now
        self.timeZone = timeZone
        self.onShowPaywall = onShowPaywall
        self.onShowIntro = onShowIntro
        self.onOpenWeeklyReport = onOpenWeeklyReport
        self.onReset = onReset
        self.openURL = openURL
        self.export = export
        self.pickBackup = pickBackup
        self.restore = restore
        today = TasksFormat.localDay(now(), timeZone: timeZone())
        readStore()
        draft = shownMessage
        observation = store.observe { [weak self] change in
            guard Self.keysRead.contains(change.key) else { return }
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.storeChanged() }
            } else {
                Task { @MainActor in self?.storeChanged() }
            }
        }
    }

    private func readStore() {
        tasks = store.list(ToDo.self, for: .tasks)?.items ?? []
        dailies = store.list(Daily.self, for: .dailies)?.items ?? []
        freezesUsed = store.value(Int.self, for: .freezesUsed) ?? 0
        lastBackup = AutoBackup.storedLastBackup(in: store)
        prefs = ShieldSettingsRules.readPrefs(in: store)
        appearance = AppearanceChoice.read(in: store)
        notificationPrefs = NotificationPreferences.read(in: store)
    }

    private func storeChanged() {
        let wasShown = shownMessage
        readStore()
        today = TasksFormat.localDay(now(), timeZone: timeZone())
        if wasShown != shownMessage { draft = shownMessage }
    }

    public var isPremiumUser: Bool { isPremium() }

    public var billingIssueState: BillingIssueState { billingIssue() }

    public var premiumSource: PremiumSource { premiumSourceNow() }

    public var inventory: FreezeInventory { SettingsRules.freezeInventory(isPremium: isPremium(), freezesUsed: freezesUsed) }

    public var weekly: StatsRules.Weekly { StatsRules.weekly(tasks: tasks, dailies: dailies, habits: [], today: today) }

    public var insight: StatsRules.Insight? { StatsRules.insight(tasks: tasks, dailies: dailies, habits: [], today: today) }

    public var reminderSubtitle: SettingsRules.ReminderSubtitle {
        SettingsRules.reminderSubtitle(permission: reminders.permission, enabled: reminders.enabled)
    }

    public var remindersSwitchEnabled: Bool { SettingsRules.remindersSwitchEnabled(permission: reminders.permission) }

    public var lastSaved: String? { SettingsRules.lastSaved(lastBackup) }

    public var shownTheme: String { ShieldSettingsRules.shownTheme(prefs, isPremium: isPremium()) }
    public var shownMessage: String { ShieldSettingsRules.shownMessage(prefs, isPremium: isPremium()) }
    public var canMessage: Bool { ShieldSettingsRules.canSetMessage(isPremium: isPremium()) }
    public var hasPremiumExtras: Bool { ShieldSnapshotBuilder.hasPremiumExtras(isPremium: isPremium()) }
    public var previewLine: String {
        let line = canMessage ? ShieldSnapshotBuilder.normalizeShieldMessage(draft) : ""
        return line.isEmpty ? SettingsText.aNewLineEveryDay : line
    }
    public var dirty: Bool { ShieldSnapshotBuilder.normalizeShieldMessage(draft) != shownMessage }

    public func editDraft(_ text: String) {
        draft = String(text.prefix(ShieldSettingsRules.messageMax))
    }

    public func followSavedMessage() {
        draft = shownMessage
    }

    public var draftCount: Int { draft.unicodeScalars.count }

    public func setAppearance(_ choice: AppearanceChoice) {
        guard choice != appearance else { return }
        try? AppearanceChoice.write(choice, in: store)
        appearance = AppearanceChoice.read(in: store)
    }

    public func setNotification(_ category: NotificationCategory, on: Bool) {
        guard notificationPrefs.isOn(category) != on else { return }
        try? NotificationPreferences.write(notificationPrefs.setting(category, on: on), in: store)
        notificationPrefs = NotificationPreferences.read(in: store)
    }

    public func setReminders(_ value: Bool) async {
        await reminders.setEnabled(value, source: .settings)
    }

    public func pickTheme(_ id: String) {
        guard ShieldSettingsRules.canUseTheme(id, isPremium: isPremium()) else {
            onShowPaywall()
            return
        }
        if id != shownTheme { telemetry.track(try? ShieldSettingsRules.setTheme(id, in: store)) }
    }

    public func saveMessage() {
        guard canMessage, dirty else { return }
        telemetry.track(try? ShieldSettingsRules.setMessage(draft, in: store))
    }

    public func exportData() async {
        busy = .export
        failure = nil
        let saved = now()
        do {
            try await export(try BackupArchive.text(from: store, exportedAt: BlockerRules.isoString(saved)), BackupArchive.fileName(exportedAt: BlockerRules.isoString(saved), appName: appName))
        } catch {
            failure = .couldNotExport
        }
        busy = nil
    }

    public func importData() async {
        confirmImport = false
        busy = .importFile
        failure = nil
        defer { busy = nil }
        guard let text = await pickBackup() else { return }
        switch SettingsRules.pickedBackup(fromFileText: text) {
        case .notABackup:
            failure = .notABackup
        case .backup(let backup):
            do {
                try restore(backup, store)
            } catch {
                failure = .couldNotImport
                BackupFailure.report(BackupFailure.importFailed, to: telemetry)
            }
        }
    }

    public func resetAppData() {
        confirmReset = false
        confirmImport = false
        failure = nil
        store.reset(origin: .native)
        readStore()
        draft = shownMessage
        onReset()
    }

    public func showPaywall() { onShowPaywall() }
    public func replayIntro() { onShowIntro() }
    public func openWeeklyReport() { onOpenWeeklyReport() }
    public func openPrivacyPolicy() { openURL(links.privacyPolicy) }
    public func openTermsOfUse() { openURL(links.termsOfUse) }
    public func openManageSubscription() { openURL(links.manageSubscription) }

    public func billingIssueAppeared() {
        guard !billingIssueViewSent, let state = billingIssueState.telemetryValue else { return }
        billingIssueViewSent = true
        telemetry.track(.billingIssueViewed, ["state": .string(state)])
    }

    public func updatePayment() {
        if let state = billingIssueState.telemetryValue {
            telemetry.track(.billingIssueFixTapped, ["state": .string(state)])
        }
        openURL(links.updatePayment)
    }

    public var failureText: String? {
        switch failure {
        case .couldNotExport: SettingsText.couldNotExport
        case .notABackup: SettingsText.notABackup(appName)
        case .couldNotImport: SettingsText.couldNotImport
        case nil: nil
        }
    }
}
