import SwiftUI

// The engagement pack's screens (P3-14): the milestones page and its
// celebration, the streak forecast, the block statistics, the calendar lock,
// the waiting room's settings and room, the Blocker's sleep card and its
// schedule suggestions. Native copy throughout (no web layer had these):
// scripts/native-strings/engagement.json holds the other four languages.

// MARK: - Copy

public enum EngagementText {
    static let locale: Locale = TasksFormat.appLocale

    // Settings rows
    public static let sectionTitle = String(localized: "engage.section", defaultValue: "Progress and focus tools")
    public static let milestones = String(localized: "engage.milestones", defaultValue: "Milestones")
    public static func earnedOf(_ count: Int, _ total: Int) -> String {
        String(localized: "engage.milestones.earned", defaultValue: "\(count) of \(total) earned")
    }
    public static let blockStats = String(localized: "engage.stats", defaultValue: "Block statistics")
    public static func blockedThisWeek(_ count: Int) -> String {
        String(localized: "engage.stats.week_short", defaultValue: "Apps held back \(count) times this week")
    }
    public static let calendarLock = String(localized: "engage.calendar", defaultValue: "Calendar lock")
    public static let calendarOn = String(localized: "engage.calendar.on", defaultValue: "Locks apps during your events")
    public static let calendarOff = String(localized: "engage.calendar.off", defaultValue: "Off")
    public static let waitingRoom = String(localized: "engage.waiting", defaultValue: "Waiting room")
    public static func waitingOn(_ seconds: Int) -> String {
        String(localized: "engage.waiting.on", defaultValue: "\(seconds) seconds before a pass unlocks")
    }

    // Milestones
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
        }
    }

    public static func familyName(_ family: MilestoneKind.Family) -> String {
        switch family {
        case .start: return String(localized: "engage.f.start", defaultValue: "Getting started")
        case .streak: return String(localized: "engage.f.streak", defaultValue: "Streaks")
        case .tasks: return String(localized: "engage.f.tasks", defaultValue: "Tasks")
        case .routines: return String(localized: "engage.f.routines", defaultValue: "Routines")
        case .setup: return String(localized: "engage.f.setup", defaultValue: "Your setup")
        }
    }

    public static func earnedOn(_ date: String) -> String {
        String(localized: "engage.m.earned_on", defaultValue: "Earned \(date)")
    }
    public static let newMilestone = String(localized: "engage.celebrate.title", defaultValue: "Milestone reached")
    public static func newMilestones(_ count: Int) -> String {
        String(localized: "engage.celebrate.title_many", defaultValue: "\(count) milestones reached")
    }
    public static let keepGoing = String(localized: "engage.celebrate.keep_going", defaultValue: "Keep going")

    // Streak forecast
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

    // Block statistics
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
    public static let attemptsChart = String(localized: "engage.stats.chart", defaultValue: "Block screens shown each day")

    // Calendar lock
    public static let calendarIntro = String(localized: "engage.calendar.intro", defaultValue: "While an event in your calendar runs, the apps on your main list stay locked. Only the times of events are read; nothing leaves your device.")
    public static let calendarSwitch = String(localized: "engage.calendar.switch", defaultValue: "Lock during events")
    public static let calendarDenied = String(localized: "engage.calendar.denied", defaultValue: "Calendar access is off. Turn it on in iOS Settings to use the calendar lock.")
    public static let openSettings = String(localized: "engage.calendar.open_settings", defaultValue: "Open Settings")
    public static let calendarsHeader = String(localized: "engage.calendar.calendars", defaultValue: "Calendars to follow")
    public static let upcomingHeader = String(localized: "engage.calendar.upcoming", defaultValue: "Next locks")
    public static let noUpcoming = String(localized: "engage.calendar.none", defaultValue: "No timed events in the next two days.")
    public static let calendarFooter = String(localized: "engage.calendar.footer", defaultValue: "All-day and declined events are skipped. Short events lock for at least 15 minutes, an iOS minimum.")
    public static func window(_ start: String, _ end: String) -> String {
        String(localized: "engage.calendar.window", defaultValue: "\(start) to \(end)")
    }

    // Waiting room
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

    // Sleep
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

    // Templates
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

    // Formatting

    /// `YYYY-MM-DD` as "18 December" in the app's language.
    static func day(_ key: String) -> String {
        guard let date = date(key) else { return key }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate("MMMMd")
        return formatter.string(from: date)
    }

    /// `YYYY-MM-DD` as the short weekday ("Mon").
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

    /// An ISO timestamp as "Thu 14:30".
    static func moment(_ iso: String) -> String {
        guard let date = BlockerRules.date(fromISO: iso) else { return iso }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate("EEE jm")
        return formatter.string(from: date)
    }

    static func time(_ iso: String) -> String {
        guard let date = BlockerRules.date(fromISO: iso) else { return iso }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate("jm")
        return formatter.string(from: date)
    }

    /// Hours with at most one decimal, in the app's language.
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

