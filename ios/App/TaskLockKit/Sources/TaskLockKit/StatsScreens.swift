import SwiftUI
import Observation

// The native stats (roadmap P3-03, docs/research/native-stats-plan.md): the
// calendar strip (CalendarStrip.tsx), the monthly heatmap
// (MonthlyCalendarHeatmap.tsx), the item stats sheet (ItemStatsModal.tsx) and
// the weekly card (SettingsView.tsx's WeeklyStatsCard). Formatting, layout and
// animation only: every decision is `StatsRules`', and nothing here writes.
// In the kit, not the App target, so it needs no project file entry; it
// imports SwiftUI and Observation and nothing of Capacitor or Screen Time.
//
// The copy is P2-07's String Catalog, in the App's bundle (`Bundle.main`, which
// a localized string reads when no bundle is named): the English is the web
// layer's text, verbatim, and the other languages are the web layer's
// translations; scripts/sync-native-strings.mjs holds the catalog to both
// (scripts/native-strings/stats.json).

// MARK: - Copy

/// The stats' copy, by catalog key. A `\(name)` in an English text is the web layer's `{name}`.
public enum StatsText {
    /// The locale of the app's strings (`TasksFormat.appLocale`): dates and numbers in the language of the text around them.
    public static let locale: Locale = TasksFormat.appLocale

    // The calendar strip
    static let backToToday = String(localized: "stats.calendar.back_to_today", defaultValue: "Back to today")
    static let today = String(localized: "stats.today", defaultValue: "Today")
    static func count(_ done: Int, _ total: Int) -> String {
        String(localized: "stats.calendar.count", defaultValue: "\(done) / \(total) tasks complete")
    }

    // The item stats sheet
    static let subtitle = String(localized: "stats.item.subtitle", defaultValue: "Detailed Statistics")
    static let close = String(localized: "stats.item.close", defaultValue: "Close statistics")
    static let previous = String(localized: "stats.item.previous", defaultValue: "Previous month")
    static let previousPremium = String(localized: "stats.item.previous_premium", defaultValue: "Previous month (Premium)")
    static let next = String(localized: "stats.item.next", defaultValue: "Next month")
    static let upsellTitle = String(localized: "stats.upsell.title", defaultValue: "Past months are part of Premium")
    static let upsellBody = String(localized: "stats.upsell.body", defaultValue: "This month's stats are always free. Premium lets you browse every month.")
    static let seePremium = String(localized: "stats.upsell.see_premium", defaultValue: "See Premium")
    static let dismissUpsell = String(localized: "stats.upsell.dismiss", defaultValue: "Dismiss Premium note")
    static let completion = String(localized: "stats.item.completion", defaultValue: "Completion")
    static func ofDays(_ totalCompleted: Int, _ totalDue: Int) -> String {
        String(localized: "stats.item.of_days", defaultValue: "\(totalCompleted) of \(totalDue) days")
    }
    static let bestStreak = String(localized: "stats.item.best_streak", defaultValue: "Best Streak")
    static let inThisMonth = String(localized: "stats.item.in_this_month", defaultValue: "In this month")
    static let bestWeekday = String(localized: "stats.item.best_weekday", defaultValue: "Best Weekday")

    // The heatmap's cells, for VoiceOver
    static let cellDone = String(localized: "stats.heatmap.done", defaultValue: "Done")
    static let cellFrozen = String(localized: "stats.heatmap.frozen", defaultValue: "Streak saved")

    // The weekly card
    static func chart(_ value: String) -> String {
        String(localized: "stats.weekly.chart", defaultValue: "Completions per day this week: \(value)")
    }
    static let doneThisWeek = String(localized: "stats.weekly.done", defaultValue: "Done this week")
    static let weeklyBestStreak = String(localized: "stats.weekly.best_streak", defaultValue: "Best streak")
    static let activeDays = String(localized: "stats.weekly.active_days", defaultValue: "Active days")

    // The weekly insight
    static func insightMore(_ thisWeek: Int, _ lastWeek: Int) -> String {
        String(localized: "stats.insight.more", defaultValue: "\(thisWeek) done this week, up from \(lastWeek) the week before.")
    }
    static func insightFewer(_ thisWeek: Int, _ lastWeek: Int) -> String {
        String(localized: "stats.insight.fewer", defaultValue: "\(thisWeek) done this week, \(lastWeek) the week before. One more today closes the gap.")
    }
    static func insightBestDay(_ weekday: String, _ total: Int) -> String {
        String(localized: "stats.insight.best_day", defaultValue: "Your best day this week: \(weekday), with \(total) done.")
    }
    static let insightFreshStart = String(localized: "stats.insight.fresh_start", defaultValue: "Nothing done in the last 7 days. Finish one thing today to start a new week.")
}

