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
    public let report: @MainActor (ScreenTimeRange, Date) -> AnyView
    public let card: @MainActor (Date) -> AnyView

    public static let cardHeight: CGFloat = 372

    public init(isAuthorized: @escaping @MainActor () -> Bool, report: @escaping @MainActor (ScreenTimeRange, Date) -> AnyView, card: @escaping @MainActor (Date) -> AnyView) {
        self.isAuthorized = isAuthorized
        self.report = report
        self.card = card
    }
}

public enum ReportFreshness {
    public static let maxAge: TimeInterval = 300

    public static func isStale(_ loaded: Date, now: Date, calendar: Calendar = .current) -> Bool {
        let age = now.timeIntervalSince(loaded)
        return age < 0 || age >= maxAge || !calendar.isDate(loaded, inSameDayAs: now)
    }
}

private struct KeepsFresh: ViewModifier {
    @Binding var asOf: Date
    let active: Bool

    func body(content: Content) -> some View {
        content
            .onChange(of: active) { _, now in if now { refresh() } }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                if active { refresh() }
            }
    }

    private func refresh() {
        if ReportFreshness.isStale(asOf, now: .now) { asOf = .now }
    }
}

extension View {
    func keepsFresh(_ asOf: Binding<Date>, active: Bool) -> some View {
        modifier(KeepsFresh(asOf: asOf, active: active))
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
    let active: Bool
    @Environment(\.screenTimeReport) private var builder
    @State private var range: ScreenTimeRange = .today
    @State private var opened: Set<ScreenTimeRange> = [.today]
    @State private var asOf = Date.now

    private static let otherPeriodAfter: TimeInterval = 1.5

    public init(active: Bool = true) {
        self.active = active
    }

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
                    builder.report(each, asOf)
                }
                .opacity(each == range ? 1 : 0)
                .allowsHitTesting(each == range)
                .accessibilityHidden(each != range)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .keepsBackSwipeOverSystemView()
        .onChange(of: range) { _, now in opened.insert(now) }
        .keepsFresh($asOf, active: active)
        .task {
            try? await Task.sleep(for: .seconds(Self.otherPeriodAfter))
            if !Task.isCancelled { opened = Set(ScreenTimeRange.allCases) }
        }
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

private struct SketchPulsing: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.tabVisible) private var tabVisible
    @State private var began = Date.now
    @State private var still = false

    func body(content: Content) -> some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || still || !tabVisible)) { context in
            content
                .opacity(reduceMotion || still ? 1 : SketchPulse.strength(at: context.date.timeIntervalSince(began)))
        }
        .task {
            try? await Task.sleep(for: .seconds(SketchPulse.length))
            if !Task.isCancelled { still = true }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct SketchBlock: View {
    var width: CGFloat?
    let height: CGFloat
    var radius: CGFloat = 5

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(Palette.mark.opacity(0.9))
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil)
    }
}

struct ScreenTimeSketch: View {
    let range: ScreenTimeRange

    private var bars: [CGFloat] {
        switch range {
        case .today: return [0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.3, 0.55, 0.4, 0.3, 0.6, 0.8, 0.5, 0.35, 0.45, 0.7, 0.55]
        case .week: return [0.45, 0.7, 0.5, 0.65, 0.55, 0.85, 0.4]
        }
    }

    var body: some View {
        Color.clear
            .overlay(alignment: .top) { content }
            .clipped()
            .modifier(SketchPulsing())
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 10) {
                SketchBlock(width: 150, height: 14)
                SketchBlock(width: 220, height: 40, radius: 10)
                if range == .week { SketchBlock(width: 170, height: 12) }
            }
            HStack(alignment: .bottom, spacing: range == .week ? 14 : 4) {
                ForEach(bars.indices, id: \.self) { index in
                    SketchBlock(height: 150 * bars[index], radius: 4)
                }
            }
            .frame(height: 170, alignment: .bottom)
            HStack(spacing: 12) {
                SketchBlock(height: 78, radius: 14)
                SketchBlock(height: 78, radius: 14)
            }
            SketchBlock(width: 110, height: 16)
            ForEach(0..<4, id: \.self) { _ in
                HStack(spacing: 10) {
                    SketchBlock(width: 28, height: 28, radius: 7)
                    SketchBlock(width: 120, height: 14)
                    Spacer(minLength: 8)
                    SketchBlock(width: 64, height: 14)
                }
                .padding(.bottom, 10)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ScreenTimeCardSketch: View {
    private static let bars: [CGFloat] = [0.5, 0.75, 0.45, 0.65, 0.55, 0.9, 0.4]
    private static let rows: [CGFloat] = [0.75, 0.5, 0.35]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                SketchBlock(width: 150, height: 36, radius: 9)
                SketchBlock(width: 56, height: 13)
            }
            .frame(height: 66, alignment: .bottom)
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(Self.bars.indices, id: \.self) { index in
                    VStack(spacing: 9) {
                        SketchBlock(height: 92 * Self.bars[index], radius: 8)
                            .frame(maxWidth: 32)
                        SketchBlock(width: 10, height: 10, radius: 3)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 114, alignment: .bottom)
            Divider()
            VStack(spacing: 13) {
                ForEach(Self.rows.indices, id: \.self) { index in
                    HStack(spacing: 14) {
                        SketchBlock(width: 36, height: 36, radius: 9)
                        GeometryReader { proxy in
                            VStack(alignment: .leading, spacing: 11) {
                                SketchBlock(width: 96, height: 12)
                                SketchBlock(width: proxy.size.width * Self.rows[index], height: 6, radius: 3)
                            }
                            .frame(maxHeight: .infinity)
                        }
                    }
                    .frame(height: 40)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .modifier(SketchPulsing())
    }
}
