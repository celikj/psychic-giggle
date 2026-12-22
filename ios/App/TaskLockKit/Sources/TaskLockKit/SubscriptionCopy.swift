import Foundation

// The offer copy of the native paywall (roadmap P2-05b): a port of
// src/lib/subscriptionCopy.ts, held by SubscriptionCopyTests.swift to the same
// cases as its Vitest file. Nothing here imports RevenueCat or StoreKit:
// PurchaseService (App target) maps the SDK's product into `PaywallProduct`.
//
// App Review guideline 3.1.2(c) requires the amount that will actually be
// billed to be at least as clear and conspicuous as any free trial or
// introductory price. TaskLock was rejected under it, so every line is built
// here from the structured numbers, and an offer is stated only when RevenueCat
// confirmed this Apple ID can still get it (`IntroOfferEligibility`).
//
// Sentences are catalog keys with their English source in `PaywallCopy.english`:
// for the ones the web layer had, the same keys and texts as its messages
// (frozen in scripts/native-strings/web-messages.json). Every key, the unit
// words ("7 days") included, is in the App catalog in five languages:
// scripts/sync-native-strings.mjs writes it from
// scripts/native-strings/paywall-copy.json, and scripts/paywall-copy.test.mjs
// holds that file to this table and to the catalog.

/// The slice of a store product's introductory price the copy reads (RevenueCat's `IntroPrice`).
/// Encoded, it is the shape the web layer reads (`introPrice` of a package), as the Capacitor plugin handed it over.
public struct PaywallIntroPrice: Equatable, Sendable, Encodable {
    /// 0 for a free trial; non-zero for discounted introductory pricing.
    public var price: Double
    public var priceString: String
    /// Billing periods the offer covers, e.g. 3 months at the intro price.
    public var cycles: Int
    /// DAY, WEEK, MONTH or YEAR.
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

/// The slice of a store product the paywall reads (RevenueCat's `StoreProduct`).
/// Named apart from it: the App target imports both modules, and a file there
/// must never have to qualify either.
/// Encoded, it is the `product` of a package as the web layer reads it (RevenueCat's `PurchasesStoreProduct`).
public struct PaywallProduct: Equatable, Sendable, Encodable {
    /// The store product identifier.
    public var identifier: String
    /// The store's title. Only a last resort for the plan name.
    public var title: String?
    /// The store's formatted price: the most prominent type on the row.
    public var priceString: String
    /// The same price as a number, as the bridge hands it to the web layer.
    public var price: Double
    /// ISO 8601 duration, e.g. P1M, P1Y, P3M. Nil when the store gave none.
    public var subscriptionPeriod: String?
    public var introPrice: PaywallIntroPrice?
    /// The ISO 4217 code of the price's currency (P3-23: the per-day price is written in it). Nil when the store gave none; then no per-day price is shown. Encoded only when present, so the shape the web layer read is unchanged.
    public var currencyCode: String?
    /// True for a one-time purchase (the lifetime plan, a non-consumable): no period, nothing renews. Nil for a subscription, and then it is not encoded, so the shape the web layer read is unchanged.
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

    /// Whether this is a one-time purchase rather than a subscription.
    public var isOneTime: Bool { oneTime == true }

    /// `P1Y` for a year and `P3M` for three months, from a period's unit (DAY, WEEK, MONTH, YEAR) and its length; nil for any other unit.
    public static func isoPeriod(unit: String, value: Int) -> String? {
        let letters = ["DAY": "D", "WEEK": "W", "MONTH": "M", "YEAR": "Y"]
        guard let letter = letters[unit.uppercased()], value > 0 else { return nil }
        return "P" + String(value) + letter
    }
}

/// A billing period read from the store's ISO 8601 duration.
public struct BillingPeriod: Equatable, Sendable {
    public let count: Int
    /// DAY, WEEK, MONTH or YEAR.
    public let unit: String

    public init(count: Int, unit: String) {
        self.count = count
        self.unit = unit
    }
}

public enum SubscriptionCopy {
    /// "P1M" -> one month, "P3M" -> three; nil for anything unparseable, rather than a guess (`^\d+` is ASCII digits, as in the TypeScript).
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

