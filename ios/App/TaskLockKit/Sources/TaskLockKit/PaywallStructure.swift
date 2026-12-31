import Foundation

public enum PaywallStructure {
    public enum Page: String, CaseIterable, Sendable {
        case plan
        case tasks
        case week
        case passes
        case shield
    }

    public static func counted(_ key: String, _ count: Int, _ values: [String: String] = [:]) -> PaywallMessage {
        PaywallMessage(key + (count == 1 ? ".one" : ".other"), values.merging(["count": String(count)]) { ours, _ in ours })
    }

    public static func hasTrial(_ product: PaywallProduct, _ eligibility: IntroOfferEligibility?) -> Bool {
        if case .freeTrial = TrialTimeline.trialOffer(product, eligibility) { return true }
        return false
    }

    public static func trialDays(_ product: PaywallProduct, _ eligibility: IntroOfferEligibility?) -> Int? {
        guard case .freeTrial(let days) = TrialTimeline.trialOffer(product, eligibility), let days, days >= 1 else { return nil }
        return days
    }

    public static func leadBody(source: String) -> PaywallMessage {
        switch source {
        case "locking", "daily": return PaywallMessage("paywall.lead.body.limit")
        case "first_unlock": return PaywallMessage("paywall.header.just_unlocked")
        default: return PaywallMessage("paywall.lead.body")
        }
    }

    public static func leadCheck(source: String, stoppedThisWeek: Int?) -> PaywallMessage? {
        if source == "locking" || source == "daily" { return nil }
        if let count = stoppedThisWeek, count > 0 { return counted("paywall.header.stopped_week", count) }
        return PaywallMessage("paywall.lead.check")
    }

    public struct LeadBeat: Equatable, Sendable {
        public let title: PaywallMessage
        public let detail: PaywallMessage
    }

    public static func leadBeats(_ product: PaywallProduct, _ copy: SubscriptionCopy.OfferCopy, _ eligibility: IntroOfferEligibility?, reminderDaysBefore: Int?) -> [LeadBeat] {
        guard let days = trialDays(product, eligibility), !copy.cadence.isEmpty else { return [] }
        var beats = [LeadBeat(title: PaywallMessage("paywall.lead.today"), detail: PaywallMessage("paywall.card.trial.detail"))]
        if let reminderDaysBefore {
            beats.append(LeadBeat(title: counted("paywall.lead.reminder", reminderDaysBefore), detail: PaywallMessage("paywall.lead.reminder.detail")))
        }
        beats.append(LeadBeat(
            title: counted("paywall.lead.after", days, ["price": copy.priceString, "cadence": copy.cadence]),
            detail: PaywallMessage("paywall.lead.after.detail")
        ))
        return beats
    }

    public static func trialLeadBody(source: String, stoppedThisWeek: Int?, trialDays: Int) -> PaywallMessage {
        if source == "locking" || source == "daily" || source == "first_unlock" { return leadBody(source: source) }
        if let count = stoppedThisWeek, count > 0 { return counted("paywall.header.stopped_week", count) }
        return counted("paywall.lead.trial", trialDays)
    }

    public static let requiredSource = "required"
    public static let afterSetup = "setup"
    public static let onOpen = "open"

    public static func requiredBody(trigger: String, trialDays: Int?) -> PaywallMessage {
        let key = trigger == afterSetup ? "paywall.required.setup" : "paywall.required.open"
        return trialDays.map { counted(key + ".trial", $0) } ?? PaywallMessage(key)
    }

    public static func headline(_ ordered: [PaywallPackage]) -> PaywallPackage? {
        ordered.first
    }

    public static func otherPlans(_ ordered: [PaywallPackage]) -> [PaywallPackage] {
        Array(ordered.dropFirst())
    }

    public static func savingsBadge(_ product: PaywallProduct, among products: [PaywallProduct]) -> PaywallMessage? {
        guard isPlan(product, "YEAR"),
              let monthly = products.first(where: { isPlan($0, "MONTH") && $0.currencyCode == product.currencyCode }),
              let percent = PaywallSavings.annualPercent(annual: product.price, monthly: monthly.price)
        else { return nil }
        return PaywallMessage("paywall.card.save", ["percent": String(percent)])
    }

