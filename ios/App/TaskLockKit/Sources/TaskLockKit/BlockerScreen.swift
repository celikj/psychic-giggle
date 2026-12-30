import SwiftUI

public enum BlockerText {
    public static let locale: Locale = TasksFormat.appLocale

    public static let weekdayNames: [String] = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        return calendar.shortStandaloneWeekdaySymbols
    }()

    static func time(_ time: String) -> String { ItemsFormat.time(time, locale: locale) }
    static func percent(_ percent: Int) -> String { TasksFormat.percent(percent, locale: locale) }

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
    static let lockOff = String(localized: "blocker.lock_off", defaultValue: "The lock is off")
    static let lockOffDetail = String(localized: "blocker.lock_off.detail", defaultValue: "Your apps stay open until you turn it on.")
    static let tileOn = String(localized: "blocker.tile.on", defaultValue: "On")
    static let tileOff = String(localized: "blocker.tile.off", defaultValue: "Off")
    static let tileStart = String(localized: "blocker.tile.start", defaultValue: "Start a session")
    static func tileActive(_ count: Int) -> String {
        String(localized: "blocker.tile.active", defaultValue: "Active: \(count)")
    }
    static let noLockingItems = String(localized: "no.locking.items.today.add.a.locking", defaultValue: "No locking items today. Add a locking to-do or daily")
    static let progressTowardUnlock = String(localized: "progress.toward.unlock", defaultValue: "Progress toward unlock")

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

    static let lockingItemsToday = String(localized: "locking.items.today", defaultValue: "Locking items today")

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

    static let focusSession = String(localized: "focus.session", defaultValue: "Focus Session")
    static let lockDistractions = String(localized: "lock.distractions.for.a.set.time", defaultValue: "Lock distractions for a set time")
    static let chooseFocusApps = String(localized: "choose.focus.apps", defaultValue: "Choose focus apps")
    static let chooseFocusAppsFirst = String(localized: "choose.your.focus.apps.first.nothing.would", defaultValue: "Choose your focus apps first. Nothing would be blocked yet.")
    static let focusNoRoom = String(localized: "focus.no_room", defaultValue: "iOS limits how many schedules an app can have, and yours are all in use. Turn off a scheduled block, then start again.")
    static func minutes(_ mins: Int) -> String {
        String(localized: "min", defaultValue: "\(mins) min")
    }
    static let cancel = String(localized: "cancel", defaultValue: "Cancel")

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
    static let removeApps = String(localized: "strict.remove_apps", defaultValue: "Remove apps from the locked list")
    static let putOffDaily = String(localized: "strict.put_off_daily", defaultValue: "Move a locking daily to later or off today")
    static let resetsAtMidnight = String(localized: "this.resets.at.midnight", defaultValue: "This resets at midnight.")
    static let enable = String(localized: "enable", defaultValue: "Enable")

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
    static func blockTooShort(_ minutes: Int) -> String {
        String(localized: "schedule.too_short", defaultValue: "A block needs at least \(minutes) minutes. iOS can't start a shorter one while the app is closed.")
    }

    static let strictTitle = String(localized: "tasks.alert.strict_title", defaultValue: "Strict Mode")
    static let errorTitle = String(localized: "tasks.alert.error_title", defaultValue: "Something went wrong")
    static let strictIsActive = String(localized: "strict.mode.is.active.finish.your.locking", defaultValue: "Strict Mode is active. Finish your locking tasks or wait until midnight.")
    static let couldNotSave = String(localized: "onboarding.first_item.failed", defaultValue: "That couldn't be saved. Please try again.")
    static let listNotReadable = String(localized: "save.list_unreadable.message", defaultValue: "One item in this list is in a format this version can't read, so the list can't be changed. Import a backup, or reset the app data in Profile.")
    static let openSettings = String(localized: "save.list_unreadable.open_settings", defaultValue: "Open Profile")
}

enum BlockerTheme {
    static let amber = Palette.amber
    static let purple = Palette.purple
    static let green = Palette.done

    static func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(16)
            .background(CardSurface(radius: 20))
    }

    static func notice(_ text: String, systemImage: String, color: Color) -> some View {
        Label(text, icon: systemImage)
            .font(.footnote)
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 12).fill(color.opacity(0.1)))
    }
}