// MARK: - Milestones

/// One milestone's badge: its icon in a ring that fills with progress.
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

/// Every milestone, by family, with the streak forecast on top.
public struct MilestonesPage: View {
    let model: EngagementModel

    public init(model: EngagementModel) { self.model = model }

    public var body: some View {
        let items = model.milestones
        Form {
            Section {
                StreakForecastCard(model: model)
            }
            ForEach([MilestoneKind.Family.start, .streak, .tasks, .routines, .setup], id: \.self) { family in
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
                } header: {
                    Text(EngagementText.familyName(family)).foregroundStyle(Palette.textSecondary)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.groupedPage)
        .navigationTitle(EngagementText.milestones)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The next streak length worth reaching, and the day it falls on.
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

/// The sheet over the app when a milestone is reached.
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
        let main = kinds.last ?? .dayOne
        VStack(spacing: 20) {
            Spacer(minLength: 12)
            ZStack {
                Circle().fill(Palette.streak.opacity(0.15)).frame(width: 150, height: 150)
                    .scaleEffect(shown ? 1 : 0.6)
                MilestoneBadge(item: MilestoneProgress(kind: main, earnedOn: "", progress: main.target), size: 104)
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
            Button(action: onClose) {
                Text(EngagementText.keepGoing).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .prominentButtonStyle()
            .tint(Palette.accent)
        }
        .padding(24)
        .presentationDetents([.medium, .large])
        .onAppear {
            shown = true
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }
}

public extension View {
    /// Shows the celebration when a milestone is reached.
    func milestoneCelebration(_ model: EngagementModel) -> some View {
        // Read here, in the caller's body, so the view follows the model.
        let showing = !model.celebration.isEmpty
        return sheet(isPresented: Binding(get: { showing }, set: { if !$0 { model.dismissCelebration() } })) {
            MilestoneCelebration(kinds: model.celebration) { model.dismissCelebration() }
        }
    }
}

// MARK: - Block statistics

public struct BlockStatsPage: View {
    let model: EngagementModel

    public init(model: EngagementModel) { self.model = model }

    public var body: some View {
        let stats = model.stats
        Form {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(EngagementText.thisWeek).font(.subheadline).foregroundStyle(Palette.textSecondary)
                    Text(stats.weekTotal, format: .number).font(.system(size: 44, weight: .bold, design: .rounded)).monospacedDigit()
                    Text(comparison(stats)).font(.footnote.weight(.semibold)).foregroundStyle(Palette.textSecondary)
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
                StatsBars(days: stats.week, today: model.today)
                    .frame(height: 150)
                    .padding(.vertical, 6)
                    .accessibilityLabel(EngagementText.attemptsChart)
                    .accessibilityValue(stats.week.map { "\(EngagementText.weekday($0.date)) \($0.count)" }.joined(separator: ", "))
                if stats.weekTotal == 0 {
                    Text(EngagementText.noAttempts).font(.footnote).foregroundStyle(Palette.textSecondary)
                }
            }
            Section {
                LabeledContent(EngagementText.last30) { Text(stats.monthTotal, format: .number).monospacedDigit().foregroundStyle(Palette.textSecondary) }
                if let busiest = stats.busiest {
                    LabeledContent(EngagementText.busiest) { Text(verbatim: "\(EngagementText.day(busiest.date)) (\(busiest.count))").foregroundStyle(Palette.textSecondary) }
                }
                LabeledContent(EngagementText.scheduled) { Text(EngagementText.perWeek(EngagementText.hours(minutes: stats.scheduledMinutesPerWeek))).foregroundStyle(Palette.textSecondary) }
            } footer: {
                Text(EngagementText.statsNote).foregroundStyle(Palette.textSecondary)
            }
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

/// Seven bars, today's in the accent colour.
struct StatsBars: View {
    let days: [BlockStats.Day]
    let today: String

    var body: some View {
        let top = max(1, days.map(\.count).max() ?? 1)
        HStack(alignment: .bottom, spacing: 10) {
            ForEach(days) { day in
                VStack(spacing: 6) {
                    Text(day.count, format: .number).font(.caption2.monospacedDigit()).foregroundStyle(Palette.textSecondary)
                    GeometryReader { proxy in
                        VStack {
                            Spacer(minLength: 0)
                            RoundedRectangle(cornerRadius: 6)
                                .fill(day.date == today ? Palette.accent : Palette.accent.opacity(0.35))
                                .frame(height: max(4, proxy.size.height * CGFloat(day.count) / CGFloat(top)))
                        }
                    }
                    Text(EngagementText.weekday(day.date)).font(.caption2).foregroundStyle(Palette.textSecondary)
                }
            }
        }
    }
}

// MARK: - Calendar lock

public struct CalendarLockPage: View {
    let model: EngagementModel

    public init(model: EngagementModel) { self.model = model }

    public var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(get: { model.calendar.enabled }, set: { value in Task { await model.setCalendarLock(value) } })) {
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
                Section {
                    ForEach(model.calendarList) { calendar in
                        Button {
                            model.toggleCalendar(calendar.id)
                        } label: {
                            HStack {
                                Circle()
                                    .fill(color(calendar))
                                    .frame(width: 12, height: 12)
                                    .accessibilityHidden(true)
                                Text(calendar.title).foregroundStyle(.primary)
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
                Section {
                    if model.calendar.windows.isEmpty {
                        Text(EngagementText.noUpcoming).foregroundStyle(Palette.textSecondary)
                    }
                    ForEach(model.calendar.windows, id: \.id) { window in
                        Label(EngagementText.window(EngagementText.moment(window.start), EngagementText.time(window.end)), icon: "lock.fill")
                    }
                } header: {
                    Text(EngagementText.upcomingHeader).foregroundStyle(Palette.textSecondary)
                } footer: {
                    Text(EngagementText.calendarFooter).foregroundStyle(Palette.textSecondary)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.groupedPage)
        .navigationTitle(EngagementText.calendarLock)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { model.refreshCalendar() }
    }

    private func color(_ calendar: CalendarInfo) -> Color {
        guard let rgb = calendar.rgb, rgb.count == 3 else { return Palette.muted }
        return Color(red: rgb[0], green: rgb[1], blue: rgb[2])
    }
}

// MARK: - The waiting room

public struct WaitingRoomPage: View {
    let model: EngagementModel

    public init(model: EngagementModel) { self.model = model }

    public var body: some View {
        Form {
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
        .scrollContentBackground(.hidden)
        .background(Palette.groupedPage)
        .navigationTitle(EngagementText.waitingRoom)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The pause itself: a breathing circle and a countdown; the pass is offered only once it is over.
public struct WaitingRoomView: View {
    let seconds: Int
    let finish: (_ unlock: Bool) -> Void
    @State private var left: Int
    @State private var inhale = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(seconds: Int, finish: @escaping (_ unlock: Bool) -> Void) {
        self.seconds = seconds
        self.finish = finish
        _left = State(initialValue: seconds)
    }

    public var body: some View {
        VStack(spacing: 24) {
            Text(EngagementText.roomTitle).font(.title.weight(.bold)).padding(.top, 24)
            ZStack {
                Circle().fill(Palette.sky.opacity(0.18))
                    .frame(width: 220, height: 220)
                    .scaleEffect(reduceMotion ? 1 : (inhale ? 1 : 0.62))
                Circle().fill(Palette.sky.opacity(0.35))
                    .frame(width: 140, height: 140)
                    .scaleEffect(reduceMotion ? 1 : (inhale ? 1.1 : 0.7))
                VStack(spacing: 4) {
                    Text(inhale ? EngagementText.breatheIn : EngagementText.breatheOut).font(.headline)
                    if left > 0 {
                        Text(left, format: .number).font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit()
                            .contentTransition(.numericText(countsDown: true))
                    }
                }
            }
            .frame(height: 240)
            Text(EngagementText.roomQuestion).font(.title3.weight(.semibold)).multilineTextAlignment(.center)
            Spacer()
            VStack(spacing: 12) {
                Button {
                    finish(false)
                } label: {
                    Text(EngagementText.notNow).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .prominentButtonStyle()
                .tint(Palette.accent)
                Button {
                    finish(true)
                } label: {
                    Text(left > 0 ? EngagementText.waitMore(left) : EngagementText.unlockNow)
                        .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .secondaryButtonStyle()
                .disabled(left > 0)
            }
        }
        .padding(24)
        .interactiveDismissDisabled()
        .task {
            // A light tap as the room opens, as the other app's waiting room gives (P3-18).
            Haptic.light()
            breathe()
            while left > 0 {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
                withAnimation { left -= 1 }
            }
        }
    }

    /// Four seconds in, four out, for as long as the room is open.
    private func breathe() {
        guard !reduceMotion else { inhale = true; return }
        withAnimation(.easeInOut(duration: 4).repeatForever(autoreverses: true)) { inhale = true }
    }
}

// MARK: - The Blocker's cards

/// The sleep lock: off, a line and Turn on; on, the night and its times.
struct SleepLockCard: View {
    let model: BlockerModel
    @State private var bedtime = "23:00"
    @State private var wake = "07:00"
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
                if editing || !sleep.enabled {
                    HStack(spacing: 10) {
                        timePicker(EngagementText.bedtime, $bedtime)
                        timePicker(EngagementText.wake, $wake)
                    }
                }
                HStack(spacing: 10) {
                    if sleep.enabled {
                        Button {
                            model.saveSleep(SleepSettings(enabled: false, bedtime: sleep.bedtime, wake: sleep.wake, blockId: sleep.blockId, unknownFields: sleep.unknownFields), label: EngagementText.sleepLabel)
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
                        model.saveSleep(SleepSettings(enabled: true, bedtime: bedtime, wake: wake, blockId: sleep.blockId, unknownFields: sleep.unknownFields), label: EngagementText.sleepLabel)
                        // Turning the sleep lock on succeeds with a buzz, as the other app's sleep block does (P3-18).
                        if model.sleep.enabled { Haptic.success() }
                        editing = false
                    } label: {
                        Text(sleep.enabled ? (editing ? EngagementText.saveTimes : BlockerText.change) : EngagementText.turnOn)
                            .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 8)
                    }
                    .prominentButtonStyle()
                    .buttonBorderShape(.roundedRectangle(radius: 12))
                    .tint(Palette.purple)
                    .disabled(SleepRules.minutes(bedtime: bedtime, wake: wake) == 0 && (editing || !sleep.enabled))
                }
            }
        }
        .onAppear {
            bedtime = model.sleep.bedtime
            wake = model.sleep.wake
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

/// Ready-made schedules: the form's starting points, or added in one tap.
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

/// The chips over the schedule form.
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