    /// "7 days", "1 month": the unit words, which the web layer had from Intl's long format and this build has from the catalog: `billing.unit.<unit>.one` for 1 and `.other` for more, each with `{count}`, through `resolve`. A unit this build doesn't know gets the generic phrase.
    public static func countedUnits(_ count: Int, _ unit: String, resolve: (PaywallMessage) -> String = PaywallCopy.englishText) -> String {
        let names = ["DAY": "day", "WEEK": "week", "MONTH": "month", "YEAR": "year"]
        guard let name = names[unit.uppercased()] else {
            return resolve(PaywallMessage("billing.period.count", ["count": String(count)]))
        }
        return resolve(PaywallMessage("billing.unit." + name + (count == 1 ? ".one" : ".other"), ["count": String(count)]))
    }

    /// "per year" for P1Y, "per 3 months" for P3M, in the screen's language; nil when the store gave no period.
    public static func cadence(_ period: BillingPeriod?, resolve: (PaywallMessage) -> String = PaywallCopy.englishText) -> String? {
        guard let period else { return nil }
        let names = ["YEAR": "billing.per.year", "MONTH": "billing.per.month", "WEEK": "billing.per.week", "DAY": "billing.per.day"]
        if period.count == 1, let key = names[period.unit] { return resolve(PaywallMessage(key)) }
        return resolve(PaywallMessage("billing.per.duration", ["duration": countedUnits(period.count, period.unit, resolve: resolve)]))
    }

    /// "Annual" for P1Y, "Monthly" for P1M, "Every 3 months" for P3M, in the screen's language; nil when the store gave no period, and the caller falls back to the title.
    public static func planName(_ period: BillingPeriod?, resolve: (PaywallMessage) -> String = PaywallCopy.englishText) -> String? {
        guard let period else { return nil }
        let names = ["YEAR": "annual", "MONTH": "monthly", "WEEK": "weekly", "DAY": "daily"]
        if period.count == 1, let key = names[period.unit] { return resolve(PaywallMessage(key)) }
        return resolve(PaywallMessage("every", ["value": countedUnits(period.count, period.unit, resolve: resolve)]))
    }

    /// Everything the paywall needs to describe one package, with the billed amount present in every line that mentions an offer.
    public struct OfferCopy: Equatable, Sendable {
        /// Plan name, e.g. "Annual". Never carries offer wording.
        public let planName: String
        /// The billed amount: the most prominent thing in the row.
        public let priceString: String
        /// Billing cadence under the price, e.g. "per year". Empty when the store gave no period.
        public let cadence: String
        /// Offer line, only when there is one. Always names the billed amount, e.g. "7 days free, then $29.99 per year".
        public let offerNote: String?
        /// Full-sentence disclosure for the terms block.
        public let terms: String
        /// A one-time purchase (the lifetime plan): every line says it is paid once and nothing renews.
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

