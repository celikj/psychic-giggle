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
    public static let active = String(localized: "active.unlimited.locking.tasks.and.routines", defaultValue: "Active — unlimited locking tasks and routines")
    public static let manageSubscription = String(localized: "manage.subscription", defaultValue: "Manage subscription")
    public static func upgradeTo(_ premiumName: String) -> String {
        String(localized: "upgrade.to", defaultValue: "Upgrade to \(premiumName)")
    }
    public static let upgradeToPremium = String(localized: "upgrade.to.premium", defaultValue: "Upgrade to Premium")
    public static let unlimited = String(localized: "unlimited.locking.to.dos.and.dailies.plus", defaultValue: "Unlimited locking to-dos and dailies, plus 3 streak freezes a month")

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
    public static let remindersBlocked = String(localized: "blocked.enable.in.settings.notifications", defaultValue: "Blocked — enable in Settings › Notifications")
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
    public static let storedOnly = String(localized: "tasks.dailies.habits.and.streaks.are.stored", defaultValue: "Tasks, dailies, habits, and streaks are stored only on your device and are never uploaded. Exporting a backup is the only way they leave it — and only when you choose to.")
    public static func privacyUsage(_ appName: String) -> String {
        String(localized: "privacy.usage.events", defaultValue: "To improve \(appName), the app sends usage events (like “a task was completed”) with a random ID for this install. They never include what you type, which apps you block, or your name or email.")
    }
    public static let privacyPolicy = String(localized: "privacy.policy", defaultValue: "Privacy Policy")
    public static let termsOfUse = String(localized: "terms.of.use", defaultValue: "Terms of Use")
    public static func version(_ version: String) -> String {
        String(localized: "v", defaultValue: "v\(version)")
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

/// The tab's colours, from the one palette (P3-10), as the Blocker tab's.
private enum SettingsTheme {
    static let accent = ItemsTheme.accent
    /// The upgrade card's gradient end (`orange-500`).
    static let orange = Palette.orange
    static let sky = Palette.sky

    static func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 16).fill(Palette.card))
    }

    /// The smaller tile of a row inside a group: 32 points.
    static func smallIcon(_ symbol: String, tint: Color = accent) -> some View {
        Image(systemName: symbol)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(tint)
            .frame(width: 32, height: 32)
            .background(RoundedRectangle(cornerRadius: 9).fill(tint.opacity(0.15)))
            .accessibilityHidden(true)
    }

    /// The web's `RowIcon`: a 40-point tile in the accent's tint.
    static func icon(_ symbol: String, tint: Color = accent) -> some View {
        Image(systemName: symbol)
            .font(.title3)
            .foregroundStyle(tint)
            .frame(width: 40, height: 40)
            .background(RoundedRectangle(cornerRadius: 12).fill(tint.opacity(0.15)))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(tint.opacity(0.25), lineWidth: 1))
            .accessibilityHidden(true)
    }
}

/// A row that does something (`Row`): a tile, a title, a subtitle, a spinner while busy. `destructive` tints the tile and the title red, for the one row that removes data.
private struct SettingsRow: View {
    let symbol: String
    let title: String
    let subtitle: String
    var busy = false
    var destructive = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                SettingsTheme.icon(symbol, tint: destructive ? .red : SettingsTheme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(destructive ? AnyShapeStyle(Palette.alert) : AnyShapeStyle(.primary))
                    Text(subtitle).font(.caption).foregroundStyle(Palette.textSecondary).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                if busy { ProgressView().controlSize(.small) }
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 16).fill(Palette.card))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .opacity(busy ? 0.4 : 1)
        .accessibilityElement(children: .combine)
    }
}

