import SwiftUI

// The native Settings tab (roadmap P3-06; ADR 0001 row 14): the layout of
// SettingsView.tsx and ShieldSettingsCard.tsx over `SettingsModel`, in the
// kit so it needs no project file entry, as the Blocker tab is (P3-04b).
// Formatting and layout only: every decision and every write is the model's.
// It imports SwiftUI and nothing of Capacitor or Screen Time. The App target
// hosts it in the shell and supplies what the rows open: the share sheet and
// the document picker (the backup), the paywall, the intro, the weekly report
// and the links (TasksEnvironment.swift).
//
// The copy is P2-07's String Catalog, in the App's bundle: the English is the
// web layer's text, verbatim, and the other languages are the web layer's
// translations; scripts/sync-native-strings.mjs holds the catalog to both
// (scripts/native-strings/settings.json).

// MARK: - Copy

/// The Settings tab's copy, by catalog key: the web layer's own keys, so every line reads as SettingsView.tsx and ShieldSettingsCard.tsx do. A `\(name)` in an English text is the web layer's `{name}`.
public enum SettingsText {
    public static let title = String(localized: "nav.settings", defaultValue: "Settings")
    public static let dataOwnership = String(localized: "settings.data.ownership", defaultValue: "Your data, your device")

    // Subscription
    public static let subscription = String(localized: "subscription", defaultValue: "Subscription")
    public static let active = String(localized: "active.unlimited.locking.tasks.and.routines", defaultValue: "Active: unlimited locking tasks and routines")
    public static let manageSubscription = String(localized: "manage.subscription", defaultValue: "Manage subscription")
    public static func upgradeTo(_ premiumName: String) -> String {
        String(localized: "upgrade.to", defaultValue: "Upgrade to \(premiumName)")
    }
    public static let upgradeToPremium = String(localized: "upgrade.to.premium", defaultValue: "Upgrade to Premium")
    public static let unlimited = String(localized: "unlimited.locking.to.dos.and.dailies.plus", defaultValue: "Unlimited locking to-dos and dailies, plus 3 streak freezes a month")

    // A renewal payment that failed (native copy): the banner, and the Premium row while Apple retries
    public static let billingGraceTitle = String(localized: "settings.billing.grace_title", defaultValue: "Payment didn't go through")
    public static let billingGraceBody = String(localized: "settings.billing.grace_body", defaultValue: "Apple couldn't renew Premium. Update your payment method to keep it.")
    public static let billingLapsedTitle = String(localized: "settings.billing.lapsed_title", defaultValue: "Premium paused")
    public static let billingLapsedBody = String(localized: "settings.billing.lapsed_body", defaultValue: "The last renewal payment failed. Update your payment method to get Premium back.")
    public static let updatePayment = String(localized: "settings.billing.update_payment", defaultValue: "Update Payment")
    /// The Premium row's second line in the grace period, in place of plain "Active".
    public static let activePaymentRetry = String(localized: "settings.billing.active_retrying", defaultValue: "Active for now. Apple is retrying the renewal payment.")

    // This week, streak insurance
    public static let thisWeek = String(localized: "this.week", defaultValue: "This Week")
    public static let weeklyReportOpen = String(localized: "weekly.report.open", defaultValue: "See your weekly report")
    public static let streakInsurance = String(localized: "streak.insurance", defaultValue: "Streak Insurance")
    public static let streakFreezes = String(localized: "streak.freezes", defaultValue: "Streak Freezes")
    public static let rescues = String(localized: "automatically.rescues.a.missed.day", defaultValue: "Automatically rescues a missed day")
    public static let remaining = String(localized: "remaining", defaultValue: "Remaining")

