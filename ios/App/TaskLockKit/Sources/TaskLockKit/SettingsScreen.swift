import SwiftUI

public enum SettingsText {
    public static let title = String(localized: "profile.title", defaultValue: "Profile")

    public static let subscription = String(localized: "subscription", defaultValue: "Subscription")
    public static let active = String(localized: "active.unlimited.locking.tasks.and.routines", defaultValue: "Active: unlimited locking tasks and routines")
    public static let activeLifetime = String(localized: "settings.premium.lifetime", defaultValue: "Lifetime: paid once, nothing renews")
    public static func activeGift(until date: String) -> String {
        String(localized: "settings.premium.gift", defaultValue: "A gift until \(date): nothing to pay, nothing renews")
    }
    public static let activeGiftForGood = String(localized: "settings.premium.gift_for_good", defaultValue: "A gift for good: nothing to pay, nothing renews")
    public static let lifetimeSubscriptionNote = String(localized: "settings.premium.lifetime_subscription", defaultValue: "Premium is yours for life. If you also had a subscription, make sure it's cancelled so it doesn't renew.")
    public static let manageSubscription = String(localized: "manage.subscription", defaultValue: "Manage subscription")
    public static func upgradeTo(_ premiumName: String) -> String {
        String(localized: "upgrade.to", defaultValue: "Upgrade to \(premiumName)")
    }
    public static let upgradeToPremium = String(localized: "upgrade.to.premium", defaultValue: "Upgrade to Premium")
    public static let unlimited = String(localized: "unlimited.locking.to.dos.and.dailies.plus", defaultValue: "Unlimited locking to-dos and dailies, plus 3 streak freezes a month")

    public static let billingGraceTitle = String(localized: "settings.billing.grace_title", defaultValue: "Payment didn't go through")
    public static let billingGraceBody = String(localized: "settings.billing.grace_body", defaultValue: "Apple couldn't renew Premium. Update your payment method to keep it.")
    public static let billingLapsedTitle = String(localized: "settings.billing.lapsed_title", defaultValue: "Premium paused")
    public static let billingLapsedBody = String(localized: "settings.billing.lapsed_body", defaultValue: "The last renewal payment failed. Update your payment method to get Premium back.")
    public static let updatePayment = String(localized: "settings.billing.update_payment", defaultValue: "Update Payment")
    public static let activePaymentRetry = String(localized: "settings.billing.active_retrying", defaultValue: "Active for now. Apple is retrying the renewal payment.")

    public static let weeklyReportOpen = String(localized: "weekly.report.open", defaultValue: "See your weekly report")
    public static let streakFreezes = String(localized: "streak.freezes", defaultValue: "Streak Freezes")
    public static let rescues = String(localized: "automatically.rescues.a.missed.day", defaultValue: "Automatically rescues a missed day")

    public static let blockScreen = String(localized: "block.screen", defaultValue: "Block Screen")
    public static func preview(_ name: String) -> String {
        String(localized: "block.screen.preview.theme", defaultValue: "Block screen preview, \(name) theme")
    }
    public static let twoLockingItemsLeft = String(localized: "2.locking.items.left", defaultValue: "2 locking items left")
    public static let nextUp = String(localized: "next.up.brush.teeth", defaultValue: "Next up: 🦷 Brush teeth")
    public static let aNewLineEveryDay = String(localized: "a.new.line.every.day", defaultValue: "A new line every day")
    public static let closeApp = String(localized: "close.app", defaultValue: "Close app")
    public static func openApp(_ appName: String) -> String {
        String(localized: "block.screen.open", defaultValue: "Open \(appName)")
    }
    public static let openViaNotification = String(localized: "block.screen.notify", defaultValue: "Open via notification")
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
    public static func themeName(_ id: String) -> String {
        switch id {
        case "ocean": return String(localized: "ocean", defaultValue: "Ocean")
        case "forest": return String(localized: "forest", defaultValue: "Forest")
        case "dusk": return String(localized: "dusk", defaultValue: "Dusk")
        case "mono": return String(localized: "mono", defaultValue: "Mono")
        default: return String(localized: "shield.theme.cherry", defaultValue: "Cherry")
        }
    }

