import Foundation
import XCTest
import TaskLockKit

/// `SubscriptionCopy`, `TrialTimeline.trialOffer` and `PaywallDates` answer as
/// src/lib/subscriptionCopy.ts and src/lib/trialTimeline.ts do (roadmap
/// P2-05b); the cases follow their Vitest files.
final class SubscriptionCopyTests: XCTestCase {
    private let trial = PaywallIntroPrice(price: 0, priceString: "$0.00", cycles: 1, periodUnit: "DAY", periodNumberOfUnits: 7)
    private let paidIntro = PaywallIntroPrice(price: 0.99, priceString: "$0.99", cycles: 3, periodUnit: "MONTH", periodNumberOfUnits: 1)

    private func product(
        _ identifier: String = "tasklock_premium_annual",
        title: String? = nil,
        price: String = "$29.99",
        period: String? = "P1Y",
        intro: PaywallIntroPrice? = nil
    ) -> PaywallProduct {
        PaywallProduct(identifier: identifier, title: title, priceString: price, subscriptionPeriod: period, introPrice: intro)
    }

    /// ICU puts a narrow no-break space between a time and its day period. The copy is compared with plain spaces.
    private func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{202F}", with: " ").replacingOccurrences(of: "\u{00A0}", with: " ")
    }

    // MARK: parsePeriod

    func testParsePeriodReadsTheIso8601Durations() {
        XCTAssertEqual(SubscriptionCopy.parsePeriod("P1Y"), BillingPeriod(count: 1, unit: "YEAR"))
        XCTAssertEqual(SubscriptionCopy.parsePeriod("P1M"), BillingPeriod(count: 1, unit: "MONTH"))
        XCTAssertEqual(SubscriptionCopy.parsePeriod("P3M"), BillingPeriod(count: 3, unit: "MONTH"))
        XCTAssertEqual(SubscriptionCopy.parsePeriod("P1W"), BillingPeriod(count: 1, unit: "WEEK"))
        XCTAssertEqual(SubscriptionCopy.parsePeriod("P7D"), BillingPeriod(count: 7, unit: "DAY"))
        XCTAssertEqual(SubscriptionCopy.parsePeriod(" p1y "), BillingPeriod(count: 1, unit: "YEAR"))
    }

    func testParsePeriodReturnsNilRatherThanGuessing() {
        let unreadable: [String?] = [nil, "", "1 year", "P", "PM", "P1X", "P1Y1", "Y1", "P-1Y"]
        for text in unreadable {
            XCTAssertNil(SubscriptionCopy.parsePeriod(text), text ?? "nil")
        }
        XCTAssertEqual(PaywallProduct.isoPeriod(unit: "year", value: 1), "P1Y")
        XCTAssertEqual(PaywallProduct.isoPeriod(unit: "MONTH", value: 3), "P3M")
        XCTAssertNil(PaywallProduct.isoPeriod(unit: "FORTNIGHT", value: 1))
        XCTAssertNil(PaywallProduct.isoPeriod(unit: "DAY", value: 0))
    }

    // MARK: offerCopy

    func testNamesThePlanAndCadenceFromThePeriodNotTheStoreListing() {
        let copy = SubscriptionCopy.offerCopy(product(title: "7 DAYS FREE!"), .eligible)
        XCTAssertEqual(copy.planName, "Annual")
        XCTAssertEqual(copy.cadence, "per year")
        XCTAssertEqual(copy.priceString, "$29.99")
        XCTAssertNil(copy.offerNote)
    }

    func testTheLifetimePlanIsPaidOnceAndNeverRenews() {
        let lifetime = PaywallProduct(identifier: "tasklock_lifetime", title: "Steadlock Lifetime", priceString: "$79.99", subscriptionPeriod: nil, introPrice: trial, oneTime: true)
        for eligibility: IntroOfferEligibility? in [.eligible, .ineligible, nil] {
            let copy = SubscriptionCopy.offerCopy(lifetime, eligibility)
            XCTAssertEqual(copy.planName, "Lifetime")
            XCTAssertEqual(copy.priceString, "$79.99")
            XCTAssertEqual(copy.cadence, "")
            XCTAssertNil(copy.offerNote)
            XCTAssertTrue(copy.oneTime)
            XCTAssertEqual(copy.terms, "$79.99, paid once. This is not a subscription: nothing renews and there is nothing to cancel.")
            XCTAssertFalse(copy.terms.contains("Renews"))
        }
        // A subscription is never one-time, and a product with no period that is not marked one-time keeps the subscription wording.
        XCTAssertFalse(SubscriptionCopy.offerCopy(product(), .eligible).oneTime)
        XCTAssertFalse(product().isOneTime)
        XCTAssertFalse(SubscriptionCopy.offerCopy(product(period: nil), nil).oneTime)
    }

    func testHandlesMultiUnitPeriods() {
        let copy = SubscriptionCopy.offerCopy(product("q", price: "$9.99", period: "P3M"), .eligible)
        XCTAssertEqual(copy.planName, "Every 3 months")
        XCTAssertEqual(copy.cadence, "per 3 months")
    }

    // The rejection: a trial must never appear without the amount billed after it.
    func testStatesTheBilledAmountAlongsideAFreeTrial() {
        let copy = SubscriptionCopy.offerCopy(product(intro: trial), .eligible)
        XCTAssertEqual(copy.offerNote, "7 days free, then $29.99 per year")
        XCTAssertTrue(copy.terms.hasPrefix("Free for 7 days, then $29.99 per year."), copy.terms)
        XCTAssertTrue(copy.terms.contains("Cancel at least 24 hours before the trial ends"), copy.terms)
    }

    func testStatesTheBilledAmountAlongsideDiscountedIntroductoryPricing() {
        let copy = SubscriptionCopy.offerCopy(product("m", price: "$4.99", period: "P1M", intro: paidIntro), .eligible)
        XCTAssertEqual(copy.offerNote, "$0.99 for 3 months, then $4.99 per month")
        XCTAssertTrue(copy.terms.contains("$0.99 for the first 3 months, then $4.99 per month"), copy.terms)
    }

    func testSingularisesAOneUnitIntroPeriod() {
        let week = product("w", price: "$4.99", period: "P1W", intro: trial)
        XCTAssertEqual(SubscriptionCopy.offerCopy(week, .eligible).offerNote, "7 days free, then $4.99 per week")
        let month = PaywallIntroPrice(price: 0, priceString: "$0.00", cycles: 1, periodUnit: "MONTH", periodNumberOfUnits: 1)
        let monthly = product("m", price: "$4.99", period: "P1M", intro: month)
        XCTAssertEqual(SubscriptionCopy.offerCopy(monthly, .eligible).offerNote, "1 month free, then $4.99 per month")
    }

    func testNeverAdvertisesAnOfferTheStoreDidNotReport() {
        let copy = SubscriptionCopy.offerCopy(product("m", price: "$4.99", period: "P1M"), .eligible)
        XCTAssertNil(copy.offerNote)
        XCTAssertEqual(copy.terms, "$4.99 per month. Renews automatically until cancelled. Manage or cancel anytime in your App Store settings.")
    }

    func testDegradesSafelyWhenTheStoreGivesNoPeriod() {
        let copy = SubscriptionCopy.offerCopy(product(title: "  Plan  ", period: nil), .eligible)
        XCTAssertEqual(copy.planName, "Plan")
        XCTAssertEqual(copy.cadence, "")
        XCTAssertTrue(copy.terms.hasPrefix("$29.99. Renews automatically"), copy.terms)
        XCTAssertEqual(SubscriptionCopy.offerCopy(product("x", title: "  ", price: "$1", period: nil), .eligible).planName, "Subscription")
    }

    // MARK: offerCopy and trial eligibility

    func testShowsOnlyThePlainPriceWithoutADefiniteEligible() {
        let plain = SubscriptionCopy.OfferCopy(
            planName: "Annual",
            priceString: "$29.99",
            cadence: "per year",
            offerNote: nil,
            terms: "$29.99 per year. Renews automatically until cancelled. Manage or cancel anytime in your App Store settings."
        )
        let eligibilities: [IntroOfferEligibility?] = [.ineligible, .unknown, nil]
        for eligibility in eligibilities {
            XCTAssertEqual(SubscriptionCopy.offerCopy(product(intro: trial), eligibility), plain, "\(String(describing: eligibility))")
            let discounted = product("m", price: "$4.99", period: "P1M", intro: paidIntro)
            XCTAssertNil(SubscriptionCopy.offerCopy(discounted, eligibility).offerNote)
        }
    }

    // Guideline 3.1.2(c) holds on every branch: the billed amount is always the price.
    func testAlwaysStatesTheBilledAmountWhateverTheEligibility() {
        let eligibilities: [IntroOfferEligibility?] = [.eligible, .ineligible, .unknown, nil]
        for eligibility in eligibilities {
            let copy = SubscriptionCopy.offerCopy(product(intro: trial), eligibility)
            XCTAssertEqual(copy.priceString, "$29.99")
            XCTAssertEqual(copy.cadence, "per year")
            XCTAssertTrue(copy.terms.contains("$29.99 per year"), copy.terms)
            if let offerNote = copy.offerNote { XCTAssertTrue(offerNote.contains("$29.99 per year"), offerNote) }
        }
    }

    func testAResolverOfTheScreenLandsInsideComposedSentences() {
        let copy = SubscriptionCopy.offerCopy(product(intro: trial), .eligible) { message in
            "<" + message.key + (message.values.isEmpty ? "" : "+") + ">"
        }
        XCTAssertEqual(copy.planName, "<annual>")
        XCTAssertEqual(copy.cadence, "<billing.per.year>")
        XCTAssertEqual(copy.offerNote, "<free.then+>")
        XCTAssertEqual(copy.terms, "<free.for.then.the.subscription.renews.automatically+>")
        // A unit this build does not know gets the generic phrase.
        XCTAssertEqual(SubscriptionCopy.countedUnits(3, "FORTNIGHT"), "3 billing periods")
        XCTAssertEqual(SubscriptionCopy.countedUnits(1, "month"), "1 month")
        XCTAssertEqual(SubscriptionCopy.countedUnits(7, "DAY"), "7 days")
    }

    // MARK: The unit words are catalog keys too (the final audit's F8)

    /// "7 days" is `billing.unit.day.other` with the count, resolved as every composed sentence is: on the web build Intl gave these words, here the catalog does.
    func testTheUnitWordsAreCatalogKeysFilledThroughTheResolver() {
        let named: (PaywallMessage) -> String = { "<" + $0.key + ">" }
        XCTAssertEqual(SubscriptionCopy.countedUnits(1, "day", resolve: named), "<billing.unit.day.one>")
        XCTAssertEqual(SubscriptionCopy.countedUnits(7, "DAY", resolve: named), "<billing.unit.day.other>")
        XCTAssertEqual(SubscriptionCopy.countedUnits(2, "week", resolve: named), "<billing.unit.week.other>")
        XCTAssertEqual(SubscriptionCopy.countedUnits(1, "month", resolve: named), "<billing.unit.month.one>")
        XCTAssertEqual(SubscriptionCopy.countedUnits(3, "YEAR", resolve: named), "<billing.unit.year.other>")
        // A unit this build does not know gets the generic phrase's key.
        XCTAssertEqual(SubscriptionCopy.countedUnits(3, "FORTNIGHT", resolve: named), "<billing.period.count>")
        XCTAssertEqual(SubscriptionCopy.countedUnits(7, "days"), "7 billing periods")
        XCTAssertEqual(SubscriptionCopy.countedUnits(1, "year"), "1 year")
    }

    func testCadenceAndPlanNameResolveThroughTheScreen() {
        let named: (PaywallMessage) -> String = { "<" + $0.key + ">" }
        XCTAssertEqual(SubscriptionCopy.cadence(BillingPeriod(count: 1, unit: "YEAR"), resolve: named), "<billing.per.year>")
        XCTAssertEqual(SubscriptionCopy.cadence(BillingPeriod(count: 3, unit: "MONTH"), resolve: named), "<billing.per.duration>")
        XCTAssertNil(SubscriptionCopy.cadence(nil, resolve: named))
        XCTAssertEqual(SubscriptionCopy.planName(BillingPeriod(count: 1, unit: "MONTH"), resolve: named), "<monthly>")
        XCTAssertEqual(SubscriptionCopy.planName(BillingPeriod(count: 3, unit: "MONTH"), resolve: named), "<every>")
        XCTAssertNil(SubscriptionCopy.planName(nil, resolve: named))
    }

    /// A translation lands inside the composed sentences, the unit words included.
    func testATranslationLandsInsideTheComposedSentencesUnitWordsIncluded() {
        let german: [String: String] = [
            "annual": "Jährlich", "billing.per.year": "pro Jahr", "billing.unit.day.other": "{count} Tage",
            "free.then": "{introSpan} kostenlos, danach {billed}", "billing.unit.month.other": "{count} Monate",
            "billing.per.duration": "je {duration}", "every": "Alle {value}",
        ]
        let resolve: (PaywallMessage) -> String = { PaywallCopy.fill(german[$0.key] ?? "<" + $0.key + ">", $0.values) }
        let copy = SubscriptionCopy.offerCopy(product(intro: trial), .eligible, resolve: resolve)
        XCTAssertEqual(copy.planName, "Jährlich")
        XCTAssertEqual(copy.cadence, "pro Jahr")
        XCTAssertEqual(copy.offerNote, "7 Tage kostenlos, danach $29.99 pro Jahr")
        let quarterly = SubscriptionCopy.offerCopy(product("q", price: "$9.99", period: "P3M"), .eligible, resolve: resolve)
        XCTAssertEqual(quarterly.planName, "Alle 3 Monate")
        XCTAssertEqual(quarterly.cadence, "je 3 Monate")
    }

    /// The catalog spells a placeholder `%N$@`, N its place in the English. `named` gives it its `{name}` back, so `fill` fills a translation that reorders them.
    func testTheCatalogSSpecifiersAreNamedAgainInTheEnglishOrder() {
        let english = "Then {price} {cadence} from {date}."
        XCTAssertEqual(PaywallCopy.named("Dann %2$@ %1$@ ab %3$@.", english: english), "Dann {cadence} {price} ab {date}.")
        XCTAssertEqual(
            PaywallCopy.fill(PaywallCopy.named("Dann %2$@ %1$@ ab %3$@.", english: english), ["price": "$29.99", "cadence": "pro Jahr", "date": "11. Dez"]),
            "Dann pro Jahr $29.99 ab 11. Dez."
        )
        // The English source itself has no specifier and is given back as it is.
        XCTAssertEqual(PaywallCopy.named(english, english: english), english)
        // Not a specifier of this template: a place the English has no placeholder for, another format, a bare percent sign.
        XCTAssertEqual(PaywallCopy.named("%3$@ %2$lld 100% %$@ %1$@", english: "{count} times"), "%3$@ %2$lld 100% %$@ {count}")
        XCTAssertEqual(PaywallCopy.named("{count}%", english: "{count} times"), "{count}%")
        // A template without placeholders names none.
        XCTAssertEqual(PaywallCopy.named("%1$@", english: "Free"), "%1$@")
    }

    // MARK: trialOffer (the P1-02 rule, the same decision offerCopy makes)

    func testATrialIsOnlyDescribedToAnEligibleAppleID() {
        XCTAssertEqual(TrialTimeline.trialOffer(product(intro: trial), .eligible), .freeTrial(days: 7))
        XCTAssertEqual(TrialTimeline.trialOffer(product(intro: trial), .ineligible), .none)
        XCTAssertEqual(TrialTimeline.trialOffer(product(intro: trial), .unknown), .none)
        XCTAssertEqual(TrialTimeline.trialOffer(product(intro: trial), nil), .none)
        // A paid introductory price is not a free trial: its copy is the offer note, and there is no timeline.
        let discounted = product("m", price: "$4.99", period: "P1M", intro: paidIntro)
        XCTAssertEqual(TrialTimeline.trialOffer(discounted, .eligible), .none)
        XCTAssertNotNil(SubscriptionCopy.offerCopy(discounted, .eligible).offerNote)
    }

    func testTrialDaysAreWholeDaysOnly() {
        let month = PaywallIntroPrice(price: 0, priceString: "$0.00", cycles: 1, periodUnit: "MONTH", periodNumberOfUnits: 1)
        XCTAssertEqual(TrialTimeline.trialDays(fromIntro: month), nil)
        XCTAssertEqual(TrialTimeline.trialDays(fromIntro: trial), 7)
        XCTAssertEqual(TrialTimeline.trialDays(fromIntro: PaywallIntroPrice(price: 0, priceString: "$0", cycles: 2, periodUnit: "WEEK", periodNumberOfUnits: 1)), 14)
        XCTAssertNil(TrialTimeline.trialDays(fromIntro: nil))
        XCTAssertNil(TrialTimeline.trialDays(fromIntro: PaywallIntroPrice(price: 0, priceString: "$0", cycles: 1, periodUnit: "DAY", periodNumberOfUnits: 0)))
        // A month-long trial is the button ("Start free trial"), but no card.
        XCTAssertEqual(TrialTimeline.trialOffer(product(intro: month), .eligible), .freeTrial(days: nil))
    }

    func testOfferCopyAndTrialOfferAgreeOnEveryProductAndEligibility() {
        let products = [product(intro: trial), product(intro: paidIntro), product(), product(title: "Plan")]
        let eligibilities: [IntroOfferEligibility?] = [.eligible, .ineligible, .unknown, nil]
        for item in products {
            for eligibility in eligibilities {
                let stated = SubscriptionCopy.offerCopy(item, eligibility).offerNote?.contains(" free, then ") == true
                let offered = TrialTimeline.trialOffer(item, eligibility) != .none
                XCTAssertEqual(stated, offered, "\(item.identifier) \(String(describing: eligibility))")
            }
        }
    }

    // MARK: The English source of the composed sentences

    func testEveryTemplateResolvesAndNeverShowsItsBraces() {
        let values = [
            "code": "7", "count": "2", "value": "3 months", "duration": "3 months", "billed": "$1 per year",
            "introSpan": "7 days", "introSpanTotal": "1 month", "priceString": "$1", "identifier": "default",
            "appName": "App", "premiumName": "App Premium", "date": "Dec 11", "cancelDate": "Dec 13",
            "cancelTime": "10:00 AM", "price": "$1", "cadence": "per year",
        ]
        for key in PaywallCopy.english.keys {
            let text = PaywallCopy.englishText(for: PaywallMessage(key, values))
            XCTAssertFalse(text.contains("{"), "\(key): \(text)")
        }
        XCTAssertEqual(
            PaywallCopy.englishText(for: PaywallMessage("free.then", ["introSpan": "7 days", "billed": "$29.99 per year"])),
            "7 days free, then $29.99 per year"
        )
    }

    // MARK: Dates

    func testDatesAreTheLocalesMediumDateWithoutTheYearAndAShortTime() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let locale = Locale(identifier: "en_US")
        // 2026-12-11 15:00 UTC.
        let instant = 1_797_001_200_000.0
        XCTAssertEqual(PaywallDates.date(instant, now: Date(timeIntervalSince1970: 1_796_558_400), locale: locale, timeZone: zone), "Dec 11")
        XCTAssertEqual(plain(PaywallDates.time(instant, locale: locale, timeZone: zone)), "10:00 AM")
        // A day in another year than today's: with the year.
        XCTAssertEqual(PaywallDates.date(instant, now: Date(timeIntervalSince1970: 1_811_808_000), locale: locale, timeZone: zone), "Dec 11, 2026")
    }

    // MARK: The reminder's text (plan section 3.9)

    func testTheReminderTextNamesTheBillingDayTheChargeAndTheSafeDeadline() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let locale = Locale(identifier: "en_US")
        // 2026-12-06 12:00 UTC: a 7-day trial that ends on Dec 13 at 12:00.
        let start = 1_796_558_400_000.0
        let timeline = TrialTimeline.timeline(startedAt: start, endsAt: start + TrialTimeline.dayMs * 7, now: start, reminderHour: 10, timeZone: zone)
        let withPrice = TrialReminderContent.make(timeline: timeline, premiumName: "App Premium", product: product(intro: trial), locale: locale, timeZone: zone)
        XCTAssertEqual(plain(withPrice.title), "Your free trial ends on Dec 13")
        XCTAssertEqual(
            plain(withPrice.body),
            "Unless you've cancelled, App Premium renews on Dec 13 at $29.99 per year. To avoid the charge, cancel before Dec 12, 12:00 PM in your App Store settings."
        )
        // Without a known price and period: the second text, which promises nothing about the amount.
        let noProduct = TrialReminderContent.make(timeline: timeline, premiumName: "App Premium", product: nil, locale: locale, timeZone: zone)
        XCTAssertEqual(plain(noProduct.title), plain(withPrice.title))
        XCTAssertEqual(
            plain(noProduct.body),
            "Unless you've cancelled, App Premium renews on Dec 13. To avoid the charge, cancel before Dec 12, 12:00 PM in your App Store settings."
        )
        let noPeriod = TrialReminderContent.make(timeline: timeline, premiumName: "App Premium", product: product(period: nil), locale: locale, timeZone: zone)
        XCTAssertEqual(plain(noPeriod.body), plain(noProduct.body))
    }
}

