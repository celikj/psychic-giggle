import SwiftUI

public enum ScreenTimeRange: String, CaseIterable, Hashable, Sendable {
    case today
    case week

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

public struct ScreenTimeReportBuilder {
    public let isAuthorized: @MainActor () -> Bool
    public let report: @MainActor (ScreenTimeRange) -> AnyView
    public let card: @MainActor () -> AnyView

    public static let cardHeight: CGFloat = 372

    public init(isAuthorized: @escaping @MainActor () -> Bool, report: @escaping @MainActor (ScreenTimeRange) -> AnyView, card: @escaping @MainActor () -> AnyView) {
        self.isAuthorized = isAuthorized
        self.report = report
        self.card = card
    }
}

private struct ScreenTimeReportKey: EnvironmentKey {
    static let defaultValue: ScreenTimeReportBuilder? = nil
}

public extension EnvironmentValues {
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
    public static let needsAccess = String(localized: "screentime.needs_access", defaultValue: "Allow Screen Time access in the Blocks tab to see how you spend time on your phone.")
    public static let note = String(localized: "screentime.note", defaultValue: "Read from Screen Time on this device. The numbers never leave your phone, not even to this app.")

    static func name(_ range: ScreenTimeRange) -> String {
        switch range {
        case .today: return today
        case .week: return week
        }
    }
}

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
            AppIcon.image(systemImage)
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