    // Block screen
    public static let blockScreen = String(localized: "block.screen", defaultValue: "Block Screen")
    public static func preview(_ name: String) -> String {
        String(localized: "block.screen.preview.theme", defaultValue: "Block screen preview, \(name) theme")
    }
    public static let twoLockingItemsLeft = String(localized: "2.locking.items.left", defaultValue: "2 locking items left")
    public static let nextUp = String(localized: "next.up.brush.teeth", defaultValue: "Next up: 🦷 Brush teeth")
    public static let aNewLineEveryDay = String(localized: "a.new.line.every.day", defaultValue: "A new line every day")
    public static let closeApp = String(localized: "close.app", defaultValue: "Close app")
    public static let color = String(localized: "color", defaultValue: "Color")
    public static let premiumBadge = String(localized: "premium.2", defaultValue: "Premium")
    public static let blockScreenColor = String(localized: "block.screen.color", defaultValue: "Block screen color")
    public static func premium(_ name: String) -> String {
        String(localized: "premium", defaultValue: "\(name) (Premium)")
    }
    public static let yourMessage = String(localized: "your.message", defaultValue: "Your message")
    public static let messagePlaceholder = String(localized: "shown.instead.of.the.daily.line", defaultValue: "Shown instead of the daily line")
    public static let blockScreenMessage = String(localized: "block.screen.message", defaultValue: "Block screen message")
    public static let save = String(localized: "save", defaultValue: "Save")
    public static let leaveEmpty = String(localized: "leave.empty.for.a.new.line.every", defaultValue: "Leave empty for a new line every day.")
    public static let writeYourOwnPremium = String(localized: "write.your.own.block.screen.message.premium", defaultValue: "Write your own block screen message (Premium)")
    public static let writeYourOwn = String(localized: "write.your.own.message", defaultValue: "Write your own message")
    /// The themes' names, by id (`SHIELD_THEMES`' `name`).
    public static func themeName(_ id: String) -> String {
        switch id {
        case "ocean": return String(localized: "ocean", defaultValue: "Ocean")
        case "forest": return String(localized: "forest", defaultValue: "Forest")
        case "dusk": return String(localized: "dusk", defaultValue: "Dusk")
        case "mono": return String(localized: "mono", defaultValue: "Mono")
        default: return String(localized: "ember", defaultValue: "Ember")
        }
    }

    // Getting started, notifications
    public static let gettingStarted = String(localized: "getting.started", defaultValue: "Getting Started")
    public static let replayTheIntro = String(localized: "replay.the.intro", defaultValue: "Replay the intro")
    public static let seeTheWalkthrough = String(localized: "see.the.welcome.walkthrough.again", defaultValue: "See the welcome walkthrough again")
    public static let notifications = String(localized: "notifications", defaultValue: "Notifications")
    public static let reminders = String(localized: "reminders", defaultValue: "Reminders")
    public static let remindersBlocked = String(localized: "blocked.enable.in.settings.notifications", defaultValue: "Blocked: enable in Settings › Notifications")
    public static let remindersOn = String(localized: "heads.up.before.timed.lockouts.and.a", defaultValue: "Heads-up before timed lockouts, and a nudge if still open by evening")
    public static let off = String(localized: "off", defaultValue: "Off")

    // Appearance (P3-10): native copy, the web layer had no light theme
    public static let appearance = String(localized: "settings.appearance.title", defaultValue: "Appearance")
    public static let appearanceSystem = String(localized: "settings.appearance.system", defaultValue: "System")
    public static let appearanceLight = String(localized: "settings.appearance.light", defaultValue: "Light")
    public static let appearanceDark = String(localized: "settings.appearance.dark", defaultValue: "Dark")
    /// A choice's name in the row.
    public static func appearanceName(_ choice: AppearanceChoice) -> String {
        switch choice {
        case .system: appearanceSystem
        case .light: appearanceLight
        case .dark: appearanceDark
        }
    }

    // Backup
    public static let backup = String(localized: "backup", defaultValue: "Backup")
    /// The row and the page that hold the backup and "Reset app data".
    public static let backupAndData = String(localized: "settings.backup_and_data", defaultValue: "Backup & Data")
    public static let autoBackup = String(localized: "auto.backup", defaultValue: "Auto Backup")
    public static func lastSaved(_ value: String) -> String {
        String(localized: "last.saved", defaultValue: "Last saved: \(value)")
    }
    public static let waitingForFirstSave = String(localized: "waiting.for.first.save", defaultValue: "Waiting for first save…")
    public static let icloud = String(localized: "icloud", defaultValue: "iCloud")
    public static let exportData = String(localized: "export.data", defaultValue: "Export data")
    public static let saveAJsonBackup = String(localized: "save.a.json.backup.of.everything", defaultValue: "Save a JSON backup of everything")
    public static let importData = String(localized: "import.data", defaultValue: "Import data")
    public static let restoreFromA = String(localized: "restore.tasks.dailies.and.habits.from.a", defaultValue: "Restore tasks, dailies, and habits from a backup")
    public static let importReplaces = String(localized: "importing.a.backup.replaces.all.current.tasks", defaultValue: "Importing a backup replaces all current tasks, dailies, and habits on this device. Continue?")
    public static let ok = String(localized: "ok", defaultValue: "OK")
    public static let cancel = String(localized: "cancel", defaultValue: "Cancel")
    public static let couldNotExport = String(localized: "could.not.export.your.data.try.again", defaultValue: "Could not export your data. Try again.")
    public static func notABackup(_ appName: String) -> String {
        String(localized: "that.file.doesn.t.look.like.a", defaultValue: "That file doesn't look like a \(appName) backup.")
    }
    public static let couldNotImport = String(localized: "could.not.import.that.file", defaultValue: "Could not import that file.")