// MARK: - Formatting

/// The stats' dates and weekday names, as the web layer's `toLocaleDateString` and `weekdayLabels` give them.
public enum StatsFormat {
    private static func calendar(_ locale: Locale) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        calendar.timeZone = .current
        return calendar
    }

    /// The sheet's month: "July 2026" (`month: 'long', year: 'numeric'`).
    public static func monthYear(_ month: String, locale: Locale = StatsText.locale) -> String {
        guard let date = TasksFormat.date(ofLocalDay: month + "-01") else { return month }
        return date.formatted(Date.FormatStyle(locale: locale, calendar: calendar(locale), timeZone: .current).month(.wide).year())
    }

    /// The weekdays' long names, Sunday first (`weekdayLabels('long')`).
    public static func weekdayNames(locale: Locale = StatsText.locale) -> [String] {
        calendar(locale).weekdaySymbols
    }

    /// The weekdays' narrow names, Sunday first (`weekdayLabels('narrow')`).
    public static func weekdayLetters(locale: Locale = StatsText.locale) -> [String] {
        calendar(locale).veryShortWeekdaySymbols
    }

    /// A whole percentage as `formatPercent` writes it.
    public static func percent(_ value: Int, locale: Locale = StatsText.locale) -> String {
        TasksFormat.percent(value, locale: locale)
    }
}

/// The stats' colours, from the one palette (P3-10): the web layer's accent orange and done green.
enum StatsTheme {
    static let accent = Palette.accent
    static let amber = Palette.amber
    static let done = Palette.done
    static let card = Palette.surface
}

// MARK: - The calendar strip

