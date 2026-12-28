import Charts
import DeviceActivity
import FamilyControls
import ManagedSettings
import SwiftUI

enum ReportColor {
    static let accent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0xFF / 255, green: 0x6B / 255, blue: 0x7D / 255, alpha: 1)
            : UIColor(red: 0xD4 / 255, green: 0x21 / 255, blue: 0x3D / 255, alpha: 1)
    })
    static let secondary = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0xBD / 255, green: 0xB0 / 255, blue: 0xAB / 255, alpha: 1)
            : UIColor(red: 0x5C / 255, green: 0x43 / 255, blue: 0x49 / 255, alpha: 1)
    })
}

struct UsageSummary {
    struct App: Identifiable {
        let id: String
        let token: ApplicationToken?
        let name: String
        var duration: TimeInterval
        var pickups: Int
        var notifications: Int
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

    var dailyAverage: TimeInterval {
        buckets.isEmpty ? total : total / Double(buckets.count)
    }

    struct Builder {
        private var result = UsageSummary()
        private var byKey: [String: App] = [:]
        private var buckets: [Date: TimeInterval] = [:]

        mutating func add(segment: DateInterval, duration: TimeInterval, pickupsWithoutApp: Int) {
            result.total += duration
            result.pickups += pickupsWithoutApp
            buckets[segment.start, default: 0] += duration
        }

        mutating func add(app activity: DeviceActivityData.ApplicationActivity) {
            let application = activity.application
            let name = application.localizedDisplayName ?? application.bundleIdentifier ?? ""
            let key = application.bundleIdentifier ?? application.token.map { "\($0.hashValue)" } ?? name
            var app = byKey[key] ?? App(id: key, token: application.token, name: name, duration: 0, pickups: 0, notifications: 0)
            app.duration += activity.totalActivityDuration
            app.pickups += activity.numberOfPickups
            app.notifications += activity.numberOfNotifications
            byKey[key] = app
            result.pickups += activity.numberOfPickups
            result.notifications += activity.numberOfNotifications
        }

        var summary: UsageSummary {
            var out = result
            out.buckets = buckets.map { Bucket(start: $0.key, duration: $0.value) }.sorted { $0.start < $1.start }
            out.apps = byKey.values.filter { $0.duration >= 60 }.sorted { $0.duration > $1.duration }
            return out
        }
    }
}

enum ReportText {
    static func L(_ key: String, _ english: String) -> String {
        Bundle.main.localizedString(forKey: key, value: english, table: nil)
    }

    static var today: String { L("report.today", "Screen time today") }
    static var week: String { L("report.week", "Screen time, last 7 days") }
    static var dailyAverage: String { L("report.daily_average", "Daily average") }
    static var pickups: String { L("report.pickups", "Pickups") }
    static var notifications: String { L("report.notifications", "Notifications") }
    static var mostUsed: String { L("report.most_used", "Most used") }
    static var empty: String { L("report.empty", "No screen time recorded yet for this period.") }
    static var other: String { L("report.other_app", "App") }
    static var chart: String { L("report.chart", "Screen time by period") }
    static func opens(_ count: Int) -> String {
        String.localizedStringWithFormat(L("report.opens", "%lld pickups"), count)
    }
}

enum ReportFormat {
    static func duration(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        if minutes < 1 { return Duration.seconds(0).formatted(.units(allowed: [.minutes], width: .abbreviated)) }
        return Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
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
        Chart(summary.buckets) { bucket in
            BarMark(
                x: .value("Time", bucket.start, unit: hourly ? .hour : .day),
                y: .value("Minutes", bucket.duration / 60)
            )
            .foregroundStyle(accent.gradient)
            .cornerRadius(3)
        }
        .chartXAxis {
            AxisMarks(values: hourly ? .stride(by: .hour, count: 6) : .stride(by: .day)) { _ in
                AxisValueLabel(format: hourly ? .dateTime.hour() : .dateTime.weekday(.abbreviated))
                    .foregroundStyle(ReportColor.secondary)
            }
        }
        .chartYAxis {
            AxisMarks { value in
                AxisGridLine()
                AxisValueLabel {
                    if let minutes = value.as(Double.self) { Text(ReportFormat.duration(minutes * 60)) }
                }
                .foregroundStyle(ReportColor.secondary)
            }
        }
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

    private let accent = ReportColor.accent

    private func isToday(_ bucket: UsageSummary.Bucket) -> Bool { Calendar.current.isDateInToday(bucket.start) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                Text(ReportFormat.duration(summary.buckets.first(where: isToday)?.duration ?? 0))
                    .font(.largeTitle.weight(.bold))
                    .monospacedDigit()
                Text(verbatim: "\(ReportText.dailyAverage): \(ReportFormat.duration(summary.dailyAverage))")
                    .font(.footnote)
                    .foregroundStyle(ReportColor.secondary)
            }
            .accessibilityElement(children: .combine)
            Chart(summary.buckets) { bucket in
                BarMark(
                    x: .value("Day", bucket.start, unit: .day),
                    y: .value("Minutes", bucket.duration / 60),
                    width: .ratio(0.5)
                )
                .foregroundStyle(isToday(bucket) ? accent : accent.opacity(0.35))
                .cornerRadius(6)
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true)
                        .foregroundStyle(ReportColor.secondary)
                }
            }
            .chartYAxis(.hidden)
            .frame(maxHeight: .infinity)
            .accessibilityLabel(ReportText.chart)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