    public static let replayTheIntro = String(localized: "replay.the.intro", defaultValue: "Replay the intro")
    public static let seeTheWalkthrough = String(localized: "see.the.welcome.walkthrough.again", defaultValue: "See the welcome walkthrough again")
    public static let notifications = String(localized: "notifications", defaultValue: "Notifications")
    public static let reminders = String(localized: "reminders", defaultValue: "Reminders")
    public static let remindersBlocked = String(localized: "blocked.enable.in.settings.notifications", defaultValue: "Blocked: enable in Settings › Notifications")
    public static let remindersBlockedAndOff = String(localized: "settings.reminders.blocked_and_off", defaultValue: "Blocked: allow notifications in Settings › Notifications, then turn on Reminders here")
    public static let remindersOn = String(localized: "heads.up.before.timed.lockouts.and.a", defaultValue: "Heads-up before timed lockouts, and a nudge if still open by evening")
    public static let off = String(localized: "off", defaultValue: "Off")

    public static let appearance = String(localized: "settings.appearance.title", defaultValue: "Appearance")
    public static let appearanceSystem = String(localized: "settings.appearance.system", defaultValue: "System")
    public static let appearanceLight = String(localized: "settings.appearance.light", defaultValue: "Light")
    public static let appearanceDark = String(localized: "settings.appearance.dark", defaultValue: "Dark")
    public static func appearanceName(_ choice: AppearanceChoice) -> String {
        switch choice {
        case .system: appearanceSystem
        case .light: appearanceLight
        case .dark: appearanceDark
        }
    }

    public static let backup = String(localized: "backup", defaultValue: "Backup")
    public static let backupAndData = String(localized: "settings.backup_and_data", defaultValue: "Backup & Data")
    public static let autoBackup = String(localized: "auto.backup", defaultValue: "Auto Backup")
    public static func lastSaved(_ value: String) -> String {
        String(localized: "last.saved", defaultValue: "Last saved: \(value)")
    }
    public static let waitingForFirstSave = String(localized: "waiting.for.first.save", defaultValue: "Waiting for first save…")
    public static let thisDevice = String(localized: "settings.backup.this_device", defaultValue: "This device")
    public static let autoBackupFooter = String(localized: "settings.backup.auto_footer", defaultValue: "A copy of your tasks and dailies on this device. It is deleted with the app and doesn't include schedules or settings.")
    public static let exportData = String(localized: "export.data", defaultValue: "Export data")
    public static let saveAJsonBackup = String(localized: "save.a.json.backup.of.everything", defaultValue: "Save your tasks and dailies as a JSON file")
    public static let importData = String(localized: "import.data", defaultValue: "Import data")
    public static let restoreFromA = String(localized: "restore.tasks.dailies.and.habits.from.a", defaultValue: "Restore tasks and dailies from a backup")
    public static let importReplaces = String(localized: "importing.a.backup.replaces.all.current.tasks", defaultValue: "Importing a backup replaces all current tasks and dailies on this device. Continue?")
    public static let ok = String(localized: "ok", defaultValue: "OK")
    public static let cancel = String(localized: "cancel", defaultValue: "Cancel")
    public static let couldNotExport = String(localized: "could.not.export.your.data.try.again", defaultValue: "Could not export your data. Try again.")
    public static func notABackup(_ appName: String) -> String {
        String(localized: "that.file.doesn.t.look.like.a", defaultValue: "That file doesn't look like a \(appName) backup.")
    }
    public static let couldNotImport = String(localized: "could.not.import.that.file", defaultValue: "Could not import that file.")

    public static let resetAppData = String(localized: "settings.reset.title", defaultValue: "Reset app data")
    public static let resetRemovesEverything = String(localized: "settings.reset.subtitle", defaultValue: "Removes every to-do, daily, schedule and setting on this device")
    public static let resetConfirmTitle = String(localized: "settings.reset.confirm_title", defaultValue: "Reset app data?")
    public static let resetConfirmMessage = String(localized: "settings.reset.confirm_message", defaultValue: "This removes every to-do, daily, schedule and setting on this device, and it can't be undone. Export your data first to keep your to-dos and dailies. Premium isn't affected: your purchase stays with your App Store account.")
    public static let reset = String(localized: "settings.reset.confirm_button", defaultValue: "Reset")