/// The Tasks tab's strip of days: the week before and the two weeks after today (CalendarStrip.tsx).
public struct StatsCalendarStrip: View {
    let today: String
    let selected: String
    let completed: Set<String>
    let withTasks: Set<String>
    /// A day's to-dos, done and in all, for VoiceOver; nil for a day without any.
    let summary: (String) -> (done: Int, total: Int)?
    let onSelect: (String) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(today: String, selected: String, completed: Set<String>, withTasks: Set<String>, summary: @escaping (String) -> (done: Int, total: Int)?, onSelect: @escaping (String) -> Void) {
        self.today = today
        self.selected = selected
        self.completed = completed
        self.withTasks = withTasks
        self.summary = summary
        self.onSelect = onSelect
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(TasksFormat.monthLabel(of: selected, today: today, locale: StatsText.locale))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.textSecondary)
                    .padding(.leading, 4)
                Spacer()
                if selected != today {
                    Button(StatsText.backToToday) { onSelect(today) }
                        .secondaryButtonStyle()
                        .buttonBorderShape(.capsule)
                        .controlSize(.small)
                        .font(.caption.weight(.semibold))
                        .tint(StatsTheme.accent)
                        .transition(.opacity.combined(with: .move(edge: .trailing)))
                }
            }
            .padding(.trailing, 4)
            .frame(minHeight: 28)
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 6) {
                        ForEach(TasksFormat.stripDays(today: today, locale: StatsText.locale)) { day in
                            cell(day).id(day.date)
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                }
                // The cells at the edges fade, so a half-visible day reads as "more to scroll".
                .mask {
                    LinearGradient(stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: 0.04),
                        .init(color: .black, location: 0.96),
                        .init(color: .clear, location: 1),
                    ], startPoint: .leading, endPoint: .trailing)
                }
                .onAppear { centre(proxy, animated: false) }
                .onChange(of: selected) { _, _ in centre(proxy, animated: true) }
            }
        }
    }

    private func centre(_ proxy: ScrollViewProxy, animated: Bool) {
        if animated {
            withAnimation(Motion.adjusted(Motion.scroll, reduceMotion: reduceMotion)) { proxy.scrollTo(selected, anchor: .center) }
        } else {
            // A jump on the first layout: an animated first centring makes the whole strip slide on open.
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { proxy.scrollTo(selected, anchor: .center) }
        }
    }

    private func cell(_ day: TasksFormat.StripDay) -> some View {
        let state = StatsRules.stripCell(date: day.date, selected: selected, today: today, completed: completed, withTasks: withTasks)
        let counts = summary(day.date)
        return Button {
            onSelect(day.date)
        } label: {
            VStack(spacing: 4) {
                Text(day.weekday)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(state.isSelected ? AnyShapeStyle(Palette.onAccent.opacity(0.7)) : AnyShapeStyle(Palette.textSecondaryColor))
                Text(String(day.dayNumber))
                    .font(.body.weight(.bold))
                    .foregroundStyle(numberColour(state))
                Circle()
                    .fill(dotColour(state))
                    .frame(width: 6, height: 6)
                    .accessibilityHidden(true)
            }
            .frame(width: 44)
            .padding(.vertical, 10)
            .background {
                RoundedRectangle(cornerRadius: 14)
                    .fill(state.isSelected ? StatsTheme.accent : (state.isToday ? Color(.tertiarySystemFill) : .clear))
            }
            .overlay {
                if state.isToday && !state.isSelected {
                    RoundedRectangle(cornerRadius: 14).strokeBorder(Color.primary.opacity(0.2), lineWidth: 1)
                }
            }
            .scaleEffect(state.isSelected ? 1.05 : 1)
            .animation(Motion.adjusted(.easeOut(duration: Motion.settleSeconds), reduceMotion: reduceMotion), value: state.isSelected)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label(day, isToday: state.isToday))
        .accessibilityAddTraits(state.isSelected ? [.isSelected] : [])
        .accessibilityValue(counts.map { Text(StatsText.count($0.done, $0.total)) } ?? Text(verbatim: ""))
    }

    /// The full date, as the web strip's `aria-label`; today's is said to be today.
    private func label(_ day: TasksFormat.StripDay, isToday: Bool) -> String {
        let date = TasksFormat.fullDate(day.date, locale: StatsText.locale)
        return isToday ? StatsText.today + ", " + date : date
    }

    private func numberColour(_ state: StatsRules.StripCell) -> AnyShapeStyle {
        if state.isSelected { return AnyShapeStyle(Palette.onAccent) }
        if state.isToday { return AnyShapeStyle(Palette.accentText) }
        return state.isFuture ? AnyShapeStyle(Palette.textSecondaryColor) : AnyShapeStyle(Color.primary)
    }

    /// Done, then has to-dos, then nothing: days with work stay findable at a glance.
    private func dotColour(_ state: StatsRules.StripCell) -> Color {
        switch state.dot {
        case .done: return StatsTheme.done
        case .tasks: return state.isSelected ? Palette.onAccent.opacity(0.7) : Color.secondary.opacity(0.6)
        case .none: return .clear
        }
    }
}

// MARK: - The monthly heatmap

/// One month of an item, a square per day under its weekday (MonthlyCalendarHeatmap.tsx).
public struct StatsMonthlyHeatmap: View {
    let stats: StatsRules.MonthStats

    public init(stats: StatsRules.MonthStats) {
        self.stats = stats
    }

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    public var body: some View {
        let heatmap = StatsRules.heatmap(stats)
        VStack(spacing: 8) {
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Array(StatsFormat.weekdayLetters().enumerated()), id: \.offset) { _, letter in
                    Text(letter)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Palette.textSecondary)
                        .textCase(.uppercase)
                }
            }
            .accessibilityHidden(true)
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(0..<heatmap.leading, id: \.self) { _ in
                    Color.clear.aspectRatio(1, contentMode: .fit)
                        .accessibilityHidden(true)
                }
                ForEach(heatmap.days) { day in
                    cell(day)
                }
            }
        }
    }

    private func cell(_ day: StatsRules.HeatmapDay) -> some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(fill(day.state))
            .overlay {
                if day.state == .frozen {
                    RoundedRectangle(cornerRadius: 4).strokeBorder(StatsTheme.accent.opacity(0.5), lineWidth: 1)
                    Text(verbatim: "❄").font(.caption2).foregroundStyle(Palette.onAccent.opacity(0.8))
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .accessibilityElement()
            .accessibilityLabel(TasksFormat.fullDate(day.date, locale: StatsText.locale))
            .accessibilityValue(value(day.state))
    }

    private func fill(_ state: StatsRules.CellState) -> Color {
        switch state {
        case .done: return StatsTheme.accent
        case .frozen: return StatsTheme.accent.opacity(0.4)
        case .none: return Color.primary.opacity(0.06)
        }
    }

    private func value(_ state: StatsRules.CellState) -> String {
        switch state {
        case .done: return StatsText.cellDone
        case .frozen: return StatsText.cellFrozen
        case .none: return ""
        }
    }
}

