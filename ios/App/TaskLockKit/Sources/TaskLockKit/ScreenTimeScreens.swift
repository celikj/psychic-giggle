import SwiftUI

// P3-15: the screen time report. Apple keeps per-app usage inside a
// DeviceActivityReport extension (ScreenTimeReport/), which draws it in a view
// the app embeds and never hands the numbers to the app. This package may not
// import DeviceActivity (Package.swift), so the app passes the embedded view in
// through `\.screenTimeReport`; without it (tests, previews, the Mac) the page
// says the report is not available here.

/// The span a report covers.
public enum ScreenTimeRange: String, CaseIterable, Hashable, Sendable {
    /// Since midnight, in hours.
    case today
    /// The last seven days, today among them, in days.
    case week

    /// The span's start and end, in the calendar given.
    public func interval(now: Date, calendar: Calendar = .current) -> DateInterval {
        let today = calendar.startOfDay(for: now)
        switch self {
        case .today:
            return DateInterval(start: today, end: now)
        case .week:
            let start = calendar.date(byAdding: .day, value: -6, to: today) ?? today
            return DateInterval(start: start, end: now)
        }
    }
}

/// What the app gives the page: whether Screen Time access is approved, and the embedded report for a span.
public struct ScreenTimeReportBuilder {
    public let isAuthorized: @MainActor () -> Bool
    public let report: @MainActor (ScreenTimeRange) -> AnyView

    public init(isAuthorized: @escaping @MainActor () -> Bool, report: @escaping @MainActor (ScreenTimeRange) -> AnyView) {
        self.isAuthorized = isAuthorized
        self.report = report
    }
}

private struct ScreenTimeReportKey: EnvironmentKey {
    static let defaultValue: ScreenTimeReportBuilder? = nil
}

public extension EnvironmentValues {
    /// The app's screen time report, or nil where there is none (tests, previews).
    var screenTimeReport: ScreenTimeReportBuilder? {
        get { self[ScreenTimeReportKey.self] }
        set { self[ScreenTimeReportKey.self] = newValue }
    }
}

public enum ScreenTimeText {
    public static let title = String(localized: "screentime.title", defaultValue: "Screen time")
    public static let detail = String(localized: "screentime.detail", defaultValue: "Time on your phone, app by app")
    public static let today = String(localized: "screentime.today", defaultValue: "Today")
    public static let week = String(localized: "screentime.week", defaultValue: "Last 7 days")
    public static let range = String(localized: "screentime.range", defaultValue: "Period")
    public static let unavailable = String(localized: "screentime.unavailable", defaultValue: "The screen time report is not available on this device.")
    public static let needsAccess = String(localized: "screentime.needs_access", defaultValue: "Allow Screen Time access in the Blocker tab to see how you spend time on your phone.")
    public static let note = String(localized: "screentime.note", defaultValue: "Read from Screen Time on this device. The numbers never leave your phone, not even to this app.")

    static func name(_ range: ScreenTimeRange) -> String {
        switch range {
        case .today: return today
        case .week: return week
        }
    }
}

/// Settings → Screen time: the span picker over the embedded report.
public struct ScreenTimePage: View {
    @Environment(\.screenTimeReport) private var builder
    @State private var range: ScreenTimeRange = .today

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            Picker(ScreenTimeText.range, selection: $range) {
                ForEach(ScreenTimeRange.allCases, id: \.self) { range in
                    Text(ScreenTimeText.name(range)).tag(range)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            if let builder {
                if builder.isAuthorized() {
                    // The extension's view scrolls on its own; it takes the rest of the page.
                    builder.report(range)
                        .id(range)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    message(ScreenTimeText.needsAccess, systemImage: "hourglass")
                }
            } else {
                message(ScreenTimeText.unavailable, systemImage: "iphone.slash")
            }
        }
        .readableWidth(nil)
        .background(Palette.groupedPage)
        .navigationTitle(ScreenTimeText.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func message(_ text: String, systemImage: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 36))
                .foregroundStyle(Palette.textSecondary)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(ScreenTimeText.note)
                .font(.footnote)
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
