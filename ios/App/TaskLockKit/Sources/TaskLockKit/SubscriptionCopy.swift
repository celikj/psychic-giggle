import Foundation

public struct PaywallIntroPrice: Equatable, Sendable, Encodable {
    public var price: Double
    public var priceString: String
    public var cycles: Int
    public var periodUnit: String
    public var periodNumberOfUnits: Int

    public init(price: Double, priceString: String, cycles: Int, periodUnit: String, periodNumberOfUnits: Int) {
        self.price = price
        self.priceString = priceString
        self.cycles = cycles
        self.periodUnit = periodUnit
        self.periodNumberOfUnits = periodNumberOfUnits
    }
}

public struct PaywallProduct: Equatable, Sendable, Encodable {
    public var identifier: String
    public var title: String?
    public var priceString: String
    public var price: Double
    public var subscriptionPeriod: String?
    public var introPrice: PaywallIntroPrice?
    public var currencyCode: String?
    public var oneTime: Bool?

    public init(identifier: String, title: String? = nil, priceString: String, price: Double = 0, subscriptionPeriod: String?, introPrice: PaywallIntroPrice? = nil, currencyCode: String? = nil, oneTime: Bool? = nil) {
        self.identifier = identifier
        self.title = title
        self.priceString = priceString
        self.price = price
        self.subscriptionPeriod = subscriptionPeriod
        self.introPrice = introPrice
        self.currencyCode = currencyCode
        self.oneTime = oneTime
    }

    public var isOneTime: Bool { oneTime == true }

    public static func isoPeriod(unit: String, value: Int) -> String? {
        let letters = ["DAY": "D", "WEEK": "W", "MONTH": "M", "YEAR": "Y"]
        guard let letter = letters[unit.uppercased()], value > 0 else { return nil }
        return "P" + String(value) + letter
    }
}

public struct BillingPeriod: Equatable, Sendable {
    public let count: Int
    public let unit: String

    public init(count: Int, unit: String) {
        self.count = count
        self.unit = unit
    }
}

public enum SubscriptionCopy {
    public static func parsePeriod(_ iso: String?) -> BillingPeriod? {
        guard let iso else { return nil }
        let text = iso.trimmingCharacters(in: .whitespaces).uppercased()
        guard text.first == "P" else { return nil }
        var index = text.index(after: text.startIndex)
        while index < text.endIndex, text[index].isASCII, text[index].isNumber { index = text.index(after: index) }
        guard let count = Int(text[text.index(after: text.startIndex)..<index]) else { return nil }
        let rest = text[index...]
        guard rest.count == 1 else { return nil }
        let units = ["D": "DAY", "W": "WEEK", "M": "MONTH", "Y": "YEAR"]
        guard let unit = units[String(rest)] else { return nil }
        return BillingPeriod(count: count, unit: unit)
    }

    public static func countedUnits(_ count: Int, _ unit: String, resolve: (PaywallMessage) -> String = PaywallCopy.englishText) -> String {
        let names = ["DAY": "day", "WEEK": "week", "MONTH": "month", "YEAR": "year"]
        guard let name = names[unit.uppercased()] else {
            return resolve(PaywallMessage("billing.period.count", ["count": String(count)]))
        }
        return resolve(PaywallMessage("billing.unit." + name + (count == 1 ? ".one" : ".other"), ["count": String(count)]))
    }

    public static func cadence(_ period: BillingPeriod?, resolve: (PaywallMessage) -> String = PaywallCopy.englishText) -> String? {
        guard let period else { return nil }
        let names = ["YEAR": "billing.per.year", "MONTH": "billing.per.month", "WEEK": "billing.per.week", "DAY": "billing.per.day"]
        if period.count == 1, let key = names[period.unit] { return resolve(PaywallMessage(key)) }
        return resolve(PaywallMessage("billing.per.duration", ["duration": countedUnits(period.count, period.unit, resolve: resolve)]))
    }

    public static func planName(_ period: BillingPeriod?, resolve: (PaywallMessage) -> String = PaywallCopy.englishText) -> String? {
        guard let period else { return nil }
        let names = ["YEAR": "annual", "MONTH": "monthly", "WEEK": "weekly", "DAY": "daily"]
        if period.count == 1, let key = names[period.unit] { return resolve(PaywallMessage(key)) }
        return resolve(PaywallMessage("every", ["value": countedUnits(period.count, period.unit, resolve: resolve)]))
    }

