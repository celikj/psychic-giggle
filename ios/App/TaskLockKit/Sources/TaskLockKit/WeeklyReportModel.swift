import Foundation
import Observation

@MainActor
@Observable
public final class WeeklyReportModel {
    public let entry: WeeklyReportRules.Entry
    public let appName: String

    public private(set) var presentation: WeeklyReportRules.Presentation
    public private(set) var paywallUp = false
    public private(set) var closed = false

    private let report: WeeklyReportRules.ReportInput
    private var isPremium: Bool
    private let telemetry: Telemetry
    private let resolve: (PaywallMessage) -> String
    private var appeared = false

    public var onClose: @MainActor () -> Void = {}

    public var onPaywall: @MainActor (WeeklyReportRules.PaywallRequest, @escaping @MainActor (Bool) -> Void) -> Void = { _, completion in completion(false) }

    public init(
        entry: WeeklyReportRules.Entry,
        input: WeeklyReportRules.ReportInput,
        isPremium: Bool,
        appName: String,
        telemetry: Telemetry = .shared,
        resolve: @escaping (PaywallMessage) -> String = PaywallCopy.englishText
    ) {
        self.entry = entry
        self.report = input
        self.isPremium = isPremium
        self.appName = appName
        self.telemetry = telemetry
        self.resolve = resolve
        self.presentation = WeeklyReportRules.presentation(entry: entry, isPremium: isPremium, input: input, resolve: resolve)
    }

    public var breakdownUnlocked: Bool { presentation.report.breakdownUnlocked }

    public var showsOfferBlock: Bool {
        entry == .day7 && presentation.paywall != nil
    }

    public var canOpenPaywall: Bool { !closed && !paywallUp && presentation.paywall != nil }

    public func appear() {
        guard !appeared, !closed else { return }
        appeared = true
        var props: [String: TelemetryProp?] = [:]
        for (key, value) in presentation.viewed { props[key] = value }
        telemetry.track(.weeklyReportViewed, props)
    }

    public func close() {
        guard !closed, !paywallUp else { return }
        closed = true
        onClose()
    }

    public func openPaywall() {
        guard canOpenPaywall, let request = presentation.paywall else { return }
        paywallUp = true
        onPaywall(request) { [weak self] _ in
            self?.paywallUp = false
        }
    }

    public func planChanged(isPremium: Bool) {
        if isPremium { premiumArrived() }
    }

    public func premiumArrived() {
        guard !isPremium else { return }
        isPremium = true
        presentation = WeeklyReportRules.presentation(entry: entry, isPremium: true, input: report, resolve: resolve)
    }
}
