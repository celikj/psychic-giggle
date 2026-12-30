import SwiftUI
import Observation

public enum StatsText {
    public static let locale: Locale = TasksFormat.appLocale

    static let backToToday = String(localized: "stats.calendar.back_to_today", defaultValue: "Back to today")
    static let today = String(localized: "stats.today", defaultValue: "Today")
    static func count(_ done: Int, _ total: Int) -> String {
        String(localized: "stats.calendar.count", defaultValue: "\(done) / \(total) tasks complete")
    }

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

    static let cellDone = String(localized: "stats.heatmap.done", defaultValue: "Done")
    static let cellFrozen = String(localized: "stats.heatmap.frozen", defaultValue: "Streak saved")

    static func chart(_ value: String) -> String {
        String(localized: "stats.weekly.chart", defaultValue: "Completions per day this week: \(value)")
    }
    static let doneThisWeek = String(localized: "stats.weekly.done", defaultValue: "Done this week")
    static let weeklyBestStreak = String(localized: "stats.weekly.best_streak", defaultValue: "Best streak")
    static let activeDays = String(localized: "stats.weekly.active_days", defaultValue: "Active days")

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

public enum StatsFormat {
    private static func calendar(_ locale: Locale) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        calendar.timeZone = .current
        return calendar
    }

    public static func monthYear(_ month: String, locale: Locale = StatsText.locale) -> String {
        guard let date = TasksFormat.date(ofLocalDay: month + "-01") else { return month }
        return date.formatted(Date.FormatStyle(locale: locale, calendar: calendar(locale), timeZone: .current).month(.wide).year())
    }

    public static func weekdayNames(locale: Locale = StatsText.locale) -> [String] {
        calendar(locale).weekdaySymbols
    }

    public static func weekdayLetters(locale: Locale = StatsText.locale) -> [String] {
        calendar(locale).veryShortWeekdaySymbols
    }

    public static func percent(_ value: Int, locale: Locale = StatsText.locale) -> String {
        TasksFormat.percent(value, locale: locale)
    }
}

enum StatsTheme {
    static let accent = Palette.accent
    static let amber = Palette.amber
    static let done = Palette.done
    static let card = Palette.surface
}

public struct StatsCalendarStrip: View {
    let today: String
    let selected: String
    let completed: Set<String>
    let withTasks: Set<String>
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
                        .tint(Palette.accentText)
                        .transition(.opacity.combined(with: .move(edge: .trailing)).orFadeIn(reduceMotion))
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
                    .fill(state.isSelected ? StatsTheme.accent : (state.isToday ? Palette.card : .clear))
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

    private func label(_ day: TasksFormat.StripDay, isToday: Bool) -> String {
        let date = TasksFormat.fullDate(day.date, locale: StatsText.locale)
        return isToday ? StatsText.today + ", " + date : date
    }

    private func numberColour(_ state: StatsRules.StripCell) -> AnyShapeStyle {
        if state.isSelected { return AnyShapeStyle(Palette.onAccent) }
        if state.isToday { return AnyShapeStyle(Palette.accentText) }
        return state.isFuture ? AnyShapeStyle(Palette.textSecondaryColor) : AnyShapeStyle(Color.primary)
    }

    private func dotColour(_ state: StatsRules.StripCell) -> Color {
        switch state.dot {
        case .done: return StatsTheme.done
        case .tasks: return state.isSelected ? Palette.onAccent.opacity(0.7) : Color.secondary.opacity(0.6)
        case .none: return .clear
        }
    }
}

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
                    RoundedRectangle(cornerRadius: 4).strokeBorder(Palette.sky, lineWidth: 1)
                    Text(verbatim: "❄").font(.caption2).foregroundStyle(Palette.sky)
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
        case .frozen: return Palette.sky.opacity(0.18)
        case .none: return Palette.mark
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

@Observable
@MainActor
public final class ItemStatsModel: Identifiable {
    public enum Kind: String {
        case daily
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
    public var showsUpsell: Bool { navigation.showUpsell && !isPremium }
    public var canGoNext: Bool { !StatsRules.isCurrentMonth(navigation.month, today: today) }
    public var icon: String { emoji.isEmpty ? "🎯" : emoji }