// MARK: - The item stats sheet

/// The item stats sheet's state: the item as its row showed it when the sheet
/// opened, the month shown and the past-months note. `today` is kept current
/// by the tab, as the web sheet's prop is; `isPremium` is read again when a
/// paywall opened from the sheet closes.
@Observable
@MainActor
public final class ItemStatsModel: Identifiable {
    public enum Kind: String {
        case daily, habit
    }

    public let kind: Kind
    public let title: String
    public let emoji: String
    let targetDays: [Int]
    let completed: [String]?
    let frozen: [String]?
    public var today: String
    public var isPremium: Bool
    public private(set) var navigation: StatsRules.Navigation

    @ObservationIgnored private let paywall: (any ItemsPaywall)?
    @ObservationIgnored private let throttle: TasksPaywallThrottle
    @ObservationIgnored private let premiumNow: @MainActor () -> Bool
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private var paywallOpen = false

    public convenience init(daily: Daily, today: String, isPremium: Bool, paywall: (any ItemsPaywall)? = nil, throttle: TasksPaywallThrottle? = nil, premiumNow: (@MainActor () -> Bool)? = nil, now: @escaping @Sendable () -> Date = { Date() }) {
        self.init(kind: .daily, title: daily.title, emoji: daily.emoji, targetDays: daily.targetDays, completed: daily.completedDates, frozen: daily.frozenDates, today: today, isPremium: isPremium, paywall: paywall, throttle: throttle, premiumNow: premiumNow, now: now)
    }

    public convenience init(habit: Habit, today: String, isPremium: Bool, paywall: (any ItemsPaywall)? = nil, throttle: TasksPaywallThrottle? = nil, premiumNow: (@MainActor () -> Bool)? = nil, now: @escaping @Sendable () -> Date = { Date() }) {
        self.init(kind: .habit, title: habit.title, emoji: habit.emoji, targetDays: habit.targetDays, completed: habit.completedDates, frozen: habit.frozenDates, today: today, isPremium: isPremium, paywall: paywall, throttle: throttle, premiumNow: premiumNow, now: now)
    }

    init(kind: Kind, title: String, emoji: String, targetDays: [Int], completed: [String]?, frozen: [String]?, today: String, isPremium: Bool, paywall: (any ItemsPaywall)?, throttle: TasksPaywallThrottle?, premiumNow: (@MainActor () -> Bool)?, now: @escaping @Sendable () -> Date) {
        self.kind = kind
        self.title = title
        self.emoji = emoji
        self.targetDays = targetDays
        self.completed = completed
        self.frozen = frozen
        self.today = today
        self.isPremium = isPremium
        self.paywall = paywall
        self.throttle = throttle ?? TasksPaywallThrottle()
        self.premiumNow = premiumNow ?? { isPremium }
        self.now = now
        navigation = .opening(today: today)
    }

    public var month: String { navigation.month }
    public var stats: StatsRules.MonthStats {
        StatsRules.itemMonth(targetDays: targetDays, completed: completed, frozen: frozen, month: navigation.month)
    }
    /// The note shows only to a free user who asked for a past month.
    public var showsUpsell: Bool { navigation.showUpsell && !isPremium }
    public var canGoNext: Bool { !StatsRules.isCurrentMonth(navigation.month, today: today) }
    /// The emoji, or "🎯" for an item without one.
    public var icon: String { emoji.isEmpty ? "🎯" : emoji }

    public func previous() { navigation = StatsRules.navigate(navigation, .previous(isPremium: isPremium)) }
    public func next() { navigation = StatsRules.navigate(navigation, .next(today: today)) }
    public func dismissUpsell() { navigation = StatsRules.navigate(navigation, .dismissUpsell) }

    /// "See Premium": the paywall with `source: stats`, `trigger: user` and this item's type, through the session's throttle (a deliberate tap is never held back, and the view is counted). The sheet stays under it. A close without buying starts the source's repeat window, as `usePaywall` does; whichever way it ends, Premium is read again, so a purchase opens the past months at once.
    public func seePremium() {
        guard !paywallOpen, let paywall else { return }
        guard case let .open(throttled, sessionViews) = throttle.request(.stats, trigger: .user, now: now().timeIntervalSince1970 * 1000) else { return }
        paywallOpen = true
        paywall.presentStatsPaywall(itemType: kind.rawValue, throttled: throttled, sessionViews: sessionViews) { [weak self] outcome in
            guard let self else { return }
            self.paywallOpen = false
            self.isPremium = self.premiumNow()
            if case .dismissed? = outcome {
                self.throttle.dismissed(.stats, now: self.now().timeIntervalSince1970 * 1000)
            }
        }
    }
}

