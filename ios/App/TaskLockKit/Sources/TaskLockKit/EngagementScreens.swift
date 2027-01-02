import SwiftUI

public enum EngagementText {
    static let locale: Locale = TasksFormat.appLocale

    public static let milestones = String(localized: "engage.milestones", defaultValue: "Milestones")
    public static let blockStats = String(localized: "engage.stats", defaultValue: "Block statistics")
    public static let calendarLock = String(localized: "engage.calendar", defaultValue: "Calendar lock")
    public static let waitingRoom = String(localized: "engage.waiting", defaultValue: "Waiting room")

    public static func milestoneTitle(_ kind: MilestoneKind) -> String {
        let count = kind.target
        switch kind {
        case .dayOne: return String(localized: "engage.m.day_one", defaultValue: "Day one")
        case .streak3, .streak7, .streak14, .streak30, .streak60, .streak100:
            return String(localized: "engage.m.streak", defaultValue: "\(count) days in a row")
        case .tasks1: return String(localized: "engage.m.tasks_1", defaultValue: "First task done")
        case .tasks10, .tasks50, .tasks100, .tasks500:
            return String(localized: "engage.m.tasks", defaultValue: "\(count) tasks done")
        case .routines10, .routines100, .routines500:
            return String(localized: "engage.m.routines", defaultValue: "\(count) routine days")
        case .firstSchedule: return String(localized: "engage.m.first_schedule", defaultValue: "First schedule")
        case .sleepLock: return String(localized: "engage.m.sleep", defaultValue: "Lights out")
        case .calendarLock: return String(localized: "engage.m.calendar", defaultValue: "In sync")
        case .januaryHat: return String(localized: "engage.m.hat", defaultValue: "Christmas hat")
        }
    }

    public static func milestoneDetail(_ kind: MilestoneKind) -> String {
        let count = kind.target
        switch kind.family {
        case .start: return String(localized: "engage.m.day_one_detail", defaultValue: "You set up your first lock")
        case .streak: return String(localized: "engage.m.streak_detail", defaultValue: "Keep a routine going \(count) days in a row")
        case .tasks: return kind == .tasks1
            ? String(localized: "engage.m.tasks_1_detail", defaultValue: "Finish one task")
            : String(localized: "engage.m.tasks_detail", defaultValue: "Finish \(count) tasks")
        case .routines: return String(localized: "engage.m.routines_detail", defaultValue: "Check off routines on \(count) days in all")
        case .setup:
            switch kind {
            case .firstSchedule: return String(localized: "engage.m.first_schedule_detail", defaultValue: "Add a scheduled block")
            case .sleepLock: return String(localized: "engage.m.sleep_detail", defaultValue: "Turn on the sleep lock")
            default: return String(localized: "engage.m.calendar_detail", defaultValue: "Turn on the calendar lock")
            }
        case .season: return String(localized: "engage.m.hat_detail", defaultValue: "Yours for opening the app in January")
        }
    }

    public static func milestoneIcon(_ kind: MilestoneKind) -> String {
        switch kind.family {
        case .start: return "flag.fill"
        case .streak: return "flame.fill"
        case .tasks: return "checkmark.seal.fill"
        case .routines: return "repeat.circle.fill"
        case .setup:
            switch kind {
            case .firstSchedule: return "calendar.badge.clock"
            case .sleepLock: return "moon.stars.fill"
            default: return "calendar"
            }
        case .season: return "snowflake"
        }
    }

    public static func familyName(_ family: MilestoneKind.Family) -> String {
        switch family {
        case .start: return String(localized: "engage.f.start", defaultValue: "Getting started")
        case .streak: return String(localized: "engage.f.streak", defaultValue: "Streaks")
        case .tasks: return String(localized: "engage.f.tasks", defaultValue: "Tasks")
        case .routines: return String(localized: "engage.f.routines", defaultValue: "Routines")
        case .setup: return String(localized: "engage.f.setup", defaultValue: "Your setup")
        case .season: return String(localized: "engage.f.season", defaultValue: "Seasonal")
        }
    }

    public static let peekWears = String(localized: "engage.hat.wears", defaultValue: "Peek wears")
    public static let streakOutfit = String(localized: "engage.hat.streak", defaultValue: "Streak outfit")

    public static func earnedOn(_ date: String) -> String {
        String(localized: "engage.m.earned_on", defaultValue: "Earned \(date)")
    }
    public static let newMilestone = String(localized: "engage.celebrate.title", defaultValue: "Milestone reached")
    public static func newMilestones(_ count: Int) -> String {
        String(localized: "engage.celebrate.title_many", defaultValue: "\(count) milestones reached")
    }
    public static let keepGoing = String(localized: "engage.celebrate.keep_going", defaultValue: "Keep going")