    /// The copy for one package. `eligibility` is required on purpose: the intro offer is described only when it is `eligible`; `ineligible`, `unknown` and nil (not checked yet) all get the plain price, because a trial that can't be confirmed must never be promised.
    /// - Parameter resolve: Turns a message into the sentence the screen shows. The default gives the English source; the screen passes its catalog lookup, so a translation lands inside a composed sentence too.
    public static func offerCopy(
        _ product: PaywallProduct,
        _ eligibility: IntroOfferEligibility?,
        resolve: (PaywallMessage) -> String = PaywallCopy.englishText
    ) -> OfferCopy {
        // The lifetime plan: paid once, so no cadence, no offer and no word of renewing.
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
        // "$29.99 per year", or just "$29.99" when the store didn't give a period.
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

        // Discounted introductory pricing rather than a free trial.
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

/// The English source of every sentence the paywall composes from parts, by
/// catalog key. For the keys the web layer also has, the text is exactly its
/// message's English; the `paywall.reminder.*` keys are plan section 3.9's.
/// A screen resolves a message through the catalog (`PaywallText.message` in
/// the App target); `englishText` is what a resolver that has no catalog gives.
///
/// A `{name}` in a template is filled from the message's values at run time,
/// or, for `{appName}` and `{premiumName}`, by the screen, from `AppBrand`:
/// no template spells the app's name.
public enum PaywallCopy {
    public static let english: [String: String] = [
        // Plan names, cadences and units (subscriptionCopy.ts).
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
        // The per-plan terms and offer notes (subscriptionCopy.ts).
        "renews.automatically.until.cancelled.manage.or.cancel": "{billed}. Renews automatically until cancelled. Manage or cancel anytime in your App Store settings.",
        "free.then": "{introSpan} free, then {billed}",
        "free.for.then.the.subscription.renews.automatically": "Free for {introSpan}, then {billed}. The subscription renews automatically until cancelled. Cancel at least 24 hours before the trial ends to avoid being charged. Manage or cancel anytime in your App Store settings.",
        "for.then": "{priceString} for {introSpanTotal}, then {billed}",
        "for.the.first.then.renews.automatically.until": "{priceString} for the first {introSpanTotal}, then {billed}. Renews automatically until cancelled. Manage or cancel anytime in your App Store settings.",
        "paid.once.no.subscription": "{price}, paid once. This is not a subscription: nothing renews and there is nothing to cancel.",
        // The purchase-flow notices (purchases.ts), which PurchaseRules carries by these keys.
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
        // Why the offerings are unavailable (useMonetization.ts): the store's own sentence, shown small and dim.
        "offering.is.configured.but.returned.no.purchasable": "Offering \"{identifier}\" is configured but returned no purchasable products. Check that the products are attached to it and fetchable from App Store Connect.",
        "revenuecat.has.no.current.offering.configured.for": "RevenueCat has no current offering configured for this app.",
        // The reminder notification (docs/research/native-paywall-plan.md, section 3.9).
        "paywall.reminder.title": "Your free trial ends on {date}",
        "paywall.reminder.body": "Unless you've cancelled, {premiumName} renews on {date} at {price} {cadence}. To avoid the charge, cancel before {cancelDate}, {cancelTime} in your App Store settings.",
        "paywall.reminder.body_no_price": "Unless you've cancelled, {premiumName} renews on {date}. To avoid the charge, cancel before {cancelDate}, {cancelTime} in your App Store settings.",
        // The unit words, which the web layer had from Intl's long format ("7 days"): one form for 1 and one for more, each with the count (`SubscriptionCopy.countedUnits`).
        "billing.unit.day.one": "{count} day",
        "billing.unit.day.other": "{count} days",
        "billing.unit.week.one": "{count} week",
        "billing.unit.week.other": "{count} weeks",
        "billing.unit.month.one": "{count} month",
        "billing.unit.month.other": "{count} months",
        "billing.unit.year.one": "{count} year",
        "billing.unit.year.other": "{count} years",
    ]

    /// A template with `{name}` placeholders filled. A name the template doesn't have is left unused; a placeholder with no value stays as written.
    public static func fill(_ template: String, _ values: [String: String]) -> String {
        values.reduce(template) { text, pair in
            text.replacingOccurrences(of: "{" + pair.key + "}", with: pair.value)
        }
    }

    /// The catalog's text of a template with its placeholders named again, ready for `fill`: the catalog spells each as `%N$@`, N its place in the English (`scripts/sync-native-strings.mjs`), so a translation may reorder them. The English source itself, a specifier the English has no placeholder for, and anything else that is not `%N$@` stay as written.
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

    /// The `{name}` placeholders of a template, in the order it has them.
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

    /// The English sentence of a message: its template with the values filled in. `{appName}` and `{premiumName}` are the screen's to fill.
    public static func englishText(for message: PaywallMessage) -> String {
        fill(english[message.key] ?? message.key, message.values)
    }
}

/// The paywall's dates, in the locale's format (plan section 3): a medium date
/// without a year ("Dec 11"), with the year when it differs from the current
/// one ("Dec 11, 2026"), and a short time ("10:00 AM").
public enum PaywallDates {
    private static func style(_ locale: Locale, _ timeZone: TimeZone) -> Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: Calendar(identifier: .gregorian), timeZone: timeZone)
    }

    /// The date of an instant (epoch milliseconds), as the paywall writes one.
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

    /// The time of day of an instant (epoch milliseconds), as every text about avoiding the charge names it.
    public static func time(_ ms: Double, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        Date(timeIntervalSince1970: ms / 1000).formatted(style(locale, timeZone).hour().minute())
    }
}