    public static func foundBackup(_ appName: String) -> String {
        String(localized: "found.an.existing.backup.in.icloud.would", defaultValue: "Found a \(appName) backup on this device. Would you like to restore it?")
    }
    public static func couldNotRestore(_ appName: String) -> String {
        String(localized: "that.backup.couldn.t.be.restored.so", defaultValue: "That backup couldn't be restored, so \(appName) will start fresh.")
    }

    public static let about = String(localized: "about", defaultValue: "About")
    public static func privacyUsage(_ appName: String) -> String {
        String(localized: "privacy.usage.events", defaultValue: "To improve \(appName), the app sends usage events (like “a task was completed”) with a random ID for this install. They never include what you type, which apps you block, or your name or email.")
    }
    public static let privacyPolicy = String(localized: "privacy.policy", defaultValue: "Privacy Policy")
    public static let termsOfUse = String(localized: "terms.of.use", defaultValue: "Terms of Use")
    public static func version(_ version: String) -> String {
        String(localized: "v", defaultValue: "v\(version)")
    }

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

    public static func reminderSubtitle(_ subtitle: SettingsRules.ReminderSubtitle) -> String {
        switch subtitle {
        case .blocked: remindersBlocked
        case .blockedAndOff: remindersBlockedAndOff
        case .on: remindersOn
        case .off: off
        }
    }
}

enum SettingsTheme {
    static let accent = ItemsTheme.accent
}

struct SettingsTag: View {
    let text: String
    let tint: Color
    var symbol: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { AppIcon.image(symbol).accessibilityHidden(true) }
            Text(text)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(tint)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(tint.opacity(0.12)))
    }
}

struct SettingsTitle: View {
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

public enum SettingsPage: Hashable {
    case blockScreen
    case notifications
    case backup
    case about
    case passcode
}

public struct SettingsScreen: View {
    let model: SettingsModel
    let close: (@MainActor () -> Void)?
    @State private var remindersOn: Bool?

    public init(model: SettingsModel, close: (@MainActor () -> Void)? = nil) {
        self.model = model
        self.close = close
    }

    public var body: some View {
        NavigationStack {
            Form {
                Group {
                    if let engagement = model.engagement {
                        portrait(engagement)
                    }
                    billingBanner
                    subscription
                    preferences
                    Section {
                        NavigationLink(value: SettingsPage.backup) {
                            Label {
                                SettingsTitle(title: SettingsText.backupAndData, detail: model.lastSaved.map(SettingsText.lastSaved) ?? SettingsText.waitingForFirstSave)
                            } icon: {
                                AppIcon.image("icloud")
                            }
                        }
                        NavigationLink(value: SettingsPage.about) {
                            Label(SettingsText.about, icon: "hand.raised")
                        }
                    } footer: {
                        Text(verbatim: "\(model.appName) \(SettingsText.version(model.version))")
                            .foregroundStyle(Palette.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 16)
                            .testingGroupMenu(model.accessGate)
                    }
                }
                .listRowBackground(Palette.card)
            }
            .scrollContentBackground(.hidden)
            .readableWidth(nil)
            .background(Palette.groupedPage)
            .navigationTitle(SettingsText.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let close {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(action: close) { AppIcon.image("xmark") }
                            .accessibilityLabel(DeviceText.dismiss)
                    }
                }
            }
            .navigationDestination(for: SettingsPage.self) { page in
                Group {
                    switch page {
                    case .blockScreen: SettingsBlockScreenPage(model: model)
                    case .notifications: SettingsNotificationsPage(model: model)
                    case .backup: SettingsBackupPage(model: model)
                    case .about: SettingsAboutPage(model: model)
                    case .passcode: ScreenTimePasscodePage()
                    }
                }
                .onAppear { Haptic.light() }
            }
        }
        .tint(SettingsTheme.accent)
    }