    public static let forecastTitle = String(localized: "engage.forecast.title", defaultValue: "Streak forecast")
    public static func forecastLine(_ count: Int, _ date: String) -> String {
        String(localized: "engage.forecast.line", defaultValue: "Keep it up every day and you reach \(count) days on \(date).")
    }
    public static func daysToGo(_ count: Int) -> String {
        String(localized: "engage.forecast.to_go", defaultValue: "\(count) to go")
    }
    public static func currentStreak(_ count: Int) -> String {
        String(localized: "engage.forecast.current", defaultValue: "Current streak: \(count)")
    }
    public static let keepTodayToo = String(localized: "engage.forecast.today", defaultValue: "Today still counts: check something off to keep it.")
    public static let forecastNone = String(localized: "engage.forecast.none", defaultValue: "Check off a routine today to start a streak.")
    public static let forecastDone = String(localized: "engage.forecast.done", defaultValue: "A year in a row. Nothing left to forecast.")

    public static let thisWeek = String(localized: "engage.stats.this_week", defaultValue: "Held back this week")
    public static func vsLastWeek(_ percent: String) -> String {
        String(localized: "engage.stats.vs_last", defaultValue: "\(percent) vs last week")
    }
    public static let sameAsLastWeek = String(localized: "engage.stats.same", defaultValue: "Same as last week")
    public static let last30 = String(localized: "engage.stats.month", defaultValue: "Last 30 days")
    public static let busiest = String(localized: "engage.stats.busiest", defaultValue: "Busiest day")
    public static let scheduled = String(localized: "engage.stats.scheduled", defaultValue: "Scheduled lock time")
    public static func perWeek(_ hours: String) -> String {
        String(localized: "engage.stats.per_week", defaultValue: "\(hours) h a week")
    }
    public static let statsNote = String(localized: "engage.stats.note", defaultValue: "Each time a locked app showed its block screen counts once. Counted on this device only.")
    public static let noAttempts = String(localized: "engage.stats.empty", defaultValue: "Nothing held back yet this week.")
    public static let daysLocked = String(localized: "engage.stats.days_locked", defaultValue: "Premium shows how often each day stopped you.")
    public static let attemptsChart = String(localized: "engage.stats.chart", defaultValue: "Block screens shown each day")

    public static let calendarIntro = String(localized: "engage.calendar.intro", defaultValue: "While an event in your calendar runs, the apps on your main list stay locked. Your events are read on this device only and never leave it.")
    public static let calendarSwitch = String(localized: "engage.calendar.switch", defaultValue: "Lock during events")
    public static let calendarDenied = String(localized: "engage.calendar.denied", defaultValue: "Calendar access is off. Turn it on in iOS Settings to use the calendar lock.")
    public static let openSettings = String(localized: "engage.calendar.open_settings", defaultValue: "Open Settings")
    public static let calendarsHeader = String(localized: "engage.calendar.calendars", defaultValue: "Calendars to follow")
    public static let upcomingHeader = String(localized: "engage.calendar.upcoming", defaultValue: "Next locks")
    public static let noUpcoming = String(localized: "engage.calendar.none", defaultValue: "No timed events in the next seven days.")
    public static let calendarFooter = String(localized: "engage.calendar.footer", defaultValue: "Tap an event to leave it out. Events that last all day or over 12 hours, that you declined or that are marked free never lock. A short one locks for 15 minutes, the least iOS allows.")
    public static let calendarFresh = String(localized: "engage.calendar.fresh", defaultValue: "New and changed events are picked up each time you open the app.")
    public static func window(_ start: String, _ end: String) -> String {
        String(localized: "engage.calendar.window", defaultValue: "\(start) to \(end)")
    }
    public static func untilNow(_ end: String) -> String {
        String(localized: "engage.calendar.now", defaultValue: "Now, until \(end)")
    }
    public static let untitledEvent = String(localized: "engage.calendar.untitled", defaultValue: "Untitled event")
    public static let eventLocks = String(localized: "engage.calendar.event_locks", defaultValue: "Locks your apps")
    public static let eventSkipped = String(localized: "engage.calendar.event_skipped", defaultValue: "Left out")
    public static func showAllEvents(_ count: Int) -> String {
        String(localized: "engage.calendar.show_all", defaultValue: "Show all \(count)")
    }
    public static let calendarIdle = String(localized: "engage.calendar.idle", defaultValue: "Events can't lock anything yet. Go back to Blocks, choose your apps and turn the lock on.")

    public static let waitingIntro = String(localized: "engage.waiting.intro", defaultValue: "Before an emergency pass unlocks your apps, take a short pause. Most urges pass in under a minute.")
    public static let waitingSwitch = String(localized: "engage.waiting.switch", defaultValue: "Pause before a pass")
    public static let waitingLength = String(localized: "engage.waiting.length", defaultValue: "Pause length")
    public static func seconds(_ seconds: Int) -> String {
        String(localized: "engage.waiting.seconds", defaultValue: "\(seconds) s")
    }
    public static let roomTitle = String(localized: "engage.room.title", defaultValue: "Take a breath")
    public static let breatheIn = String(localized: "engage.room.in", defaultValue: "Breathe in")
    public static let breatheOut = String(localized: "engage.room.out", defaultValue: "Breathe out")
    public static let roomQuestion = String(localized: "engage.room.question", defaultValue: "Do you still need your apps right now?")
    public static let unlockNow = String(localized: "engage.room.unlock", defaultValue: "Use my pass")
    public static let notNow = String(localized: "engage.room.leave", defaultValue: "I'm good, keep them locked")
    public static func waitMore(_ seconds: Int) -> String {
        String(localized: "engage.room.wait", defaultValue: "Unlock in \(seconds) s")
    }