/// An item's month: navigation, the soft upsell, the heatmap and three tiles (ItemStatsModal.tsx). Presented as a sheet by the Dailies and Habits tabs.
public struct ItemStatsSheet: View {
    let model: ItemStatsModel
    let onClose: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(model: ItemStatsModel, onClose: @escaping () -> Void) {
        self.model = model
        self.onClose = onClose
    }

    public var body: some View {
        let stats = model.stats
        VStack(spacing: 0) {
            header
            Divider().opacity(0.4)
            ScrollView {
                VStack(spacing: 24) {
                    monthBar
                    if model.showsUpsell {
                        upsell.transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    StatsMonthlyHeatmap(stats: stats)
                        .padding(16)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(StatsTheme.card))
                    tiles(stats)
                }
                .padding(24)
                .animation(Motion.adjusted(.easeOut(duration: Motion.settleSeconds), reduceMotion: reduceMotion), value: model.showsUpsell)
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text(verbatim: model.icon).font(.title2)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: model.title)
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .accessibilityAddTraits(.isHeader)
                Text(StatsText.subtitle)
                    .font(.caption)
                    .foregroundStyle(Palette.textSecondary)
            }
            Spacer(minLength: 8)
            Button { onClose() } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color(.tertiarySystemFill)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(StatsText.close)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    private var monthBar: some View {
        HStack {
            Button {
                Haptic.selection()
                model.previous()
            } label: {
                Image(systemName: "chevron.left").frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(.tertiarySystemFill)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(model.isPremium ? StatsText.previous : StatsText.previousPremium)
            Spacer()
            Text(StatsFormat.monthYear(model.month))
                .font(.subheadline.weight(.bold))
                .accessibilityAddTraits(.updatesFrequently)
            Spacer()
            Button {
                Haptic.selection()
                model.next()
            } label: {
                Image(systemName: "chevron.right").frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(.tertiarySystemFill)))
            }
            .buttonStyle(.plain)
            .disabled(!model.canGoNext)
            .opacity(model.canGoNext ? 1 : 0.3)
            .accessibilityLabel(StatsText.next)
        }
    }