    private static func isPlan(_ product: PaywallProduct, _ unit: String) -> Bool {
        guard let period = SubscriptionCopy.parsePeriod(product.subscriptionPeriod) else { return false }
        return period.count == 1 && period.unit.uppercased() == unit
    }

    public static func perDayLine(_ product: PaywallProduct, locale: Locale = .current) -> PaywallMessage? {
        PaywallSavings.perDayString(product, locale: locale).map { PaywallMessage("paywall.card.per_day", ["perDay": $0]) }
    }

    public static func trialRow(_ product: PaywallProduct, _ eligibility: IntroOfferEligibility?) -> (title: PaywallMessage, detail: PaywallMessage)? {
        guard let days = trialDays(product, eligibility) else { return nil }
        return (counted("paywall.card.trial", days), PaywallMessage("paywall.card.trial.detail"))
    }

    public static func startLines(_ copy: SubscriptionCopy.OfferCopy?, trial: Bool, purchasing: Bool) -> (first: PaywallMessage, second: PaywallMessage?) {
        if purchasing { return (PaywallMessage("paywall.cta.waiting"), nil) }
        guard let copy else { return (PaywallMessage("paywall.cta.subscribe"), nil) }
        if copy.oneTime { return (PaywallMessage("paywall.cta.lifetime"), PaywallMessage("paywall.cta.lifetime_price", ["price": copy.priceString])) }
        let values = ["price": copy.priceString, "cadence": copy.cadence]
        return trial
            ? (PaywallMessage("paywall.cta.trial"), PaywallMessage("paywall.cta.trial_price", values))
            : (PaywallMessage("paywall.cta.subscribe"), PaywallMessage("paywall.cta.subscribe_price", values))
    }

    public static func finePrint(_ copy: SubscriptionCopy.OfferCopy?, trialDays: Int?) -> PaywallMessage {
        if let copy, copy.oneTime { return PaywallMessage("paywall.fine.lifetime") }
        guard let copy, let trialDays, !copy.cadence.isEmpty else { return PaywallMessage("paywall.fine.renews") }
        return counted("paywall.fine.trial", trialDays, ["price": copy.priceString, "cadence": copy.cadence])
    }

    public struct SheetRow: Equatable {
        public let title: PaywallMessage
        public let detail: PaywallMessage?
        public let perDay: PaywallMessage?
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

    public static func reminderStep(_ product: PaywallProduct, _ eligibility: IntroOfferEligibility?, permission: TrialReminder.Permission, now: Double, daysBefore: Int = TrialReminderLead.standard, timeZone: TimeZone = .current) -> TrialTimeline.Timeline? {
        guard permission != .denied, let days = trialDays(product, eligibility) else { return nil }
        let choices = TrialReminderLead.choices(trialDays: days)
        guard !choices.isEmpty else { return nil }
        let lead = choices.contains(daysBefore) ? daysBefore : (choices.last ?? daysBefore)
        let timeline = TrialTimeline.prospective(now: now, trialDays: days, daysBefore: lead, timeZone: timeZone)
        guard timeline.reminderDayIndex != nil, timeline.reminderAt != nil else { return nil }
        return timeline
    }

    public static func reminderChoices(_ product: PaywallProduct, _ eligibility: IntroOfferEligibility?, now: Double, timeZone: TimeZone = .current) -> [(daysBefore: Int, remindAt: Double)] {
        guard let days = trialDays(product, eligibility) else { return [] }
        return TrialReminderLead.choices(trialDays: days).compactMap { lead in
            TrialTimeline.prospective(now: now, trialDays: days, daysBefore: lead, timeZone: timeZone).reminderAt.map { (lead, $0) }
        }
    }

    public static func daysBefore(_ timeline: TrialTimeline.Timeline) -> Int? {
        timeline.reminderDayIndex.map { timeline.totalDays - $0 }
    }
}
