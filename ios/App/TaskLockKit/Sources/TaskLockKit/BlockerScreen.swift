import SwiftUI

// The native Blocker tab (roadmap P3-04b; docs/research/native-blocker-plan.md,
// section 5): the layout of BlockerView.tsx, FocusCard.tsx and
// ScheduledBlocksCard.tsx over `BlockerModel`, in the kit so it needs no
// project file entry, as the Dailies and Habits tabs are (P3-02). Formatting,
// layout and animation only: every decision and every write is the model's.
// It imports SwiftUI and nothing of Capacitor or Screen Time. The App target
// hosts it in the shell (P3-04b's last commit; see the PR's Handoff).
//
// The copy is P2-07's String Catalog, in the App's bundle: the English is the
// web layer's text, verbatim, and the other languages are the web layer's
// translations; scripts/sync-native-strings.mjs holds the catalog to both
// (scripts/native-strings/blocker.json).

// MARK: - Copy

/// The Blocker tab's copy, by catalog key. A `\(name)` in an English text is the web layer's `{name}`. The plural messages (`pluralMessage`) have their `one` form as a separate key, as the web layer does.
public enum BlockerText {
    /// The locale of the app's strings (`TasksFormat.appLocale`): dates and numbers in the language of the text around them.
    public static let locale: Locale = TasksFormat.appLocale