    public struct OfferCopy: Equatable, Sendable {
        public let planName: String
        public let priceString: String
        public let cadence: String
        public let offerNote: String?
        public let terms: String
        public let oneTime: Bool

        public init(planName: String, priceString: String, cadence: String, offerNote: String?, terms: String, oneTime: Bool = false) {
            self.planName = planName
            self.priceString = priceString
            self.cadence = cadence
            self.offerNote = offerNote
            self.terms = terms
            self.oneTime = oneTime
        }
    }

    public static func offerCopy(
        _ product: PaywallProduct,
        _ eligibility: IntroOfferEligibility?,
        resolve: (PaywallMessage) -> String = PaywallCopy.englishText
    ) -> OfferCopy {
        if product.isOneTime {
            return OfferCopy(
                planName: resolve(PaywallMessage("lifetime")),
                priceString: product.priceString,
                cadence: "",
                offerNote: nil,
                terms: resolve(PaywallMessage("paid.once.no.subscription", ["price": product.priceString])),
                oneTime: true
            )
        }
        let period = parsePeriod(product.subscriptionPeriod)
        let cadenceText = cadence(period, resolve: resolve) ?? ""
        let title = product.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let planText = planName(period, resolve: resolve) ?? title
        let plan = planText.isEmpty ? resolve(PaywallMessage("subscription")) : planText
        let billed = cadenceText.isEmpty ? product.priceString : product.priceString + " " + cadenceText

        guard eligibility == .eligible, let intro = product.introPrice, intro.periodNumberOfUnits > 0 else {
            return OfferCopy(
                planName: plan,
                priceString: product.priceString,
                cadence: cadenceText,
                offerNote: nil,
                terms: resolve(PaywallMessage("renews.automatically.until.cancelled.manage.or.cancel", ["billed": billed]))
            )
        }

        let introSpan = countedUnits(intro.periodNumberOfUnits, intro.periodUnit, resolve: resolve)
        if intro.price == 0 {
            let values = ["introSpan": introSpan, "billed": billed]
            return OfferCopy(
                planName: plan,
                priceString: product.priceString,
                cadence: cadenceText,
                offerNote: resolve(PaywallMessage("free.then", values)),
                terms: resolve(PaywallMessage("free.for.then.the.subscription.renews.automatically", values))
            )
        }

        let introSpanTotal = intro.cycles > 1
            ? countedUnits(intro.periodNumberOfUnits * intro.cycles, intro.periodUnit, resolve: resolve)
            : introSpan
        let values = ["priceString": intro.priceString, "introSpanTotal": introSpanTotal, "billed": billed]
        return OfferCopy(
            planName: plan,
            priceString: product.priceString,
            cadence: cadenceText,
            offerNote: resolve(PaywallMessage("for.then", values)),
            terms: resolve(PaywallMessage("for.the.first.then.renews.automatically.until", values))
        )
    }
}

