import Foundation
import Observation

// The Settings tab's model (roadmap P3-06): what SettingsView.tsx kept in
// `useState` and read off its props, over the store and the reminders, in the
// kit so the screen needs no project file entry (as the Blocker tab is). The
// decisions are the rules' (`SettingsRules`, `ShieldSettingsRules`,
// `BackupArchive`); this reads the store, holds the screen's state, and
// carries out what the rows do through closures the App target supplies
// (the share sheet, the document picker, the paywall, the intro, the weekly
// report, the reset's follow-through, the links).

/// The links the tab opens (`src/lib/links.ts`), supplied by the App target.
public struct SettingsLinks: Equatable, Sendable {
    public let privacyPolicy: URL
    public let termsOfUse: URL
    /// Apple's own subscription management screen.
    public let manageSubscription: URL
    /// Apple's payment method page: the billing banner's "Update Payment".
    public let updatePayment: URL

    public init(privacyPolicy: URL, termsOfUse: URL, manageSubscription: URL, updatePayment: URL = SettingsLinks.applePaymentMethod) {
        self.privacyPolicy = privacyPolicy
        self.termsOfUse = termsOfUse
        self.manageSubscription = manageSubscription
        self.updatePayment = updatePayment
    }

    /// Apple's page for the account's payment method.
    public static let applePaymentMethod = URL(string: "https://apps.apple.com/account/billing")!
}

/// What went wrong with the last export or import, as the web tab's one line under the rows.
public enum SettingsFailure: Equatable {
    /// `could.not.export.your.data.try.again`.
    case couldNotExport
    /// `that.file.doesn.t.look.like.a`: the picked file is not a backup.
    case notABackup
    /// `could.not.import.that.file`: nothing was picked, or the restore failed.
    case couldNotImport
}

@MainActor
@Observable
public final class SettingsModel {
    /// A row is waiting on the system (the share sheet, the picker): its spinner.
    public enum Busy: Equatable {
        case export
        case importFile
    }

    // MARK: What the store holds

    public private(set) var tasks: [ToDo] = []
    public private(set) var dailies: [Daily] = []
    /// `tl_freezes_used`, as stored.
    public private(set) var freezesUsed = 0
    /// `tl_last_backup` read as a date; nil until the first automatic backup.
    public private(set) var lastBackup: Date?
    /// The block screen's saved choices.
    public private(set) var prefs = ShieldSettingsRules.defaultPrefs
    /// The app's look (`tl_appearance`, P3-10); the App target applies it to the window.
    public private(set) var appearance = AppearanceChoice.fallback
    /// Which kinds of reminder are on (`tl_notification_prefs`, P3-13); the scheduler reads the same key.
    public private(set) var notificationPrefs = NotificationPreferences.allOn
    /// The engagement pack's model (P3-14), set by the App target: the milestones, statistics, calendar lock and waiting room rows.
    public var engagement: EngagementModel?
    /// "Prevent uninstall while blocking" (P3-20), set by the App target, which reads the shield stores for it.
    public var uninstallLock: UninstallLockModel?
    public private(set) var today = ""

    // MARK: Screen state

    /// The reminders' switch and permission, as the scheduler holds them.
    public let reminders: ReminderScheduler
    /// The message being edited; follows the saved one when that changes underneath (hydration, a purchase).
    public var draft = ""
    public private(set) var busy: Busy?
    public private(set) var failure: SettingsFailure?
    /// The import's question ("Importing a backup replaces all current tasks and dailies on this device. Continue?") is up.
    public var confirmImport = false
    /// The reset's question ("Reset app data?") is up.
    public var confirmReset = false

    // MARK: Given by the App target

    /// The app's display name (`AppBrand.displayName` in the App target), for the privacy line and the import's refusal.
    public let appName: String
    /// "<app> Premium", as the paywall names it.
    public let premiumName: String
    /// `package.json`'s version: the line at the bottom.
    public let version: String
    public let links: SettingsLinks