/// The web's custom switch (`role="switch"`), as the Blocker tab's: a pill, dimmed while it cannot act.
struct SettingsSwitch: View {
    let isOn: Bool
    let dimmed: Bool
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule().fill(isOn ? ItemsTheme.accent : Color(.tertiarySystemFill)).frame(width: 48, height: 28)
                Circle().fill(Palette.onAccent).frame(width: 22, height: 22).padding(3).shadow(color: .black.opacity(0.15), radius: 2, y: 1)
            }
            .opacity(dimmed ? 0.5 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(dimmed)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// The web's small tinted tag (`Premium`, `iCloud`).
struct SettingsTag: View {
    let text: String
    let tint: Color
    var symbol: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).accessibilityHidden(true) }
            Text(text)
        }
        .font(.caption2.weight(.bold))
        .foregroundStyle(tint)
        .textCase(.uppercase)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(RoundedRectangle(cornerRadius: 4).fill(tint.opacity(0.1)))
    }
}

// MARK: - The screen

/// The pages Settings opens: what used to sit on the one long page, behind a row each.
public enum SettingsPage: Hashable {
    case blockScreen
    case backup
    case about
}

/// The Settings tab, over `SettingsModel`. The page holds the subscription,
/// this week, and two short groups of rows. The block screen's editor, the
/// backup and the privacy notes each open on a page of their own.
public struct SettingsScreen: View {
    let model: SettingsModel