    // Reset (About): the way out of a list this build cannot read, and of any other state the app cannot edit
    public static let resetAppData = String(localized: "settings.reset.title", defaultValue: "Reset app data")
    public static let resetRemovesEverything = String(localized: "settings.reset.subtitle", defaultValue: "Removes every to-do, daily, habit, schedule and setting on this device")
    public static let resetConfirmTitle = String(localized: "settings.reset.confirm_title", defaultValue: "Reset app data?")
    public static let resetConfirmMessage = String(localized: "settings.reset.confirm_message", defaultValue: "This removes every to-do, daily, habit, schedule and setting on this device, and it can't be undone. Import a backup first if there is one. Premium isn't affected: your purchase stays with your App Store account.")
    public static let reset = String(localized: "settings.reset.confirm_button", defaultValue: "Reset")

    // The first run's question, and a restore that failed (FirstRunLaunch.swift, in the App target)
    public static func foundBackup(_ appName: String) -> String {
        String(localized: "found.an.existing.backup.in.icloud.would", defaultValue: "Found an existing \(appName) backup in iCloud! Would you like to restore it?")
    }
    public static func couldNotRestore(_ appName: String) -> String {
        String(localized: "that.backup.couldn.t.be.restored.so", defaultValue: "That backup couldn't be restored, so \(appName) will start fresh.")
    }

    // About
    public static let about = String(localized: "about", defaultValue: "About")
    public static let staysOnDevice = String(localized: "your.data.stays.on.this.device", defaultValue: "Your data stays on this device")
    public static let storedOnly = String(localized: "tasks.dailies.habits.and.streaks.are.stored", defaultValue: "Tasks, dailies, habits, and streaks are stored only on your device and are never uploaded. They leave it only when you choose to export a backup.")
    public static func privacyUsage(_ appName: String) -> String {
        String(localized: "privacy.usage.events", defaultValue: "To improve \(appName), the app sends usage events (like “a task was completed”) with a random ID for this install. They never include what you type, which apps you block, or your name or email.")
    }
    public static let privacyPolicy = String(localized: "privacy.policy", defaultValue: "Privacy Policy")
    public static let termsOfUse = String(localized: "terms.of.use", defaultValue: "Terms of Use")
    public static func version(_ version: String) -> String {
        String(localized: "v", defaultValue: "v\(version)")
    }

    // The Notifications page (P3-13): native copy.
    public static let notificationTypes = String(localized: "settings.notifications.types", defaultValue: "Notification types")
    public static let notificationTypesFooter = String(localized: "settings.notifications.footer", defaultValue: "Reminders arrive only while Reminders is on. Nothing is sent between midnight and 00:30.")
    public static func notificationTitle(_ category: NotificationCategory) -> String {
        switch category {
        case .routines: String(localized: "settings.notifications.routines", defaultValue: "Routines")
        case .schedules: String(localized: "settings.notifications.schedules", defaultValue: "Scheduled blocks")
        case .focus: String(localized: "settings.notifications.focus", defaultValue: "Focus sessions")
        case .breaks: String(localized: "settings.notifications.breaks", defaultValue: "Emergency pass")
        case .streaks: String(localized: "settings.notifications.streaks", defaultValue: "Streaks")
        case .planning: String(localized: "settings.notifications.planning", defaultValue: "Planning")
        }
    }
    public static func notificationDetail(_ category: NotificationCategory) -> String {
        switch category {
        case .routines: String(localized: "settings.notifications.routines_detail", defaultValue: "Before a timed routine locks, and in the evening if something is still open")
        case .schedules: String(localized: "settings.notifications.schedules_detail", defaultValue: "Before a block starts, when it starts and when it ends")
        case .focus: String(localized: "settings.notifications.focus_detail", defaultValue: "When a focus session ends")
        case .breaks: String(localized: "settings.notifications.breaks_detail", defaultValue: "Before the pass ends, and when it has ended")
        case .streaks: String(localized: "settings.notifications.streaks_detail", defaultValue: "In the evening, when a streak would end tonight")
        case .planning: String(localized: "settings.notifications.planning_detail", defaultValue: "In the evening, when nothing is planned for tomorrow")
        }
    }
    public static func notificationIcon(_ category: NotificationCategory) -> String {
        switch category {
        case .routines: "repeat"
        case .schedules: "calendar.badge.clock"
        case .focus: "timer"
        case .breaks: "cross.case"
        case .streaks: "flame"
        case .planning: "sun.horizon"
        }
    }

