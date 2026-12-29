import Charts
import DeviceActivity
import FamilyControls
import ManagedSettings
import SwiftUI

enum ReportColor {
    static let page = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0x12 / 255, green: 0x10 / 255, blue: 0x0F / 255, alpha: 1)
            : UIColor(red: 0xE8 / 255, green: 0xE5 / 255, blue: 0xE3 / 255, alpha: 1)
    })
    static let card = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0x21 / 255, green: 0x1D / 255, blue: 0x1C / 255, alpha: 1)
            : .white
    })
    static let accent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0xFF / 255, green: 0x6B / 255, blue: 0x7D / 255, alpha: 1)
            : UIColor(red: 0xD4 / 255, green: 0x21 / 255, blue: 0x3D / 255, alpha: 1)
    })
    static let calm = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0x8F / 255, green: 0x85 / 255, blue: 0x7F / 255, alpha: 1)
            : UIColor(red: 0x8A / 255, green: 0x7F / 255, blue: 0x7B / 255, alpha: 1)
    })
    static let mark = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0x3A / 255, green: 0x33 / 255, blue: 0x32 / 255, alpha: 1)
            : UIColor(red: 0xCA / 255, green: 0xC4 / 255, blue: 0xC1 / 255, alpha: 1)
    })
    static let secondary = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0xBD / 255, green: 0xB0 / 255, blue: 0xAB / 255, alpha: 1)
            : UIColor(red: 0x5E / 255, green: 0x53 / 255, blue: 0x55 / 255, alpha: 1)
    })
}

struct LockedChoice {
    let apps: Set<ApplicationToken>
    let categories: Set<ActivityCategoryToken>

    static func load() -> LockedChoice? {
        guard let data = TaskLockShared.defaults?.data(forKey: TaskLockShared.selectionKey),
              let chosen = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data),
              !chosen.applicationTokens.isEmpty || !chosen.categoryTokens.isEmpty else { return nil }
        return LockedChoice(apps: chosen.applicationTokens, categories: chosen.categoryTokens)
    }

    func holds(_ app: ApplicationToken?, in category: ActivityCategoryToken?) -> Bool {
        app.map(apps.contains) == true || category.map(categories.contains) == true
    }
}

struct UsageSummary {
    struct App: Identifiable {
        let id: String
        let token: ApplicationToken?
        let name: String
        var duration: TimeInterval
        var pickups: Int
        var notifications: Int
        var isLocked = false
    }

    struct Bucket: Identifiable {
        var id: Date { start }
        let start: Date
        var duration: TimeInterval
    }

    var total: TimeInterval = 0
    var pickups = 0
    var notifications = 0
    var buckets: [Bucket] = []
    var apps: [App] = []
    var appsToday: [App] = []
    var knowsLocks = false

    var dailyAverage: TimeInterval {
        buckets.isEmpty ? total : total / Double(buckets.count)
    }

    struct Builder {
        private var result = UsageSummary()
        private var byKey: [String: App] = [:]
        private var todayByKey: [String: App] = [:]
        private let locked: LockedChoice?

        init(locked: LockedChoice?) {
            self.locked = locked
        }
        private var buckets: [Date: TimeInterval] = [:]

        mutating func add(segment: DateInterval, duration: TimeInterval, pickupsWithoutApp: Int) {
            result.total += duration
            result.pickups += pickupsWithoutApp
            buckets[segment.start, default: 0] += duration
        }

        mutating func add(app activity: DeviceActivityData.ApplicationActivity, category: ActivityCategoryToken?, today: Bool) {
            let application = activity.application
            let name = application.localizedDisplayName ?? application.bundleIdentifier ?? ""
            let key = application.bundleIdentifier ?? application.token.map { "\($0.hashValue)" } ?? name
            var app = byKey[key] ?? App(id: key, token: application.token, name: name, duration: 0, pickups: 0, notifications: 0)
            app.duration += activity.totalActivityDuration
            app.pickups += activity.numberOfPickups
            app.notifications += activity.numberOfNotifications
            byKey[key] = app
            if today {
                var part = todayByKey[key] ?? App(id: key, token: application.token, name: name, duration: 0, pickups: 0, notifications: 0)
                part.duration += activity.totalActivityDuration
                if locked?.holds(application.token, in: category) == true { part.isLocked = true }
                todayByKey[key] = part
            }
            result.pickups += activity.numberOfPickups
            result.notifications += activity.numberOfNotifications
        }

        var summary: UsageSummary {
            var out = result
            out.buckets = buckets.map { Bucket(start: $0.key, duration: $0.value) }.sorted { $0.start < $1.start }
            out.apps = byKey.values.filter { $0.duration >= 60 }.sorted { $0.duration > $1.duration }
            out.knowsLocks = locked != nil
            out.appsToday = todayByKey.values.filter { $0.duration >= 60 }.sorted { $0.duration > $1.duration }
            return out
        }
    }
}