    public func previous() { navigation = StatsRules.navigate(navigation, .previous(isPremium: isPremium)) }
    public func next() { navigation = StatsRules.navigate(navigation, .next(today: today)) }
    public func dismissUpsell() { navigation = StatsRules.navigate(navigation, .dismissUpsell) }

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
            Divider()
            ScrollView {
                VStack(spacing: 24) {
                    monthBar
                    if model.showsUpsell {
                        upsell.transition(.move(edge: .bottom).combined(with: .opacity).orFadeIn(reduceMotion))
                    }
                    StatsMonthlyHeatmap(stats: stats)
                        .padding(16)
                        .background(CardSurface(radius: 12))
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
                AppIcon.image("xmark")
                    .font(.body.weight(.semibold))
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Palette.control))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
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
                AppIcon.image("chevron.left").frame(width: 44, height: 44)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Palette.control))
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
                AppIcon.image("chevron.right").frame(width: 44, height: 44)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Palette.control))
            }
            .buttonStyle(.plain)
            .disabled(!model.canGoNext)
            .opacity(model.canGoNext ? 1 : 0.3)
            .accessibilityLabel(StatsText.next)
        }
    }

    private var upsell: some View {
        HStack(alignment: .top, spacing: 12) {
            AppIcon.image("sparkles")
                .foregroundStyle(StatsTheme.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(StatsText.upsellTitle).font(.subheadline.weight(.semibold))
                Text(StatsText.upsellBody).font(.caption).foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button { model.seePremium() } label: {
                    Text(StatsText.seePremium).reachOutset()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Palette.accentText)
                .padding(.top, 4)
            }
            Spacer(minLength: 0)
            Button { model.dismissUpsell() } label: {
                AppIcon.image("xmark").font(.caption2.weight(.semibold)).foregroundStyle(Palette.textSecondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                    .padding(-8)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(StatsText.dismissUpsell)
        }
        .padding(14)
        .background(CardSurface(radius: 12))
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
                AppIcon.image(icon).foregroundStyle(tint)
            }
            Text(value).font(detail == nil ? .title3.weight(.bold) : .title.weight(.bold))
            if let detail {
                Text(detail).font(.caption).foregroundStyle(Palette.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(CardSurface(radius: 12))
        .accessibilityElement(children: .combine)
    }
}

public struct StatsWeeklyCard: View {
    let weekly: StatsRules.Weekly
    let today: String
    let insight: StatsRules.Insight?

    public init(weekly: StatsRules.Weekly, today: String, insight: StatsRules.Insight? = nil) {
        self.weekly = weekly
        self.today = today
        self.insight = insight
    }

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

    public static func spoken(_ weekly: StatsRules.Weekly, insight: StatsRules.Insight?) -> String {
        let parts: [String?] = [
            StatsText.chart(weekly.days.map { String($0.total) }.joined(separator: ", ")),
            "\(StatsText.doneThisWeek): \(weekly.totalCompletions)",
            "\(StatsText.weeklyBestStreak): \(weekly.bestStreak)",
            "\(StatsText.activeDays): \(weekly.activeDays)/7",
            insight.map { text($0) },
        ]
        return parts.compactMap { $0 }.joined(separator: ". ")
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
            Divider()
            HStack {
                figure(icon: "checkmark.circle.fill", tint: StatsTheme.done, value: Text(String(weekly.totalCompletions)), label: StatsText.doneThisWeek)
                figure(icon: "flame.fill", tint: .orange, value: Text(String(weekly.bestStreak)), label: StatsText.weeklyBestStreak)
                figure(icon: "calendar", tint: .cyan,
                       value: Text(String(weekly.activeDays)) + Text(verbatim: "/7").font(.caption.weight(.semibold)).foregroundStyle(Palette.textSecondary),
                       label: StatsText.activeDays)
            }
            if let insight {
                Divider()
                Label {
                    Text(Self.text(insight))
                        .font(.footnote)
                        .foregroundStyle(Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    AppIcon.image(Self.icon(insight)).foregroundStyle(StatsTheme.accent)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(16)
        .background(CardSurface(radius: 20))
    }

    private func weekday(_ date: String) -> Int? {
        ItemRules.dayNumber(date).map(ItemRules.weekday)
    }

    private func bar(_ day: StatsRules.WeekDay, tallest: Int, letter: String) -> some View {
        let isToday = day.date == today
        return VStack(spacing: 6) {
            if day.total > 0 {
                Text(String(day.total))
                    .font(.system(size: 11, weight: .bold))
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
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isToday ? AnyShapeStyle(Palette.accentText) : AnyShapeStyle(Palette.textSecondaryColor))
        }
        .frame(maxWidth: .infinity)
    }

    private func fill(_ total: Int, isToday: Bool) -> AnyShapeStyle {
        if total == 0 { return AnyShapeStyle(Palette.mark) }
        if isToday { return AnyShapeStyle(StatsTheme.accent) }
        return AnyShapeStyle(StatsTheme.accent.opacity(0.45))
    }

    private func figure(icon: String, tint: Color, value: Text, label: String) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 4) {
                AppIcon.image(icon).font(.caption).foregroundStyle(tint)
                value.font(.headline.weight(.bold))
            }
            Text(label).font(.system(size: 11, weight: .medium)).foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