    private func portrait(_ engagement: EngagementModel) -> some View {
        Section {
            VStack(spacing: 8) {
                HouseLock(size: 96, mood: .started, wear: engagement.wear, playful: true)
                    .withHeadroom()
                Text(EngagementText.currentStreak(engagement.streakNow.streak))
                    .font(.headline)
            }
            .frame(maxWidth: .infinity)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        }
    }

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
                    AppIcon.image("creditcard.trianglebadge.exclamationmark")
                        .foregroundStyle(.orange)
                }
                .accessibilityElement(children: .combine)
                Button(SettingsText.updatePayment) { model.updatePayment() }
                    .fontWeight(.semibold)
            }
            .onAppear { model.billingIssueAppeared() }
        }
    }

    private var premiumDetail: String {
        switch model.premiumSource {
        case .lifetime: return SettingsText.activeLifetime
        case .gift(let until?, _): return SettingsText.activeGift(until: until.formatted(date: .long, time: .omitted))
        case .gift(nil, _): return SettingsText.activeGiftForGood
        case .subscription: break
        }
        return model.billingIssueState == .inGracePeriod ? SettingsText.activePaymentRetry : SettingsText.active
    }

    @ViewBuilder
    private var subscription: some View {
        if model.isPremiumUser {
            Section {
                LabeledContent {
                    AppIcon.image("checkmark.seal.fill").foregroundStyle(SettingsTheme.accent).accessibilityHidden(true)
                } label: {
                    SettingsTitle(title: model.premiumName, detail: premiumDetail)
                }
                if model.premiumSource.offersManagement {
                    Button(SettingsText.manageSubscription) { model.openManageSubscription() }
                }
            } footer: {
                if model.premiumSource == .lifetime(mayHaveSubscription: true) {
                    Text(SettingsText.lifetimeSubscriptionNote)
                }
            }
        } else {
            Section {
                Button {
                    model.showPaywall()
                } label: {
                    HStack(spacing: 12) {
                        AppIcon.image("sparkles")
                            .font(.title3)
                            .foregroundStyle(SettingsTheme.accent)
                            .accessibilityHidden(true)
                        SettingsTitle(title: SettingsText.upgradeToPremium, detail: SettingsText.unlimited)
                            .foregroundStyle(.primary)
                        Spacer(minLength: 8)
                        AppIcon.image("chevron.right")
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

    private var preferences: some View {
        Section {
            NavigationLink(value: SettingsPage.blockScreen) {
                LabeledContent {
                    Text(SettingsText.themeName(model.shownTheme)).foregroundStyle(Palette.textSecondary)
                } label: {
                    Label(SettingsText.blockScreen, icon: "lock.shield")
                }
            }
            if let lock = model.uninstallLock {
                UninstallLockRow(model: lock)
            }
            if !DeviceKind.isMac {
                NavigationLink(value: SettingsPage.passcode) {
                    Label {
                        SettingsTitle(title: EarlyStopText.passcodeRow, detail: EarlyStopText.passcodeRowDetail)
                    } icon: {
                        AppIcon.image("lock.shield")
                    }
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
                    AppIcon.image("bell")
                }
            }
            .disabled(!model.remindersSwitchEnabled)
            if remindersOn ?? model.reminders.enabled {
                NavigationLink(value: SettingsPage.notifications) {
                    Label(SettingsText.notificationTypes, icon: "bell.badge")
                }
            }
            Picker(selection: Binding(get: { model.appearance }, set: { model.setAppearance($0) })) {
                ForEach(AppearanceChoice.allCases, id: \.self) { choice in
                    Text(SettingsText.appearanceName(choice)).tag(choice)
                }
            } label: {
                Label(SettingsText.appearance, icon: "circle.lefthalf.filled")
            }
            .pickerStyle(.menu)
            Button {
                model.replayIntro()
            } label: {
                Label(SettingsText.replayTheIntro, icon: "play.circle")
                    .foregroundStyle(.primary)
            }
            .accessibilityHint(SettingsText.seeTheWalkthrough)
        }
    }
}

public struct SettingsBlockScreenPage: View {
    let model: SettingsModel

    public init(model: SettingsModel) { self.model = model }

    public var body: some View {
        ScrollView {
            ShieldSettingsScreen(model: model)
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

public struct SettingsBackupPage: View {
    let model: SettingsModel

    public init(model: SettingsModel) { self.model = model }

    public var body: some View {
        Form {
            Group {
                CloudSyncSection()
                Section {
                    LabeledContent {
                        Text(SettingsText.thisDevice).foregroundStyle(Palette.textSecondary)
                    } label: {
                        Label {
                            SettingsTitle(title: SettingsText.autoBackup, detail: model.lastSaved.map(SettingsText.lastSaved) ?? SettingsText.waitingForFirstSave)
                        } icon: {
                            AppIcon.image("iphone")
                        }
                    }
                } footer: {
                    Text(SettingsText.autoBackupFooter).foregroundStyle(Palette.textSecondary)
                }
                Section {
                    busyButton(SettingsText.exportData, detail: SettingsText.saveAJsonBackup, symbol: "square.and.arrow.up", busy: model.busy == .export) {
                        Task { await model.exportData() }
                    }
                    .background(ShareAnchor())
                    busyButton(SettingsText.importData, detail: SettingsText.restoreFromA, symbol: "square.and.arrow.down", busy: model.busy == .importFile) {
                        model.confirmImport = true
                    }
                    .confirmationDialog(
                        SettingsText.importReplaces,
                        isPresented: Binding(get: { model.confirmImport }, set: { if !$0 { model.confirmImport = false } }),
                        titleVisibility: .visible
                    ) {
                        Button(SettingsText.ok) { Task { await model.importData() } }
                        Button(SettingsText.cancel, role: .cancel) {}
                    } message: {
                        if CloudSync.shared.isEnabled { Text(CloudSyncText.importNote) }
                    }
                } footer: {
                    if let failure = model.failureText {
                        Text(failure).foregroundStyle(Palette.alert)
                    }
                }
                Section {
                    Button(role: .destructive) {
                        model.confirmReset = true
                    } label: {
                        Label(SettingsText.resetAppData, icon: "arrow.counterclockwise")
                            .foregroundStyle(Palette.danger)
                    }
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
                } footer: {
                    Text(SettingsText.resetRemovesEverything).foregroundStyle(Palette.textSecondary)
                }
            }
            .listRowBackground(Palette.card)
        }
        .scrollContentBackground(.hidden)
        .background(Palette.groupedPage)
        .navigationTitle(SettingsText.backupAndData)
        .navigationBarTitleDisplayMode(.inline)
        .tint(SettingsTheme.accent)
    }

    private func busyButton(_ title: String, detail: String, symbol: String, busy: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label {
                SettingsTitle(title: title, detail: detail).foregroundStyle(.primary)
            } icon: {
                if busy { ProgressView() } else { AppIcon.image(symbol) }
            }
        }
        .disabled(busy)
    }
}

public struct SettingsNotificationsPage: View {
    let model: SettingsModel

    public init(model: SettingsModel) { self.model = model }

    public var body: some View {
        Form {
            Group {
                Section {
                    ForEach(NotificationCategory.allCases, id: \.self) { category in
                        Toggle(isOn: Binding(get: { model.notificationPrefs.isOn(category) }, set: { model.setNotification(category, on: $0) })) {
                            Label {
                                SettingsTitle(title: SettingsText.notificationTitle(category), detail: SettingsText.notificationDetail(category))
                            } icon: {
                                AppIcon.image(SettingsText.notificationIcon(category))
                            }
                        }
                    }
                } footer: {
                    Text(SettingsText.notificationTypesFooter).foregroundStyle(Palette.textSecondary)
                }
            }
            .listRowBackground(Palette.card)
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
            Group {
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
                        LabeledContent(SettingsText.privacyPolicy) { AppIcon.image("arrow.up.right").foregroundStyle(Palette.textTertiary) }
                            .foregroundStyle(.primary)
                    }
                    Button { model.openTermsOfUse() } label: {
                        LabeledContent(SettingsText.termsOfUse) { AppIcon.image("arrow.up.right").foregroundStyle(Palette.textTertiary) }
                            .foregroundStyle(.primary)
                    }
                } footer: {
                    Text(verbatim: "\(model.appName) \(SettingsText.version(model.version))")
                        .foregroundStyle(Palette.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 16)
                }
            }
            .listRowBackground(Palette.card)
        }
        .scrollContentBackground(.hidden)
        .background(Palette.groupedPage)
        .navigationTitle(SettingsText.about)
        .navigationBarTitleDisplayMode(.inline)
        .tint(SettingsTheme.accent)
    }
}