enum ReportText {
    static func L(_ key: String, _ english: String) -> String {
        Bundle.main.localizedString(forKey: key, value: english, table: nil)
    }

    static var today: String { L("report.today", "Screen time today") }
    static var todayShort: String { L("report.today_short", "Today") }
    static var week: String { L("report.week", "Screen time, last 7 days") }
    static var dailyAverage: String { L("report.daily_average", "Daily average") }
    static var pickups: String { L("report.pickups", "Pickups") }
    static var notifications: String { L("report.notifications", "Notifications") }
    static var mostUsed: String { L("report.most_used", "Most used") }
    static var empty: String { L("report.empty", "No screen time recorded yet for this period.") }
    static var locked: String { L("report.locked", "Locked") }
    static var other: String { L("report.other_app", "App") }
    static var chart: String { L("report.chart", "Screen time by period") }
    static func opens(_ count: Int) -> String {
        String.localizedStringWithFormat(L("report.opens", "%lld pickups"), count)
    }
}

enum ReportFormat {
    static func duration(_ seconds: TimeInterval, short: Bool = false) -> String {
        let minutes = Int(seconds / 60)
        let width: Duration.UnitsFormatStyle.UnitWidth = short ? .narrow : .abbreviated
        if minutes < 1 { return Duration.seconds(0).formatted(.units(allowed: [.minutes], width: width)) }
        return Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: width))
    }
}

enum UsageAxis {
    private static let steps: [Double] = [15, 30, 60, 120, 180, 240, 360, 480, 720]
    private static let most: Double = 4

    static func minutes(for buckets: [UsageSummary.Bucket]) -> [Double] {
        let longest = (buckets.map(\.duration).max() ?? 0) / 60
        let step = steps.first { longest <= $0 * most } ?? 1440
        let count = max(1, Int((longest / step).rounded(.up)))
        return (0...count).map { Double($0) * step }
    }
}

struct UsageReportView: View {
    let summary: UsageSummary
    let hourly: Bool

    private let accent = ReportColor.accent

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                chart
                stats
                apps
            }
            .padding(16)
        }
        .background(ReportColor.page.ignoresSafeArea())
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(hourly ? ReportText.today : ReportText.week)
                .font(.subheadline)
                .foregroundStyle(ReportColor.secondary)
            Text(ReportFormat.duration(summary.total))
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .monospacedDigit()
            if !hourly {
                Text(verbatim: "\(ReportText.dailyAverage): \(ReportFormat.duration(summary.dailyAverage))")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(ReportColor.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var chart: some View {
        let ticks = UsageAxis.minutes(for: summary.buckets)
        return Chart(summary.buckets) { bucket in
            BarMark(
                x: .value("Time", bucket.start, unit: hourly ? .hour : .day),
                y: .value("Minutes", bucket.duration / 60)
            )
            .foregroundStyle(accent.gradient)
            .cornerRadius(3)
        }
        .chartXAxis {
            AxisMarks(values: hourly ? .stride(by: .hour, count: 6) : .stride(by: .day)) { _ in
                AxisValueLabel(format: hourly ? .dateTime.hour() : .dateTime.weekday(.abbreviated), centered: !hourly)
                    .foregroundStyle(ReportColor.secondary)
            }
        }
        .chartYAxis {
            AxisMarks(values: ticks) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let minutes = value.as(Double.self) { Text(minutes == 0 ? "0" : ReportFormat.duration(minutes * 60)) }
                }
                .foregroundStyle(ReportColor.secondary)
            }
        }
        .chartYScale(domain: 0...(ticks.last ?? 60))
        .frame(height: 170)
        .accessibilityLabel(ReportText.chart)
    }

    private var stats: some View {
        HStack(spacing: 12) {
            tile(ReportText.pickups, value: summary.pickups, systemImage: "iphone.gen3")
            tile(ReportText.notifications, value: summary.notifications, systemImage: "bell.badge")
        }
    }

    private func tile(_ title: String, value: Int, systemImage: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: systemImage)
                .font(.footnote)
                .foregroundStyle(ReportColor.secondary)
            Text(value, format: .number)
                .font(.title2.weight(.bold))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var apps: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ReportText.mostUsed).font(.headline)
            if summary.apps.isEmpty {
                Text(ReportText.empty)
                    .font(.subheadline)
                    .foregroundStyle(ReportColor.secondary)
            } else {
                let longest = summary.apps.first?.duration ?? 1
                ForEach(summary.apps.prefix(15)) { app in
                    row(app, longest: longest)
                }
            }
        }
    }

    private func row(_ app: UsageSummary.App, longest: TimeInterval) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Group {
                    if let token = app.token {
                        Label(token)
                            .labelStyle(.iconOnly)
                    } else {
                        Image(systemName: "app.fill").foregroundStyle(ReportColor.secondary)
                    }
                }
                .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Group {
                        if let token = app.token, app.name.isEmpty {
                            Label(token).labelStyle(.titleOnly)
                        } else {
                            Text(app.name.isEmpty ? ReportText.other : app.name)
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    Text(ReportText.opens(app.pickups))
                        .font(.caption)
                        .foregroundStyle(ReportColor.secondary)
                }
                Spacer(minLength: 8)
                Text(ReportFormat.duration(app.duration))
                    .font(.subheadline)
                    .monospacedDigit()
            }
            GeometryReader { proxy in
                Capsule()
                    .fill(accent.opacity(0.85))
                    .frame(width: max(4, proxy.size.width * app.duration / max(longest, 1)))
            }
            .frame(height: 4)
        }
        .accessibilityElement(children: .combine)
    }
}