    /// The Reminders row's subtitle.
    public static func reminderSubtitle(_ subtitle: SettingsRules.ReminderSubtitle) -> String {
        switch subtitle {
        case .blocked: remindersBlocked
        case .on: remindersOn
        case .off: off
        }
    }
}

// MARK: - Pieces

/// The tab's colours, from the one palette (P3-10).
enum SettingsTheme {
    static let accent = ItemsTheme.accent
}

/// The small tinted tag the block screen's editor uses (`Premium`).
struct SettingsTag: View {
    let text: String
    let tint: Color
    var symbol: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).accessibilityHidden(true) }
            Text(text)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(tint)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(tint.opacity(0.12)))
    }
}

/// A row's title with a second, smaller line under it.
private struct SettingsTitle: View {
    let title: String
    let detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            if let detail {
                Text(detail).font(.footnote).foregroundStyle(Palette.textSecondary)
            }
        }
    }
}

// MARK: - The screen

/// The pages Settings opens.
public enum SettingsPage: Hashable {
    case blockScreen
    /// P3-13: the kinds of reminder, one switch each.
    case notifications
    /// P3-14: the engagement pack's pages.
    case milestones
    case blockStats
    case calendarLock
    case waitingRoom
    /// P3-15: the screen time report, drawn by the ScreenTimeReport extension.
    case screenTime
    case backup
    case about
}

/// The Settings tab, over `SettingsModel`: a grouped list in the platform's
/// own style (as the system's Settings), with the block screen's editor, the
/// backup and the privacy notes each on a page of its own.
public struct SettingsScreen: View {
    let model: SettingsModel
    /// What the Reminders switch shows. The switch's request runs async and may end with nothing changed (the
    /// permission refused), so the switch is set back from the model once the request returns.
    @State private var remindersOn: Bool?

    public init(model: SettingsModel) {
        self.model = model
    }

    public var body: some View {
        NavigationStack {
            Form {
                billingBanner
                subscription
                thisWeek
                preferences
                if let engagement = model.engagement {
                    tools(engagement)
                }
                Section {
                    NavigationLink(value: SettingsPage.backup) {
                        Label {
                            SettingsTitle(title: SettingsText.backupAndData, detail: model.lastSaved.map(SettingsText.lastSaved) ?? SettingsText.waitingForFirstSave)
                        } icon: {
                            Image(systemName: "icloud")
                        }
                    }
                    NavigationLink(value: SettingsPage.about) {
                        Label(SettingsText.about, systemImage: "hand.raised")
                    }
                } footer: {
                    Text(verbatim: "\(model.appName) \(SettingsText.version(model.version))")
                        .frame(maxWidth: .infinity)
                        .padding(.top, 16)
                }
            }
            .scrollContentBackground(.hidden)
            // The wide layout (iPad) centres the groups; the phone layout is unchanged.
            .readableWidth(nil)
            .background(Palette.groupedPage)
            .navigationTitle(SettingsText.title)
            .navigationDestination(for: SettingsPage.self) { page in
                Group {
                    switch page {
                    case .blockScreen: SettingsBlockScreenPage(model: model)
                    case .notifications: SettingsNotificationsPage(model: model)
                    case .milestones: if let engagement = model.engagement { MilestonesPage(model: engagement) }
                    case .blockStats: if let engagement = model.engagement { BlockStatsPage(model: engagement) }
                    case .calendarLock: if let engagement = model.engagement { CalendarLockPage(model: engagement) }
                    case .waitingRoom: if let engagement = model.engagement { WaitingRoomPage(model: engagement) }
                    case .screenTime: ScreenTimePage()
                    case .backup: SettingsBackupPage(model: model)
                    case .about: SettingsAboutPage(model: model)
                    }
                }
                // A light tap as a settings page opens, as the other app's rows give (P3-18).
                .onAppear { Haptic.light() }
            }
        }
        .tint(SettingsTheme.accent)
    }

