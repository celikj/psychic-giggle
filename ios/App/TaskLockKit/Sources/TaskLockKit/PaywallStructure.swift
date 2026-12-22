import Foundation

// The paywall's structure (roadmap P3-23): the pure decisions of the cover
// rebuilt in the structure of the reference paywall (its pages in their order,
// the plan card, "Other plans", the pinned start pill, the fine print, the
// reminder step). `PaywallScreen` (App target) draws them; the tests in
// `PaywallRulesTests` hold them, so what the screen promises is decided where
// XCTest can reach it.
//
// The honest trial runs through all of it: a trial row, a trial line in the
// fine print, a "days free" badge and the reminder step exist only for a free
// trial RevenueCat confirmed this Apple ID eligible for (`TrialTimeline.trialOffer`).
// Every text is a `PaywallMessage`: the screen resolves it in its language.

public enum PaywallStructure {
    /// The dotted pages after the lead page, in their order: the plan page, then the four things Premium gives.
    public enum Page: String, CaseIterable, Sendable {
        case plan
        case tasks
        case week
        case passes
        case shield
    }

    /// A text with `.one` for one and `.other` for more, `{count}` filled.
    public static func counted(_ key: String, _ count: Int, _ values: [String: String] = [:]) -> PaywallMessage {
        PaywallMessage(key + (count == 1 ? ".one" : ".other"), values.merging(["count": String(count)]) { ours, _ in ours })
    }

    // MARK: The trial

    /// Whether the product's free trial may be described to this Apple ID: eligibility confirmed, a free introductory price.
    public static func hasTrial(_ product: PaywallProduct, _ eligibility: IntroOfferEligibility?) -> Bool {
        if case .freeTrial = TrialTimeline.trialOffer(product, eligibility) { return true }
        return false
    }

    /// The whole days of that trial; nil when there is none to describe, or when its length is a month or a year (no fixed number of days).
    public static func trialDays(_ product: PaywallProduct, _ eligibility: IntroOfferEligibility?) -> Int? {
        guard case .freeTrial(let days) = TrialTimeline.trialOffer(product, eligibility), let days, days >= 1 else { return nil }
        return days
    }

    // MARK: The lead page

    /// The lead page's subtitle, by what opened the paywall: a limit says what stays open, the first unlock what just happened, the rest the promise.
    public static func leadBody(source: String) -> PaywallMessage {
        switch source {
        case "locking", "daily": return PaywallMessage("paywall.lead.body.limit")
        case "first_unlock": return PaywallMessage("paywall.header.just_unlocked")
        default: return PaywallMessage("paywall.lead.body")
        }
    }

    /// The one line under the lead page's button. A limit has none: its way out ("Add without locking") takes the place. Otherwise the week's count when there is one (always "about"), else "Cancel anytime", which promises no trial before eligibility is known.
    public static func leadCheck(source: String, stoppedThisWeek: Int?) -> PaywallMessage? {
        if source == "locking" || source == "daily" { return nil }
        if let count = stoppedThisWeek, count > 0 { return counted("paywall.header.stopped_week", count) }
        return PaywallMessage("paywall.lead.check")
    }

    // MARK: The plan card

    /// The plan the card shows: the first of the ordered plans (annual first). The rest are "Other plans".
    public static func headline(_ ordered: [PaywallPackage]) -> PaywallPackage? {
        ordered.first
    }

    /// The plans the "Other plans" sheet lists: every one but the card's, in their order. Empty hides the pill.
    public static func otherPlans(_ ordered: [PaywallPackage]) -> [PaywallPackage] {
        Array(ordered.dropFirst())
    }

    /// The card's line under the plan name: "{perDay}/day · cancel anytime". Nil when no per-day price can be written (no period, no currency, a zero price).
    public static func perDayLine(_ product: PaywallProduct, locale: Locale = .current) -> PaywallMessage? {
        PaywallSavings.perDayString(product, locale: locale).map { PaywallMessage("paywall.card.per_day", ["perDay": $0]) }
    }

    /// The card's inner row, only for a confirmed trial of whole days: "Free for 7 days" over "No payment due today".
    public static func trialRow(_ product: PaywallProduct, _ eligibility: IntroOfferEligibility?) -> (title: PaywallMessage, detail: PaywallMessage)? {
        guard let days = trialDays(product, eligibility) else { return nil }
        return (counted("paywall.card.trial", days), PaywallMessage("paywall.card.trial.detail"))
    }

    // MARK: The start pill and the fine print