    public static let sleepTitle = String(localized: "engage.sleep.title", defaultValue: "Sleep lock")
    public static let sleepLabel = String(localized: "engage.sleep.label", defaultValue: "Sleep")
    public static let sleepOffLine = String(localized: "engage.sleep.off", defaultValue: "Lock distracting apps every night, from bedtime to wake-up.")
    public static func sleepOnLine(_ start: String, _ end: String, _ hours: String) -> String {
        String(localized: "engage.sleep.on", defaultValue: "Every night \(start) to \(end), \(hours) h")
    }
    public static let bedtime = String(localized: "engage.sleep.bedtime", defaultValue: "Bedtime")
    public static let wake = String(localized: "engage.sleep.wake", defaultValue: "Wake-up")
    public static let turnOn = String(localized: "engage.sleep.turn_on", defaultValue: "Turn on")
    public static let saveTimes = String(localized: "engage.sleep.save", defaultValue: "Save times")
    public static let turnOff = String(localized: "engage.sleep.turn_off", defaultValue: "Turn off")

    public static func templateName(_ template: ScheduleTemplate) -> String {
        switch template {
        case .focusedMornings: return String(localized: "engage.t.mornings", defaultValue: "Focused mornings")
        case .workHours: return String(localized: "engage.t.work", defaultValue: "Work hours")
        case .schoolHours: return String(localized: "engage.t.school", defaultValue: "School hours")
        case .quietEvenings: return String(localized: "engage.t.evenings", defaultValue: "Quiet evenings")
        case .weekendReset: return String(localized: "engage.t.weekend", defaultValue: "Weekend reset")
        }
    }
    public static func templateIcon(_ template: ScheduleTemplate) -> String {
        switch template {
        case .focusedMornings: return "sunrise.fill"
        case .workHours: return "briefcase.fill"
        case .schoolHours: return "graduationcap.fill"
        case .quietEvenings: return "moon.fill"
        case .weekendReset: return "leaf.fill"
        }
    }
    public static let suggested = String(localized: "engage.t.suggested", defaultValue: "Suggested schedules")
    public static let startFrom = String(localized: "engage.t.start_from", defaultValue: "Start from")
    public static let add = String(localized: "engage.t.add", defaultValue: "Add")
    public static let weekdays = String(localized: "engage.t.weekdays", defaultValue: "Weekdays")
    public static let weekends = String(localized: "engage.t.weekends", defaultValue: "Weekends")

    static func day(_ key: String) -> String {
        guard let date = date(key) else { return key }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate("MMMMd")
        return formatter.string(from: date)
    }

    static func weekday(_ key: String) -> String {
        guard let date = date(key) else { return "" }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate("EEE")
        return formatter.string(from: date)
    }

    static func date(_ key: String) -> Date? {
        let parser = DateFormatter()
        parser.calendar = Calendar(identifier: .gregorian)
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        return parser.date(from: key)
    }

    static func moment(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate("EEE jm")
        return formatter.string(from: date)
    }

    static func when(_ event: CalendarLockEvent, now: Date) -> String {
        event.start <= now ? untilNow(time(event.lockEnd)) : window(moment(event.start), time(event.lockEnd))
    }

    static func name(of event: CalendarLockEvent) -> String {
        event.title.isEmpty ? untitledEvent : event.title
    }

    static func time(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate("jm")
        return formatter.string(from: date)
    }

    static func hours(minutes: Int) -> String {
        (Double(minutes) / 60).formatted(.number.precision(.fractionLength(0...1)).locale(locale))
    }

    static func days(_ days: [Int]) -> String {
        if days.count == 7 { return BlockerText.everyDay }
        if days == [1, 2, 3, 4, 5] { return weekdays }
        if days == [0, 6] { return weekends }
        return days.compactMap { BlockerText.weekdayNames.indices.contains($0) ? BlockerText.weekdayNames[$0] : nil }.joined(separator: ", ")
    }
}

struct MilestoneBadge: View {
    let item: MilestoneProgress
    var size: CGFloat = 56