public enum PaywallCopy {
    public static let english: [String: String] = [
        "annual": "Annual",
        "monthly": "Monthly",
        "weekly": "Weekly",
        "daily": "Daily",
        "every": "Every {value}",
        "subscription": "Subscription",
        "lifetime": "Lifetime",
        "billing.period.count": "{count} billing periods",
        "billing.per.year": "per year",
        "billing.per.month": "per month",
        "billing.per.week": "per week",
        "billing.per.day": "per day",
        "billing.per.duration": "per {duration}",
        "renews.automatically.until.cancelled.manage.or.cancel": "{billed}. Renews automatically until cancelled. Manage or cancel anytime in your App Store settings.",
        "free.then": "{introSpan} free, then {billed}",
        "free.for.then.the.subscription.renews.automatically": "Free for {introSpan}, then {billed}. The subscription renews automatically until cancelled. Cancel at least 24 hours before the trial ends to avoid being charged. Manage or cancel anytime in your App Store settings.",
        "for.then": "{priceString} for {introSpanTotal}, then {billed}",
        "for.the.first.then.renews.automatically.until": "{priceString} for the first {introSpanTotal}, then {billed}. Renews automatically until cancelled. Manage or cancel anytime in your App Store settings.",
        "paid.once.no.subscription": "{price}, paid once. This is not a subscription: nothing renews and there is nothing to cancel.",
        "the.app.store.isn.t.reachable.right": "The App Store isn't reachable right now. Please try again in a moment.",
        "the.app.store.finished.but.premium.didn": "The App Store finished, but Premium didn't unlock. Tap Restore Purchases, or try again in a moment.",
        "you.appear.to.be.offline.check.your": "You appear to be offline. Check your connection and try again.",
        "purchases.are.turned.off.on.this.device": "Purchases are turned off on this device (Settings › Screen Time › Content & Privacy Restrictions).",
        "this.plan.isn.t.available.right.now": "This plan isn't available right now. Please try again later.",
        "this.apple.account.already.has.tap.restore": "This Apple Account already has {premiumName}. Tap Restore Purchases to unlock it here.",
        "a.purchase.is.already.in.progress.please": "A purchase is already in progress. Please wait a moment.",
        "the.app.store.ran.into.a.problem": "The App Store ran into a problem. Please try again.",
        "the.purchase.couldn.t.be.completed.please": "The purchase couldn't be completed. Please try again. (error {code})",
        "your.purchase.is.waiting.for.approval.for": "Your purchase is waiting for approval (for example Ask to Buy). Premium unlocks automatically once it's approved.",
        "premium.restored": "Premium restored.",
        "no.active.subscription.was.found.for.this": "No active {appName} subscription was found for this Apple Account.",
        "purchases.couldn.t.be.restored.please.try": "Purchases couldn't be restored. Please try again. (error {code})",
        "offering.is.configured.but.returned.no.purchasable": "Offering \"{identifier}\" is configured but returned no purchasable products. Check that the products are attached to it and fetchable from App Store Connect.",
        "revenuecat.has.no.current.offering.configured.for": "RevenueCat has no current offering configured for this app.",
        "paywall.reminder.title": "Your free trial ends on {date}",
        "paywall.reminder.body": "Unless you've cancelled, {premiumName} renews on {date} at {price} {cadence}. To avoid the charge, cancel before {cancelDate}, {cancelTime} in your App Store settings.",
        "paywall.reminder.body_no_price": "Unless you've cancelled, {premiumName} renews on {date}. To avoid the charge, cancel before {cancelDate}, {cancelTime} in your App Store settings.",
        "billing.unit.day.one": "{count} day",
        "billing.unit.day.other": "{count} days",
        "billing.unit.week.one": "{count} week",
        "billing.unit.week.other": "{count} weeks",
        "billing.unit.month.one": "{count} month",
        "billing.unit.month.other": "{count} months",
        "billing.unit.year.one": "{count} year",
        "billing.unit.year.other": "{count} years",
    ]

    public static func fill(_ template: String, _ values: [String: String]) -> String {
        values.reduce(template) { text, pair in
            text.replacingOccurrences(of: "{" + pair.key + "}", with: pair.value)
        }
    }

    public static func named(_ text: String, english: String) -> String {
        let order = placeholders(in: english)
        let characters = Array(text)
        var result = ""
        var index = 0
        while index < characters.count {
            let character = characters[index]
            guard character == "%" else {
                result.append(character)
                index += 1
                continue
            }
            var end = index + 1
            var digits = ""
            while end < characters.count, characters[end].isASCII, characters[end].isNumber {
                digits.append(characters[end])
                end += 1
            }
            let isSpecifier = !digits.isEmpty && end + 1 < characters.count && characters[end] == "$" && characters[end + 1] == "@"
            if isSpecifier, let position = Int(digits), position >= 1, position <= order.count {
                result.append("{" + order[position - 1] + "}")
                index = end + 2
            } else {
                result.append(character)
                index += 1
            }
        }
        return result
    }

    private static func placeholders(in template: String) -> [String] {
        var names: [String] = []
        var rest = Substring(template)
        while let open = rest.range(of: "{"), let close = rest[open.upperBound...].firstIndex(of: "}") {
            let name = rest[open.upperBound..<close]
            if !name.isEmpty, name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) { names.append(String(name)) }
            rest = rest[close...].dropFirst()
        }
        return names
    }

    public static func englishText(for message: PaywallMessage) -> String {
        fill(english[message.key] ?? message.key, message.values)
    }
}

public enum PaywallDates {
    private static func style(_ locale: Locale, _ timeZone: TimeZone) -> Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: Calendar(identifier: .gregorian), timeZone: timeZone)
    }

    public static func date(_ ms: Double, now: Date = Date(), locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        let date = Date(timeIntervalSince1970: ms / 1000)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
        let format = style(locale, timeZone)
        return sameYear
            ? date.formatted(format.month(.abbreviated).day())
            : date.formatted(format.month(.abbreviated).day().year())
    }

    public static func time(_ ms: Double, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        Date(timeIntervalSince1970: ms / 1000).formatted(style(locale, timeZone).hour().minute())
    }
}