    /// The start pill's two lines, the same size and colour (guideline 3.1.2(c)): "Start free trial" over "Then {price} {cadence}", "Subscribe" over "{price} {cadence}", or "Waiting for the App Store…" alone while a purchase runs. A trailing space left by an empty cadence is the screen's to trim.
    public static func startLines(_ copy: SubscriptionCopy.OfferCopy?, trial: Bool, purchasing: Bool) -> (first: PaywallMessage, second: PaywallMessage?) {
        if purchasing { return (PaywallMessage("paywall.cta.waiting"), nil) }
        guard let copy else { return (PaywallMessage("paywall.cta.subscribe"), nil) }
        if copy.oneTime { return (PaywallMessage("paywall.cta.lifetime"), PaywallMessage("paywall.cta.lifetime_price", ["price": copy.priceString])) }
        let values = ["price": copy.priceString, "cadence": copy.cadence]
        return trial
            ? (PaywallMessage("paywall.cta.trial"), PaywallMessage("paywall.cta.trial_price", values))
            : (PaywallMessage("paywall.cta.subscribe"), PaywallMessage("paywall.cta.subscribe_price", values))
    }

    /// The one line under the start pill: the trial's length with the price after it, or, without a trial of whole days, that it renews until cancelled; for the lifetime plan, that it is paid once.
    public static func finePrint(_ copy: SubscriptionCopy.OfferCopy?, trialDays: Int?) -> PaywallMessage {
        if let copy, copy.oneTime { return PaywallMessage("paywall.fine.lifetime") }
        guard let copy, let trialDays, !copy.cadence.isEmpty else { return PaywallMessage("paywall.fine.renews") }
        return counted("paywall.fine.trial", trialDays, ["price": copy.priceString, "cadence": copy.cadence])
    }

    // MARK: The "Other plans" sheet

    public struct SheetRow: Equatable {
        /// "Monthly · $9.99"
        public let title: PaywallMessage
        /// "7-day free trial" for a confirmed trial, "One-time payment" for the lifetime plan, "Renews per month" otherwise; nil without a period.
        public let detail: PaywallMessage?
        /// "$0.33/day"
        public let perDay: PaywallMessage?
        /// "7 DAYS FREE", only on a plan confirmed eligible.
        public let badge: PaywallMessage?
    }

    public static func sheetRow(_ product: PaywallProduct, _ copy: SubscriptionCopy.OfferCopy, _ eligibility: IntroOfferEligibility?, locale: Locale = .current) -> SheetRow {
        let days = trialDays(product, eligibility)
        let detail: PaywallMessage?
        if copy.oneTime {
            detail = PaywallMessage("paywall.sheet.lifetime")
        } else if let days {
            detail = counted("paywall.sheet.trial", days)
        } else if !copy.cadence.isEmpty {
            detail = PaywallMessage("paywall.sheet.renews", ["cadence": copy.cadence])
        } else {
            detail = nil
        }
        return SheetRow(
            title: PaywallMessage("paywall.sheet.row", ["plan": copy.planName, "price": copy.priceString]),
            detail: detail,
            perDay: PaywallSavings.perDayString(product, locale: locale).map { PaywallMessage("paywall.sheet.per_day", ["perDay": $0]) },
            badge: days.map { counted("paywall.sheet.badge", $0) }
        )
    }

    // MARK: The reminder step

    /// The timeline the reminder step shows for the chosen lead, when the step comes between the start pill and the App Store sheet: a confirmed trial of whole days with room for a reminder (four days or more), unless notifications are turned off (then no reminder can come, so there is nothing to choose). Nil sends the start pill straight to the purchase.
    public static func reminderStep(_ product: PaywallProduct, _ eligibility: IntroOfferEligibility?, permission: TrialReminder.Permission, now: Double, daysBefore: Int = TrialReminderLead.standard, timeZone: TimeZone = .current) -> TrialTimeline.Timeline? {
        guard permission != .denied, let days = trialDays(product, eligibility) else { return nil }
        let choices = TrialReminderLead.choices(trialDays: days)
        guard !choices.isEmpty else { return nil }
        let lead = choices.contains(daysBefore) ? daysBefore : (choices.last ?? daysBefore)
        let timeline = TrialTimeline.prospective(now: now, trialDays: days, daysBefore: lead, timeZone: timeZone)
        guard timeline.reminderDayIndex != nil, timeline.reminderAt != nil else { return nil }
        return timeline
    }

    /// The rows of the reminder step: each lead the trial has room for, with the day it falls on (epoch milliseconds), in the step's order.
    public static func reminderChoices(_ product: PaywallProduct, _ eligibility: IntroOfferEligibility?, now: Double, timeZone: TimeZone = .current) -> [(daysBefore: Int, remindAt: Double)] {
        guard let days = trialDays(product, eligibility) else { return [] }
        return TrialReminderLead.choices(trialDays: days).compactMap { lead in
            TrialTimeline.prospective(now: now, trialDays: days, daysBefore: lead, timeZone: timeZone).reminderAt.map { (lead, $0) }
        }
    }

    /// "3 days before": the reminder's day counted back from the day the first charge lands.
    public static func daysBefore(_ timeline: TrialTimeline.Timeline) -> Int? {
        timeline.reminderDayIndex.map { timeline.totalDays - $0 }
    }
}