/// `BillingIssueRules`: a renewal payment that failed, read from the `premium`
/// entitlement, and the Settings banner's two events. (In this file so the
/// test target's file list in the project stays as it is.)
@MainActor
final class BillingIssueTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_796_558_400)
    private let day: TimeInterval = 24 * 60 * 60

    private func entitlement(active: Bool, issue: Bool = true, unsubscribed: Bool = false, expiresIn days: Double? = 3) -> BillingIssueRules.Entitlement {
        BillingIssueRules.Entitlement(
            isActive: active,
            billingIssueDetectedAt: issue ? now.addingTimeInterval(-2 * day) : nil,
            unsubscribeDetectedAt: unsubscribed ? now.addingTimeInterval(-day) : nil,
            expirationDate: days.map { now.addingTimeInterval($0 * day) }
        )
    }

    // MARK: The rule

    func testNoEntitlementIsNoIssue() {
        XCTAssertEqual(BillingIssueRules.state(nil, now: now), .none)
    }

    func testAnActiveEntitlementWithoutAnIssueIsNoIssue() {
        XCTAssertEqual(BillingIssueRules.state(entitlement(active: true, issue: false), now: now), .none)
    }

    func testAnActiveEntitlementWithAnIssueIsInTheGracePeriod() {
        XCTAssertEqual(BillingIssueRules.state(entitlement(active: true), now: now), .inGracePeriod)
    }

    func testAnExpiredEntitlementWithAnIssueIsLapsedWithinTheRetryWindow() {
        XCTAssertEqual(BillingIssueRules.state(entitlement(active: false, expiresIn: -1), now: now), .lapsed)
        XCTAssertEqual(BillingIssueRules.state(entitlement(active: false, expiresIn: -60), now: now), .lapsed)
    }

    func testAnExpiredEntitlementPastTheRetryWindowIsNoIssue() {
        XCTAssertEqual(BillingIssueRules.state(entitlement(active: false, expiresIn: -61), now: now), .none)
    }

    func testAnExpiredEntitlementWithoutAnExpirationDateIsNoIssue() {
        XCTAssertEqual(BillingIssueRules.state(entitlement(active: false, expiresIn: nil), now: now), .none)
    }

    func testAnExpiredEntitlementWithoutAnIssueIsNoIssue() {
        XCTAssertEqual(BillingIssueRules.state(entitlement(active: false, issue: false, expiresIn: -1), now: now), .none)
    }

    func testRenewalTurnedOffHidesTheIssueInEitherState() {
        XCTAssertEqual(BillingIssueRules.state(entitlement(active: true, unsubscribed: true), now: now), .none)
        XCTAssertEqual(BillingIssueRules.state(entitlement(active: false, unsubscribed: true, expiresIn: -1), now: now), .none)
    }

    func testTheTelemetryValues() {
        XCTAssertNil(BillingIssueState.none.telemetryValue)
        XCTAssertEqual(BillingIssueState.inGracePeriod.telemetryValue, "grace")
        XCTAssertEqual(BillingIssueState.lapsed.telemetryValue, "lapsed")
    }

    // MARK: The banner's events

    private let suite = "test.tasklock.billing-issue"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var sink: RecordingTelemetrySink!
    private var telemetry: Telemetry!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        sink = RecordingTelemetrySink()
        telemetry = SharedJSON.telemetry(store: store, clock: ManualClock(), transport: FakeCaptureTransport(), sink: sink)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func settings(state: @escaping @MainActor () -> BillingIssueState, opened: @escaping @MainActor (URL) -> Void = { _ in }) -> SettingsModel {
        SettingsModel(
            store: store,
            reminders: ReminderScheduler(store: store, center: SilentReminderCenter(), telemetry: telemetry),
            telemetry: telemetry,
            appName: "App", premiumName: "App Premium", version: "1.1.0",
            links: SettingsLinks(
                privacyPolicy: URL(string: "https://example.test/privacy")!,
                termsOfUse: URL(string: "https://example.test/terms")!,
                manageSubscription: URL(string: "https://example.test/manage")!
            ),
            isPremium: { state() == .inGracePeriod },
            billingIssue: state,
            openURL: opened
        )
    }

    private func events(_ name: String) -> [[String: TelemetryProp]] {
        sink.events.filter { $0.event == name }.map(\.props)
    }

    func testTheViewIsSentOncePerSessionWithItsState() {
        var state = BillingIssueState.inGracePeriod
        let model = settings(state: { state })
        model.billingIssueAppeared()
        model.billingIssueAppeared()
        state = .lapsed
        model.billingIssueAppeared()
        let views = events("billing_issue_viewed")
        XCTAssertEqual(views.count, 1)
        XCTAssertEqual(views.first?["state"], .string("grace"))
    }

    func testNoViewIsSentWithoutAnIssue() {
        let model = settings(state: { .none })
        model.billingIssueAppeared()
        XCTAssertTrue(events("billing_issue_viewed").isEmpty)
        XCTAssertEqual(model.billingIssueState, .none)
    }

    func testUpdatePaymentSendsTheTapAndOpensApplesPaymentPage() {
        var opened: [URL] = []
        let model = settings(state: { .lapsed }, opened: { opened.append($0) })
        model.updatePayment()
        XCTAssertEqual(opened, [URL(string: "https://apps.apple.com/account/billing")!])
        let taps = events("billing_issue_fix_tapped")
        XCTAssertEqual(taps.count, 1)
        XCTAssertEqual(taps.first?["state"], .string("lapsed"))
    }
}

/// A notification center that shows nothing, for the Settings model above.
@MainActor
private final class SilentReminderCenter: TaskReminderCenter {
    func authorizationStatus() async -> TrialReminder.Permission { .prompt }
    func pendingIdentifiers() async -> [String] { [] }
    func cancelReminders(withIdentifiers identifiers: [String]) async {}
    func addReminder(identifier: String, content: ReminderContent, trigger: ReminderTrigger) async -> Bool { true }
    func requestAuthorization() async -> TrialReminder.Permission? { .granted }
}