    var body: some View {
        let fraction = Double(item.progress) / Double(max(1, item.kind.target))
        ZStack {
            Circle().stroke(Palette.muted.opacity(0.25), lineWidth: 4)
            Circle()
                .trim(from: 0, to: item.earned ? 1 : fraction)
                .stroke(item.earned ? Palette.streak : Palette.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            AppIcon.image(EngagementText.milestoneIcon(item.kind))
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(item.earned ? AnyShapeStyle(Palette.streak) : AnyShapeStyle(Palette.textTertiary))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

public struct MilestonesPage: View {
    let model: EngagementModel

    public init(model: EngagementModel) { self.model = model }

    public var body: some View {
        let items = model.milestones
        Form {
            Group {
                Section {
                    StreakForecastCard(model: model)
                }
                ForEach(families(items), id: \.self) { family in
                    Section {
                        ForEach(items.filter { $0.kind.family == family }) { item in
                            HStack(spacing: 14) {
                                MilestoneBadge(item: item, size: 44)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(EngagementText.milestoneTitle(item.kind)).font(.body.weight(.semibold))
                                    Text(item.earnedOn.map { EngagementText.earnedOn(EngagementText.day($0)) } ?? EngagementText.milestoneDetail(item.kind))
                                        .font(.footnote)
                                        .foregroundStyle(Palette.textSecondary)
                                }
                                Spacer(minLength: 8)
                                if !item.earned, item.kind.target > 1 {
                                    Text(verbatim: "\(item.progress)/\(item.kind.target)")
                                        .font(.footnote.monospacedDigit())
                                        .foregroundStyle(Palette.textSecondary)
                                }
                            }
                            .padding(.vertical, 2)
                            .accessibilityElement(children: .combine)
                        }
                        if family == .season { hatRow }
                    } header: {
                        Text(EngagementText.familyName(family)).foregroundStyle(Palette.textSecondary)
                    }
                }
            }
            .listRowBackground(Palette.card)
        }
        .scrollContentBackground(.hidden)
        .background(Palette.groupedPage)
        .navigationTitle(EngagementText.milestones)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func families(_ items: [MilestoneProgress]) -> [MilestoneKind.Family] {
        [.season, .start, .streak, .tasks, .routines, .setup].filter { family in items.contains { $0.kind.family == family } }
    }

    private var hatRow: some View {
        Picker(selection: Binding(get: { model.wearsHat }, set: { model.setWearsHat($0) })) {
            Text(EngagementText.milestoneTitle(.januaryHat)).tag(true)
            Text(EngagementText.streakOutfit).tag(false)
        } label: {
            HStack(spacing: 14) {
                HouseLock(size: 32, mood: .started, wear: model.wear)
                    .withHeadroom()
                    .frame(width: 44)
                Text(EngagementText.peekWears).font(.body.weight(.semibold))
            }
            .padding(.vertical, 2)
        }
        .pickerStyle(.menu)
    }
}

public struct StreakForecastCard: View {
    let model: EngagementModel

    public init(model: EngagementModel) { self.model = model }

    public var body: some View {
        let now = model.streakNow
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                AppIcon.image("chart.line.uptrend.xyaxis").foregroundStyle(Palette.streak).accessibilityHidden(true)
                Text(EngagementText.forecastTitle).font(.headline)
                Spacer()
                if now.streak > 0 {
                    Label(EngagementText.currentStreak(now.streak), icon: "flame.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Palette.streak)
                        .labelStyle(.titleAndIcon)
                }
            }
            if now.streak == 0 {
                Text(EngagementText.forecastNone).font(.subheadline).foregroundStyle(Palette.textSecondary)
            } else if let next = model.forecast {
                Text(EngagementText.forecastLine(next.target, EngagementText.day(next.date))).font(.subheadline)
                ProgressView(value: Double(now.streak), total: Double(next.target))
                    .tint(Palette.streak)
                HStack {
                    Text(EngagementText.daysToGo(next.daysLeft)).font(.caption.weight(.semibold)).foregroundStyle(Palette.textSecondary)
                    Spacer()
                    if !now.keptToday {
                        Text(EngagementText.keepTodayToo).font(.caption).foregroundStyle(Palette.textSecondary).multilineTextAlignment(.trailing)
                    }
                }
            } else {
                Text(EngagementText.forecastDone).font(.subheadline).foregroundStyle(Palette.textSecondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

public struct MilestoneCelebration: View {
    let kinds: [MilestoneKind]
    let onClose: () -> Void
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(kinds: [MilestoneKind], onClose: @escaping () -> Void) {
        self.kinds = kinds
        self.onClose = onClose
    }

    public var body: some View {
        TallStep {
            celebration
                .padding([.horizontal, .top], 24)
        } footer: {
            Button(action: onClose) {
                Text(EngagementText.keepGoing).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .prominentButtonStyle()
            .padding(.top, 12)
            .padding([.horizontal, .bottom], 24)
        }
        .presentationDetents([.medium, .large])
        .onAppear {
            shown = true
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    private var celebration: some View {
        let main = kinds.last ?? .dayOne
        return VStack(spacing: 20) {
            Spacer(minLength: 12)
            ZStack {
                Circle().fill(Palette.streak.opacity(0.15)).frame(width: 150, height: 150)
                    .scaleEffect(shown ? 1 : 0.6)
                prize(main)
                    .scaleEffect(shown ? 1 : 0.4)
                    .rotationEffect(.degrees(shown ? 0 : -30))
            }
            .animation(Motion.adjusted(Motion.press, reduceMotion: reduceMotion), value: shown)
            Text(kinds.count > 1 ? EngagementText.newMilestones(kinds.count) : EngagementText.newMilestone)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Palette.streak)
                .textCase(.uppercase)
            VStack(spacing: 6) {
                ForEach(kinds.reversed(), id: \.self) { kind in
                    Text(EngagementText.milestoneTitle(kind))
                        .font(kind == main ? .title.weight(.bold) : .headline)
                        .multilineTextAlignment(.center)
                }
            }
            Text(EngagementText.milestoneDetail(main))
                .font(.body)
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)
            Spacer(minLength: 12)
        }
    }

    @ViewBuilder private func prize(_ kind: MilestoneKind) -> some View {
        if let wear = kind.newWear {
            HouseLock(size: 96, mood: .open, wear: wear, playful: true)
        } else {
            MilestoneBadge(item: MilestoneProgress(kind: kind, earnedOn: "", progress: kind.target), size: 104)
        }
    }
}

extension MilestoneKind {
    public var newWear: LockWear? {
        switch self {
        case .streak7: return .scarf
        case .streak30: return .beanie
        case .streak100: return .crown
        case .januaryHat: return .hat
        default: return nil
        }
    }
}

public extension View {
    func milestoneCelebration(_ model: EngagementModel) -> some View {
        let showing = !model.celebration.isEmpty
        return sheet(isPresented: Binding(get: { showing }, set: { if !$0 { model.dismissCelebration() } })) {
            MilestoneCelebration(kinds: model.celebration) { model.dismissCelebration() }
        }
    }
}

public struct BlockStatsPage: View {
    let model: EngagementModel
    let daysUnlocked: Bool
    let showPaywall: @MainActor () -> Void

    public init(model: EngagementModel, daysUnlocked: Bool, showPaywall: @escaping @MainActor () -> Void) {
        self.model = model
        self.daysUnlocked = daysUnlocked
        self.showPaywall = showPaywall
    }

    public var body: some View {
        let stats = model.stats
        Form {
            Group {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(EngagementText.thisWeek).font(.subheadline).foregroundStyle(Palette.textSecondary)
                        Text(stats.weekTotal, format: .number).font(.system(size: 44, weight: .bold, design: .rounded)).monospacedDigit()
                        Text(comparison(stats)).font(.footnote.weight(.semibold)).foregroundStyle(Palette.textSecondary)
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                    StatsBars(days: stats.week, today: model.today, unlocked: daysUnlocked)
                        .frame(height: 150)
                        .padding(.vertical, 6)
                        .accessibilityLabel(EngagementText.attemptsChart)
                        .accessibilityValue(stats.week.map { "\(EngagementText.weekday($0.date)) \($0.count)" }.joined(separator: ", "))
                        .accessibilityHidden(!daysUnlocked)
                    if stats.weekTotal == 0 {
                        Text(EngagementText.noAttempts).font(.footnote).foregroundStyle(Palette.textSecondary)
                    }
                    if !daysUnlocked {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(EngagementText.daysLocked)
                                .font(.subheadline)
                                .foregroundStyle(Palette.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Button(DailiesText.seePremium) { showPaywall() }
                                .secondaryButtonStyle()
                        }
                        .padding(.vertical, 4)
                    }
                }
                Section {
                    LabeledContent(EngagementText.last30) { Text(stats.monthTotal, format: .number).monospacedDigit().foregroundStyle(Palette.textSecondary) }
                    if daysUnlocked, let busiest = stats.busiest {
                        LabeledContent(EngagementText.busiest) { Text(verbatim: "\(EngagementText.day(busiest.date)) (\(busiest.count))").foregroundStyle(Palette.textSecondary) }
                    }
                    LabeledContent(EngagementText.scheduled) { Text(EngagementText.perWeek(EngagementText.hours(minutes: stats.scheduledMinutesPerWeek))).foregroundStyle(Palette.textSecondary) }
                } footer: {
                    Text(EngagementText.statsNote).foregroundStyle(Palette.textSecondary)
                }
            }
            .listRowBackground(Palette.card)
        }
        .scrollContentBackground(.hidden)
        .background(Palette.groupedPage)
        .navigationTitle(EngagementText.blockStats)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { model.foreground() }
    }

    private func comparison(_ stats: BlockStats.Summary) -> String {
        guard stats.lastWeekTotal > 0 else { return " " }
        let change = Double(stats.weekTotal - stats.lastWeekTotal) / Double(stats.lastWeekTotal)
        if abs(change) < 0.005 { return EngagementText.sameAsLastWeek }
        return EngagementText.vsLastWeek(change.formatted(.percent.precision(.fractionLength(0)).sign(strategy: .always()).locale(EngagementText.locale)))
    }
}

struct StatsBars: View {
    let days: [BlockStats.Day]
    let today: String
    let unlocked: Bool

    var body: some View {
        let top = max(1, days.map(\.count).max() ?? 1)
        HStack(alignment: .bottom, spacing: 10) {
            ForEach(days) { day in
                VStack(spacing: 6) {
                    if unlocked {
                        Text(day.count, format: .number).font(.caption2.monospacedDigit()).foregroundStyle(Palette.textSecondary)
                    }
                    GeometryReader { proxy in
                        VStack {
                            Spacer(minLength: 0)
                            RoundedRectangle(cornerRadius: 6)
                                .fill(day.date == today ? Palette.accent : Palette.accent.opacity(0.35))
                                .frame(height: max(4, proxy.size.height * CGFloat(day.count) / CGFloat(top)))
                                .blur(radius: unlocked ? 0 : 6)
                        }
                    }
                    Text(EngagementText.weekday(day.date)).font(.caption2).foregroundStyle(Palette.textSecondary)
                }
            }
        }
    }
}

public struct CalendarLockPage: View {
    let model: EngagementModel
    let blocker: BlockerModel
    @State private var showsAll = false

    private static let shownAtFirst = 8

    public init(model: EngagementModel, blocker: BlockerModel) {
        self.model = model
        self.blocker = blocker
    }

    public var body: some View {
        Form {
            Group {
                Section {
                    Toggle(isOn: Binding(get: { model.calendar.enabled }, set: { turn($0) })) {
                        Label(EngagementText.calendarSwitch, icon: "calendar.badge.clock")
                    }
                    .disabled(model.askingCalendar || model.calendarState == .unavailable)
                } footer: {
                    Text(EngagementText.calendarIntro).foregroundStyle(Palette.textSecondary)
                }
                if model.calendarState == .denied {
                    Section {
                        Text(EngagementText.calendarDenied).font(.subheadline)
                        Button(EngagementText.openSettings) { model.openSettings() }
                    }
                }
                if model.calendar.enabled, model.calendarState == .granted {
                    if !blocker.holdsApps {
                        Section {
                            Label(EngagementText.calendarIdle, icon: "exclamationmark.triangle")
                                .font(.subheadline)
                                .foregroundStyle(Palette.amber)
                        }
                    }
                    Section {
                        if model.calendarEvents.isEmpty {
                            Text(EngagementText.noUpcoming).foregroundStyle(Palette.textSecondary)
                        }
                        ForEach(shownEvents) { event in
                            Button { toggle(event) } label: {
                                CalendarEventRow(event: event, color: color(event.calendarId), now: blocker.now)
                            }
                        }
                        if shownEvents.count < model.calendarEvents.count {
                            Button(EngagementText.showAllEvents(model.calendarEvents.count)) { showsAll = true }
                        }
                    } header: {
                        Text(EngagementText.upcomingHeader).foregroundStyle(Palette.textSecondary)
                    } footer: {
                        VStack(alignment: .leading, spacing: 8) {
                            if !model.calendarEvents.isEmpty { Text(EngagementText.calendarFooter) }
                            Text(EngagementText.calendarFresh)
                        }
                        .foregroundStyle(Palette.textSecondary)
                    }
                    Section {
                        ForEach(model.calendarList) { calendar in
                            Button { toggle(calendar) } label: {
                                HStack {
                                    CalendarDot(color: color(calendar.id))
                                    Text(calendar.title).foregroundStyle(Color.primary)
                                    Spacer()
                                    if model.follows(calendar.id) {
                                        AppIcon.image("checkmark").foregroundStyle(Palette.accent).fontWeight(.semibold)
                                    }
                                }
                            }
                            .accessibilityAddTraits(model.follows(calendar.id) ? .isSelected : [])
                        }
                    } header: {
                        Text(EngagementText.calendarsHeader).foregroundStyle(Palette.textSecondary)
                    }
                }
            }
            .listRowBackground(Palette.card)
        }
        .scrollContentBackground(.hidden)
        .background(Palette.groupedPage)
        .navigationTitle(EngagementText.calendarLock)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { model.refreshCalendar() }
    }

    private var shownEvents: [CalendarLockEvent] {
        showsAll ? model.calendarEvents : Array(model.calendarEvents.prefix(Self.shownAtFirst))
    }

    private func turn(_ on: Bool) {
        blocker.changeCalendar(endsALock: !on) { Task { await model.setCalendarLock(on) } }
    }

    private func toggle(_ event: CalendarLockEvent) {
        blocker.changeCalendar(endsALock: model.holdsNow(event: event.id)) {
            Haptic.selection()
            model.toggleEvent(event.id)
        }
    }

    private func toggle(_ calendar: CalendarInfo) {
        blocker.changeCalendar(endsALock: model.follows(calendar.id) && model.holdsNow(calendar: calendar.id)) {
            model.toggleCalendar(calendar.id)
        }
    }

    private func color(_ id: String) -> Color {
        CalendarDot.color(model.calendarList.first { $0.id == id })
    }
}

struct CalendarDot: View {
    let color: Color

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 12, height: 12)
            .accessibilityHidden(true)
    }

    static func color(_ calendar: CalendarInfo?) -> Color {
        guard let rgb = calendar?.rgb, rgb.count == 3 else { return Palette.muted }
        return Color(red: rgb[0], green: rgb[1], blue: rgb[2])
    }
}

private struct CalendarEventRow: View {
    let event: CalendarLockEvent
    let color: Color
    let now: Date

    var body: some View {
        HStack(spacing: 12) {
            CalendarDot(color: color)
            VStack(alignment: .leading, spacing: 2) {
                Text(EngagementText.name(of: event))
                    .foregroundStyle(event.skipped ? AnyShapeStyle(Palette.textSecondary) : AnyShapeStyle(Color.primary))
                    .lineLimit(2)
                Text(verbatim: event.skipped ? "\(EngagementText.when(event, now: now)) \u{2022} \(EngagementText.eventSkipped)" : EngagementText.when(event, now: now))
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(Palette.textSecondary)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            AppIcon.image(event.skipped ? "lock.open.fill" : "lock.fill")
                .foregroundStyle(event.skipped ? AnyShapeStyle(Palette.textTertiary) : AnyShapeStyle(Palette.accent))
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue(event.skipped ? "" : EngagementText.eventLocks)
    }
}

public struct WaitingRoomPage: View {
    let model: EngagementModel

    public init(model: EngagementModel) { self.model = model }

    public var body: some View {
        Form {
            Group {
                Section {
                    Toggle(isOn: Binding(get: { model.waitingRoom.enabled }, set: { model.setWaitingRoom(enabled: $0) })) {
                        Label(EngagementText.waitingSwitch, icon: "hourglass")
                    }
                    if model.waitingRoom.enabled {
                        Picker(EngagementText.waitingLength, selection: Binding(get: { model.waitingRoom.wait }, set: { model.setWaitingSeconds($0) })) {
                            ForEach(WaitingRoomSettings.choices, id: \.self) { seconds in
                                Text(EngagementText.seconds(seconds)).tag(seconds)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                } footer: {
                    Text(EngagementText.waitingIntro).foregroundStyle(Palette.textSecondary)
                }
            }
            .listRowBackground(Palette.card)
        }
        .scrollContentBackground(.hidden)
        .background(Palette.groupedPage)
        .navigationTitle(EngagementText.waitingRoom)
        .navigationBarTitleDisplayMode(.inline)
    }
}

public struct WaitingRoomView: View {
    let seconds: Int
    let unlockLabel: String
    let note: String?
    let finish: (_ unlock: Bool) -> Void
    @State private var left: Int
    @State private var inhale = false
    @State private var breathing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(seconds: Int, unlockLabel: String = EngagementText.unlockNow, note: String? = nil, finish: @escaping (_ unlock: Bool) -> Void) {
        self.seconds = seconds
        self.unlockLabel = unlockLabel
        self.note = note
        self.finish = finish
        _left = State(initialValue: seconds)
    }

    public var body: some View {
        TallStep {
            room
                .padding(24)
        } footer: {
            VStack(spacing: 12) {
                Button {
                    finish(false)
                } label: {
                    Text(EngagementText.notNow).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .prominentButtonStyle()
                Button {
                    finish(true)
                } label: {
                    Text(left > 0 ? EngagementText.waitMore(left) : unlockLabel)
                        .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .secondaryButtonStyle()
                .disabled(left > 0)
            }
            .padding(.top, 12)
            .padding([.horizontal, .bottom], 24)
        }
        .interactiveDismissDisabled()
        .task {
            Haptic.light()
            while left > 0 {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
                withAnimation(Motion.adjusted(.default, reduceMotion: reduceMotion)) { left -= 1 }
                if left == 0 { Spoken.say(unlockLabel, queued: true) }
            }
        }
        .task { await breathe() }
    }

    private var room: some View {
        VStack(spacing: 24) {
            Text(EngagementText.roomTitle).font(.title.weight(.bold)).multilineTextAlignment(.center).padding(.top, 24)
            ZStack {
                Circle().fill(Palette.sky.opacity(0.18))
                    .frame(width: 220, height: 220)
                    .scaleEffect(reduceMotion ? 1 : (inhale ? 1 : 0.62))
                Circle().fill(Palette.sky.opacity(0.35))
                    .frame(width: 140, height: 140)
                    .scaleEffect(reduceMotion ? 1 : (inhale ? 1.1 : 0.7))
                VStack(spacing: 4) {
                    Text(inhale || !breathing ? EngagementText.breatheIn : EngagementText.breatheOut)
                        .font(.headline)
                        .contentTransition(.opacity)
                        .animation(Motion.fade, value: inhale)
                    if left > 0 {
                        Text(left, format: .number).font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit()
                            .contentTransition(.numericText(countsDown: true))
                    }
                }
            }
            .frame(height: 240)
            VStack(spacing: 8) {
                Text(EngagementText.roomQuestion).font(.title3.weight(.semibold))
                if let note { Text(note).font(.footnote).foregroundStyle(Palette.textSecondary) }
            }
            .multilineTextAlignment(.center)
            Spacer(minLength: 0)
        }
    }

    private func breathe() async {
        breathing = true
        while !Task.isCancelled {
            withAnimation(Motion.adjusted(Motion.breath, reduceMotion: reduceMotion)) { inhale.toggle() }
            try? await Task.sleep(for: .seconds(Motion.breathSeconds))
        }
    }
}

struct SleepLockCard: View {
    let model: BlockerModel
    @State private var bedtime = "23:00"
    @State private var wake = "07:00"
    @State private var level = SleepLevel.windDown
    @State private var editing = false

    var body: some View {
        let sleep = model.sleep
        BlockerTheme.card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    AppIcon.image("moon.stars.fill")
                        .font(.title3)
                        .foregroundStyle(Palette.purple)
                        .frame(width: 28)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(EngagementText.sleepTitle).font(.subheadline.weight(.semibold))
                        Text(sleep.enabled
                             ? EngagementText.sleepOnLine(BlockerText.time(sleep.bedtime), BlockerText.time(sleep.wake), EngagementText.hours(minutes: SleepRules.minutes(bedtime: sleep.bedtime, wake: sleep.wake)))
                             : EngagementText.sleepOffLine)
                            .font(.caption)
                            .foregroundStyle(Palette.textSecondary)
                    }
                    Spacer()
                }
                if model.nightIsLocked {
                    BlockerTheme.notice(EarlyStopText.nightLocked(BlockerText.time(sleep.wake)), systemImage: "lock.fill", color: Palette.purple)
                } else {
                    controls(sleep)
                }
            }
        }
        .onAppear {
            bedtime = model.sleep.bedtime
            wake = model.sleep.wake
            level = model.sleep.level
        }
        .onChange(of: model.sleep.level) { _, stored in level = stored }
    }

    private func settings(enabled: Bool, bedtime: String, wake: String, level: SleepLevel) -> SleepSettings {
        SleepSettings(enabled: enabled, bedtime: bedtime, wake: wake, blockId: model.sleep.blockId, level: level, unknownFields: model.sleep.unknownFields)
    }

    @ViewBuilder
    private func controls(_ sleep: SleepSettings) -> some View {
        if editing || !sleep.enabled {
            HStack(spacing: 10) {
                timePicker(EngagementText.bedtime, $bedtime)
                timePicker(EngagementText.wake, $wake)
            }
        }
        SleepLevelPicker(level: sleep.enabled ? sleep.level : level) { picked in
            if sleep.enabled {
                model.saveSleep(settings(enabled: true, bedtime: sleep.bedtime, wake: sleep.wake, level: picked), label: EngagementText.sleepLabel)
            } else {
                level = picked
            }
        }
        HStack(spacing: 10) {
            if sleep.enabled {
                Button {
                    model.saveSleep(settings(enabled: false, bedtime: sleep.bedtime, wake: sleep.wake, level: sleep.level), label: EngagementText.sleepLabel)
                    editing = false
                } label: {
                    Text(EngagementText.turnOff).font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 8)
                }
                .secondaryButtonStyle()
            }
            Button {
                if sleep.enabled, !editing {
                    editing = true
                    return
                }
                model.saveSleep(settings(enabled: true, bedtime: bedtime, wake: wake, level: sleep.enabled ? sleep.level : level), label: EngagementText.sleepLabel)
                if model.sleep.enabled, model.earlyStop == nil, model.alert == nil { Haptic.success() }
                editing = false
            } label: {
                Text(sleep.enabled ? (editing ? EngagementText.saveTimes : BlockerText.change) : EngagementText.turnOn)
                    .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 8)
                    .onAccentLabel()
            }
            .prominentButtonStyle(tint: Palette.purple)
            .buttonBorderShape(.roundedRectangle(radius: 12))
            .disabled(SleepRules.minutes(bedtime: bedtime, wake: wake) == 0 && (editing || !sleep.enabled))
        }
    }

    private func timePicker(_ label: String, _ time: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ItemsSectionLabel(text: label)
            DatePicker(
                "",
                selection: Binding(
                    get: {
                        let parts = time.wrappedValue.split(separator: ":").compactMap { Int($0) }
                        return Calendar.current.date(bySettingHour: parts.first ?? 23, minute: parts.count > 1 ? parts[1] : 0, second: 0, of: Date()) ?? Date()
                    },
                    set: { date in
                        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                        time.wrappedValue = String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
                    }
                ),
                displayedComponents: .hourAndMinute
            )
            .labelsHidden()
            .environment(\.locale, BlockerText.locale)
            .accessibilityLabel(label)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Palette.control))
    }
}

struct ScheduleTemplateRow: View {
    let template: ScheduleTemplate
    let action: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            AppIcon.image(EngagementText.templateIcon(template))
                .foregroundStyle(ItemsTheme.time)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(EngagementText.templateName(template)).font(.subheadline.weight(.semibold))
                Text(verbatim: "\(BlockerText.time(template.startTime)) - \(BlockerText.time(template.endTime)) \u{2022} \(EngagementText.days(template.days))")
                    .font(.caption)
                    .foregroundStyle(Palette.textSecondary)
            }
            Spacer()
            Button(action: action) {
                Text(EngagementText.add).font(.footnote.weight(.semibold)).padding(.horizontal, 6)
            }
            .secondaryButtonStyle()
            .accessibilityLabel(Text(verbatim: "\(EngagementText.add) \(EngagementText.templateName(template))"))
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.control.opacity(0.7)))
    }
}

struct ScheduleTemplateChips: View {
    let pick: (ScheduleTemplate) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ItemsSectionLabel(text: EngagementText.startFrom)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ScheduleTemplate.allCases, id: \.self) { template in
                        Button {
                            pick(template)
                        } label: {
                            Label(EngagementText.templateName(template), icon: EngagementText.templateIcon(template))
                                .font(.footnote.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(ItemsTheme.time.opacity(0.14)))
                                .foregroundStyle(ItemsTheme.time)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}
