import Foundation
import Observation

// The weekly report cover's view model (roadmap P2-06b): what the screen
// decides, without a view. `WeeklyReportView` renders it; the App target
// (`WeeklyReportPresenter`, in NativeRouter.swift) makes it from the store,
// the App Group and RevenueCat, presents the cover through `NativeRouter`,
// and provides the paywall and the close.
//
// - **One event, as it appears.** `appear()` sends `weekly_report_viewed`
//   once, with the properties `WeeklyReportRules.viewedProps` made of this
//   presentation: the entry, the count as a bucket and the offer. Nothing
//   else is sent, and nothing when the cover is only made.
// - **The paywall is the paywall's.** The model asks for it with the
//   request of the rules (`{ source: weekly_report, trigger }`), one at a
//   time, and never for a subscriber: prices, the trial terms, restore and
//   the purchase sheet stay on the paywall (P2-05b).
// - **Premium arriving while the report is open** (a trial started from its
//   paywall, a restore elsewhere) is shown at once: the chart's values
//   appear and the offer block goes, as the plan's device list asks. The
//   event of the appearance is not sent again: it described what was on
//   screen when the report appeared.

/// The weekly report cover's view model. Main actor only, as the screen is.
@MainActor
@Observable
public final class WeeklyReportModel {
    /// How the report was opened: the app's day-7 offer, or the user from Settings.
    public let entry: WeeklyReportRules.Entry
    /// The app's display name, from the single source (`AppBrand`), for every sentence that names the app.
    public let appName: String

    /// What the screen shows.
    public private(set) var presentation: WeeklyReportRules.Presentation
    /// The paywall this cover asked for is up, on its way, or on its way out: nothing asks for it twice, and the report does not close under it. The presenter clears it when the paywall's cover is gone (`onPaywall`'s completion), not when the paywall resolves: for the length of its dismissal animation a tap on Close does nothing (review 6215913513, finding 1).
    public private(set) var paywallUp = false
    /// The cover closed (Close, or "Not now"): nothing happens after that.
    public private(set) var closed = false

    private let report: WeeklyReportRules.ReportInput
    private var isPremium: Bool
    private let telemetry: Telemetry
    private let resolve: (PaywallMessage) -> String
    private var appeared = false

    /// Called once, when the cover is closed; the presenter dismisses it.
    public var onClose: @MainActor () -> Void = {}

    /// Asks for the native paywall with the request of the rules. `completion` runs exactly once: `true` when a cover appeared (it is gone by then), `false` when none did — also when the ask resolves without ever showing a cover (a subscriber's, or a refused presentation), so `paywallUp` ends false and the report's buttons stay live either way.
    public var onPaywall: @MainActor (WeeklyReportRules.PaywallRequest, @escaping @MainActor (Bool) -> Void) -> Void = { _, completion in completion(false) }

    /// - Parameters:
    ///   - input: What the report is computed from, with the caller's one reading of today.
    ///   - isPremium: The entitlement as the store knows it now. A trial counts as Premium.
    ///   - resolve: Turns the paywall's messages into the screen's language; the App target passes its catalog lookup, as the paywall screen does.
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

    // MARK: What the screen shows

    /// Whether the per-day numbers may be shown and read (D4). A free view shows the same bars blurred, with no value.
    public var breakdownUnlocked: Bool { presentation.report.breakdownUnlocked }

    /// The offer block is the day-7 report's, for a free user: its body, one button and "Not now". A report opened from Settings has none, and a subscriber's neither.
    public var showsOfferBlock: Bool {
        entry == .day7 && presentation.paywall != nil
    }

    /// Whether the buttons that ask for the paywall can be tapped now.
    public var canOpenPaywall: Bool { !closed && !paywallUp && presentation.paywall != nil }

    // MARK: While the cover is up

    /// Once, when the cover has appeared: `weekly_report_viewed`, with `trigger`, `attempts` and `offer` only.
    public func appear() {
        guard !appeared, !closed else { return }
        appeared = true
        var props: [String: TelemetryProp?] = [:]
        for (key, value) in presentation.viewed { props[key] = value }
        telemetry.track(.weeklyReportViewed, props)
    }

    /// Close, from the top right, or "Not now" under the offer. Once.
    public func close() {
        guard !closed, !paywallUp else { return }
        closed = true
        onClose()
    }

    /// The offer's button, or "See Premium" on the locked chart: the paywall of P2-05b, presented over this cover by the presenter. One at a time.
    public func openPaywall() {
        guard canOpenPaywall, let request = presentation.paywall else { return }
        paywallUp = true
        onPaywall(request) { [weak self] _ in
            self?.paywallUp = false
        }
    }

    /// Premium arrived while the cover is open. The report is made again as a Premium one: the values show, and nothing asks for a purchase any more.
    public func premiumArrived() {
        guard !isPremium else { return }
        isPremium = true
        presentation = WeeklyReportRules.presentation(entry: entry, isPremium: true, input: report, resolve: resolve)
    }
}