    // MARK: Progress and focus tools (P3-14)

    private func tools(_ engagement: EngagementModel) -> some View {
        Section {
            NavigationLink(value: SettingsPage.milestones) {
                Label {
                    SettingsTitle(title: EngagementText.milestones, detail: EngagementText.earnedOf(engagement.earnedCount, MilestoneKind.allCases.count))
                } icon: {
                    Image(systemName: "rosette")
                }
            }
            NavigationLink(value: SettingsPage.screenTime) {
                Label {
                    SettingsTitle(title: ScreenTimeText.title, detail: ScreenTimeText.detail)
                } icon: {
                    Image(systemName: "hourglass.circle")
                }
            }
            NavigationLink(value: SettingsPage.blockStats) {
                Label {
                    SettingsTitle(title: EngagementText.blockStats, detail: EngagementText.blockedThisWeek(engagement.stats.weekTotal))
                } icon: {
                    Image(systemName: "chart.bar")
                }
            }
            NavigationLink(value: SettingsPage.calendarLock) {
                Label {
                    SettingsTitle(title: EngagementText.calendarLock, detail: engagement.calendar.enabled ? EngagementText.calendarOn : EngagementText.calendarOff)
                } icon: {
                    Image(systemName: "calendar.badge.clock")
                }
            }
            NavigationLink(value: SettingsPage.waitingRoom) {
                Label {
                    SettingsTitle(title: EngagementText.waitingRoom, detail: engagement.waitingRoom.enabled ? EngagementText.waitingOn(engagement.waitingRoom.wait) : EngagementText.calendarOff)
                } icon: {
                    Image(systemName: "hourglass")
                }
            }
        } header: {
            Text(EngagementText.sectionTitle)
        }
    }

    // MARK: Billing issue

    /// A renewal payment that failed: what happened, and the way to Apple's payment page. Nothing when there is no issue.
    @ViewBuilder
    private var billingBanner: some View {
        let state = model.billingIssueState
        if state != .none {
            let grace = state == .inGracePeriod
            Section {
                Label {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(grace ? SettingsText.billingGraceTitle : SettingsText.billingLapsedTitle)
                            .font(.headline)
                        Text(grace ? SettingsText.billingGraceBody : SettingsText.billingLapsedBody)
                            .font(.subheadline)
                            .foregroundStyle(Palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 4)
                } icon: {
                    Image(systemName: "creditcard.trianglebadge.exclamationmark")
                        .foregroundStyle(.orange)
                }
                .accessibilityElement(children: .combine)
                Button(SettingsText.updatePayment) { model.updatePayment() }
                    .fontWeight(.semibold)
            }
            .onAppear { model.billingIssueAppeared() }
        }
    }

    // MARK: Subscription