    /// The weekdays' short names, Sunday first (`weekdayLabels('short')`).
    public static let weekdayNames: [String] = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        return calendar.shortStandaloneWeekdaySymbols
    }()

    static func time(_ time: String) -> String { ItemsFormat.time(time, locale: locale) }
    static func percent(_ percent: Int) -> String { TasksFormat.percent(percent, locale: locale) }

    // Header
    static let appsLocked = String(localized: "apps.locked", defaultValue: "Apps Locked")
    static let appsUnlocked = String(localized: "apps.unlocked.2", defaultValue: "Apps Unlocked")
    static func finishItems(_ lockingLeft: Int) -> String {
        String(localized: "finish.item.to.unlock", defaultValue: "Finish \(lockingLeft) items to unlock")
    }
    static func finishOneItem(_ lockingLeft: Int) -> String {
        String(localized: "finish.item.to.unlock.one", defaultValue: "Finish \(lockingLeft) item to unlock")
    }
    static func lockAgainAt(_ value: String, _ title: String) -> String {
        String(localized: "apps.lock.again.at", defaultValue: "Apps lock again at \(value) (\(title))")
    }
    static let greatJob = String(localized: "great.job.your.apps.are.open", defaultValue: "Great job! Your apps are open.")
    static let noLockingItems = String(localized: "no.locking.items.today.add.a.locking", defaultValue: "No locking items today. Add a locking to-do or daily")
    static let progressTowardUnlock = String(localized: "progress.toward.unlock", defaultValue: "Progress toward unlock")
    static func toDosDoneToday(_ completedToday: Int, _ length: Int) -> String {
        String(localized: "to.dos.done.today", defaultValue: "\(completedToday) / \(length) to-dos done today")
    }
    static func lockingCount(_ lockingDone: Int, _ length: Int) -> String {
        String(localized: "locking", defaultValue: "\(lockingDone) / \(length) locking")
    }

    // The emergency pass
    static func emergencyActive(_ value1: Int, _ value2: String) -> String {
        String(localized: "emergency.pass.active.apps.lock.again.in", defaultValue: "Emergency pass active. Apps lock again in \(value1):\(value2)")
    }
    static let emergencyUsedToday = String(localized: "emergency.pass.used.today.back.tomorrow", defaultValue: "Emergency pass used today. Available again tomorrow.")
    static func emergencyPassDaily(_ minutes: Int) -> String {
        String(localized: "emergency.pass.daily", defaultValue: "Emergency pass: \(minutes) min, once a day")
    }
    static let useYourEmergencyPass = String(localized: "use.your.emergency.pass", defaultValue: "Use your emergency pass?")
    static func unlocksYourApps(_ emergencyPassMinutes: Int) -> String {
        String(localized: "unlocks.your.apps.for.minutes.you.get", defaultValue: "Unlocks your apps for \(emergencyPassMinutes) minutes. You get one pass per day.")
    }
    static func emergencyPassesLeft(_ minutes: Int, _ passesLeft: Int, _ passesPerDay: Int) -> String {
        String(localized: "emergency.pass.left", defaultValue: "Emergency pass: \(minutes) min, \(passesLeft) of \(passesPerDay) left today")
    }
    static func unlocksYourAppsLeft(_ emergencyPassMinutes: Int, _ passesLeft: Int, _ passesPerDay: Int) -> String {
        String(localized: "unlocks.your.apps.passes.left", defaultValue: "Unlocks your apps for \(emergencyPassMinutes) minutes. \(passesLeft) of \(passesPerDay) passes left today.")
    }
    static let unlock = String(localized: "unlock", defaultValue: "Unlock")

    // Locking items
    static let lockingItemsToday = String(localized: "locking.items.today", defaultValue: "Locking items today")

    // The App Blocker card
    static let appBlocker = String(localized: "app.blocker", defaultValue: "App Blocker")
    static let blocksRealApps = String(localized: "blocks.real.apps.with.apple.screen.time", defaultValue: "Blocks real apps with Apple Screen Time")
    static let allowAccessThenPick = String(localized: "allow.screen.time.access.then.pick.the", defaultValue: "Allow Screen Time access, then pick the apps you want locked while tasks are pending.")
    static let tryAgain = String(localized: "try.again", defaultValue: "Try again")
    static let allowAccess = String(localized: "allow.screen.time.access", defaultValue: "Allow Screen Time access")
    static func appleKeepsUsage(_ appName: String) -> String {
        String(localized: "apple.keeps.your.app.usage.on.this", defaultValue: "Apple keeps your app usage on this iPhone. \(appName) never sees which apps you use or for how long.")
    }
    static func appsCategoriesSelected(_ selectionCount: Int) -> String {
        String(localized: "app.categories.selected", defaultValue: "\(selectionCount) apps & categories selected")
    }
    static func appCategoriesSelectedOne(_ selectionCount: Int) -> String {
        String(localized: "app.categories.selected.one", defaultValue: "\(selectionCount) app & categories selected")
    }
    static let chooseAppsToBlock = String(localized: "choose.apps.to.block", defaultValue: "Choose apps to block")
    static let change = String(localized: "change", defaultValue: "Change")
    static let pick = String(localized: "pick", defaultValue: "Pick")
    static let lockUntilTasksDone = String(localized: "lock.until.tasks.done", defaultValue: "Lock until tasks done")
    static let off = String(localized: "off", defaultValue: "Off")
    static let selectedAppsLockedNow = String(localized: "selected.apps.are.locked.right.now", defaultValue: "Selected apps are locked right now")
    static let unlockedAllTasksDone = String(localized: "unlocked.all.tasks.done", defaultValue: "Unlocked: all tasks done")
    static func lockedFinishItems(_ lockingLeft: Int) -> String {
        String(localized: "locked.finish.item", defaultValue: "Locked: finish \(lockingLeft) items to unlock")
    }
    static func lockedFinishOneItem(_ lockingLeft: Int) -> String {
        String(localized: "locked.finish.item.one", defaultValue: "Locked: finish \(lockingLeft) item to unlock")
    }
    static let unlocked = String(localized: "unlocked", defaultValue: "Unlocked")
    static let lockingLabel = String(localized: "locking.label", defaultValue: "Locking")
    static func instructions(_ locking: String) -> String {
        String(localized: "mark.locking.instructions", defaultValue: "Mark a to-do or daily as \(locking), and your chosen apps stay blocked until it’s done. Timed dailies lock from their start time.")
    }

    // The focus card
    static let focusSession = String(localized: "focus.session", defaultValue: "Focus Session")
    static let lockDistractions = String(localized: "lock.distractions.for.a.set.time", defaultValue: "Lock distractions for a set time")
    static let chooseFocusApps = String(localized: "choose.focus.apps", defaultValue: "Choose focus apps")
    static let chooseFocusAppsFirst = String(localized: "choose.your.focus.apps.first.nothing.would", defaultValue: "Choose your focus apps first. Nothing would be blocked yet.")
    static func minutes(_ mins: Int) -> String {
        String(localized: "min", defaultValue: "\(mins) min")
    }
    static let cancel = String(localized: "cancel", defaultValue: "Cancel")

    // Advanced: Strict Mode
    static let advanced = String(localized: "advanced", defaultValue: "Advanced")
    static let strictMode = String(localized: "strict.mode", defaultValue: "Strict Mode")
    static let strictActive = String(localized: "active.controls.locked.until.tasks.done", defaultValue: "Active: controls locked until tasks done")
    static let strictArmed = String(localized: "armed.activates.when.locking.items.are.pending", defaultValue: "Armed: activates when locking items are pending")
    static let strictOff = String(localized: "prevents.disabling.the.blocker.or.deleting.locking", defaultValue: "Prevents disabling the blocker or deleting locking tasks")
    static let blockerControlsLocked = String(localized: "blocker.controls.are.locked.until.all.locking", defaultValue: "Blocker controls are locked until all locking items are done")
    static let enableStrictMode = String(localized: "enable.strict.mode", defaultValue: "Enable Strict Mode?")
    static let whileLockingPending = String(localized: "while.locking.items.are.pending.you.won", defaultValue: "While locking items are pending, you won't be able to:")
    static let turnOffTheBlocker = String(localized: "turn.off.the.app.blocker", defaultValue: "Turn off the app blocker")
    static let deleteLockingTasks = String(localized: "delete.locking.tasks", defaultValue: "Delete locking tasks")
    static let removeTheLockingFlag = String(localized: "remove.the.locking.flag.from.items", defaultValue: "Remove the locking flag from items")
    static let resetsAtMidnight = String(localized: "this.resets.at.midnight", defaultValue: "This resets at midnight.")
    static let enable = String(localized: "enable", defaultValue: "Enable")

    // Scheduled blocks
    static let scheduledBlocks = String(localized: "scheduled.blocks", defaultValue: "Scheduled Blocks")
    static let lockDuringFixedHours = String(localized: "lock.distractions.during.fixed.hours", defaultValue: "Lock distractions during fixed hours")
    static let usesMainList = String(localized: "uses.main.app.blocker.list", defaultValue: "Uses main app blocker list")
    static let block = String(localized: "block", defaultValue: "Block")
    static let active = String(localized: "active", defaultValue: "Active")
    static let everyDay = String(localized: "every.day", defaultValue: "Every day")
    static func schedule(_ value: String) -> String {
        String(localized: "schedule", defaultValue: "\(value) schedule")
    }
    static func deleteSchedule(_ value: String) -> String {
        String(localized: "delete.schedule", defaultValue: "Delete \(value) schedule")
    }
    static let addSchedule = String(localized: "add.schedule", defaultValue: "Add Schedule")
    static let labelPlaceholder = String(localized: "label.e.g.work.hours", defaultValue: "Label (e.g. Work hours)")
    static let startTime = String(localized: "start.time", defaultValue: "Start Time")
    static let endTime = String(localized: "end.time", defaultValue: "End Time")
    static let save = String(localized: "save", defaultValue: "Save")

    // Alerts: the Tasks screen's titles, and the Strict Mode reason the web layer's `strictState` carries.
    static let strictTitle = String(localized: "tasks.alert.strict_title", defaultValue: "Strict Mode")
    static let errorTitle = String(localized: "tasks.alert.error_title", defaultValue: "Something went wrong")
    static let strictIsActive = String(localized: "strict.mode.is.active.finish.your.locking", defaultValue: "Strict Mode is active. Finish your locking tasks or wait until midnight.")
    static let couldNotSave = String(localized: "onboarding.first_item.failed", defaultValue: "That couldn't be saved. Please try again.")
    /// The alert for a list this build cannot read (`SaveRefusal`): the Tasks screen's sentences, from its catalog entry.
    static let listNotReadable = String(localized: "save.list_unreadable.message", defaultValue: "One item in this list is in a format this version can't read, so the list can't be changed. Import a backup, or reset the app data in Profile.")
    static let openSettings = String(localized: "save.list_unreadable.open_settings", defaultValue: "Open Profile")
}