    private let store: PersistedStore
    private let telemetry: Telemetry
    private let isPremium: @MainActor () -> Bool
    private let billingIssue: @MainActor () -> BillingIssueState
    /// `billing_issue_viewed` went out in this session (the model lives as long as the process).
    @ObservationIgnored private var billingIssueViewSent = false
    private let now: @Sendable () -> Date
    private let timeZone: @Sendable () -> TimeZone
    private let onShowPaywall: @MainActor () -> Void
    private let onShowIntro: @MainActor () -> Void
    private let onOpenWeeklyReport: @MainActor () -> Void
    /// After "Reset app data" emptied the store: the App target stands the app where a fresh launch of an empty install stands (the onboarding).
    private let onReset: @MainActor () -> Void
    private let openURL: @MainActor (URL) -> Void
    private let export: @MainActor (_ text: String, _ fileName: String) async throws -> Void
    private let pickBackup: @MainActor () async -> String?
    private let restore: @MainActor (BackupArchive.Backup, PersistedStore) throws -> Void
    @ObservationIgnored private var observation: PersistedStore.Observation?

    private static let keysRead: Set<String> = Set([
        StoredKey.tasks, .dailies, .freezesUsed, .lastBackup, .shieldTheme, .shieldMessage, .appearance, .notificationPrefs,
    ].map(\.rawValue))

    /// - Parameters:
    ///   - isPremium: Whether this user has the Premium extras (`monetization.isPremium`).
    ///   - billingIssue: A renewal payment that failed (`BillingIssueRules`), for the banner at the top.
    ///   - export: Hands the backup file to the share sheet (`shareBackup`): the file's text and its name. Throws when it could not.
    ///   - pickBackup: The document picker: the picked file's text, or nil when nothing was picked.
    ///   - onReset: Runs once after "Reset app data" emptied the store (`resetAppData`).
    ///   - restore: Writes a picked backup into the store; `BackupArchive.restore` unless a test stands in a failing one, so the import's failure path (and its `app_error`) can be driven.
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

    /// The clock again (a day may have rolled over), and the draft follows the saved message when that changed underneath (ShieldSettingsCard's effect on `savedMessage`).
    private func storeChanged() {
        let wasShown = shownMessage
        readStore()
        today = TasksFormat.localDay(now(), timeZone: timeZone())
        if wasShown != shownMessage { draft = shownMessage }
    }

    // MARK: What the screen shows

    public var isPremiumUser: Bool { isPremium() }

    /// The billing banner's state; `none` hides it.
    public var billingIssueState: BillingIssueState { billingIssue() }

    /// The month's streak freezes.
    public var inventory: FreezeInventory { SettingsRules.freezeInventory(isPremium: isPremium(), freezesUsed: freezesUsed) }

    /// The weekly card's numbers (`store.getWeeklyStats()`).
    public var weekly: StatsRules.Weekly { StatsRules.weekly(tasks: tasks, dailies: dailies, habits: [], today: today) }

    /// The sentence under the weekly card: this week against the one before.
    public var insight: StatsRules.Insight? { StatsRules.insight(tasks: tasks, dailies: dailies, habits: [], today: today) }

    public var reminderSubtitle: SettingsRules.ReminderSubtitle {
        SettingsRules.reminderSubtitle(permission: reminders.permission, enabled: reminders.enabled)
    }

    public var remindersSwitchEnabled: Bool { SettingsRules.remindersSwitchEnabled(permission: reminders.permission) }

    /// `last.saved` with the time, or nil while nothing was saved yet (`waiting.for.first.save`).
    public var lastSaved: String? { SettingsRules.lastSaved(lastBackup) }

    // MARK: The block screen's look

    /// The theme the screen shows: the saved one when this user may use it, else the default.
    public var shownTheme: String { ShieldSettingsRules.shownTheme(prefs, isPremium: isPremium()) }
    /// The message the editor starts from: nothing for a user who may not set one.
    public var shownMessage: String { ShieldSettingsRules.shownMessage(prefs, isPremium: isPremium()) }
    public var canMessage: Bool { ShieldSettingsRules.canSetMessage(isPremium: isPremium()) }
    /// `hasPremiumExtras(isPremium)`: whether the Premium extras are this user's (the card's badge shows when they are not).
    public var hasPremiumExtras: Bool { ShieldSnapshotBuilder.hasPremiumExtras(isPremium: isPremium()) }
    /// The message as it will be shown, or the daily line's placeholder while empty.
    public var previewLine: String {
        let line = canMessage ? ShieldSnapshotBuilder.normalizeShieldMessage(draft) : ""
        return line.isEmpty ? SettingsText.aNewLineEveryDay : line
    }
    /// The draft differs from what is saved.
    public var dirty: Bool { ShieldSnapshotBuilder.normalizeShieldMessage(draft) != shownMessage }