    @ViewBuilder
    private var subscription: some View {
        if model.isPremiumUser {
            Section {
                LabeledContent {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(SettingsTheme.accent).accessibilityHidden(true)
                } label: {
                    // While Apple retries a failed renewal the row does not say plain "Active".
                    SettingsTitle(title: model.premiumName, detail: model.billingIssueState == .inGracePeriod ? SettingsText.activePaymentRetry : SettingsText.active)
                }
                Button(SettingsText.manageSubscription) { model.openManageSubscription() }
            }
        } else {
            Section {
                Button {
                    model.showPaywall()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "sparkles")
                            .font(.title3)
                            .foregroundStyle(SettingsTheme.accent)
                            .accessibilityHidden(true)
                        SettingsTitle(title: SettingsText.upgradeToPremium, detail: SettingsText.unlimited)
                            .foregroundStyle(.primary)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Palette.textTertiary)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(SettingsText.upgradeTo(model.premiumName))
            }
        }
    }

    // MARK: This week

    /// The weekly card, the way to the weekly report (`WeeklyStatsCard` with `onOpen`), and the month's streak freezes.
    private var thisWeek: some View {
        Section {
            Button {
                model.openWeeklyReport()
            } label: {
                StatsWeeklyCard(weekly: model.weekly, today: model.today, insight: model.insight)
            }
            .buttonStyle(.plain)
            .listRowInsets(EdgeInsets())
            .accessibilityLabel(SettingsText.weeklyReportOpen)
            LabeledContent {
                Text(verbatim: "\(model.inventory.remaining) / \(model.inventory.total)")
                    .monospacedDigit()
            } label: {
                Label {
                    SettingsTitle(title: SettingsText.streakFreezes, detail: SettingsText.rescues)
                } icon: {
                    Image(systemName: "snowflake")
                }
            }
        } header: {
            Text(SettingsText.thisWeek)
        }
    }

    // MARK: Preferences

    private var preferences: some View {
        Section {
            NavigationLink(value: SettingsPage.blockScreen) {
                LabeledContent {
                    Text(SettingsText.themeName(model.shownTheme))
                } label: {
                    Label(SettingsText.blockScreen, systemImage: "lock.shield")
                }
            }
            Toggle(isOn: Binding(
                get: { remindersOn ?? model.reminders.enabled },
                set: { value in
                    remindersOn = value
                    Task {
                        await model.setReminders(value)
                        remindersOn = nil
                    }
                }
            )) {
                Label {
                    SettingsTitle(title: SettingsText.reminders, detail: SettingsText.reminderSubtitle(model.reminderSubtitle))
                } icon: {
                    Image(systemName: "bell")
                }
            }
            .disabled(!model.remindersSwitchEnabled)
            // P3-13: the kinds, once reminders are on.
            if remindersOn ?? model.reminders.enabled {
                NavigationLink(value: SettingsPage.notifications) {
                    Label(SettingsText.notificationTypes, systemImage: "bell.badge")
                }
            }
            // System, Light or Dark (P3-10): the App target applies the saved choice to the window, so the switch is live.
            Picker(selection: Binding(get: { model.appearance }, set: { model.setAppearance($0) })) {
                ForEach(AppearanceChoice.allCases, id: \.self) { choice in
                    Text(SettingsText.appearanceName(choice)).tag(choice)
                }
            } label: {
                Label(SettingsText.appearance, systemImage: "circle.lefthalf.filled")
            }
            .pickerStyle(.menu)
            Button {
                model.replayIntro()
            } label: {
                Label(SettingsText.replayTheIntro, systemImage: "play.circle")
                    .foregroundStyle(.primary)
            }
            .accessibilityHint(SettingsText.seeTheWalkthrough)
        }
    }
}

// MARK: - The pages

/// The block screen's editor (P3-06): the preview, the color themes and the message.
public struct SettingsBlockScreenPage: View {
    let model: SettingsModel

    public init(model: SettingsModel) { self.model = model }

    public var body: some View {
        ScrollView {
            ShieldSettingsScreen(model: model)
                // The message saves when its field loses focus; Back with the keyboard up may not end the focus first.
                .onDisappear { model.saveMessage() }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
        }
        .background(Palette.groupedPage)
        .navigationTitle(SettingsText.blockScreen)
        .navigationBarTitleDisplayMode(.inline)
        .tint(SettingsTheme.accent)
    }
}

/// The automatic backup, export and import, and "Reset app data" (#107) at the bottom.
public struct SettingsBackupPage: View {
    let model: SettingsModel

    public init(model: SettingsModel) { self.model = model }