    public init(model: SettingsModel) {
        self.model = model
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(SettingsText.title).font(.largeTitle.weight(.bold))
                        Text(SettingsText.dataOwnership).font(.subheadline).foregroundStyle(Palette.textSecondary)
                    }
                    .padding(.bottom, 8)
                    subscription
                    ItemsSectionLabel(text: SettingsText.thisWeek)
                    weeklyCard
                    streakFreezes
                    preferences
                    dataGroup
                    HStack {
                        Text(model.appName).foregroundStyle(Palette.textTertiary)
                        Spacer()
                        Text(SettingsText.version(model.version)).foregroundStyle(Palette.textTertiary)
                    }
                    .font(.footnote)
                    .padding(.horizontal, 8)
                    .padding(.top, 4)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(Palette.groupedPage)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: SettingsPage.self) { page in
                switch page {
                case .blockScreen: SettingsBlockScreenPage(model: model)
                case .backup: SettingsBackupPage(model: model)
                case .about: SettingsAboutPage(model: model)
                }
            }
        }
        .tint(SettingsTheme.accent)
    }

    // MARK: Subscription

    private var subscription: some View {
        VStack(alignment: .leading, spacing: 8) {
            ItemsSectionLabel(text: SettingsText.subscription)
            if model.isPremiumUser {
                SettingsTheme.card {
                    VStack(spacing: 12) {
                        HStack(spacing: 12) {
                            SettingsTheme.icon("sparkles")
                            VStack(alignment: .leading, spacing: 2) {
                                Text(model.premiumName).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                                Text(SettingsText.active).font(.caption).foregroundStyle(Palette.textSecondary)
                            }
                            Spacer(minLength: 0)
                        }
                        Button {
                            model.openManageSubscription()
                        } label: {
                            Text(SettingsText.manageSubscription)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Palette.textSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.plain)
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(.separator), lineWidth: 1))
                    }
                }
            } else {
                Button {
                    model.showPaywall()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "sparkles")
                            .font(.title3)
                            .foregroundStyle(Palette.onAccent)
                            .frame(width: 36, height: 36)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Palette.onAccent.opacity(0.2)))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(SettingsText.upgradeToPremium).font(.subheadline.weight(.bold)).foregroundStyle(Palette.onAccent)
                            Text(SettingsText.unlimited).font(.caption).foregroundStyle(Palette.onAccent.opacity(0.8)).multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").foregroundStyle(Palette.onAccent.opacity(0.7)).accessibilityHidden(true)
                    }
                    .padding(16)
                    .background(
                        LinearGradient(colors: [SettingsTheme.accent, SettingsTheme.orange], startPoint: .topLeading, endPoint: .bottomTrailing)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(SettingsText.upgradeTo(model.premiumName))
            }
        }
    }

    // MARK: This week

    /// The weekly card, the way to the weekly report (`WeeklyStatsCard` with `onOpen`); the card brings its own padding and background.
    private var weeklyCard: some View {
        Button {
            model.openWeeklyReport()
        } label: {
            StatsWeeklyCard(weekly: model.weekly, today: model.today)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(SettingsText.weeklyReportOpen)
    }

    /// The streak freezes left this month, under the week (the "Streak Insurance" heading it had is folded into "This Week").
    private var streakFreezes: some View {
        let inventory = model.inventory
        return SettingsTheme.card {
            HStack(spacing: 12) {
                SettingsTheme.icon("flame.fill", tint: .orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(SettingsText.streakFreezes).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    Text(SettingsText.rescues).font(.caption).foregroundStyle(Palette.textSecondary)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(String(inventory.remaining)).font(.subheadline.weight(.bold)).foregroundStyle(.primary)
                        Text(verbatim: "/ \(inventory.total)").font(.subheadline.weight(.medium)).foregroundStyle(Palette.textSecondary)
                    }
                    Text(SettingsText.remaining).font(.caption2).foregroundStyle(Palette.textSecondary).textCase(.uppercase)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: The two groups

    /// The block screen, reminders, appearance and the intro: one card, a row each.
    private var preferences: some View {
        SettingsGroup {
            NavigationLink(value: SettingsPage.blockScreen) {
                SettingsLine(symbol: "lock.shield", title: SettingsText.blockScreen, subtitle: SettingsText.themeName(model.shownTheme)) {
                    SettingsChevron()
                }
            }
            .buttonStyle(.plain)
            SettingsDivider()
            SettingsLine(symbol: "bell", title: SettingsText.reminders, subtitle: SettingsText.reminderSubtitle(model.reminderSubtitle)) {
                SettingsSwitch(isOn: model.reminders.enabled, dimmed: !model.remindersSwitchEnabled, label: SettingsText.reminders) {
                    Task { await model.setReminders(!model.reminders.enabled) }
                }
            }
            SettingsDivider()
            // System, Light or Dark (P3-10): the App target applies the saved choice to the window, so the switch is live.
            SettingsLine(symbol: "circle.lefthalf.filled", title: SettingsText.appearance) {
                Picker(SettingsText.appearance, selection: Binding(get: { model.appearance }, set: { model.setAppearance($0) })) {
                    ForEach(AppearanceChoice.allCases, id: \.self) { choice in
                        Text(SettingsText.appearanceName(choice)).tag(choice)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .tint(Palette.textSecondary)
                .accessibilityLabel(SettingsText.appearance)
            }
            SettingsDivider()
            Button {
                model.replayIntro()
            } label: {
                SettingsLine(symbol: "play.circle", title: SettingsText.replayTheIntro) {
                    SettingsChevron()
                }
            }
            .buttonStyle(.plain)
            .accessibilityHint(SettingsText.seeTheWalkthrough)
        }
    }

    /// The backup (with "Reset app data") and the privacy notes: a page each.
    private var dataGroup: some View {
        SettingsGroup {
            NavigationLink(value: SettingsPage.backup) {
                SettingsLine(
                    symbol: "icloud", tint: SettingsTheme.sky, title: SettingsText.backupAndData,
                    subtitle: model.lastSaved.map(SettingsText.lastSaved) ?? SettingsText.waitingForFirstSave
                ) {
                    SettingsChevron()
                }
            }
            .buttonStyle(.plain)
            SettingsDivider()
            NavigationLink(value: SettingsPage.about) {
                SettingsLine(symbol: "checkmark.shield", tint: .green, title: SettingsText.about, subtitle: SettingsText.staysOnDevice) {
                    SettingsChevron()
                }
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - The pages

/// A page Settings opens: its title in the bar, the tab's background, the same margins.
private struct SettingsPageScaffold<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                content()
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(Palette.groupedPage)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The block screen's editor (P3-06): the preview, the color themes and the message.
public struct SettingsBlockScreenPage: View {
    let model: SettingsModel

    public init(model: SettingsModel) { self.model = model }

    public var body: some View {
        SettingsPageScaffold(title: SettingsText.blockScreen) {
            ShieldSettingsScreen(model: model)
        }
    }
}

/// The automatic backup, export and import, and "Reset app data" (#107) at the bottom.
public struct SettingsBackupPage: View {
    let model: SettingsModel

    public init(model: SettingsModel) { self.model = model }

    public var body: some View {
        SettingsPageScaffold(title: SettingsText.backupAndData) {
            SettingsTheme.card {
                HStack(spacing: 12) {
                    SettingsTheme.icon("cloud", tint: SettingsTheme.sky)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(SettingsText.autoBackup).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                        Text(model.lastSaved.map(SettingsText.lastSaved) ?? SettingsText.waitingForFirstSave)
                            .font(.caption).foregroundStyle(Palette.textSecondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    SettingsTag(text: SettingsText.icloud, tint: SettingsTheme.sky)
                }
            }
            SettingsRow(symbol: "icloud.and.arrow.down", title: SettingsText.exportData, subtitle: SettingsText.saveAJsonBackup, busy: model.busy == .export) {
                Task { await model.exportData() }
            }
            SettingsRow(symbol: "icloud.and.arrow.up", title: SettingsText.importData, subtitle: SettingsText.restoreFromA, busy: model.busy == .importFile) {
                model.confirmImport = true
            }
            if let failure = model.failureText {
                Text(failure).font(.caption).foregroundStyle(Palette.alert).padding(.horizontal, 8)
            }
            // The web error screen's "Clear data" (ErrorBoundary.tsx), which went with the web layer: the way out of a list this build cannot read.
            SettingsRow(symbol: "arrow.counterclockwise", title: SettingsText.resetAppData, subtitle: SettingsText.resetRemovesEverything, destructive: true) {
                model.confirmReset = true
            }
            .padding(.top, 16)
        }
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
}

/// What stays on the device and what the app sends, and the two documents.
public struct SettingsAboutPage: View {
    let model: SettingsModel

    public init(model: SettingsModel) { self.model = model }

    public var body: some View {
        SettingsPageScaffold(title: SettingsText.about) {
            SettingsTheme.card {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.shield").foregroundStyle(.green).accessibilityHidden(true)
                        Text(SettingsText.staysOnDevice).font(.footnote.weight(.semibold)).foregroundStyle(Palette.textSecondary)
                    }
                    Text(SettingsText.storedOnly).font(.footnote).foregroundStyle(Palette.textSecondary)
                    Text(SettingsText.privacyUsage(model.appName)).font(.footnote).foregroundStyle(Palette.textSecondary)
                }
            }
            SettingsGroup {
                Button {
                    model.openPrivacyPolicy()
                } label: {
                    SettingsLine(symbol: "hand.raised", title: SettingsText.privacyPolicy) { SettingsChevron(symbol: "arrow.up.right") }
                }
                .buttonStyle(.plain)
                SettingsDivider()
                Button {
                    model.openTermsOfUse()
                } label: {
                    SettingsLine(symbol: "doc.text", title: SettingsText.termsOfUse) { SettingsChevron(symbol: "arrow.up.right") }
                }
                .buttonStyle(.plain)
            }
            HStack {
                Text(model.appName).foregroundStyle(Palette.textTertiary)
                Spacer()
                Text(SettingsText.version(model.version)).foregroundStyle(Palette.textTertiary)
            }
            .font(.footnote)
            .padding(.horizontal, 8)
        }
    }
}

// MARK: - Grouped rows

/// Rows in one card, separated by hairlines: the grouped list's look.
private struct SettingsGroup<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) { content() }
            .background(RoundedRectangle(cornerRadius: 16).fill(Palette.card))
    }
}

/// The hairline between two rows of a group, starting after the icon.
private struct SettingsDivider: View {
    var body: some View {
        Divider().padding(.leading, 58)
    }
}

/// One row of a group: a small tile, a title, an optional subtitle, and what sits at its end.
private struct SettingsLine<Trailing: View>: View {
    let symbol: String
    var tint: Color = SettingsTheme.accent
    let title: String
    var subtitle: String? = nil
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 12) {
            SettingsTheme.smallIcon(symbol, tint: tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                if let subtitle {
                    Text(subtitle).font(.caption).foregroundStyle(Palette.textSecondary).lineLimit(2).multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }
}

/// The mark at the end of a row that opens something.
private struct SettingsChevron: View {
    var symbol = "chevron.right"

    var body: some View {
        Image(systemName: symbol)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Palette.textTertiary)
            .accessibilityHidden(true)
    }
}