    /// Typing: at most `SHIELD_MESSAGE_MAX` characters, as the web field's `maxLength`.
    public func editDraft(_ text: String) {
        draft = String(text.prefix(ShieldSettingsRules.messageMax))
    }

    /// The draft follows the saved message (ShieldSettingsCard's effect on `savedMessage`): a purchase, or a write from elsewhere.
    public func followSavedMessage() {
        draft = shownMessage
    }

    /// The draft's length as the web counts it (`Array.from(draft).length`): code points.
    public var draftCount: Int { draft.unicodeScalars.count }

    // MARK: What the rows do

    /// The Appearance row (P3-10): saves the choice when it is not the one shown. No telemetry: no Settings row sends one but the block screen's.
    public func setAppearance(_ choice: AppearanceChoice) {
        guard choice != appearance else { return }
        try? AppearanceChoice.write(choice, in: store)
        appearance = AppearanceChoice.read(in: store)
    }

    /// A row of the Notifications page (P3-13): saves the kind's choice; the scheduler's sync follows the key. No telemetry, as the Appearance row.
    public func setNotification(_ category: NotificationCategory, on: Bool) {
        guard notificationPrefs.isOn(category) != on else { return }
        try? NotificationPreferences.write(notificationPrefs.setting(category, on: on), in: store)
        notificationPrefs = NotificationPreferences.read(in: store)
    }

    /// The Reminders switch (`setEnabled(value, 'settings')`).
    public func setReminders(_ value: Bool) async {
        await reminders.setEnabled(value, source: .settings)
    }

    /// `pickTheme`: a theme this user may not use opens the paywall; the one shown already is left alone.
    public func pickTheme(_ id: String) {
        guard ShieldSettingsRules.canUseTheme(id, isPremium: isPremium()) else {
            onShowPaywall()
            return
        }
        if id != shownTheme { telemetry.track(try? ShieldSettingsRules.setTheme(id, in: store)) }
    }

    /// `saveMessage`: only when there is something to save and this user may; the event goes out with the write.
    public func saveMessage() {
        guard canMessage, dirty else { return }
        telemetry.track(try? ShieldSettingsRules.setMessage(draft, in: store))
    }

    /// `handleExport`: the share sheet; a failure is the one line under the rows.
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

    /// `handleImport`: the picker, then the restore of what was picked (`BackupArchive.restore`: the three keys, as the file holds them). A file that is not a backup, or a restore that failed, is the one line; nothing is written then that the file did not hold whole. A restore that failed is reported as `app_error` (`BackupFailure`).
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

    // MARK: Reset

    /// "Reset app data", confirmed: every `tl_` key goes (`PersistedStore.reset`, exactly what the web error screen's "Clear data" removed) and nothing else — not the Screen Time app selection, not the purchase, not a file. This tab reads the empty store again, as after a restore, and drops what it held of its own (the questions, the failure, a message not saved); then `onReset` runs once, with the store already empty.
    public func resetAppData() {
        confirmReset = false
        confirmImport = false
        failure = nil
        store.reset(origin: .native)
        readStore()
        draft = shownMessage
        onReset()
    }

    // MARK: Where the rows go

    public func showPaywall() { onShowPaywall() }
    public func replayIntro() { onShowIntro() }
    public func openWeeklyReport() { onOpenWeeklyReport() }
    public func openPrivacyPolicy() { openURL(links.privacyPolicy) }
    public func openTermsOfUse() { openURL(links.termsOfUse) }
    public func openManageSubscription() { openURL(links.manageSubscription) }

    // MARK: Billing issue

    /// The banner appeared: `billing_issue_viewed`, once per session whatever the state or how often the tab is shown.
    public func billingIssueAppeared() {
        guard !billingIssueViewSent, let state = billingIssueState.telemetryValue else { return }
        billingIssueViewSent = true
        telemetry.track(.billingIssueViewed, ["state": .string(state)])
    }

    /// "Update Payment": `billing_issue_fix_tapped`, then Apple's payment page.
    public func updatePayment() {
        if let state = billingIssueState.telemetryValue {
            telemetry.track(.billingIssueFixTapped, ["state": .string(state)])
        }
        openURL(links.updatePayment)
    }

    /// The text of the last failure, or nil.
    public var failureText: String? {
        switch failure {
        case .couldNotExport: SettingsText.couldNotExport
        case .notABackup: SettingsText.notABackup(appName)
        case .couldNotImport: SettingsText.couldNotImport
        case nil: nil
        }
    }
}