struct UsageCardView: View {
    let summary: UsageSummary

    private static let barHeight: CGFloat = 92
    private static let shown = 3
    private static let valueWidth: CGFloat = 84

    private struct Day: Identifiable {
        var id: Date { date }
        let date: Date
        let duration: TimeInterval
        let isToday: Bool
    }

    private var days: [Day] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        return (0..<7).reversed().compactMap { ago in
            guard let date = calendar.date(byAdding: .day, value: -ago, to: today) else { return nil }
            let spent = summary.buckets.filter { calendar.isDate($0.start, inSameDayAs: date) }.reduce(0) { $0 + $1.duration }
            return Day(date: date, duration: spent, isToday: ago == 0)
        }
    }

    var body: some View {
        let days = days
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                Text(ReportFormat.duration(days.last?.duration ?? 0, short: true))
                    .font(.system(size: 40, weight: .bold))
                    .tracking(-0.8)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(ReportText.todayShort)
                    .font(.subheadline)
                    .foregroundStyle(ReportColor.secondary)
            }
            .accessibilityElement(children: .combine)
            week(days)
            Divider()
            apps
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            ReportColor.card
                .overlay(LinearGradient(colors: [.white.opacity(0.0316), .white.opacity(0.0016)], startPoint: .top, endPoint: .bottom))
                .ignoresSafeArea()
        }
    }

    private func week(_ days: [Day]) -> some View {
        let longest = max(days.map(\.duration).max() ?? 0, 1)
        return HStack(alignment: .bottom, spacing: 8) {
            ForEach(days) { day in
                VStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(day.isToday ? ReportColor.accent : ReportColor.mark)
                        .frame(maxWidth: 32)
                        .frame(height: max(6, Self.barHeight * day.duration / longest))
                    Text(day.date, format: .dateTime.weekday(.narrow))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(day.isToday ? ReportColor.accent : ReportColor.secondary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(day.date, format: .dateTime.weekday(.wide)))
                .accessibilityValue(ReportFormat.duration(day.duration))
            }
        }
        .frame(height: Self.barHeight + 22, alignment: .bottom)
    }

    @ViewBuilder
    private var apps: some View {
        if summary.appsToday.isEmpty {
            Text(ReportText.empty)
                .font(.subheadline)
                .foregroundStyle(ReportColor.secondary)
        } else {
            let longest = summary.appsToday.first?.duration ?? 1
            VStack(spacing: 13) {
                ForEach(summary.appsToday.prefix(Self.shown)) { app in
                    row(app, share: app.duration / max(longest, 1))
                }
            }
        }
    }

    private func row(_ app: UsageSummary.App, share: Double) -> some View {
        let stands = app.isLocked || !summary.knowsLocks
        return HStack(spacing: 14) {
            Group {
                if let token = app.token {
                    Label(token)
                        .labelStyle(.iconOnly)
                        .scaleEffect(1.5)
                } else {
                    Image(systemName: "app.fill").foregroundStyle(ReportColor.secondary)
                }
            }
            .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    if let token = app.token, app.name.isEmpty {
                        Label(token).labelStyle(.titleOnly)
                    } else {
                        Text(app.name.isEmpty ? ReportText.other : app.name)
                    }
                    if app.isLocked {
                        Image(systemName: "lock.fill")
                            .font(.caption2)
                            .foregroundStyle(ReportColor.accent)
                            .accessibilityLabel(ReportText.locked)
                    }
                }
                .font(.callout)
                .lineLimit(1)
                GeometryReader { proxy in
                    HStack(spacing: 10) {
                        Capsule()
                            .fill(stands ? ReportColor.accent : ReportColor.calm)
                            .frame(width: max(6, (proxy.size.width - Self.valueWidth) * share), height: 6)
                        Text(ReportFormat.duration(app.duration, short: true))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(stands ? ReportColor.accent : ReportColor.secondary)
                            .fixedSize()
                    }
                    .frame(height: proxy.size.height)
                }
                .frame(height: 16)
            }
        }
        .frame(height: 40)
        .accessibilityElement(children: .combine)
    }
}