    public var body: some View {
        Form {
            // iCloud sync (CloudSyncSettings.swift): the switch and its status.
            CloudSyncSection()
            Section {
                LabeledContent {
                    Text(SettingsText.icloud)
                } label: {
                    Label {
                        SettingsTitle(title: SettingsText.autoBackup, detail: model.lastSaved.map(SettingsText.lastSaved) ?? SettingsText.waitingForFirstSave)
                    } icon: {
                        Image(systemName: "icloud")
                    }
                }
            }
            Section {
                busyButton(SettingsText.exportData, detail: SettingsText.saveAJsonBackup, symbol: "square.and.arrow.up", busy: model.busy == .export) {
                    Task { await model.exportData() }
                }
                busyButton(SettingsText.importData, detail: SettingsText.restoreFromA, symbol: "square.and.arrow.down", busy: model.busy == .importFile) {
                    model.confirmImport = true
                }
            } footer: {
                if let failure = model.failureText {
                    Text(failure).foregroundStyle(Palette.alert)
                }
            }
            // The web error screen's "Clear data" (ErrorBoundary.tsx), which went with the web layer: the way out of a list this build cannot read.
            Section {
                Button(role: .destructive) {
                    model.confirmReset = true
                } label: {
                    Label(SettingsText.resetAppData, systemImage: "arrow.counterclockwise")
                        .foregroundStyle(Palette.danger)
                }
            } footer: {
                Text(SettingsText.resetRemovesEverything)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.groupedPage)
        .navigationTitle(SettingsText.backupAndData)
        .navigationBarTitleDisplayMode(.inline)
        .tint(SettingsTheme.accent)
        .confirmationDialog(
            SettingsText.importReplaces,
            isPresented: Binding(get: { model.confirmImport }, set: { if !$0 { model.confirmImport = false } }),
            titleVisibility: .visible
        ) {
            Button(SettingsText.ok) { Task { await model.importData() } }
            Button(SettingsText.cancel, role: .cancel) {}
        }
        // "Reset app data", confirmed: what goes, what stays, and that there is no way back.
        .confirmationDialog(
            SettingsText.resetConfirmTitle,
            isPresented: Binding(get: { model.confirmReset }, set: { if !$0 { model.confirmReset = false } }),
            titleVisibility: .visible
        ) {
            Button(SettingsText.reset, role: .destructive) { model.resetAppData() }
            Button(SettingsText.cancel, role: .cancel) {}
        } message: {
            Text(SettingsText.resetConfirmMessage)
        }
    }

    /// A row that runs something slow (export, import): a spinner in place of its icon while it runs.
    private func busyButton(_ title: String, detail: String, symbol: String, busy: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label {
                SettingsTitle(title: title, detail: detail).foregroundStyle(.primary)
            } icon: {
                if busy { ProgressView() } else { Image(systemName: symbol) }
            }
        }
        .disabled(busy)
    }
}

/// What stays on the device and what the app sends, and the two documents.
/// The kinds of reminder (P3-13): a switch each, on until turned off. The Reminders switch stays the master switch.
public struct SettingsNotificationsPage: View {
    let model: SettingsModel

    public init(model: SettingsModel) { self.model = model }

    public var body: some View {
        Form {
            Section {
                ForEach(NotificationCategory.allCases, id: \.self) { category in
                    Toggle(isOn: Binding(get: { model.notificationPrefs.isOn(category) }, set: { model.setNotification(category, on: $0) })) {
                        Label {
                            SettingsTitle(title: SettingsText.notificationTitle(category), detail: SettingsText.notificationDetail(category))
                        } icon: {
                            Image(systemName: SettingsText.notificationIcon(category))
                        }
                    }
                }
            } footer: {
                Text(SettingsText.notificationTypesFooter)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.groupedPage)
        .navigationTitle(SettingsText.notificationTypes)
        .navigationBarTitleDisplayMode(.inline)
    }
}

public struct SettingsAboutPage: View {
    let model: SettingsModel

    public init(model: SettingsModel) { self.model = model }

    public var body: some View {
        Form {
            Section {
                Text(CloudSyncText.aboutBody)
                Text(SettingsText.privacyUsage(model.appName))
            } header: {
                Text(CloudSyncText.aboutTitle)
            }
            .font(.subheadline)
            .foregroundStyle(Palette.textSecondary)
            Section {
                Button { model.openPrivacyPolicy() } label: {
                    LabeledContent(SettingsText.privacyPolicy) { Image(systemName: "arrow.up.right").foregroundStyle(Palette.textTertiary) }
                        .foregroundStyle(.primary)
                }
                Button { model.openTermsOfUse() } label: {
                    LabeledContent(SettingsText.termsOfUse) { Image(systemName: "arrow.up.right").foregroundStyle(Palette.textTertiary) }
                        .foregroundStyle(.primary)
                }
            } footer: {
                Text(verbatim: "\(model.appName) \(SettingsText.version(model.version))")
                    .frame(maxWidth: .infinity)
                    .padding(.top, 16)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.groupedPage)
        .navigationTitle(SettingsText.about)
        .navigationBarTitleDisplayMode(.inline)
        .tint(SettingsTheme.accent)
    }
}