/// The block screen's colours, from the one palette (P3-10): the lock's red, the pass's amber, the focus card's purple, the blocks' blue.
enum BlockerTheme {
    static let amber = Palette.amber
    static let purple = Palette.purple
    static let green = Palette.done

    static func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.card))
    }

    /// A line in a tinted box, as the web's warning and status boxes.
    static func notice(_ text: String, systemImage: String, color: Color) -> some View {
        Label(text, systemImage: systemImage)
            .font(.footnote)
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 12).fill(color.opacity(0.1)))
    }
}

/// The web's custom switch (`role="switch"`): a pill that stays tappable while dimmed, so a refusal under Strict Mode can say why.
private struct BlockerSwitch: View {
    let isOn: Bool
    let tint: Color
    let dimmed: Bool
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule().fill(isOn ? tint : Color(.tertiarySystemFill)).frame(width: 48, height: 28)
                Circle().fill(Palette.onAccent).frame(width: 22, height: 22).padding(3).shadow(color: .black.opacity(0.15), radius: 2, y: 1)
            }
            .opacity(dimmed ? 0.5 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

// MARK: - The screen

/// The Blocker screen, the Blocks tab's content (`BlocksScreen`, P3-19). `model.appName` is the app's display name (`AppBrand.displayName` in the App target). With `engagement`, the calendar lock and the waiting room are rows here (they were Settings rows until P3-19), opening `BlocksPage`s in the tab's navigation stack; the sleep lock is the Sleep tab's since P3-19.
public struct BlockerScreen: View {
    let model: BlockerModel
    let engagement: EngagementModel?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(model: BlockerModel, engagement: EngagementModel? = nil) {
        self.model = model
        self.engagement = engagement
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if model.onMac {
                    // A Mac: Screen Time cannot block apps here. The notice in place of the lock state and the blocking controls, so nothing sends the user into a request that can only fail; the day's locking items stay listed.
                    MacNoticeCard { model.macNoticeAppeared() }
                    if !model.lockingItems.isEmpty {
                        lockingItems
                    }
                } else {
                    header
                    if !model.lockingItems.isEmpty {
                        lockingItems
                    }
                    appBlockerCard
                    instructions
                    focusCard
                    if let engagement {
                        blockTools(engagement)
                    }
                    advanced
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
            // The phone layout has no cap here; the wide one (iPad) centres the cards.
            .readableWidth(nil)
        }
        .background(Palette.groupedPage)
        .blockerAlert(model)
        .confirmationDialog(
            BlockerText.enableStrictMode,
            isPresented: Binding(get: { model.confirmation == .enableStrict }, set: { if !$0 { model.cancelConfirmation() } }),
            titleVisibility: .visible
        ) {
            Button(BlockerText.enable) { model.confirmEnableStrict() }
            Button(BlockerText.cancel, role: .cancel) { model.cancelConfirmation() }
        } message: {
            Text(strictMessage)
        }
        .confirmationDialog(
            BlockerText.useYourEmergencyPass,
            isPresented: Binding(get: { model.confirmation == .emergencyPass }, set: { if !$0 { model.cancelConfirmation() } }),
            titleVisibility: .visible
        ) {
            Button(BlockerText.unlock) { model.unlockTapped() }
            Button(BlockerText.cancel, role: .cancel) { model.cancelConfirmation() }
        } message: {
            Text(model.emergencyPassesPerDay > 1
                 ? BlockerText.unlocksYourAppsLeft(BlockerModel.emergencyPassMinutes, model.emergencyPassesLeft, model.emergencyPassesPerDay)
                 : BlockerText.unlocksYourApps(BlockerModel.emergencyPassMinutes))
        }
        // P3-14: the pause before a pass, when the waiting room is on.
        .sheet(isPresented: Binding(get: { model.waitingRoomSeconds != nil }, set: { if !$0 { model.finishWaitingRoom(unlock: false) } })) {
            WaitingRoomView(seconds: model.waitingRoomSeconds ?? 30) { unlock in model.finishWaitingRoom(unlock: unlock) }
        }
        // Each visit (the web component's mount): Advanced as a visit starts with it, the clock read, the one-second clock started.
        .onAppear {
            model.appear()
            model.startClock()
        }
        .onDisappear { model.stopClock() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            model.checkTheTime()
        }
    }

    /// The alert's title: Strict Mode's own, or the error's for any refused save.
    static func alertTitle(_ alert: BlockerModel.Alert?) -> String {
        switch alert {
        case .strictIsActive, nil: return BlockerText.strictTitle
        case .couldNotSave, .listNotReadable: return BlockerText.errorTitle
        }
    }

    /// The alert's text: Strict Mode's reason, or the one `SaveRefusal` picked for the refused save.
    static func alertMessage(_ alert: BlockerModel.Alert) -> String {
        switch alert {
        case .strictIsActive: return BlockerText.strictIsActive
        case .couldNotSave: return BlockerText.couldNotSave
        case .listNotReadable: return BlockerText.listNotReadable
        }
    }

    /// The Strict Mode sheet's body: the lead, the three bullets, and the reset note.
    private var strictMessage: String {
        [
            BlockerText.whileLockingPending,
            "\u{2022} " + BlockerText.turnOffTheBlocker,
            "\u{2022} " + BlockerText.deleteLockingTasks,
            "\u{2022} " + BlockerText.removeTheLockingFlag,
            "",
            BlockerText.resetsAtMidnight,
        ].joined(separator: "\n")
    }

    // MARK: Block tools (P3-19)

    /// The calendar lock and the waiting room: block tools, so they sit with the blocker (they were Settings rows until P3-19).
    private func blockTools(_ engagement: EngagementModel) -> some View {
        BlockerTheme.card {
            VStack(spacing: 0) {
                NavigationLink(value: BlocksPage.calendarLock) {
                    toolRow(
                        symbol: "calendar.badge.clock",
                        title: EngagementText.calendarLock,
                        detail: engagement.calendar.enabled ? EngagementText.calendarOn : EngagementText.calendarOff
                    )
                }
                .buttonStyle(.plain)
                Divider()
                    .padding(.leading, 40)
                    .padding(.vertical, 12)
                NavigationLink(value: BlocksPage.waitingRoom) {
                    toolRow(
                        symbol: "hourglass",
                        title: EngagementText.waitingRoom,
                        detail: engagement.waitingRoom.enabled ? EngagementText.waitingOn(engagement.waitingRoom.wait) : EngagementText.calendarOff
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// A tool's row: its icon, its name and state, and the chevron of a page.
    private func toolRow(symbol: String, title: String, detail: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(ItemsTheme.accent)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(Palette.textSecondary)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.textTertiary)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                let done = model.allLockingDone
                Image(systemName: done ? "lock.open.fill" : "lock.fill")
                    .font(.title2)
                    .foregroundStyle(done ? BlockerTheme.green : ItemsTheme.danger)
                    .frame(width: 36)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(done ? BlockerText.appsUnlocked : BlockerText.appsLocked)
                        .font(.title2.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                    Text(headerLine)
                        .font(.subheadline)
                        .foregroundStyle(Palette.textSecondary)
                }
            }
            if !model.allLockingDone {
                progress
                emergencyPass
            }
        }
    }

    private var headerLine: String {
        switch model.headerLine {
        case .finishItem:
            return model.lockingLeft == 1 ? BlockerText.finishOneItem(model.lockingLeft) : BlockerText.finishItems(model.lockingLeft)
        case .lockAgainAt:
            let gate = model.nextGate ?? ("", "")
            return BlockerText.lockAgainAt(BlockerText.time(gate.time), gate.title)
        case .appsOpen:
            return BlockerText.greatJob
        case .noLockingItems:
            return BlockerText.noLockingItems
        }
    }

    private var progress: some View {
        VStack(spacing: 6) {
            HStack {
                Text(BlockerText.progressTowardUnlock)
                Spacer()
                Text(BlockerText.percent(model.progress.percent))
            }
            .font(.caption)
            .foregroundStyle(Palette.textSecondary)
            unlockBar(percent: model.progress.percent)
            HStack {
                Text(BlockerText.toDosDoneToday(model.completedToday, model.todaysTasks.count))
                Spacer()
                Text(BlockerText.lockingCount(model.progress.done, model.progress.total))
            }
            .font(.caption2)
            .foregroundStyle(Palette.textTertiary)
        }
    }

    /// The accent below 100, green at 100.
    private func unlockBar(percent: Int) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(.tertiarySystemFill))
                Capsule()
                    .fill(percent == 100 ? AnyShapeStyle(BlockerTheme.green) : AnyShapeStyle(ItemsTheme.accent))
                    .frame(width: proxy.size.width * Double(percent) / 100)
            }
        }
        .frame(height: 6)
        .animation(Motion.adjusted(.easeInOut(duration: Motion.fillSeconds), reduceMotion: reduceMotion), value: percent)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var emergencyPass: some View {
        if model.emergencyActive {
            let left = model.emergencySecondsLeft
            BlockerTheme.notice(
                BlockerText.emergencyActive(left / 60, String(format: "%02d", left % 60)),
                systemImage: "lifepreserver",
                color: BlockerTheme.amber
            )
        } else if model.emergencyPassesLeft == 0 {
            Label(BlockerText.emergencyUsedToday, systemImage: "lifepreserver")
                .font(.caption)
                .foregroundStyle(Palette.textSecondary)
        } else {
            Button {
                model.askForEmergencyPass()
            } label: {
                Label(model.emergencyPassesPerDay > 1
                      ? BlockerText.emergencyPassesLeft(BlockerModel.emergencyPassMinutes, model.emergencyPassesLeft, model.emergencyPassesPerDay)
                      : BlockerText.emergencyPassDaily(BlockerModel.emergencyPassMinutes), systemImage: "lifepreserver")
                    .font(.footnote.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .secondaryButtonStyle()
            .buttonBorderShape(.roundedRectangle(radius: 12))
            .tint(Color.secondary)
        }
    }

    // MARK: Locking items today

    private var lockingItems: some View {
        VStack(alignment: .leading, spacing: 8) {
            ItemsSectionLabel(text: BlockerText.lockingItemsToday)
            let items = model.lockingItems
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    if index > 0 { Divider().padding(.leading, 14) }
                    HStack(spacing: 10) {
                        Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(item.done ? BlockerTheme.green : ItemsTheme.danger.opacity(0.6))
                            .accessibilityHidden(true)
                        Text(item.title)
                            .font(.subheadline.weight(.medium))
                            .strikethrough(item.done)
                            .foregroundStyle(item.done ? .secondary : .primary)
                            .lineLimit(1)
                        Spacer()
                        if let time = item.time, !item.done {
                            ItemsTag(text: BlockerText.time(time), systemImage: "clock")
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                }
            }
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.card))
        }
    }

    // MARK: The App Blocker card

    private var appBlockerCard: some View {
        BlockerTheme.card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: "shield.fill")
                        .font(.title3)
                        .foregroundStyle(ItemsTheme.accent)
                        .frame(width: 28)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(BlockerText.appBlocker).font(.subheadline.weight(.semibold))
                        Text(BlockerText.blocksRealApps).font(.caption).foregroundStyle(Palette.textSecondary)
                    }
                    Spacer()
                    if model.busy { ProgressView().controlSize(.small) }
                }

                if !model.approved {
                    // Step 1: permission.
                    Text(BlockerText.allowAccessThenPick)
                        .font(.footnote)
                        .foregroundStyle(Palette.textSecondary)
                    if model.authProblem != nil {
                        BlockerTheme.notice(model.authProblemText, systemImage: "exclamationmark.triangle", color: BlockerTheme.amber)
                    }
                    Button {
                        model.requestAccess()
                    } label: {
                        Text(model.authProblem == nil ? BlockerText.allowAccess : BlockerText.tryAgain)
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .prominentButtonStyle()
                    .buttonBorderShape(.roundedRectangle(radius: 12))
                    .tint(ItemsTheme.accent)
                    .disabled(model.busy)
                    Text(BlockerText.appleKeepsUsage(model.appName))
                        .font(.caption2)
                        .foregroundStyle(Palette.textTertiary)
                } else {
                    // Step 2: the apps, then the switch.
                    pickerButton(title: model.hasSelection ? selectionText : BlockerText.chooseAppsToBlock, trailing: model.hasSelection ? BlockerText.change : BlockerText.pick, prominent: !model.hasSelection) {
                        model.chooseMainApps()
                    }
                    .disabled(model.busy)
                    if model.hasSelection {
                        switchRow
                        if model.enabled {
                            pill
                        }
                    }
                }
            }
        }
    }

    private var selectionText: String {
        model.status.selectionCount == 1 ? BlockerText.appCategoriesSelectedOne(model.status.selectionCount) : BlockerText.appsCategoriesSelected(model.status.selectionCount)
    }

    /// The picker's button: a title on the left, a hint and a chevron on the right.
    private func pickerButton(title: String, trailing: String, prominent: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "iphone")
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Text(trailing)
                    .font(.caption)
                    .foregroundStyle(prominent ? AnyShapeStyle(Palette.onAccent.opacity(0.8)) : AnyShapeStyle(Palette.textSecondaryColor))
                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundStyle(prominent ? AnyShapeStyle(Palette.onAccent.opacity(0.8)) : AnyShapeStyle(Palette.textSecondaryColor))
            }
            .foregroundStyle(prominent ? Palette.onAccent : Color.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 12).fill(prominent ? ItemsTheme.accent : Color(.tertiarySystemFill)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var switchRow: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(BlockerText.lockUntilTasksDone).font(.subheadline.weight(.medium))
                Text(switchLine(model.switchLines.line)).font(.caption).foregroundStyle(Palette.textSecondary)
            }
            Spacer()
            BlockerSwitch(
                isOn: model.enabled,
                tint: ItemsTheme.accent,
                dimmed: model.strict.isActive && !model.strict.canToggleBlocker,
                label: BlockerText.lockUntilTasksDone
            ) {
                model.toggleLockSwitch()
            }
        }
    }

    private func switchLine(_ line: BlockerScreenRules.SwitchLine) -> String {
        switch line {
        case .off: return BlockerText.off
        case .lockedNow: return BlockerText.selectedAppsLockedNow
        case .unlockedAllDone: return BlockerText.unlockedAllTasksDone
        }
    }

    @ViewBuilder
    private var pill: some View {
        let locked = model.switchLines.pill == .locked
        let left = model.lockingLeft
        BlockerTheme.notice(
            locked ? (left == 1 ? BlockerText.lockedFinishOneItem(left) : BlockerText.lockedFinishItems(left)) : BlockerText.unlocked,
            systemImage: locked ? "lock.fill" : "checkmark.shield.fill",
            color: locked ? ItemsTheme.danger : BlockerTheme.green
        )
        .font(.footnote.weight(.semibold))
    }

    /// The instruction line under the card, with the word "Locking" emphasized: the web splits its message around the word.
    private var instructions: some View {
        let word = BlockerText.lockingLabel
        let message = BlockerText.instructions(word)
        let parts = message.components(separatedBy: word)
        return Group {
            if parts.count >= 2 {
                Text(parts[0]) + Text(word).fontWeight(.medium).foregroundStyle(Palette.textSecondaryColor) + Text(parts.dropFirst().joined(separator: word))
            } else {
                Text(message)
            }
        }
        .font(.caption2)
        .foregroundStyle(Palette.textTertiary)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 8)
    }

    // MARK: Focus session

    private var focusCard: some View {
        BlockerTheme.card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: "timer")
                        .font(.title3)
                        .foregroundStyle(ItemsTheme.accent)
                        .frame(width: 28)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(BlockerText.focusSession).font(.subheadline.weight(.semibold))
                        Text(BlockerText.lockDistractions).font(.caption).foregroundStyle(Palette.textSecondary)
                    }
                    Spacer()
                }

                if model.approved {
                    pickerButton(title: BlockerText.chooseFocusApps, trailing: BlockerText.pick, prominent: false) {
                        model.chooseFocusApps()
                    }
                    .disabled(model.busy || model.focusActive)
                }

                if model.startFailed && !model.focusActive {
                    BlockerTheme.notice(BlockerText.chooseFocusAppsFirst, systemImage: "exclamationmark.triangle", color: BlockerTheme.amber)
                }

                if !model.focusActive {
                    HStack(spacing: 8) {
                        ForEach(BlockerScreen.presets, id: \.self) { mins in
                            Button {
                                model.startFocus(minutes: mins)
                            } label: {
                                Text(BlockerText.minutes(Int(mins)))
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                            }
                            .secondaryButtonStyle()
                            .buttonBorderShape(.roundedRectangle(radius: 10))
                            .tint(ItemsTheme.accent)
                            .disabled(model.focusActive || !model.approved)
                        }
                    }
                } else {
                    VStack(spacing: 10) {
                        Text(focusCountdown)
                            .font(.system(size: 34, weight: .bold, design: .monospaced))
                            .accessibilityLabel(focusCountdownSpoken)
                        Button {
                            model.cancelFocus()
                        } label: {
                            Label(BlockerText.cancel, systemImage: "stop.fill")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 20)
                                .padding(.vertical, 6)
                        }
                        .secondaryButtonStyle()
                        .tint(.red)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.inset))
                }
            }
        }
    }

    /// `mm:ss`, counting down every second.
    private var focusCountdown: String {
        let left = model.focusSecondsLeft
        return String(format: "%02d:%02d", left / 60, left % 60)
    }

    private var focusCountdownSpoken: String {
        let left = model.focusSecondsLeft
        return String(format: "%d:%02d", left / 60, left % 60)
    }

    // MARK: Advanced

    private var advanced: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                model.toggleAdvanced()
            } label: {
                HStack {
                    Label(BlockerText.advanced, systemImage: "slider.horizontal.3")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Palette.textSecondary)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .foregroundStyle(Palette.textTertiary)
                        .rotationEffect(.degrees(model.showAdvanced ? 180 : 0))
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(model.showAdvanced ? [.isSelected] : [])

            if model.showAdvanced {
                strictCard
                scheduledBlocksCard
            }
        }
    }

    private var strictColor: Color {
        model.strictEnabled ? (model.strict.isActive ? ItemsTheme.danger : BlockerTheme.amber) : Color.secondary.opacity(0.3)
    }

    private var strictLine: String {
        model.strict.isActive ? BlockerText.strictActive : model.strictEnabled ? BlockerText.strictArmed : BlockerText.strictOff
    }

    private var strictCard: some View {
        BlockerTheme.card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: "exclamationmark.shield.fill")
                        .font(.title3)
                        .foregroundStyle(strictColor)
                        .frame(width: 28)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(BlockerText.strictMode).font(.subheadline.weight(.medium))
                        Text(strictLine).font(.caption).foregroundStyle(Palette.textSecondary)
                    }
                    Spacer()
                    BlockerSwitch(isOn: model.strictEnabled, tint: ItemsTheme.danger, dimmed: false, label: BlockerText.strictMode) {
                        model.toggleStrict()
                    }
                }
                if model.strict.isActive {
                    BlockerTheme.notice(BlockerText.blockerControlsLocked, systemImage: "exclamationmark.shield.fill", color: ItemsTheme.danger)
                        .font(.caption.weight(.semibold))
                }
            }
        }
    }

    // MARK: Scheduled blocks

    private var scheduledBlocksCard: some View {
        BlockerTheme.card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: "calendar")
                        .font(.title3)
                        .foregroundStyle(ItemsTheme.accent)
                        .frame(width: 28)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(BlockerText.scheduledBlocks).font(.subheadline.weight(.semibold))
                        Text(BlockerText.lockDuringFixedHours).font(.caption).foregroundStyle(Palette.textSecondary)
                    }
                    Spacer()
                }

                if model.approved {
                    pickerButton(title: BlockerText.usesMainList, trailing: BlockerText.change, prominent: false) {
                        model.chooseScheduledApps()
                    }
                    .disabled(model.busy)
                }

                let active = Set(model.activeScheduleIds)
                ForEach(model.scheduledBlocks, id: \.id) { block in
                    scheduleRow(block, active: active.contains(block.id))
                }

                // P3-14: ready-made schedules while there are none of the user's own.
                if model.scheduledBlocks.isEmpty, model.scheduleForm == nil {
                    ItemsSectionLabel(text: EngagementText.suggested)
                    ForEach(model.scheduleSuggestions, id: \.self) { template in
                        ScheduleTemplateRow(template: template) { model.addTemplate(template, label: EngagementText.templateName(template)) }
                    }
                }

                if let form = model.scheduleForm {
                    scheduleForm(form)
                } else {
                    Button {
                        model.openScheduleForm()
                    } label: {
                        Label(BlockerText.addSchedule, systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .secondaryButtonStyle()
                    .tint(Color.secondary)
                }
            }
        }
        // P3-20: the break's offer before a delete, its length, and the line after.
        .scheduleSnoozeFlow(model.snooze)
    }

    private func scheduleRow(_ block: ScheduledBlock, active: Bool) -> some View {
        let name = (block.label ?? "").isEmpty ? BlockerText.block : block.label ?? ""
        let paused = block.isSnoozed(at: model.now) ? block.snooze : nil
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(name).font(.subheadline.weight(.semibold)).lineLimit(1)
                        if active {
                            Text(BlockerText.active)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(ItemsTheme.time)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(RoundedRectangle(cornerRadius: 6).fill(ItemsTheme.time.opacity(0.12)))
                        }
                    }
                    Text(scheduleLine(block)).font(.caption).foregroundStyle(Palette.textSecondary)
                }
                Spacer()
                if paused == nil {
                    // P3-20: a break asked for directly.
                    ItemsIconButton(systemImage: "moon.zzz", label: SnoozeText.snoozeAction) {
                        model.snooze.start(block.id)
                    }
                    BlockerSwitch(isOn: block.enabled, tint: ItemsTheme.time, dimmed: false, label: BlockerText.schedule(name)) {
                        model.toggleSchedule(block.id)
                    }
                }
                ItemsIconButton(systemImage: "trash", label: BlockerText.deleteSchedule(name)) {
                    // A block already on a break was offered one: its delete goes ahead.
                    if paused == nil { model.askDeleteSchedule(block.id) } else { model.deleteSchedule(block.id) }
                }
            }
            if let paused {
                SnoozedBlockLine(snooze: paused) { model.snooze.unsnooze(block.id) }
            }
        }
        .opacity(paused == nil ? 1 : 0.85)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.tertiarySystemFill).opacity(0.5)))
    }

    /// `09:00 - 17:00`, a bullet, then `Mon, Tue, ...`; or "Every day".
    private func scheduleLine(_ block: ScheduledBlock) -> String {
        let days = block.days.count == 7 ? BlockerText.everyDay : block.days.compactMap { BlockerText.weekdayNames.indices.contains($0) ? BlockerText.weekdayNames[$0] : nil }.joined(separator: ", ")
        return "\(block.startTime) - \(block.endTime) \u{2022} \(days)"
    }

    private func scheduleForm(_ form: BlockerModel.ScheduleForm) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ScheduleTemplateChips { template in model.useTemplate(template, label: EngagementText.templateName(template)) }
            TextField(BlockerText.labelPlaceholder, text: Binding(get: { model.scheduleForm?.label ?? "" }, set: { model.setScheduleLabel($0) }))
                .padding(.horizontal, 10)
                // The field grows with the text size, so a large label is never clipped (the final audit's F19).
                .frame(minHeight: 40)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(.tertiarySystemFill)))
            HStack(spacing: 10) {
                timeField(BlockerText.startTime, time: form.startTime) { model.setScheduleStart($0) }
                timeField(BlockerText.endTime, time: form.endTime) { model.setScheduleEnd($0) }
            }
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { day in
                    let on = form.days.contains(day)
                    Button {
                        model.toggleScheduleDay(day)
                    } label: {
                        Text(String(BlockerText.weekdayNames.indices.contains(day) ? BlockerText.weekdayNames[day].prefix(1) : ""))
                            .font(.footnote.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .foregroundStyle(on ? AnyShapeStyle(Palette.onAccent) : AnyShapeStyle(Palette.textSecondaryColor))
                            .background(RoundedRectangle(cornerRadius: 10).fill(on ? ItemsTheme.time : Color(.tertiarySystemFill)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(BlockerText.weekdayNames.indices.contains(day) ? BlockerText.weekdayNames[day] : "")
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            HStack(spacing: 10) {
                Button {
                    model.closeScheduleForm()
                } label: {
                    Text(BlockerText.cancel)
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .secondaryButtonStyle()
                Button {
                    model.saveSchedule()
                } label: {
                    Text(BlockerText.save)
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .prominentButtonStyle()
                .buttonBorderShape(.roundedRectangle(radius: 12))
                .tint(ItemsTheme.time)
                .disabled(!form.canSave)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.tertiarySystemFill).opacity(0.5)))
    }

    /// A `HH:MM` as the picker's date (today, in the device's time zone) and back, as the Dailies editor's.
    private func timeField(_ label: String, time: String, set: @escaping (String) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ItemsSectionLabel(text: label)
            DatePicker(
                "",
                selection: Binding(
                    get: {
                        let parts = time.split(separator: ":").compactMap { Int($0) }
                        return Calendar.current.date(bySettingHour: parts.first ?? 9, minute: parts.count > 1 ? parts[1] : 0, second: 0, of: Date()) ?? Date()
                    },
                    set: { date in
                        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                        set(String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0))
                    }
                ),
                displayedComponents: .hourAndMinute
            )
            .labelsHidden()
            .environment(\.locale, BlockerText.locale)
            .accessibilityLabel(label)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(.tertiarySystemFill)))
    }

    /// The presets of `FocusCard.tsx`, in minutes.
    static let presets: [Double] = [25, 50, 90]
}

extension View {
    /// The Blocker model's alert: Strict Mode's refusal, or a refused save with, for a list this build cannot read, the way to Profile (where a backup is imported or the app data is reset). The Blocks and Sleep tabs both show it: the sleep lock saves through the same model (P3-19).
    func blockerAlert(_ model: BlockerModel) -> some View {
        alert(
            BlockerScreen.alertTitle(model.alert),
            isPresented: Binding(get: { model.alert != nil }, set: { if !$0 { model.dismissAlert() } }),
            presenting: model.alert,
            actions: { alert in
                if alert == .listNotReadable {
                    Button(BlockerText.openSettings) { model.openSettings() }
                }
            },
            message: { alert in
                Text(BlockerScreen.alertMessage(alert))
            }
        )
    }
}
