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
    @State private var opened: Set<ScreenTimeRange> = [.today]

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
                    reports(builder)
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

    private func reports(_ builder: ScreenTimeReportBuilder) -> some View {
        ZStack {
            ForEach(ScreenTimeRange.allCases.filter { $0 == range || opened.contains($0) }, id: \.self) { each in
                ZStack {
                    ScreenTimeSketch(range: each)
                    builder.report(each)
                }
                .opacity(each == range ? 1 : 0)
                .allowsHitTesting(each == range)
                .accessibilityHidden(each != range)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: range) { _, now in opened.insert(now) }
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

public enum SketchPulse {
    public static let round: TimeInterval = 1.8
    public static let length: TimeInterval = 45

    public static func strength(at seconds: TimeInterval) -> Double {
        guard seconds > 0, seconds < length else { return 1 }
        return 0.75 + 0.25 * cos(2 * .pi * seconds / round)
    }
}

struct ScreenTimeSketch: View {
    let range: ScreenTimeRange
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var began = Date.now
    @State private var still = false

    private var bars: [CGFloat] {
        switch range {
        case .today: return [0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.3, 0.55, 0.4, 0.3, 0.6, 0.8, 0.5, 0.35, 0.45, 0.7, 0.55]
        case .week: return [0.45, 0.7, 0.5, 0.65, 0.55, 0.85, 0.4]
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || still)) { context in
            Color.clear
                .overlay(alignment: .top) { content }
                .clipped()
                .opacity(reduceMotion || still ? 1 : SketchPulse.strength(at: context.date.timeIntervalSince(began)))
        }
        .task {
            try? await Task.sleep(for: .seconds(SketchPulse.length))
            if !Task.isCancelled { still = true }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 10) {
                block(width: 150, height: 14)
                block(width: 220, height: 40, radius: 10)
                if range == .week { block(width: 170, height: 12) }
            }
            HStack(alignment: .bottom, spacing: range == .week ? 14 : 4) {
                ForEach(bars.indices, id: \.self) { index in
                    block(width: nil, height: 150 * bars[index], radius: 4)
                }
            }
            .frame(height: 170, alignment: .bottom)
            HStack(spacing: 12) {
                block(width: nil, height: 78, radius: 14)
                block(width: nil, height: 78, radius: 14)
            }
            block(width: 110, height: 16)
            ForEach(0..<4, id: \.self) { _ in
                HStack(spacing: 10) {
                    block(width: 28, height: 28, radius: 7)
                    block(width: 120, height: 14)
                    Spacer(minLength: 8)
                    block(width: 64, height: 14)
                }
                .padding(.bottom, 10)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func block(width: CGFloat?, height: CGFloat, radius: CGFloat = 5) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(Palette.mark.opacity(0.9))
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil)
    }
}