private struct BlockerSwitch: View {
    let isOn: Bool
    let tint: Color
    let dimmed: Bool
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule().fill(isOn ? tint : Palette.mark).frame(width: 48, height: 28)
                Circle().fill(Palette.houseScreen).frame(width: 22, height: 22).padding(3).shadow(color: .black.opacity(0.15), radius: 2, y: 1)
            }
            .opacity(dimmed ? 0.5 : 1)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? BlockerText.tileOn : BlockerText.tileOff)
        .accessibilityAddTraits(.isToggle)
    }
}

public struct BlockerScreen: View {
    let model: BlockerModel
    let engagement: EngagementModel?
    @State private var collapsed = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.lockedApps) private var lockedApps

    public init(model: BlockerModel, engagement: EngagementModel? = nil) {
        self.model = model
        self.engagement = engagement
    }

    public var body: some View {
        page {
            ScreenHeader(title: TabsText.blocksTitle, collapsed: $collapsed)
            if model.onMac {
                MacNoticeCard { model.macNoticeAppeared() }
                if !model.lockingItems.isEmpty {
                    lockingItems
                }
            } else {
                if model.approved && model.hasSelection {
                    lockCard
                    BlockerTheme.card { switchRow }
                    if model.enabled, !model.allLockingDone || model.scheduleRuns {
                        emergencyPass
                    }
                } else {
                    setupCard
                }
                if model.focusActive {
                    focusCard
                }
                tiles
            }
        }
        .compactBar(cardTitle, fraction: list.unlockFraction, shown: collapsed)
    }

    var focusPage: some View {
        page { focusCard }
    }

    var strictPage: some View {
        page {
            strictCard
            if !model.onMac {
                NavigationLink(value: BlocksPage.passcode) { PasscodeCard() }
                    .buttonStyle(.plain)
            }
        }
    }

    var schedulesPage: some View {
        page { scheduledBlocksCard }
    }

    private func page<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                content()
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
            .readableWidth(nil)
        }
        .background(Palette.groupedPage)
    }

    private var tiles: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 2), spacing: 12) {
            tile(.focus, symbol: "timer", title: BlockerText.focusSession, detail: model.focusActive ? focusCountdown : BlockerText.tileStart, on: model.focusActive)
            tile(.sleep, symbol: "moon.stars.fill", title: EngagementText.sleepTitle, detail: sleepDetail, on: model.sleep.enabled)
            tile(.schedules, symbol: "calendar", title: BlockerText.scheduledBlocks, detail: schedulesOn > 0 ? BlockerText.tileActive(schedulesOn) : BlockerText.tileOff, on: schedulesOn > 0)
            tile(.strict, symbol: "exclamationmark.shield.fill", title: BlockerText.strictMode, detail: model.strictEnabled ? BlockerText.tileOn : BlockerText.tileOff, on: model.strictEnabled)
            if let engagement {
                tile(.calendarLock, symbol: "calendar.badge.clock", title: EngagementText.calendarLock, detail: engagement.calendar.enabled ? BlockerText.tileOn : BlockerText.tileOff, on: engagement.calendar.enabled)
                tile(.waitingRoom, symbol: "hourglass", title: EngagementText.waitingRoom, detail: engagement.waitingRoom.enabled ? BlockerText.tileOn : BlockerText.tileOff, on: engagement.waitingRoom.enabled)
            }
        }
    }

    private var schedulesOn: Int { model.scheduledBlocks.filter { $0.enabled && $0.id != model.sleep.blockId }.count }

    private var sleepDetail: String {
        guard model.sleep.enabled else { return BlockerText.tileOff }
        return "\(BlockerText.time(model.sleep.bedtime)) - \(BlockerText.time(model.sleep.wake))"
    }

    private func tile(_ page: BlocksPage, symbol: String, title: String, detail: String, on: Bool) -> some View {
        NavigationLink(value: page) {
            VStack(alignment: .leading, spacing: 2) {
                AppIcon.image(symbol)
                    .font(.title2)
                    .foregroundStyle(on ? AnyShapeStyle(Palette.accent) : AnyShapeStyle(Palette.textSecondaryColor))
                    .frame(height: 28)
                    .accessibilityHidden(true)
                Spacer(minLength: 14)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                Text(detail)
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(on ? AnyShapeStyle(Palette.accentText) : AnyShapeStyle(Palette.textSecondaryColor))
                    .lineLimit(2)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 84, maxHeight: .infinity, alignment: .topLeading)
            .padding(16)
            .background(CardSurface(radius: 20))
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }

    static func alertTitle(_ alert: BlockerModel.Alert?) -> String {
        switch alert {
        case .strictIsActive, .strictHoldsTheLock, nil: return BlockerText.strictTitle
        case .nightIsLocked: return EngagementText.sleepTitle
        case .couldNotSave, .listNotReadable: return BlockerText.errorTitle
        }
    }

    static func alertMessage(_ alert: BlockerModel.Alert) -> String {
        switch alert {
        case .strictIsActive: return BlockerText.strictIsActive
        case .strictHoldsTheLock: return EarlyStopText.strictHolds
        case .nightIsLocked: return EarlyStopText.allNightDetail
        case .couldNotSave: return BlockerText.couldNotSave
        case .listNotReadable: return BlockerText.listNotReadable
        }
    }

    private var list: TodayList {
        TodayList.make(tasks: model.tasks, dailies: model.dailies, day: model.today, today: model.today, weekday: model.weekday, lock: model.lock)
    }

    private var percent: Int { Int((list.unlockFraction * 100).rounded()) }

    private var holding: Bool { model.enabled && !model.allLockingDone && !model.emergencyActive }

    private var cardTitle: String {
        guard model.enabled else { return BlockerText.lockOff }
        return holding ? BlockerText.appsLocked : BlockerText.appsUnlocked
    }

    private var ink: Color { holding ? Palette.houseScreen : .primary }

    private var glass: Bool { scheme == .dark && !solid }

    @ViewBuilder
    private var cardGround: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        if !holding {
            CardSurface(radius: 24)
        } else if glass {
            shape
                .fill(LinearGradient(colors: [Palette.peek.opacity(0.3), Palette.peek.opacity(0.16)], startPoint: .top, endPoint: .bottom))
                .overlay { shape.strokeBorder(Palette.accent.opacity(0.28), lineWidth: 1) }
        } else {
            shape.fill(Palette.lock)
        }
    }

    private var buttonGround: Color {
        guard holding else { return Palette.control }
        return glass ? Palette.accent.opacity(0.22) : Palette.houseScreen
    }

    private var buttonInk: Color {
        guard holding else { return .primary }
        return glass ? Palette.lockText : Palette.lock
    }

    private var lineTint: Color {
        guard holding else { return Palette.peek }
        return glass ? Palette.accent : Palette.houseScreen
    }

    private var lockCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(cardTitle)
                        .font(.title.weight(.bold))
                        .minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                    Text(model.enabled ? headerLine : BlockerText.lockOffDetail)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(holding ? Palette.lockText : Color.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    model.chooseMainApps()
                } label: {
                    Text(BlockerText.change)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(buttonInk)
                        .lineLimit(1)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 40)
                        .background(Capsule().fill(buttonGround))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(model.busy)
                .accessibilityHint(selectionText)
            }
            appGrid
            if model.enabled, !model.allLockingDone {
                UnlockLine(fraction: list.unlockFraction, tint: lineTint, track: holding ? lineTint.opacity(0.22) : Palette.mark)
                    .accessibilityElement()
                    .accessibilityLabel(BlockerText.progressTowardUnlock)
                    .accessibilityValue(BlockerText.percent(percent))
            }
        }
        .foregroundStyle(ink)
        .padding(20)
        .background { cardGround }
        .animation(Motion.fade, value: holding)
    }

    @ViewBuilder
    private var appGrid: some View {
        if let items = lockedApps?.items(), !items.isEmpty {
            let split = AppListRules.strip(count: items.count, room: 10)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 14) {
                ForEach(items.prefix(split.shown)) { item in
                    FittedAppIcon(icon: item.icon, size: 48)
                }
                if split.more > 0 {
                    Text(verbatim: "+\(split.more)")
                        .font(.headline)
                        .monospacedDigit()
                        .frame(width: 48, height: 48)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(selectionText)
        } else {
            Text(selectionText)
                .font(.subheadline.weight(.semibold))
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
            Label(BlockerText.emergencyUsedToday, icon: "lifepreserver")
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

    private var lockingItems: some View {
        VStack(alignment: .leading, spacing: 8) {
            ItemsSectionLabel(text: BlockerText.lockingItemsToday)
            let items = model.lockingItems
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    if index > 0 { Divider().padding(.leading, 14) }
                    HStack(spacing: 10) {
                        AppIcon.image(item.done ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(item.done ? BlockerTheme.green : ItemsTheme.accent.opacity(0.6))
                            .accessibilityHidden(true)
                        Text(item.title)
                            .font(.subheadline.weight(.medium))
                            .strikethrough(item.done)
                            .foregroundStyle(item.done ? AnyShapeStyle(Palette.textSecondary) : AnyShapeStyle(.primary))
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
            .background(CardSurface(radius: 12))
        }
    }

    private var setupCard: some View {
        BlockerTheme.card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    AppIcon.image("shield.fill")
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
                    .disabled(model.busy)
                    Text(BlockerText.appleKeepsUsage(model.appName))
                        .font(.caption2)
                        .foregroundStyle(Palette.textTertiary)
                } else {
                    pickerButton(title: BlockerText.chooseAppsToBlock, trailing: BlockerText.pick, prominent: true) {
                        model.chooseMainApps()
                    }
                    .disabled(model.busy)
                }
            }
        }
    }

    private var selectionText: String {
        model.status.selectionCount == 1 ? BlockerText.appCategoriesSelectedOne(model.status.selectionCount) : BlockerText.appsCategoriesSelected(model.status.selectionCount)
    }

    private func pickerButton(title: String, trailing: String, prominent: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                AppIcon.image("iphone")
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Text(trailing)
                    .font(.caption)
                    .foregroundStyle(prominent ? AnyShapeStyle(Palette.onAccent.opacity(0.8)) : AnyShapeStyle(Palette.textSecondaryColor))
                AppIcon.image("chevron.right")
                    .font(.caption2)
                    .foregroundStyle(prominent ? AnyShapeStyle(Palette.onAccent.opacity(0.8)) : AnyShapeStyle(Palette.textSecondaryColor))
            }
            .foregroundStyle(prominent ? Palette.onAccent : Color.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 12).fill(prominent ? ItemsTheme.accent : Palette.control))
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

    private var focusCard: some View {
        BlockerTheme.card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    AppIcon.image("timer")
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
                    BlockerTheme.notice(model.startProblem == .noRoom ? BlockerText.focusNoRoom : BlockerText.chooseFocusAppsFirst, systemImage: "exclamationmark.triangle", color: BlockerTheme.amber)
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
                            Label(BlockerText.cancel, icon: "stop.fill")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 20)
                                .padding(.vertical, 6)
                        }
                        .secondaryButtonStyle()
                        .tint(Palette.danger)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.inset))
                }
            }
        }
    }

    private var focusCountdown: String {
        let left = model.focusSecondsLeft
        return String(format: "%02d:%02d", left / 60, left % 60)
    }

    private var focusCountdownSpoken: String {
        let left = model.focusSecondsLeft
        return String(format: "%d:%02d", left / 60, left % 60)
    }

    private var strictColor: Color {
        model.strictEnabled ? (model.strictHolds ? ItemsTheme.accent : BlockerTheme.amber) : Color.secondary.opacity(0.3)
    }

    private var strictLine: String {
        model.strict.isActive ? BlockerText.strictActive : model.strictHolds ? EarlyStopText.strictLine : model.strictEnabled ? BlockerText.strictArmed : BlockerText.strictOff
    }

    private var strictCard: some View {
        BlockerTheme.card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    AppIcon.image("exclamationmark.shield.fill")
                        .font(.title3)
                        .foregroundStyle(strictColor)
                        .frame(width: 28)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(BlockerText.strictMode).font(.subheadline.weight(.medium))
                        Text(strictLine).font(.caption).foregroundStyle(Palette.textSecondary)
                    }
                    Spacer()
                    BlockerSwitch(isOn: model.strictEnabled, tint: ItemsTheme.accent, dimmed: false, label: BlockerText.strictMode) {
                        model.toggleStrict()
                    }
                }
                if model.strict.isActive {
                    BlockerTheme.notice(BlockerText.blockerControlsLocked, systemImage: "exclamationmark.shield.fill", color: Palette.accentText)
                        .font(.caption.weight(.semibold))
                }
            }
        }
    }

    private var scheduledBlocksCard: some View {
        BlockerTheme.card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    AppIcon.image("calendar")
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
                        Label(BlockerText.addSchedule, icon: "plus")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .secondaryButtonStyle()
                    .tint(Color.secondary)
                }
            }
        }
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
                    if BlockerRules.isTooShort(startTime: block.startTime, endTime: block.endTime) {
                        tooShortLine
                    }
                }
                Spacer()
                if paused == nil {
                    ItemsIconButton(systemImage: "moon.zzz", label: SnoozeText.snoozeAction) {
                        model.pauseSchedule(block.id)
                    }
                    BlockerSwitch(isOn: block.enabled, tint: ItemsTheme.time, dimmed: false, label: BlockerText.schedule(name)) {
                        model.toggleSchedule(block.id)
                    }
                }
                ItemsIconButton(systemImage: "trash", label: BlockerText.deleteSchedule(name)) {
                    if paused == nil { model.askDeleteSchedule(block.id) } else { model.deleteSchedule(block.id) }
                }
            }
            if let paused {
                SnoozedBlockLine(snooze: paused) { model.snooze.unsnooze(block.id) }
            }
        }
        .opacity(paused == nil ? 1 : 0.85)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.control.opacity(0.7)))
    }

    private var tooShortLine: some View {
        Label(BlockerText.blockTooShort(BlockerRules.shortestBlockMinutes), icon: "exclamationmark.triangle")
            .font(.caption)
            .foregroundStyle(BlockerTheme.amber)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func scheduleLine(_ block: ScheduledBlock) -> String {
        let days = block.days.count == 7 ? BlockerText.everyDay : block.days.compactMap { BlockerText.weekdayNames.indices.contains($0) ? BlockerText.weekdayNames[$0] : nil }.joined(separator: ", ")
        return "\(block.startTime) - \(block.endTime) \u{2022} \(days)"
    }

    private func scheduleForm(_ form: BlockerModel.ScheduleForm) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ScheduleTemplateChips { template in model.useTemplate(template, label: EngagementText.templateName(template)) }
            TextField(BlockerText.labelPlaceholder, text: Binding(get: { model.scheduleForm?.label ?? "" }, set: { model.setScheduleLabel($0) }))
                .padding(.horizontal, 10)
                .frame(minHeight: 44)
                .background(RoundedRectangle(cornerRadius: 10).fill(Palette.control))
            HStack(spacing: 10) {
                timeField(BlockerText.startTime, time: form.startTime) { model.setScheduleStart($0) }
                timeField(BlockerText.endTime, time: form.endTime) { model.setScheduleEnd($0) }
            }
            if form.isTooShort {
                tooShortLine
            }
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { day in
                    let on = form.days.contains(day)
                    Button {
                        model.toggleScheduleDay(day)
                    } label: {
                        Text(String(BlockerText.weekdayNames.indices.contains(day) ? BlockerText.weekdayNames[day].prefix(1) : ""))
                            .font(.footnote.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(on ? AnyShapeStyle(Palette.onAccent) : AnyShapeStyle(Palette.textSecondaryColor))
                            .background(RoundedRectangle(cornerRadius: 10).fill(on ? ItemsTheme.time : Palette.control))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(StatsFormat.weekdayNames()[day])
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
                        .onAccentLabel()
                }
                .prominentButtonStyle(tint: ItemsTheme.time)
                .buttonBorderShape(.roundedRectangle(radius: 12))
                .disabled(!form.canSave)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.control.opacity(0.7)))
    }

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
        .background(RoundedRectangle(cornerRadius: 10).fill(Palette.control))
    }

    static let presets: [Double] = [25, 50, 90]
}