    /// Informs, never blocks: this month's stats stay right below it.
    private var upsell: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "sparkles")
                .foregroundStyle(StatsTheme.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(StatsText.upsellTitle).font(.subheadline.weight(.semibold))
                Text(StatsText.upsellBody).font(.caption).foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button(StatsText.seePremium) { model.seePremium() }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Palette.accentText)
                    .padding(.top, 4)
            }
            Spacer(minLength: 0)
            Button { model.dismissUpsell() } label: {
                Image(systemName: "xmark").font(.caption2.weight(.semibold)).foregroundStyle(Palette.textSecondary)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(StatsText.dismissUpsell)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(StatsTheme.card))
    }

    private func tiles(_ stats: StatsRules.MonthStats) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                tile(icon: "target", tint: .orange, title: StatsText.completion,
                     value: StatsFormat.percent(StatsRules.percent(completed: stats.totalCompleted, due: stats.totalDue)),
                     detail: StatsText.ofDays(stats.totalCompleted, stats.totalDue))
                tile(icon: "flame.fill", tint: .red, title: StatsText.bestStreak,
                     value: String(stats.bestStreak), detail: StatsText.inThisMonth)
            }
            tile(icon: "trophy.fill", tint: .yellow, title: StatsText.bestWeekday,
                 value: StatsFormat.weekdayNames()[stats.bestWeekday], detail: nil)
        }
    }

    private func tile(icon: String, tint: Color, title: String, value: String, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label {
                Text(title).font(.footnote.weight(.semibold)).foregroundStyle(Palette.textSecondary)
            } icon: {
                Image(systemName: icon).foregroundStyle(tint)
            }
            Text(value).font(detail == nil ? .title3.weight(.bold) : .title.weight(.bold))
            if let detail {
                Text(detail).font(.caption).foregroundStyle(Palette.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(StatsTheme.card))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - The weekly card

/// The last seven days' completions and three numbers (SettingsView.tsx's WeeklyStatsCard). For the native Settings tab (P3-06).
public struct StatsWeeklyCard: View {
    let weekly: StatsRules.Weekly
    let today: String
    /// The sentence under the numbers; none when nil.
    let insight: StatsRules.Insight?

    public init(weekly: StatsRules.Weekly, today: String, insight: StatsRules.Insight? = nil) {
        self.weekly = weekly
        self.today = today
        self.insight = insight
    }

    /// The insight's sentence, in the app's language.
    static func text(_ insight: StatsRules.Insight) -> String {
        switch insight {
        case let .moreThanLastWeek(thisWeek, lastWeek): return StatsText.insightMore(thisWeek, lastWeek)
        case let .fewerThanLastWeek(thisWeek, lastWeek): return StatsText.insightFewer(thisWeek, lastWeek)
        case let .bestDay(weekday, total):
            let names = StatsFormat.weekdayNames()
            return StatsText.insightBestDay(names.indices.contains(weekday) ? names[weekday] : "", total)
        case .freshStart: return StatsText.insightFreshStart
        }
    }

    private static func icon(_ insight: StatsRules.Insight) -> String {
        switch insight {
        case .moreThanLastWeek: return "arrow.up.right.circle.fill"
        case .fewerThanLastWeek: return "arrow.down.right.circle.fill"
        case .bestDay: return "star.circle.fill"
        case .freshStart: return "sparkles"
        }
    }

    public var body: some View {
        let tallest = max(1, weekly.days.map(\.total).max() ?? 0)
        let letters = StatsFormat.weekdayLetters()
        VStack(spacing: 16) {
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(weekly.days, id: \.date) { day in
                    bar(day, tallest: tallest, letter: weekday(day.date).map { letters[$0] } ?? "")
                }
            }
            .frame(height: 96)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(StatsText.chart(weekly.days.map { String($0.total) }.joined(separator: ", ")))
            Divider().opacity(0.4)
            HStack {
                figure(icon: "checkmark.circle.fill", tint: StatsTheme.done, value: Text(String(weekly.totalCompletions)), label: StatsText.doneThisWeek)
                figure(icon: "flame.fill", tint: .orange, value: Text(String(weekly.bestStreak)), label: StatsText.weeklyBestStreak)
                figure(icon: "calendar", tint: .cyan,
                       value: Text(String(weekly.activeDays)) + Text(verbatim: "/7").font(.caption.weight(.semibold)).foregroundColor(.secondary),
                       label: StatsText.activeDays)
            }
            if let insight {
                Divider().opacity(0.4)
                Label {
                    Text(Self.text(insight))
                        .font(.footnote)
                        .foregroundStyle(Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: Self.icon(insight)).foregroundStyle(StatsTheme.accent)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(StatsTheme.card))
    }

    private func weekday(_ date: String) -> Int? {
        ItemRules.dayNumber(date).map(ItemRules.weekday)
    }

    private func bar(_ day: StatsRules.WeekDay, tallest: Int, letter: String) -> some View {
        let isToday = day.date == today
        return VStack(spacing: 6) {
            if day.total > 0 {
                Text(String(day.total))
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(isToday ? AnyShapeStyle(Palette.accentText) : AnyShapeStyle(Palette.textSecondaryColor))
            }
            GeometryReader { geo in
                VStack {
                    Spacer(minLength: 0)
                    RoundedRectangle(cornerRadius: 6)
                        .fill(fill(day.total, isToday: isToday))
                        .frame(height: StatsRules.barHeightPercent(total: day.total, max: tallest).map { geo.size.height * $0 / 100 } ?? 3)
                }
            }
            Text(letter)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(isToday ? AnyShapeStyle(Palette.accentText) : AnyShapeStyle(Palette.textSecondaryColor))
        }
        .frame(maxWidth: .infinity)
    }

    private func fill(_ total: Int, isToday: Bool) -> AnyShapeStyle {
        if total == 0 { return AnyShapeStyle(Color.primary.opacity(0.08)) }
        if isToday { return AnyShapeStyle(StatsTheme.accent) }
        return AnyShapeStyle(StatsTheme.accent.opacity(0.45))
    }

    private func figure(icon: String, tint: Color, value: Text, label: String) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.caption).foregroundStyle(tint)
                value.font(.headline.weight(.bold))
            }
            Text(label).font(.system(size: 10, weight: .medium)).foregroundStyle(Palette.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