extension View {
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

struct BlockerPresentations: ViewModifier {
    let model: BlockerModel

    func body(content: Content) -> some View {
        content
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
            .sheet(isPresented: Binding(get: { model.waitingRoomSeconds != nil }, set: { if !$0 { model.finishWaitingRoom(unlock: false) } })) {
                WaitingRoomView(seconds: model.waitingRoomSeconds ?? 30) { unlock in model.finishWaitingRoom(unlock: unlock) }
            }
            .sheet(isPresented: Binding(get: { model.earlyStop != nil }, set: { if !$0 { model.finishEarlyStop(false) } })) {
                WaitingRoomView(seconds: model.earlyStopSeconds ?? EarlyStopRules.waits[0], unlockLabel: EarlyStopText.endNow, note: EarlyStopText.longerEachTime) { ends in
                    model.finishEarlyStop(ends)
                }
            }
            .onAppear {
                model.appear()
                model.startClock()
            }
            .onDisappear { model.stopClock() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                model.checkTheTime()
            }
    }

    private var strictMessage: String {
        [
            BlockerText.whileLockingPending,
            "\u{2022} " + BlockerText.turnOffTheBlocker,
            "\u{2022} " + BlockerText.deleteLockingTasks,
            "\u{2022} " + BlockerText.removeTheLockingFlag,
            "\u{2022} " + BlockerText.removeApps,
            "\u{2022} " + BlockerText.putOffDaily,
            "",
            BlockerText.resetsAtMidnight,
            EarlyStopText.strictAlso,
        ].joined(separator: "\n")
    }
}
