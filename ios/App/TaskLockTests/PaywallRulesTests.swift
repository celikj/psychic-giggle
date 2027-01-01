import Foundation
import XCTest
import TaskLockKit

final class PaywallRulesTests: XCTestCase {
    private let trial = PurchaseRules.Entitlement(periodType: "TRIAL")
    private let paid = PurchaseRules.Entitlement(periodType: "NORMAL")

    func testTheEntitlementIdIsUnchanged() {
        XCTAssertEqual(PurchaseRules.entitlementId, "premium")
    }

    func testThePlanProp() {
        XCTAssertEqual(PurchaseRules.plan(nil), "free")
        XCTAssertEqual(PurchaseRules.plan(trial), "trial")
        XCTAssertEqual(PurchaseRules.plan(PurchaseRules.Entitlement(periodType: "trial")), "trial")
        XCTAssertEqual(PurchaseRules.plan(paid), "premium")
        XCTAssertEqual(PurchaseRules.plan(PurchaseRules.Entitlement(periodType: "INTRO")), "premium")
    }

    func testAPurchaseThatReturned() {
        XCTAssertEqual(PurchaseRules.outcome(after: trial), PurchaseRules.PurchaseResult(outcome: .trial))
        XCTAssertEqual(PurchaseRules.outcome(after: paid), PurchaseRules.PurchaseResult(outcome: .purchased))
        XCTAssertEqual(
            PurchaseRules.outcome(after: nil),
            PurchaseRules.PurchaseResult(outcome: .failed, code: "not_entitled", message: PaywallMessage("the.app.store.finished.but.premium.didn"))
        )
    }

    func testAPurchaseThatThrew() {
        XCTAssertEqual(PurchaseRules.classifyPurchaseError(code: "1", userCancelled: false), PurchaseRules.PurchaseResult(outcome: .cancelled, code: "1"))
        XCTAssertEqual(PurchaseRules.classifyPurchaseError(code: "2", userCancelled: true), PurchaseRules.PurchaseResult(outcome: .cancelled, code: "1"))
        XCTAssertEqual(
            PurchaseRules.classifyPurchaseError(code: "20", userCancelled: false),
            PurchaseRules.PurchaseResult(outcome: .pending, code: "20", message: PaywallMessage("your.purchase.is.waiting.for.approval.for"))
        )
        let messages: [String: String] = [
            "10": "you.appear.to.be.offline.check.your",
            "35": "you.appear.to.be.offline.check.your",
            "3": "purchases.are.turned.off.on.this.device",
            "5": "this.plan.isn.t.available.right.now",
            "6": "this.apple.account.already.has.tap.restore",
            "15": "a.purchase.is.already.in.progress.please",
            "2": "the.app.store.ran.into.a.problem",
        ]
        for (code, key) in messages {
            XCTAssertEqual(PurchaseRules.classifyPurchaseError(code: code, userCancelled: false), PurchaseRules.PurchaseResult(outcome: .failed, code: code, message: PaywallMessage(key)), code)
        }
        XCTAssertEqual(
            PurchaseRules.classifyPurchaseError(code: "42", userCancelled: false),
            PurchaseRules.PurchaseResult(outcome: .failed, code: "42", message: PaywallMessage("the.purchase.couldn.t.be.completed.please", ["code": "42"]))
        )
        XCTAssertEqual(PurchaseRules.classifyPurchaseError(code: nil, userCancelled: false).code, "unknown")
    }

    func testARestore() {
        XCTAssertEqual(PurchaseRules.restoreResult(after: paid), PurchaseRules.RestoreResult(outcome: .restored, message: PaywallMessage("premium.restored")))
        XCTAssertEqual(PurchaseRules.restoreResult(after: nil), PurchaseRules.RestoreResult(outcome: .nothingToRestore, message: PaywallMessage("no.active.subscription.was.found.for.this")))
        XCTAssertEqual(PurchaseRules.classifyRestoreError(code: "10").message, PaywallMessage("you.appear.to.be.offline.check.your"))
        XCTAssertEqual(PurchaseRules.classifyRestoreError(code: "2"), PurchaseRules.RestoreResult(outcome: .failed, code: "2", message: PaywallMessage("purchases.couldn.t.be.restored.please.try", ["code": "2"])))
        XCTAssertEqual(PurchaseRules.classifyRestoreError(code: nil).code, "unknown")
    }

    func testEligibilityFromRevenueCatsStatus() {
        XCTAssertEqual(IntroOfferEligibility.from(status: 2), .eligible)
        XCTAssertEqual(IntroOfferEligibility.from(status: 1), .ineligible)
        XCTAssertEqual(IntroOfferEligibility.from(status: 3), .ineligible)
        XCTAssertEqual(IntroOfferEligibility.from(status: 0), .unknown)
        XCTAssertEqual(IntroOfferEligibility.from(status: nil), .unknown)
        XCTAssertEqual(IntroOfferEligibility.from(status: 9), .unknown)
    }

    func testEligibilityPerProduct() {
        XCTAssertEqual(IntroOfferEligibility.map(productIds: ["a", "b", "c"], statuses: ["a": 2, "b": 1]), ["a": .eligible, "b": .ineligible, "c": .unknown])
        XCTAssertEqual(IntroOfferEligibility.productIdsToCheck(["a", nil, "", "b", "a"]), ["a", "b"])
    }

    func testTheStepAfterAResult() {
        XCTAssertEqual(PaywallActions.step(after: PurchaseRules.PurchaseResult(outcome: .trial)), .converted(started: "trial", message: nil))
        XCTAssertEqual(PaywallActions.step(after: PurchaseRules.PurchaseResult(outcome: .cancelled, code: "1")), .silent(pending: false))
        let pending = PaywallMessage("your.purchase.is.waiting.for.approval.for")
        XCTAssertEqual(PaywallActions.step(after: PurchaseRules.PurchaseResult(outcome: .pending, code: "20", message: pending)), .notice(tone: .info, message: pending, pending: true))
        let failed = PaywallMessage("the.app.store.ran.into.a.problem")
        XCTAssertEqual(PaywallActions.step(after: PurchaseRules.PurchaseResult(outcome: .failed, code: "2", message: failed)), .notice(tone: .error, message: failed, pending: false))
        let restored = PaywallMessage("premium.restored")
        XCTAssertEqual(PaywallActions.step(after: PurchaseRules.RestoreResult(outcome: .restored, message: restored)), .converted(started: "restored", message: restored))
        let nothing = PaywallMessage("no.active.subscription.was.found.for.this")
        XCTAssertEqual(PaywallActions.step(after: PurchaseRules.RestoreResult(outcome: .nothingToRestore, message: nothing)), .notice(tone: .info, message: nothing, pending: false))
    }

    func testTheStepCasesTheVitestFileAlsoCovers() {
        XCTAssertEqual(PaywallActions.step(after: PurchaseRules.PurchaseResult(outcome: .purchased)), .converted(started: "purchased", message: nil))
        XCTAssertEqual(PaywallActions.step(after: PurchaseRules.PurchaseResult(outcome: .failed, code: "x")), .silent(pending: false))
        XCTAssertEqual(PaywallActions.step(after: PurchaseRules.PurchaseResult(outcome: .pending, code: "20")), .silent(pending: true))
        let restoreFailed = PaywallMessage("purchases.couldn.t.be.restored.please.try", ["code": "2"])
        XCTAssertEqual(PaywallActions.step(after: PurchaseRules.RestoreResult(outcome: .failed, code: "2", message: restoreFailed)), .notice(tone: .error, message: restoreFailed, pending: false))
        XCTAssertEqual(PurchaseRules.classifyPurchaseError(code: "20", userCancelled: true), PurchaseRules.PurchaseResult(outcome: .cancelled, code: "1"))
        XCTAssertEqual(PurchaseRules.classifyRestoreError(code: "35").message, PaywallMessage("you.appear.to.be.offline.check.your"))
    }

    func testTheGateAdmitsOneActionAtATime() {
        let gate = PaywallActions.Gate()
        XCTAssertFalse(gate.busy)
        gate.end()
        XCTAssertNil(gate.current)
        XCTAssertTrue(gate.tryBegin(.purchase))
        XCTAssertFalse(gate.tryBegin(.purchase))
        XCTAssertFalse(gate.tryBegin(.restore))
        XCTAssertEqual(gate.current, .purchase)
        gate.end()
        XCTAssertNil(gate.current)
        XCTAssertTrue(gate.tryBegin(.restore))
    }

    func testThePlanOrder() {
        let packages: [(String, String?)] = [("w", "WEEKLY"), ("m", "MONTHLY"), ("c", nil), ("a", "annual"), ("l", "LIFETIME")]
        XCTAssertEqual(PaywallActions.order(packages, type: { $0.1 }).map { $0.0 }, ["a", "m", "w", "c", "l"])
        XCTAssertEqual(PaywallActions.defaultPackage(packages, type: { $0.1 })?.0, "a")
        XCTAssertNil(PaywallActions.defaultPackage([(String, String?)](), type: { $0.1 }))
        XCTAssertEqual(PaywallActions.order([("m", "MONTHLY")], type: { $0.1 }).map { $0.0 }, ["m"])
        XCTAssertEqual(PaywallActions.defaultPackage([("w", "WEEKLY"), ("m", "MONTHLY")], type: { $0.1 })?.0, "m")
    }

    func testTheRestoreNoticeDoesNotAssumeASubscription() {
        XCTAssertEqual(PaywallCopy.englishText(for: PaywallMessage("no.active.subscription.was.found.for.this", ["premiumName": "App Premium"])), "No active App Premium was found for this Apple Account.")
    }

    func testPremiumIsLifetimeOnlyWhenItsProductWasBoughtOnce() {
        XCTAssertEqual(PremiumSource.of(productIdentifier: "life", oneTimeProducts: ["life"], purchasedProducts: ["life"]), .lifetime(mayHaveSubscription: false))
        XCTAssertEqual(PremiumSource.of(productIdentifier: "life", oneTimeProducts: ["life"], purchasedProducts: ["life", "annual"]), .lifetime(mayHaveSubscription: true))
        XCTAssertEqual(PremiumSource.of(productIdentifier: "annual", oneTimeProducts: [], purchasedProducts: ["annual"]), .subscription)
        XCTAssertEqual(PremiumSource.of(productIdentifier: "annual", oneTimeProducts: ["life"], purchasedProducts: ["life", "annual"]), .subscription)
        XCTAssertEqual(PremiumSource.of(productIdentifier: "granted", oneTimeProducts: [], purchasedProducts: []), .subscription, "A missing expiry alone does not make it lifetime")
        XCTAssertEqual(PremiumSource.of(productIdentifier: nil, oneTimeProducts: ["life"], purchasedProducts: ["life"]), .subscription)
        XCTAssertFalse(PremiumSource.lifetime(mayHaveSubscription: false).offersManagement)
        XCTAssertTrue(PremiumSource.lifetime(mayHaveSubscription: true).offersManagement)
        XCTAssertTrue(PremiumSource.subscription.offersManagement)
    }

    func testAGrantedPremiumIsAGiftAndNotASubscription() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let nextYear = now.addingTimeInterval(366 * 24 * 60 * 60)
        let gift = PremiumSource.of(productIdentifier: "rc_promo_premium_custom", oneTimeProducts: [], purchasedProducts: ["rc_promo_premium_custom"], granted: true, expires: nextYear, now: now)
        XCTAssertEqual(gift, .gift(until: nextYear, mayHaveSubscription: false))
        XCTAssertFalse(gift.offersManagement)
        let besideASubscription = PremiumSource.of(productIdentifier: "rc_promo_premium_custom", oneTimeProducts: [], purchasedProducts: ["rc_promo_premium_custom", "annual"], granted: true, expires: nextYear, now: now)
        XCTAssertEqual(besideASubscription, .gift(until: nextYear, mayHaveSubscription: true))
        XCTAssertTrue(besideASubscription.offersManagement)
        let forGood = now.addingTimeInterval(200 * 365 * 24 * 60 * 60)
        XCTAssertEqual(PremiumSource.of(productIdentifier: "rc_promo_premium_lifetime", oneTimeProducts: [], purchasedProducts: [], granted: true, expires: forGood, now: now), .gift(until: nil, mayHaveSubscription: false))
        XCTAssertEqual(PremiumSource.of(productIdentifier: "life", oneTimeProducts: ["life"], purchasedProducts: ["life", "rc_promo_premium_custom"]), .lifetime(mayHaveSubscription: false), "An earlier gift is not a subscription")
    }

    func testOnlyTheLifetimePlanWithoutTheCurrentOnesIsIncomplete() {
        XCTAssertTrue(PaywallActions.missesCurrentPlans([String](), ["life"]))
        XCTAssertFalse(PaywallActions.missesCurrentPlans(["annual"], ["life"]))
        XCTAssertFalse(PaywallActions.missesCurrentPlans(["annual"], []))
        XCTAssertFalse(PaywallActions.missesCurrentPlans([String](), []))
    }

    func testThePlanErrorIsPlainOutsideTestBuilds() {
        let offline = PaywallActions.OfferingsNote.plain(PaywallMessage("you.appear.to.be.offline.check.your"))
        XCTAssertEqual(PaywallActions.offeringsNote(diagnostic: "raw", code: "10", showsDiagnostics: false), offline)
        XCTAssertEqual(PaywallActions.offeringsNote(diagnostic: "raw", code: "35", showsDiagnostics: false), offline)
        XCTAssertEqual(PaywallActions.offeringsNote(diagnostic: "raw", code: "23", showsDiagnostics: false), .nothing)
        XCTAssertEqual(PaywallActions.offeringsNote(diagnostic: "raw", code: nil, showsDiagnostics: false), .nothing)
        XCTAssertEqual(PaywallActions.offeringsNote(diagnostic: "raw", code: "23", showsDiagnostics: true), .diagnostic("raw"))
        XCTAssertEqual(PaywallActions.offeringsNote(diagnostic: nil, code: "35", showsDiagnostics: true), offline)
    }

    func testTheLifetimeOfferingIsAddedAfterTheCurrentOneWithoutRepeats() {
        XCTAssertEqual(PaywallActions.lifetimeOfferingId, "lifetime")
        let current = [("a", "tasklock_annual"), ("m", "tasklock_monthly")]
        let lifetime = [("l", "tasklock_lifetime"), ("a2", "tasklock_annual")]
        XCTAssertEqual(PaywallActions.withLifetime(current, lifetime, product: { $0.1 }).map { $0.0 }, ["a", "m", "l"])
        XCTAssertEqual(PaywallActions.withLifetime(current, [], product: { $0.1 }).map { $0.0 }, ["a", "m"])
        XCTAssertEqual(PaywallActions.withLifetime([], lifetime, product: { $0.1 }).map { $0.0 }, ["l", "a2"])
        let types: [String: String] = ["a": "ANNUAL", "m": "MONTHLY", "l": "LIFETIME"]
        let merged = PaywallActions.withLifetime(current, lifetime, product: { $0.1 })
        XCTAssertEqual(PaywallActions.order(merged, type: { types[$0.0] }).map { $0.0 }, ["a", "m", "l"])
    }

    func testOfferingsRetriesAndReasons() {
        XCTAssertEqual(PaywallActions.offeringsAttempts, 3)
        XCTAssertEqual([0, 1, 2, 3, 4].map(PaywallActions.offeringsRetryDelayMs), [0, 1500, 3000, 0, 0])
        XCTAssertEqual(PaywallActions.offeringsUnavailableReason(failed: true, hasCurrentOffering: true), "error")
        XCTAssertEqual(PaywallActions.offeringsUnavailableReason(failed: false, hasCurrentOffering: true), "empty_offering")
        XCTAssertEqual(PaywallActions.offeringsUnavailableReason(failed: false, hasCurrentOffering: false), "no_offering")
    }

    func testPresentingAndSettling() {
        XCTAssertFalse(PaywallActions.present(open: true, isPremium: false).presented)
        XCTAssertNil(PaywallActions.present(open: true, isPremium: false).resolution)
        XCTAssertEqual(PaywallActions.present(open: false, isPremium: true).resolution, PaywallActions.Resolution(outcome: .converted))
        XCTAssertTrue(PaywallActions.present(open: false, isPremium: false).presented)
    }
}

final class WeeklyReportRulesTests: XCTestCase {
    private typealias Rules = WeeklyReportRules

    private func fixture() throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: try SharedFixture.data(named: "weekly-report.json")) as? [String: Any])
    }

    private func rows(_ any: Any?) -> [[String: Any]] { any as? [[String: Any]] ?? [] }
    private func strings(_ any: Any?) -> [String] { any as? [String] ?? [] }
    private func int(_ dict: [String: Any], _ key: String) -> Int { (dict[key] as? NSNumber)?.intValue ?? 0 }
    private func flag(_ dict: [String: Any], _ key: String) -> Bool { (dict[key] as? NSNumber)?.boolValue ?? false }
    private func optionalFlag(_ dict: [String: Any], _ key: String) -> Bool? { (dict[key] as? NSNumber)?.boolValue }
    private func text(_ dict: [String: Any], _ key: String) -> String? { dict[key] as? String }
    private func dayCounts(_ any: Any?) -> [Rules.DayCount] {
        rows(any).map { Rules.DayCount(date: text($0, "date") ?? "", count: int($0, "count")) }
    }

    private func product(_ any: Any?) throws -> PaywallProduct {
        let object = try XCTUnwrap(any as? [String: Any], "a plan's product is not an object")
        var intro: PaywallIntroPrice?
        if let fields = object["introPrice"] as? [String: Any] {
            intro = PaywallIntroPrice(
                price: (fields["price"] as? NSNumber)?.doubleValue ?? 0,
                priceString: fields["priceString"] as? String ?? "",
                cycles: (fields["cycles"] as? NSNumber)?.intValue ?? 0,
                periodUnit: fields["periodUnit"] as? String ?? "",
                periodNumberOfUnits: (fields["periodNumberOfUnits"] as? NSNumber)?.intValue ?? 0
            )
        }
        return PaywallProduct(
            identifier: object["identifier"] as? String ?? "",
            priceString: object["priceString"] as? String ?? "",
            subscriptionPeriod: object["subscriptionPeriod"] as? String,
            introPrice: intro
        )
    }

    private func fixturePlans(_ any: Any?) throws -> [Rules.Plan] {
        try rows(any).map { Rules.Plan(product: try product($0["product"]), eligibility: text($0, "eligibility").flatMap(IntroOfferEligibility.init(rawValue:))) }
    }

    private var today: String { "2026-12-02" }

    private func trial(_ eligibility: IntroOfferEligibility?) -> Rules.Plan {
        Rules.Plan(
            product: PaywallProduct(identifier: "p", priceString: "$29.99", subscriptionPeriod: "P1Y", introPrice: PaywallIntroPrice(price: 0, priceString: "$0.00", cycles: 1, periodUnit: "DAY", periodNumberOfUnits: 7)),
            eligibility: eligibility
        )
    }

    private var monthly: Rules.Plan {
        Rules.Plan(product: PaywallProduct(identifier: "m", priceString: "$4.99", subscriptionPeriod: "P1M", introPrice: nil), eligibility: .eligible)
    }

    private func input(_ attempts: [Rules.DayCount]? = nil, plans: [Rules.Plan]? = nil, items: Bool = false) -> Rules.ReportInput {
        Rules.ReportInput(
            attempts: attempts ?? [.init(date: today, count: 3), .init(date: "2026-11-30", count: 1)],
            tasks: items ? [ToDo(id: "a", title: "t", completed: true, date: "2026-12-01", priority: .medium, isLocking: true), ToDo(id: "b", title: "t", completed: false, date: "2026-12-02", priority: .medium, isLocking: true), ToDo(id: "c", title: "t", completed: true, date: "2026-11-24", priority: .medium, isLocking: true)] : [],
            dailies: items ? [Daily(id: "d1", title: "d", emoji: "", targetDays: [0, 2, 4], isLocking: true, completedDates: ["2026-12-01", "2026-11-29", "2026-11-26"]), Daily(id: "d2", title: "d", emoji: "", targetDays: [1, 2, 3], isLocking: true, completedDates: ["2026-12-01"], frozenDates: ["2026-11-30"])] : [],
            habits: items ? [Habit(id: "h", title: "h", emoji: "", completedDates: ["2026-12-01", "2026-11-30"], color: "orange", targetDays: [0, 1, 2, 3, 4, 5, 6])] : [],
            plans: plans ?? [trial(.eligible), monthly],
            today: today
        )
    }

    func testEveryWeekOfTheFixtureMatches() throws {
        let f = try fixture()
        let attempts = dayCounts(f["attempts"])
        let cases = rows(f["weeks"])
        XCTAssertEqual(cases.count, 4)
        for row in cases {
            let today = try XCTUnwrap(text(row, "today"))
            let expected = try XCTUnwrap(row["expect"] as? [String: Any])
            let week = Rules.week(attempts: attempts, today: today)
            XCTAssertEqual(week.days, strings(expected["days"]), today)
            XCTAssertEqual(week.weekCount, int(expected, "weekCount"), today)
            let bars = rows(expected["bars"])
            XCTAssertEqual(week.bars.count, bars.count, today)
            for (bar, want) in zip(week.bars, bars) {
                XCTAssertEqual(bar.date, text(want, "date"), today)
                XCTAssertEqual(bar.weekday, int(want, "weekday"), today)
                XCTAssertEqual(bar.count, int(want, "count"), today)
                XCTAssertEqual(bar.isToday, flag(want, "isToday"), today)
            }
            let headline = try XCTUnwrap(expected["headline"] as? [String: Any])
            if text(headline, "kind") == "zero" {
                XCTAssertEqual(week.headline, .zero, today)
            } else {
                XCTAssertEqual(week.headline, .count(int(headline, "count")), today)
            }
        }
    }

    func testTheWeekIsTheLastSevenLocalDaysTodayLastAndNIsTheSumOfItsBars() {
        let week = Rules.week(attempts: [.init(date: "2026-11-26", count: 1), .init(date: "2026-12-01", count: 2), .init(date: "2026-12-02", count: 3)], today: "2026-12-02")
        XCTAssertEqual(week.days, ["2026-11-26", "2026-11-27", "2026-11-28", "2026-11-29", "2026-11-30", "2026-12-01", "2026-12-02"])
        XCTAssertEqual(week.bars.map(\.count), [1, 0, 0, 0, 0, 2, 3])
        XCTAssertEqual(week.bars.map(\.isToday), [false, false, false, false, false, false, true])
        XCTAssertEqual(week.weekCount, 6)
        XCTAssertEqual(week.headline, .count(6))
    }

    func testBarsAreNamedByTheirWeekdaySundayBeingZero() {
        XCTAssertEqual(Rules.week(attempts: [], today: "2026-12-02").bars.map(\.weekday), [4, 5, 6, 0, 1, 2, 3])
    }

    func testOlderAndFutureDaysAreLeftOutAndAMalformedTodayIsNoWeek() {
        let week = Rules.week(attempts: [.init(date: "2026-11-25", count: 10), .init(date: "2026-11-24", count: 5), .init(date: "2026-11-23", count: 2), .init(date: "2026-12-03", count: 40), .init(date: "2026-12-02", count: 1)], today: "2026-12-02")
        XCTAssertEqual(week.weekCount, 1)
        XCTAssertEqual(week.bars.filter { $0.count > 0 }.map(\.date), ["2026-12-02"])
        XCTAssertEqual(Rules.last7Days(today: "yesterday"), [])
    }

    func testAnEmptyWeekIsTheZeroHeadlineNeverAboutZero() {
        let week = Rules.week(attempts: [], today: "2026-12-02")
        XCTAssertEqual(week.headline, .zero)
        XCTAssertEqual(week.weekCount, 0)
        XCTAssertEqual(week.bars.count, 7)
        XCTAssertTrue(week.bars.allSatisfy { $0.count == 0 })
        XCTAssertEqual(Rules.headline(1), .count(1))
    }

    func testMonthYearAndLeapBoundariesLoseNoDay() {
        XCTAssertEqual(Rules.last7Days(today: "2026-03-03"), ["2026-02-25", "2026-02-26", "2026-02-27", "2026-02-28", "2026-03-01", "2026-03-02", "2026-03-03"])
        XCTAssertEqual(Rules.last7Days(today: "2027-01-03"), ["2026-12-28", "2026-12-29", "2026-12-30", "2026-12-31", "2027-01-01", "2027-01-02", "2027-01-03"])
        XCTAssertEqual(Rules.last7Days(today: "2028-03-02"), ["2028-02-25", "2028-02-26", "2028-02-27", "2028-02-28", "2028-02-29", "2028-03-01", "2028-03-02"])
        XCTAssertEqual(Rules.week(attempts: [.init(date: "2026-02-28", count: 2), .init(date: "2026-03-01", count: 5)], today: "2026-03-03").weekCount, 7)
        for day in 1...7 {
            let week = Rules.week(attempts: [], today: String(format: "2026-03-0%d", day))
            XCTAssertEqual(week.days.count, 7)
            XCTAssertEqual(Set(week.days).count, 7)
            XCTAssertEqual(week.days.last, String(format: "2026-03-0%d", day))
            XCTAssertEqual(week.bars.last?.isToday, true)
        }
    }

    func testAListedDayAddsUpAndCountsAreClampedAsTheRecordReaderClampsThem() {
        let week = Rules.week(attempts: [.init(date: "2026-12-02", count: 2), .init(date: "2026-12-02", count: 1), .init(date: "2026-12-01", count: -5), .init(date: "2026-12-01", count: 5_000_000)], today: "2026-12-02")
        XCTAssertEqual(week.bars[6].count, 3)
        XCTAssertEqual(week.bars[5].count, Rules.maxDayCount)
        XCTAssertEqual(week.weekCount, 3 + Rules.maxDayCount)
        XCTAssertEqual(Rules.maxDayCount, BlockedAttempts.maxCount)
    }

    func testABarIsTheTallestFullHeightNeverBelowTheMinimumAndANothingDayIsFlat() {
        XCTAssertEqual(Rules.barFraction(count: 0, tallest: 0), 0)
        XCTAssertEqual(Rules.barFraction(count: 0, tallest: 9), 0)
        XCTAssertEqual(Rules.barFraction(count: 9, tallest: 9), 1)
        XCTAssertEqual(Rules.barFraction(count: 3, tallest: 9), 0.33333333333333331, accuracy: 1e-9)
        XCTAssertEqual(Rules.barFraction(count: 1, tallest: 1_000_000), 0.08)
    }

    func testCompletionsAndActiveDaysAreCountedOnTheSameSevenDaysAsTheBarsAndTheBestStreakIsTheShields() {
        let done = Rules.completions(tasks: input(items: true).tasks, dailies: input(items: true).dailies, habits: input(items: true).habits, today: today)
        XCTAssertEqual(done, Rules.Completions(total: 7, activeDays: 4, bestStreak: 3))
        XCTAssertEqual(done.bestStreak, max(input(items: true).dailies.map { ItemRules.dailyStreak($0, today: today) }.max() ?? 0, input(items: true).habits.map { ItemRules.habitStreak($0, today: today) }.max() ?? 0))
    }

    func testNoStreakIsZeroWhichTheScreenShowsAsNoStreak() {
        XCTAssertEqual(Rules.completions(tasks: [], dailies: [], habits: [], today: today).bestStreak, 0)
        XCTAssertEqual(Rules.completions(tasks: [], dailies: [], habits: [Habit(id: "h", title: "h", emoji: "", completedDates: ["2026-11-28"], color: "orange", targetDays: [0, 1, 2, 3, 4, 5, 6])], today: today).bestStreak, 0)
    }

    func testFreeAndPremiumReadTheSameWeekAndPremiumAddsThePerDayNumbers() {
        let shared = input()
        let free = Rules.presentation(entry: .user, isPremium: false, input: shared)
        let premium = Rules.presentation(entry: .user, isPremium: true, input: shared)
        XCTAssertFalse(free.report.breakdownUnlocked)
        XCTAssertTrue(premium.report.breakdownUnlocked)
        XCTAssertEqual(free.report.week, premium.report.week)
        XCTAssertEqual(free.report.completions, premium.report.completions)
    }

    func testEveryOfferOfTheFixtureMatches() throws {
        let cases = rows(try fixture()["offers"])
        XCTAssertEqual(cases.count, 28)
        for row in cases {
            let entry = try XCTUnwrap(Rules.Entry(rawValue: text(row, "entry") ?? ""))
            let offer = Rules.offer(entry: entry, isPremium: flag(row, "isPremium"), plans: try fixturePlans(row["plans"]))
            let expected = try XCTUnwrap(row["expect"] as? [String: Any])
            let name = "\(row["name"] ?? "") \(entry.rawValue) premium=\(flag(row, "isPremium"))"
            switch (text(expected, "kind"), offer) {
            case ("none", .none), ("teaser", .teaser), ("plans", .plans):
                break
            case ("free_trial", .freeTrial(let note)):
                XCTAssertEqual(note, text(expected, "note"), name)
            default:
                XCTFail("\(name): \(offer) is not \(text(expected, "kind") ?? "")")
            }
        }
    }

    func testASubscriberIsOfferedNothingAndAReportTheUserOpenedOnlyTheTeaser() {
        XCTAssertEqual(Rules.offer(entry: .day7, isPremium: true, plans: [trial(.eligible)]), .none)
        XCTAssertEqual(Rules.offer(entry: .user, isPremium: false, plans: [trial(.eligible)]), .teaser)
        XCTAssertEqual(Rules.offer(entry: .user, isPremium: false, plans: [trial(.ineligible)]), .teaser)
        XCTAssertEqual(Rules.offer(entry: .user, isPremium: false, plans: []), .teaser)
    }

    func testTheDay7OfferIsThePaywallsOwnTrialLineWhenRevenueCatSaysEligibleAndItNamesTheBilledAmount() {
        let offer = Rules.offer(entry: .day7, isPremium: false, plans: [trial(.eligible), monthly])
        XCTAssertEqual(offer, .freeTrial(note: "7 days free, then $29.99 per year"))
        XCTAssertEqual(offer.kind, "free_trial")
        guard case .freeTrial(let note) = offer else { return XCTFail("expected the trial offer") }
        XCTAssertTrue(note.contains("free, then $29.99"), note)
    }

    func testNoTrialIsPromisedWhenEligibilityIsIneligibleUnknownOrNotCheckedYet() {
        for eligibility in [IntroOfferEligibility.ineligible, .unknown, nil] {
            XCTAssertEqual(Rules.offer(entry: .day7, isPremium: false, plans: [trial(eligibility), monthly]), .plans)
        }
    }

    func testNoTrialIsPromisedBeforeTheOfferingsLoadOrWhenNoPlanCarriesAFreeTrial() {
        XCTAssertEqual(Rules.offer(entry: .day7, isPremium: false, plans: []), .plans)
        XCTAssertEqual(Rules.offer(entry: .day7, isPremium: false, plans: [monthly]), .plans)
    }

    func testAPaidIntroductoryPriceIsNotAFreeTrialNorIsOneOfZeroLength() {
        let paid = PaywallProduct(identifier: "p", priceString: "$29.99", subscriptionPeriod: "P1Y", introPrice: PaywallIntroPrice(price: 1.99, priceString: "$1.99", cycles: 1, periodUnit: "MONTH", periodNumberOfUnits: 3))
        XCTAssertEqual(Rules.offer(entry: .day7, isPremium: false, plans: [Rules.Plan(product: paid, eligibility: .eligible)]), .plans)
        let zeroLength = PaywallProduct(identifier: "p", priceString: "$29.99", subscriptionPeriod: "P1Y", introPrice: PaywallIntroPrice(price: 0, priceString: "$0.00", cycles: 1, periodUnit: "DAY", periodNumberOfUnits: 0))
        XCTAssertEqual(Rules.offer(entry: .day7, isPremium: false, plans: [Rules.Plan(product: zeroLength, eligibility: .eligible)]), .plans)
    }

    func testThePaywallRequestIsTheExistingPaywallWithTheReportAsItsSource() throws {
        XCTAssertEqual(Rules.paywallRequest(.day7), Rules.PaywallRequest(source: "weekly_report", trigger: "proactive"))
        XCTAssertEqual(Rules.paywallRequest(.user), Rules.PaywallRequest(source: "weekly_report", trigger: "user"))
        XCTAssertEqual(try fixture()["paywallSource"] as? String, "weekly_report")
        XCTAssertEqual(TasksPaywallThrottle.Source(rawValue: Rules.paywallSource), .weeklyReport)
        XCTAssertEqual(TasksPaywallThrottle.Trigger(rawValue: Rules.paywallTrigger(.day7)), .proactive)
        XCTAssertEqual(TasksPaywallThrottle.Trigger(rawValue: Rules.paywallTrigger(.user)), .user)
    }

    func testOnePresentationCarriesTheReportTheOfferThePaywallRequestAndTheEventsProperties() {
        let day7 = Rules.presentation(entry: .day7, isPremium: false, input: input())
        XCTAssertEqual(day7.entry, .day7)
        XCTAssertEqual(day7.report.week.weekCount, 4)
        XCTAssertEqual(day7.offer, .freeTrial(note: "7 days free, then $29.99 per year"))
        XCTAssertEqual(day7.paywall, Rules.PaywallRequest(source: "weekly_report", trigger: "proactive"))
        XCTAssertEqual(day7.viewed, ["trigger": "day7", "attempts": "3-5", "offer": "free_trial"])
    }

    func testASubscriberIsAskedForNothingAndAReportTheUserCameForOpensADeliberateTapPaywall() {
        let subscriber = Rules.presentation(entry: .day7, isPremium: true, input: input())
        XCTAssertEqual(subscriber.offer, .none)
        XCTAssertNil(subscriber.paywall)
        XCTAssertEqual(subscriber.viewed, ["trigger": "day7", "attempts": "3-5", "offer": "none"])
        let own = Rules.presentation(entry: .user, isPremium: false, input: input())
        XCTAssertEqual(own.offer, .teaser)
        XCTAssertEqual(own.paywall, Rules.PaywallRequest(source: "weekly_report", trigger: "user"))
        XCTAssertEqual(own.viewed, ["trigger": "user", "attempts": "3-5", "offer": "teaser"])
    }

    func testTheHeadlineIsSentAsABucketNeverTheCount() {
        let many = Rules.presentation(entry: .user, isPremium: false, input: input([.init(date: today, count: 431)]))
        XCTAssertEqual(many.viewed["attempts"], .string("21+"))
        XCTAssertEqual(Set(many.viewed.keys), ["trigger", "attempts", "offer"])
        for (_, value) in many.viewed {
            XCTAssertNotEqual(value, .number(431))
            XCTAssertNotEqual(value, .string("431"))
        }
        XCTAssertEqual(Rules.viewedProps(report: many.report, offer: many.offer, entry: .user), many.viewed)
    }

    func testEveryBucketOfTheFixtureMatchesAndANumberThatIsNotFiniteCannotBePlaced() throws {
        let cases = rows(try fixture()["buckets"])
        XCTAssertGreaterThanOrEqual(cases.count, 12)
        for row in cases {
            XCTAssertEqual(TelemetryBuckets.weeklyAttempts(Double(int(row, "n"))), text(row, "expect"))
        }
        XCTAssertEqual(TelemetryBuckets.weeklyAttempts(.nan), "unknown")
        XCTAssertEqual(TelemetryBuckets.weeklyAttempts(.infinity), "unknown")
        XCTAssertEqual(TelemetryBuckets.weeklyAttempts(-.infinity), "unknown")
    }

    private func blocked(today: String = "2026-12-08", installDate: String = "2026-12-01", isPremium: Bool? = false, shown: Bool = false, onboarding: Bool = false, paywall: Bool = false, webSheet: Bool = false) -> Rules.Block? {
        Rules.day7BlockedBy(installDate: installDate, today: today, isPremium: isPremium, shown: shown, onboardingVisible: onboarding, paywallOpen: paywall, webSheetVisible: webSheet)
    }

    func testEveryDay7CheckOfTheFixtureMatches() throws {
        let cases = rows(try fixture()["blocks"])
        XCTAssertGreaterThanOrEqual(cases.count, 50)
        for row in cases {
            let rule = try XCTUnwrap(row["input"] as? [String: Any])
            let block = Rules.day7BlockedBy(
                installDate: text(rule, "installDate") ?? "", today: text(rule, "today") ?? "",
                isPremium: optionalFlag(rule, "isPremium"), shown: flag(rule, "shown"),
                onboardingVisible: flag(rule, "onboardingVisible"), paywallOpen: flag(rule, "paywallOpen"),
                webSheetVisible: flag(rule, "webSheetVisible")
            )
            XCTAssertEqual(block, (row["expect"] as? String).flatMap(Rules.Block.init(rawValue:)), "\(rule)")
        }
    }

    func testTheWindowIsAnyDayFromTheSeventhThroughTheThirteenthTheInstallDayBeingDayZero() {
        XCTAssertEqual(Rules.firstDay, 7)
        XCTAssertEqual(Rules.lastDay, 13)
        XCTAssertNil(blocked())
        XCTAssertEqual(blocked(today: "2026-12-07"), .notDay7)
        XCTAssertNil(blocked(today: "2026-12-09"))
        XCTAssertNil(blocked(today: "2026-12-14"))
        XCTAssertEqual(blocked(today: "2026-12-15"), .notDay7)
        XCTAssertEqual(blocked(today: "2026-12-31"), .notDay7)
        XCTAssertEqual(blocked(today: "2026-12-01"), .notDay7)
        XCTAssertEqual(blocked(today: "2026-11-30"), .notDay7)
    }

    func testWholeDaysAreCountedAcrossAMonthAndAYearBoundaryAndALeapDay() {
        XCTAssertNil(blocked(today: "2026-03-04", installDate: "2026-02-25"))
        XCTAssertNil(blocked(today: "2027-01-04", installDate: "2026-12-28"))
        XCTAssertNil(blocked(today: "2028-02-29", installDate: "2028-02-22"))
        XCTAssertNil(blocked(today: "2028-03-06", installDate: "2028-02-22"))
        XCTAssertEqual(blocked(today: "2028-03-07", installDate: "2028-02-22"), .notDay7)
    }

    func testWithoutARecordedInstallDateThereIsNoSeventhDay() {
        for installDate in ["pre", "unknown", "2026-13-40", ""] {
            XCTAssertEqual(blocked(installDate: installDate), .notDay7, installDate)
        }
    }

    func testItIsShownOncePerInstallAndTheStoredFlagOutranksTheMomentaryReasons() {
        XCTAssertEqual(blocked(shown: true), .alreadyShown)
        XCTAssertEqual(blocked(today: "2026-12-11", shown: true), .alreadyShown)
        XCTAssertEqual(blocked(shown: true, onboarding: true), .alreadyShown)
    }

    func testNeverToASubscriberATrialIncludedAndItWaitsWhileTheEntitlementIsUnknown() {
        XCTAssertEqual(blocked(isPremium: true), .subscriber)
        XCTAssertEqual(blocked(isPremium: nil), .planUnknown)
    }

    func testItWaitsWhileTheIntroAPaywallOrAWebSheetIsOnScreenAndOnlyThen() {
        XCTAssertEqual(blocked(onboarding: true), .onboarding)
        XCTAssertEqual(blocked(paywall: true), .paywall)
        XCTAssertEqual(blocked(onboarding: true, paywall: true), .onboarding)
        XCTAssertEqual(blocked(webSheet: true), .webSheet)
        XCTAssertEqual(blocked(paywall: true, webSheet: true), .paywall)
        XCTAssertNil(blocked(onboarding: false, paywall: false, webSheet: false))
    }

    private func day7Input(installDate: String = "2026-12-01", isPremium: Bool? = false, shown: Bool = false, onboarding: Bool = false, paywall: Bool = false, webSheet: Bool = false, plans: [Rules.Plan]) -> Rules.Day7Input {
        Rules.Day7Input(
            installDate: installDate, isPremium: isPremium, shown: shown, onboardingVisible: onboarding, paywallOpen: paywall, webSheetVisible: webSheet,
            report: Rules.ReportInput(
                attempts: [.init(date: "2026-12-08", count: 2), .init(date: "2026-12-05", count: 4), .init(date: "2026-12-01", count: 50)],
                tasks: [], dailies: [], habits: [], plans: plans, today: "2026-12-08"
            )
        )
    }

    private enum ProbeError: Error { case failed }

    private final class Probe {
        var order: [String] = []
        var shown: Rules.Presentation?
        let storeFails: Bool

        init(storeFails: Bool = false) {
            self.storeFails = storeFails
        }

        var effects: Rules.Day7Effects {
            Rules.Day7Effects(
                storeFlag: { [self] in
                    order.append(storeFails ? "flag failed" : "flag")
                    if storeFails { throw ProbeError.failed }
                },
                present: { [self] in
                    order.append("present")
                    shown = $0
                }
            )
        }
    }

    func testAFreeUserIsShownTheReportOnDay7TheFlagFirstThenTheCoverWithTheWholePresentation() {
        let probe = Probe()
        let outcome = Rules.day7WeeklyReport(day7Input(plans: [trial(.eligible), monthly]), effects: probe.effects)
        guard case .shown(let presentation) = outcome else { return XCTFail("expected the report to be shown, got \(outcome)") }
        XCTAssertEqual(probe.order, ["flag", "present"])
        XCTAssertEqual(probe.shown, presentation)
        XCTAssertEqual(presentation.report.week.weekCount, 6)
        XCTAssertEqual(presentation.offer, .freeTrial(note: "7 days free, then $29.99 per year"))
        XCTAssertEqual(presentation.paywall, Rules.PaywallRequest(source: "weekly_report", trigger: "proactive"))
        XCTAssertEqual(presentation.viewed, ["trigger": "day7", "attempts": "6-10", "offer": "free_trial"])
    }

    func testEligibilityDecidesTheButtonNotTheAudienceAndTheReportShowsBeforeTheOfferingsLoad() {
        for eligibility in [IntroOfferEligibility.ineligible, .unknown, nil] {
            let probe = Probe()
            let outcome = Rules.day7WeeklyReport(day7Input(plans: [trial(eligibility), monthly]), effects: probe.effects)
            guard case .shown(let presentation) = outcome else { return XCTFail("expected the report for eligibility \(String(describing: eligibility))") }
            XCTAssertEqual(presentation.offer, .plans)
            XCTAssertEqual(presentation.viewed["offer"], .string("plans"))
            XCTAssertEqual(probe.order, ["flag", "present"])
        }
        let probe = Probe()
        guard case .shown = Rules.day7WeeklyReport(day7Input(plans: []), effects: probe.effects) else { return XCTFail("expected the report before the offerings load") }
        XCTAssertEqual(probe.order, ["flag", "present"])
    }

    func testNothingIsShownToThoseTheRulesBlockAndNoFlagIsWritten() {
        let cases: [(Rules.Day7Input, Rules.Block)] = [
            (day7Input(installDate: "pre", plans: []), .notDay7),
            (day7Input(shown: true, plans: []), .alreadyShown),
            (day7Input(isPremium: true, plans: []), .subscriber),
            (day7Input(isPremium: nil, plans: []), .planUnknown),
            (day7Input(onboarding: true, plans: []), .onboarding),
            (day7Input(paywall: true, plans: []), .paywall),
            (day7Input(webSheet: true, plans: []), .webSheet),
        ]
        let day6 = Rules.Day7Input(installDate: "2026-12-01", isPremium: false, shown: false, onboardingVisible: false, paywallOpen: false, webSheetVisible: false, report: Rules.ReportInput(attempts: [], tasks: [], dailies: [], habits: [], plans: [], today: "2026-12-07"))
        let day30 = Rules.Day7Input(installDate: "2026-12-01", isPremium: false, shown: false, onboardingVisible: false, paywallOpen: false, webSheetVisible: false, report: Rules.ReportInput(attempts: [], tasks: [], dailies: [], habits: [], plans: [], today: "2026-12-31"))
        for (ruleInput, block) in cases + [(day6, .notDay7), (day30, .notDay7)] {
            let probe = Probe()
            XCTAssertEqual(Rules.day7WeeklyReport(ruleInput, effects: probe.effects), .blocked(block))
            XCTAssertEqual(probe.order, [], "\(block): nothing is stored and nothing is presented")
            XCTAssertNil(probe.shown)
        }
    }

    func testAFlagThatCouldNotBeStoredShowsNothingSoTheReportIsNotSpent() {
        let probe = Probe(storeFails: true)
        XCTAssertEqual(Rules.day7WeeklyReport(day7Input(plans: [trial(.eligible)]), effects: probe.effects), .flagNotStored)
        XCTAssertEqual(probe.order, ["flag failed"])
        XCTAssertNil(probe.shown)
    }
}

final class Day7ReportShownTests: XCTestCase {
    private let suite = "test.tasklock.day7-report-shown"
    private var defaults: UserDefaults!
    private var store: PersistedStore!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    func testTheFixtureIsTheTextNativeWrites() throws {
        XCTAssertEqual(try TaskLockFixture.text(StoredKey.day7ReportShown.rawKey), Day7ReportShown.written)
        XCTAssertEqual(Day7ReportShown.written, "true")
        XCTAssertEqual(StoredKey.day7ReportShown.rawValue, "tl_day7_report_shown")
    }

    func testOnlyTrueCountsAsShown() throws {
        XCTAssertFalse(Day7ReportShown.isShown(in: store))
        for raw in ["false", "null", "", "TRUE", "True", "1", "0", "\"true\"", "{\"shown\":true}", "yes", "tru", "not json"] {
            try store.setText(raw, forKey: StoredKey.day7ReportShown.rawKey, origin: .web)
            XCTAssertFalse(Day7ReportShown.isShown(in: store), raw)
        }
        try store.setText("true", forKey: StoredKey.day7ReportShown.rawKey, origin: .web)
        XCTAssertTrue(Day7ReportShown.isShown(in: store))
    }

    func testMarkingItShownWritesTheOneTextThroughTheOneWriter() throws {
        try Day7ReportShown.markShown(in: store)
        XCTAssertEqual(try store.text(forKey: StoredKey.day7ReportShown.rawKey), "true")
        XCTAssertTrue(Day7ReportShown.isShown(in: store))
        XCTAssertEqual(store.keys(), [StoredKey.day7ReportShown.rawKey])
        try Day7ReportShown.markShown(in: store)
        XCTAssertEqual(try store.text(forKey: StoredKey.day7ReportShown.rawKey), "true")
    }

    func testAReportThatDidNotAppearIsStillDue() throws {
        try Day7ReportShown.markShown(in: store)
        try Day7ReportShown.takeBack(in: store)
        XCTAssertFalse(Day7ReportShown.isShown(in: store))
        XCTAssertNil(try store.text(forKey: StoredKey.day7ReportShown.rawKey))
    }

    func testItIsAbsentInBothEarlierReleasesDataAndReadsAsNotShownThere() throws {
        for name in ["preferences-1.0.json", "preferences-1.1.json"] {
            let dump = try XCTUnwrap(JSONSerialization.jsonObject(with: try SharedFixture.data(named: name)) as? [String: String])
            XCTAssertNil(dump[StoredKey.day7ReportShown.rawKey], name)
            for (key, text) in dump { try store.setText(text, forKey: key, origin: .web) }
            XCTAssertNil(try store.text(forKey: StoredKey.day7ReportShown.rawKey), name)
            XCTAssertFalse(Day7ReportShown.isShown(in: store), name)
            defaults.removePersistentDomain(forName: suite)
            store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        }
    }

    func testClearDataRemovesItWithEveryTlKeySoOncePerInstallHoldsByTheAppsDefinition() throws {
        try Day7ReportShown.markShown(in: store)
        try store.setText("2026-12-01", forKey: StoredKey.installDate.rawKey, origin: .web)
        XCTAssertEqual(Set(store.reset(origin: .web)), [StoredKey.day7ReportShown.rawKey, StoredKey.installDate.rawKey])
        XCTAssertFalse(Day7ReportShown.isShown(in: store))
        XCTAssertNil(try store.text(forKey: StoredKey.installDate.rawKey))
    }
}

@MainActor
final class IPadTipTests: XCTestCase {
    private let suite = "test.tasklock.ipad-tip"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var sink: RecordingTelemetrySink!
    private var telemetry: Telemetry!

    override func setUp() async throws {
        try await super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        sink = RecordingTelemetrySink()
        telemetry = SharedJSON.telemetry(store: store, clock: ManualClock(), transport: FakeCaptureTransport(), sink: sink)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
        try await super.tearDown()
    }

    func testTheFixtureIsTheTextNativeWrites() throws {
        XCTAssertEqual(try TaskLockFixture.text(StoredKey.ipadTipDismissed.rawKey), IPadTip.written)
        XCTAssertEqual(StoredKey.ipadTipDismissed.rawValue, "tl_ipad_tip_dismissed")
    }

    func testOnlyTrueCountsAsClosed() throws {
        XCTAssertFalse(IPadTip.isDismissed(in: store))
        for raw in ["false", "null", "", "1", "\"true\"", "not json"] {
            try store.setText(raw, forKey: StoredKey.ipadTipDismissed.rawKey, origin: .web)
            XCTAssertFalse(IPadTip.isDismissed(in: store), raw)
        }
    }

    func testClosingItStoresTrueAndSendsTheEventWithNoProps() throws {
        IPadTip.dismiss(in: store, telemetry: telemetry)
        XCTAssertTrue(IPadTip.isDismissed(in: store))
        XCTAssertEqual(try store.text(forKey: StoredKey.ipadTipDismissed.rawKey), "true")
        let own = sink.events.filter { $0.event == "ipad_tip_dismissed" }
        XCTAssertEqual(own.count, 1)
    }

    func testItIsAbsentInBothEarlierReleasesDataAndTheTipShowsThere() throws {
        for name in ["preferences-1.0.json", "preferences-1.1.json"] {
            let dump = try XCTUnwrap(JSONSerialization.jsonObject(with: try SharedFixture.data(named: name)) as? [String: String])
            XCTAssertNil(dump[StoredKey.ipadTipDismissed.rawKey], name)
            for (key, text) in dump { try store.setText(text, forKey: key, origin: .web) }
            XCTAssertFalse(IPadTip.isDismissed(in: store), name)
            defaults.removePersistentDomain(forName: suite)
            store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        }
    }

    func testTheMacNoticeEventGoesOutOncePerSession() {
        let once = SessionOnce()
        XCTAssertTrue(once.track(.macNoticeViewed, ["source": "onboarding"], with: telemetry))
        XCTAssertFalse(once.track(.macNoticeViewed, ["source": "blocker"], with: telemetry))
        let sent = sink.events.filter { $0.event == "mac_notice_viewed" }
        XCTAssertEqual(sent.count, 1)
        XCTAssertEqual(sent.first?.props["source"], .string("onboarding"))
    }
}

final class WeeklyReportTextTests: XCTestCase {
    private typealias Text = WeeklyReportText
    private let languages = ["en", "tr", "de", "es", "fr"]
    private let about = ["en": "about", "tr": "yaklaşık", "de": "etwa", "es": "aproximadamente", "fr": "environ"]

    private func templates() throws -> [String: [String: String]] {
        let url = SharedFixture.repositoryRoot.appendingPathComponent("scripts/native-strings/weekly-report.json")
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
        let object = try XCTUnwrap(json as? [String: Any], "the templates file is not an object")
        var out: [String: [String: String]] = [:]
        for (key, value) in object where key != "_comment" {
            let languages = try XCTUnwrap(value as? [String: Any], "\(key) is not a language map")
            var texts: [String: String] = [:]
            for (language, text) in languages {
                texts[language] = try XCTUnwrap(text as? String, "\(key) \(language) is not text")
            }
            out[key] = texts
        }
        return out
    }

    private let carryingCount = [
        "weekly_report.headline.one", "weekly_report.headline.other",
        "weekly_report.chart.value.one", "weekly_report.chart.value.other",
        "weekly_report.chart.today_value.one", "weekly_report.chart.today_value.other",
    ]

    func testTheEnglishTableIsTheTemplatesFileKeyForKey() throws {
        let file = try templates()
        XCTAssertGreaterThanOrEqual(file.count, 27)
        XCTAssertEqual(Set(Text.english.keys), Set(file.keys))
        for (key, languages) in file {
            XCTAssertEqual(Text.english[key], languages["en"], key)
            for language in languages.keys { XCTAssertNotNil(languages[language], "\(key) \(language)") }
        }
        for key in Text.english.keys where key.hasSuffix(".one") {
            XCTAssertNotNil(Text.english[String(key.dropLast(".one".count)) + ".other"], key)
        }
        for key in ["weekly_report.title", "weekly_report.close", "weekly_report.not_now", "weekly_report.headline_zero", "weekly_report.count_note", "weekly_report.breakdown.cta", "weekly_report.offer.trial_cta", "weekly_report.offer.plans_cta"] {
            XCTAssertNotNil(Text.english[key], key)
        }
    }

    func testEverySentenceThatCarriesTheCountSaysAboutInEveryLanguageAndTheZeroSentenceNeverDoes() throws {
        for (key, languages) in try templates() {
            for (language, text) in languages {
                let word = about[language] ?? "?"
                if carryingCount.contains(key) {
                    XCTAssertTrue(text.contains(word), "\(key) \(language)")
                    XCTAssertTrue(text.contains("{count}"), "\(key) \(language)")
                }
                XCTAssertFalse(text.contains(word + " 0"), "\(key) \(language)")
                XCTAssertFalse(text.contains("about 0"), "\(key) \(language)")
            }
            if key == "weekly_report.headline_zero" {
                for (language, text) in languages {
                    XCTAssertFalse(text.contains(about[language] ?? "?"), "\(key) \(language)")
                    XCTAssertFalse(text.contains("{count}"), "\(key) \(language)")
                }
            }
        }
        XCTAssertTrue(Text.english["weekly_report.headline_zero", default: ""].contains("were counted"))
        XCTAssertTrue(Text.english["weekly_report.chart.none", default: ""].contains("none counted"))
    }

    func testNoSentenceBoundsTheCountOrClaimsPrecisionInEnglish() {
        let bounds = ["at least", "at most", "more than", "less than", "fewer than", "nearly", "almost", "exactly", "up to", "only", "just", "over", "under", "around", "precisely"]
        for (key, text) in Text.english {
            let lower = text.lowercased()
            for word in bounds {
                XCTAssertNil(lower.range(of: "\\b" + word + "\\b", options: .regularExpression), "\(key) says \"\(word)\"")
            }
            XCTAssertFalse(lower.contains("7 days"), key)
            XCTAssertFalse(lower.contains("all week"), key)
        }
    }

    func testTheAppNameIsAPlaceholderAndPremiumStaysUntranslated() throws {
        XCTAssertTrue(Text.english["weekly_report.headline.one", default: ""].contains("{appName}"))
        XCTAssertTrue(Text.english["weekly_report.count_note", default: ""].contains("{appName}"))
        let file = try templates()
        for (key, languages) in file {
            for (language, text) in languages {
                XCTAssertEqual(text.contains("Premium"), Text.english[key]?.contains("Premium") ?? false, "\(key) \(language)")
            }
        }
        let names = Set(file.values.flatMap { $0.values.flatMap { Text.argumentOrder(of: $0) } })
        XCTAssertEqual(names, ["appName", "count", "weekday"])
    }

    func testTemplatesBecomePositionalFormatsAndTheValuesFollowTheirNames() {
        XCTAssertEqual(Text.argumentOrder(of: "{weekday}: about {count} times"), ["weekday", "count"])
        XCTAssertEqual(Text.formatString("{weekday}: about {count} times"), "%1$@: about %2$@ times")
        XCTAssertEqual(Text.formatString("{appName} stopped you about {count} time this week."), "%1$@ stopped you about %2$@ time this week.")
        XCTAssertEqual(Text.formatString("Today so far: about {count} times"), "Today so far: about %1$@ times")
        XCTAssertEqual(Text.formatString("Your week"), "Your week")
        XCTAssertEqual(Text.argumentOrder(of: "Done this week"), [])
        for (key, template) in Text.english {
            let format = Text.formatString(template)
            XCTAssertFalse(format.contains("{"), key)
            XCTAssertEqual(format.components(separatedBy: "$@").count - 1, Text.argumentOrder(of: template).count, key)
        }
        XCTAssertEqual(Text.fill("%1$@: about %2$@ times", ["Mo.", "5"]), "Mo.: about 5 times")
        XCTAssertEqual(Text.fill("Etwa %2$@ Mal (%1$@)", ["Mo.", "5"]), "Etwa 5 Mal (Mo.)")
        XCTAssertEqual(Text.fill("100% fertig: %1$@", ["x"]), "100% fertig: x")
        XCTAssertEqual(Text.fill("%3$@ and %1$@", ["a", "b"]), "%3$@ and a")
        XCTAssertEqual(Text.fill("Your week", []), "Your week")
    }

    func testTextFillsTheValuesInTheEnglishOrderEvenWhenATranslationReordersThem() {
        let previous = Text.lookup
        defer { Text.lookup = previous }
        let de = Locale(identifier: "de_DE")
        Text.lookup = { key, fallback in key == "weekly_report.chart.value.other" ? "Etwa %2$@ Mal (%1$@)" : fallback }
        XCTAssertEqual(Text.text("weekly_report.chart.value.other", appName: "App", values: ["weekday": "Mo.", "count": "5"], locale: de), "Etwa 5 Mal (Mo.)")
        Text.lookup = { _, fallback in fallback }
        XCTAssertEqual(Text.text("weekly_report.headline.other", appName: "App", values: ["count": "12"]), "App stopped you about 12 times this week.")
        XCTAssertEqual(Text.text("weekly_report.headline.one", appName: "App", values: ["count": "1"]), "App stopped you about 1 time this week.")
        XCTAssertEqual(Text.text("weekly_report.headline_zero", appName: "App"), "No blocked attempts were counted this week.")
        XCTAssertEqual(Text.text("weekly_report.tiles.active_days_value", appName: "App", values: ["count": "4"]), "4/7")
        XCTAssertEqual(Text.text("weekly_report.chart.none", appName: "App"), ": none counted")
        XCTAssertEqual(Text.text("weekly_report.nope", appName: "App"), "weekly_report.nope")
    }
}

final class WeeklyReportFormatTests: XCTestCase {
    private typealias Format = WeeklyReportFormat
    private typealias Rules = WeeklyReportRules
    private let en = Locale(identifier: "en_US")
    private let de = Locale(identifier: "de_DE")
    private let appName = "App"

    private func report(_ count: Int) -> Rules.Report {
        let week = Rules.week(attempts: [.init(date: "2026-12-02", count: count)], today: "2026-12-02")
        return Rules.report(week: week, completions: .init(total: 0, activeDays: 0, bestStreak: 0), isPremium: false)
    }

    func testTheReportAndTheBlockStatisticsShareOneGateForTheDays() {
        for isPremium in [false, true] {
            let report = Rules.report(week: week(["2026-12-01": 4]), completions: .init(total: 0, activeDays: 0, bestStreak: 0), isPremium: isPremium)
            XCTAssertEqual(report.breakdownUnlocked, isPremium)
            XCTAssertEqual(ShieldSnapshotBuilder.hasPremiumExtras(isPremium: isPremium), report.breakdownUnlocked)
        }
    }

    private func week(_ counts: [String: Int]) -> Rules.Week {
        Rules.week(attempts: counts.keys.sorted().map { .init(date: $0, count: counts[$0] ?? 0) }, today: "2026-12-02")
    }

    func testANumberIsTheLocaleSIntegerWithItsSeparatorsAndNeverRoundedAgain() {
        XCTAssertEqual(Format.number(1_234, locale: en), "1,234")
        XCTAssertEqual(Format.number(1_234, locale: de), "1.234")
        XCTAssertEqual(Format.number(1, locale: en), "1")
        XCTAssertEqual(Format.number(999, locale: en), "999")
        XCTAssertEqual(Format.number(1_000_000, locale: en), "1,000,000")
        XCTAssertFalse(Format.number(1_200, locale: en).lowercased().contains("k"))
    }

    func testWeekdaySymbolsAreTheLocaleSShortOnesSundayFirst() {
        XCTAssertEqual(Format.weekdaySymbol(0, locale: en), "Sun")
        XCTAssertEqual(Format.weekdaySymbol(1, locale: en), "Mon")
        XCTAssertEqual(Format.weekdaySymbol(6, locale: en), "Sat")
        XCTAssertEqual(Format.weekdaySymbol(1, locale: de), "Mo.")
        for locale in [en, de, Locale(identifier: "tr_TR"), Locale(identifier: "fr_FR"), Locale(identifier: "es_ES")] {
            let symbols = (0..<7).compactMap { Format.weekdaySymbol($0, locale: locale) }
            XCTAssertEqual(symbols.count, 7)
            XCTAssertEqual(Set(symbols).count, 7)
        }
        XCTAssertNil(Format.weekdaySymbol(7, locale: en))
        XCTAssertNil(Format.weekdaySymbol(-1, locale: en))
    }

    func testTheHeadlineHasItsZeroOneAndOtherFormsAndLargeCountsKeepTheirSeparators() {
        XCTAssertEqual(Format.headline(report(0), appName: appName, locale: en), "No blocked attempts were counted this week.")
        XCTAssertEqual(Format.headline(report(1), appName: appName, locale: en), "App stopped you about 1 time this week.")
        XCTAssertEqual(Format.headline(report(2), appName: appName, locale: en), "App stopped you about 2 times this week.")
        XCTAssertEqual(Format.headline(report(1_234), appName: appName, locale: en), "App stopped you about 1,234 times this week.")
        XCTAssertEqual(Format.headline(report(1_234), appName: appName, locale: de), "App stopped you about 1.234 times this week.")
    }

    func testBarCaptionsAndVoiceOverLabels() {
        let w = week(["2026-12-01": 0, "2026-12-02": 3])
        let tuesday = w.bars[5]
        let today = w.bars[6]
        XCTAssertEqual(tuesday.date, "2026-12-01")
        XCTAssertEqual(Format.barCaption(tuesday, appName: appName, locale: en), "Tue")
        XCTAssertEqual(Format.barCaption(today, appName: appName, locale: en), "Today")
        XCTAssertEqual(Format.barCaption(tuesday, appName: appName, locale: de), "Di.")
        XCTAssertEqual(Format.barValue(today, locale: en), "3")
        XCTAssertEqual(Format.barLabel(tuesday, appName: appName, locale: en), "Tue: none counted")
        XCTAssertEqual(Format.barLabel(today, appName: appName, locale: en), "Today so far: about 3 times")
        XCTAssertEqual(Format.barLabel(week(["2026-12-01": 1]).bars[5], appName: appName, locale: en), "Tue: about 1 time")
        XCTAssertEqual(Format.barLabel(week(["2026-12-02": 1]).bars[6], appName: appName, locale: en), "Today so far: about 1 time")
        XCTAssertEqual(Format.barLabel(week(["2026-12-02": 0]).bars[6], appName: appName, locale: en), "Today: none counted")
        XCTAssertTrue(Format.barLabel(today, appName: appName, locale: en).contains("about 3"))
    }

    func testTileValuesAreTheExactCountsWithoutAnAbout() {
        XCTAssertEqual(Format.streakValue(1, appName: appName, locale: en), "1 day")
        XCTAssertEqual(Format.streakValue(3, appName: appName, locale: en), "3 days")
        XCTAssertEqual(Format.activeDaysValue(4, appName: appName, locale: en), "4/7")
        XCTAssertFalse(Format.streakValue(3, appName: appName, locale: en).contains("about"))
        XCTAssertFalse(Format.activeDaysValue(4, appName: appName, locale: en).contains("about"))
    }

    func testEveryMadeSentenceThatCarriesTheCountSaysAboutAndTheZeroOnesDoNot() {
        let w = week(["2026-12-02": 12])
        for bar in w.bars {
            let label = Format.barLabel(bar, appName: appName, locale: en)
            XCTAssertEqual(label.contains("about"), bar.count > 0, label)
        }
        XCTAssertTrue(Format.headline(Rules.report(week: w, completions: .init(total: 0, activeDays: 0, bestStreak: 0), isPremium: true), appName: appName, locale: en).contains("about 12"))
        XCTAssertFalse(Format.headline(report(0), appName: appName, locale: en).contains("about"))
    }
}

@MainActor
final class WeeklyReportModelTests: XCTestCase {
    private typealias Rules = WeeklyReportRules
    private let suite = "test.tasklock.weekly-report-model"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var clock: ManualClock!
    private var transport: FakeCaptureTransport!
    private var sink: RecordingTelemetrySink!
    private var telemetry: Telemetry!
    private var closes = 0
    private var asks: [Rules.PaywallRequest] = []
    private var answers: [@MainActor (Bool) -> Void] = []

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        clock = ManualClock()
        transport = FakeCaptureTransport()
        sink = RecordingTelemetrySink()
        let clock = self.clock!
        let transport = self.transport!
        telemetry = Telemetry(store: store, makeTransport: { transport }, now: { clock.now })
        telemetry.attach(sink)
        XCTAssertTrue(telemetry.configure(Telemetry.Config(
            aptabaseKey: "A-0000000000", isDebug: false, appVersion: "1.1.0", postHogKey: "",
            context: TelemetryContext(build: "42", iosMajor: "26", distribution: .appStore)
        )))
        telemetry.processLaunched(inForeground: true)
        sink.events = []
        closes = 0
        asks = []
        answers = []
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func input(plans: [Rules.Plan]) -> Rules.ReportInput {
        Rules.ReportInput(
            attempts: [.init(date: "2026-12-02", count: 3), .init(date: "2026-11-30", count: 1)],
            tasks: [], dailies: [], habits: [], plans: plans, today: "2026-12-02"
        )
    }

    private func plan(_ eligibility: IntroOfferEligibility?) -> Rules.Plan {
        Rules.Plan(
            product: PaywallProduct(identifier: "tasklock_premium_annual", title: "Plan", priceString: "$29.99", subscriptionPeriod: "P1Y", introPrice: PaywallIntroPrice(price: 0, priceString: "$0.00", cycles: 1, periodUnit: "DAY", periodNumberOfUnits: 7)),
            eligibility: eligibility
        )
    }

    private func makeModel(entry: Rules.Entry = .day7, isPremium: Bool = false, plans: [Rules.Plan]? = nil) -> WeeklyReportModel {
        let telemetry = self.telemetry!
        let model = WeeklyReportModel(entry: entry, input: input(plans: plans ?? [plan(.eligible)]), isPremium: isPremium, appName: "App", telemetry: telemetry, resolve: PaywallCopy.englishText)
        model.onClose = { [weak self] in self?.closes += 1 }
        model.onPaywall = { [weak self] request, done in
            self?.asks.append(request)
            self?.answers.append(done)
        }
        return model
    }

    private var events: [String] { sink.events.map(\.event) }

    func testAppearingSendsTheViewedEventOnceWithTheBucketAndTheOfferAndNothingOfTheWeek() {
        let model = makeModel()
        XCTAssertEqual(events, [])
        model.appear()
        model.appear()
        XCTAssertEqual(events, ["weekly_report_viewed"])
        let props = sink.events[0].props
        XCTAssertEqual(props["trigger"], .string("day7"))
        XCTAssertEqual(props["attempts"], .string("3-5"))
        XCTAssertEqual(props["offer"], .string("free_trial"))
        for (key, value) in props {
            XCTAssertNotEqual(value, .number(4), key)
            XCTAssertNotEqual(value, .string("4"), key)
            XCTAssertNotEqual(value, .string("2026-12-02"), key)
            XCTAssertFalse(key == "week_count" || key == "streak" || key == "days", key)
        }
        XCTAssertNotNil(props["plan"])
        XCTAssertNotNil(props["install_week"])
        XCTAssertNotNil(props["build"])
    }

    func testCloseResolvesOnceAndNothingHappensAfterIt() {
        let model = makeModel()
        model.close()
        model.close()
        XCTAssertEqual(closes, 1)
        model.openPaywall()
        XCTAssertTrue(asks.isEmpty)
        model.appear()
        XCTAssertEqual(events, [])
    }

    func testThePaywallIsAskedForOnceAtATimeWithTheRequestOfTheRules() {
        let model = makeModel()
        XCTAssertTrue(model.canOpenPaywall)
        model.openPaywall()
        model.openPaywall()
        XCTAssertEqual(asks, [Rules.PaywallRequest(source: "weekly_report", trigger: "proactive")])
        XCTAssertTrue(model.paywallUp)
        XCTAssertFalse(model.canOpenPaywall)
        answers[0](false)
        XCTAssertFalse(model.paywallUp)
        XCTAssertTrue(model.canOpenPaywall)
        model.openPaywall()
        XCTAssertEqual(asks.count, 2)
        answers[1](true)
        XCTAssertFalse(model.paywallUp)
    }

    func testCloseStaysInertUntilThePaywallIsGone() {
        let model = makeModel()
        model.openPaywall()
        XCTAssertTrue(model.paywallUp)
        model.close()
        XCTAssertEqual(closes, 0)
        XCTAssertFalse(model.closed)
        answers[0](true)
        XCTAssertFalse(model.paywallUp)
        model.close()
        XCTAssertEqual(closes, 1)
        XCTAssertTrue(model.closed)
    }

    func testAPurchaseServiceUpdateWhileFreeKeepsTheOfferAndTheLockedChart() {
        let model = makeModel()
        XCTAssertTrue(model.showsOfferBlock)
        model.planChanged(isPremium: false)
        XCTAssertTrue(model.showsOfferBlock)
        XCTAssertTrue(model.canOpenPaywall)
        XCTAssertFalse(model.breakdownUnlocked)
        model.appear()
        XCTAssertNotEqual(sink.events[0].props["offer"], .string("none"))
        model.planChanged(isPremium: true)
        XCTAssertFalse(model.showsOfferBlock)
        XCTAssertTrue(model.breakdownUnlocked)
    }

    func testASubscriberAsksForNothingAndHasNoOfferBlock() {
        let model = makeModel(isPremium: true)
        XCTAssertTrue(model.breakdownUnlocked)
        XCTAssertFalse(model.showsOfferBlock)
        XCTAssertFalse(model.canOpenPaywall)
        model.openPaywall()
        XCTAssertTrue(asks.isEmpty)
        model.appear()
        XCTAssertEqual(sink.events[0].props["offer"], .string("none"))
    }

    func testAReportTheUserOpenedHasNoOfferBlockAndAsksWithTheUsersTrigger() {
        let model = makeModel(entry: .user)
        XCTAssertFalse(model.showsOfferBlock)
        XCTAssertFalse(model.breakdownUnlocked)
        XCTAssertTrue(model.canOpenPaywall)
        model.openPaywall()
        XCTAssertEqual(asks, [Rules.PaywallRequest(source: "weekly_report", trigger: "user")])
        model.appear()
        XCTAssertEqual(sink.events[0].props["trigger"], .string("user"))
        XCTAssertEqual(sink.events[0].props["offer"], .string("teaser"))
    }

    func testBeforeTheOfferingsLoadTheOfferIsThePlansAndNobodyIsPromisedATrial() {
        let model = makeModel(plans: [])
        XCTAssertTrue(model.showsOfferBlock)
        XCTAssertEqual(model.presentation.offer, .plans)
        model.appear()
        XCTAssertEqual(sink.events[0].props["offer"], .string("plans"))
        let ineligible = makeModel(plans: [plan(.ineligible)])
        XCTAssertEqual(ineligible.presentation.offer, .plans)
    }

    func testPremiumArrivingWhileTheReportIsOpenIsShownAtOnceAndChangesNothingTwice() {
        let model = makeModel()
        model.appear()
        model.openPaywall()
        XCTAssertTrue(model.paywallUp)
        model.premiumArrived()
        XCTAssertTrue(model.breakdownUnlocked)
        XCTAssertFalse(model.showsOfferBlock)
        XCTAssertFalse(model.canOpenPaywall)
        XCTAssertEqual(model.presentation.offer, .none)
        XCTAssertNil(model.presentation.paywall)
        XCTAssertEqual(model.presentation.report.week.weekCount, 4)
        model.openPaywall()
        XCTAssertEqual(asks.count, 1)
        model.premiumArrived()
        XCTAssertEqual(model.presentation.offer, .none)
        model.appear()
        XCTAssertEqual(events, ["weekly_report_viewed"])
        XCTAssertEqual(sink.events[0].props["offer"], .string("free_trial"))
    }

    func testTheCoverDoesNotCloseWhileItsPaywallIsUp() {
        let model = makeModel()
        model.openPaywall()
        model.close()
        XCTAssertEqual(closes, 0)
        answers[0](true)
        model.close()
        XCTAssertEqual(closes, 1)
    }

    func testAPaywallThatPresentsNothingAnswersAtOnceAndTheButtonsStayLive() {
        let model = makeModel()
        model.onPaywall = { _, done in done(false) }
        model.openPaywall()
        XCTAssertFalse(model.paywallUp)
        XCTAssertTrue(model.canOpenPaywall, "The report's buttons are live again at once")
        XCTAssertFalse(model.closed)
        model.close()
        XCTAssertEqual(closes, 1)
        XCTAssertTrue(model.closed)
    }
}

@MainActor
final class StreakIntroTests: XCTestCase {
    private let suite = "test.tasklock.streak-intro"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var sink: RecordingTelemetrySink!
    private var telemetry: Telemetry!
    private var clock: ManualClock!
    private var later: [@MainActor () -> Void] = []
    private var canPresent = true

    private let today = "2026-12-06"

    override func setUp() async throws {
        try await super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        sink = RecordingTelemetrySink()
        clock = ManualClock()
        telemetry = SharedJSON.telemetry(store: store, clock: clock, transport: FakeCaptureTransport(), sink: sink)
        later = []
        canPresent = true
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
        try await super.tearDown()
    }

    private func daily(_ id: String, done: [String] = []) -> Daily {
        Daily(id: id, title: id, emoji: "", targetDays: [0, 1, 2, 3, 4, 5, 6], isLocking: false, completedDates: done)
    }

    private func setDailies(_ dailies: [Daily]) throws {
        try store.updateList(Daily.self, for: .dailies) { $0 = dailies }
    }

    private func makeModel() -> StreakIntroModel {
        let clock = clock!
        return StreakIntroModel(
            store: store,
            telemetry: telemetry,
            canPresent: { [unowned self] in self.canPresent },
            now: { clock.now },
            timeZone: { TimeZone(identifier: "UTC")! },
            after: { [unowned self] _, work in self.later.append(work) }
        )
    }

    private func runLater() {
        let work = later
        later = []
        for item in work { item() }
    }

    private func events(_ name: String, _ prop: String) -> [TelemetryProp?] {
        sink.events.filter { $0.event == name }.map { $0.props[prop] }
    }

    func testTheStateFollowsTheStreakRunningWhenItIsShown() {
        XCTAssertEqual(StreakIntroRules.state(streak: 0), .noStreak)
        XCTAssertEqual(StreakIntroRules.state(streak: -1), .noStreak)
        XCTAssertEqual(StreakIntroRules.state(streak: 1), .firstStreakUnlocked)
        XCTAssertEqual(StreakIntroRules.state(streak: 2), .finished)
        XCTAssertEqual(StreakIntroRules.state(streak: 120), .finished)
        XCTAssertEqual(StreakIntroState.allCases.map(\.rawValue), ["no_streak", "first_streak_unlocked", "finished"])
    }

    func testItWaitsAfterTheCheckOffThatStartsTheFirstStreakOrAtAForegroundWithOneRunning() {
        XCTAssertEqual(StreakIntroRules.trigger(previousBest: 0, best: 1, onboarded: true, shown: false), .firstCheckOff)
        XCTAssertNil(StreakIntroRules.trigger(previousBest: 2, best: 3, onboarded: true, shown: false))
        XCTAssertNil(StreakIntroRules.trigger(previousBest: 1, best: 0, onboarded: true, shown: false))
        XCTAssertNil(StreakIntroRules.trigger(previousBest: 0, best: 0, onboarded: true, shown: false))
        XCTAssertEqual(StreakIntroRules.trigger(previousBest: nil, best: 4, onboarded: true, shown: false), .existingStreak)
        XCTAssertNil(StreakIntroRules.trigger(previousBest: nil, best: 0, onboarded: true, shown: false))
        XCTAssertNil(StreakIntroRules.trigger(previousBest: 0, best: 1, onboarded: false, shown: false))
        XCTAssertNil(StreakIntroRules.trigger(previousBest: nil, best: 4, onboarded: false, shown: false))
        XCTAssertNil(StreakIntroRules.trigger(previousBest: 0, best: 1, onboarded: true, shown: true))
        XCTAssertNil(StreakIntroRules.trigger(previousBest: nil, best: 4, onboarded: true, shown: true))
    }

    func testTheBestStreakIsTheLongestRunAmongTheDailies() {
        XCTAssertEqual(StreakIntroRules.bestStreak(dailies: [], today: today), 0)
        let dailies = [
            daily("a", done: ["2026-12-06"]),
            daily("b", done: ["2026-12-03", "2026-12-04", "2026-12-05"]),
            daily("c", done: ["2026-12-01"]),
        ]
        XCTAssertEqual(StreakIntroRules.bestStreak(dailies: dailies, today: today), 3)
    }

    func testTheNextMilestoneIsTheNextStreakMilestone() {
        XCTAssertEqual(StreakIntroRules.milestoneTargets, [3, 7, 14, 30, 60, 100])
        XCTAssertEqual(StreakIntroRules.nextMilestone(after: 0), 3)
        XCTAssertEqual(StreakIntroRules.nextMilestone(after: 3), 7)
        XCTAssertEqual(StreakIntroRules.nextMilestone(after: 99), 100)
        XCTAssertNil(StreakIntroRules.nextMilestone(after: 100))
    }

    func testTheHoldFillsInItsTimeDrainsFasterAndTicksEachTenth() {
        XCTAssertEqual(StreakIntroRules.progress(from: 0, elapsed: StreakIntroRules.holdSeconds / 2, filling: true), 0.5, accuracy: 0.0001)
        XCTAssertEqual(StreakIntroRules.progress(from: 0.9, elapsed: 1, filling: true), 1)
        XCTAssertEqual(StreakIntroRules.progress(from: 0.5, elapsed: StreakIntroRules.drainSeconds / 4, filling: false), 0.25, accuracy: 0.0001)
        XCTAssertEqual(StreakIntroRules.progress(from: 0.1, elapsed: 1, filling: false), 0)
        XCTAssertLessThan(StreakIntroRules.drainSeconds, StreakIntroRules.holdSeconds)
        XCTAssertEqual(StreakIntroRules.tick(0), 0)
        XCTAssertEqual(StreakIntroRules.tick(0.09), 0)
        XCTAssertEqual(StreakIntroRules.tick(0.1), 1)
        XCTAssertEqual(StreakIntroRules.tick(0.55), 5)
        XCTAssertEqual(StreakIntroRules.tick(1), StreakIntroRules.tickSteps)
        XCTAssertEqual(StreakIntroRules.tick(1.4), StreakIntroRules.tickSteps)
    }

    func testAHoldKnowsWhereItIsAtAnyMoment() {
        let start = Date(timeIntervalSince1970: 1_796_515_200)
        let fill = HoldRun(from: 0, since: start, filling: true)
        XCTAssertEqual(fill.progress(at: start - 1), 0, "a frame from before the touch")
        XCTAssertEqual(fill.progress(at: start + StreakIntroRules.holdSeconds / 4), 0.25, accuracy: 0.0001)
        XCTAssertEqual(fill.progress(at: start + 60), 1)
        XCTAssertEqual(fill.seconds, StreakIntroRules.holdSeconds, accuracy: 0.0001)
        XCTAssertEqual(fill.ticksAfter.count, StreakIntroRules.tickSteps - 1, "the last tenth is the flame's own haptic")
        XCTAssertEqual(fill.ticksAfter.first ?? 0, StreakIntroRules.holdSeconds / 10, accuracy: 0.0001)
        let drain = HoldRun(from: 0.55, since: start, filling: false)
        XCTAssertEqual(drain.progress(at: start + drain.seconds), 0, accuracy: 0.0001)
        XCTAssertEqual(drain.ticksAfter, [])
        let again = HoldRun(from: 0.55, since: start, filling: true)
        XCTAssertEqual(again.ticksAfter.count, 4)
        XCTAssertEqual(HoldRun(from: 0.95, since: start, filling: true).ticksAfter, [])
        XCTAssertEqual(HoldRun(from: 1, since: start, filling: true).ticksAfter, [])
    }

    func testTheFixtureIsTheTextNativeWrites() throws {
        XCTAssertEqual(try TaskLockFixture.text(StoredKey.streakIntroShown.rawKey), StreakIntroShown.written)
        XCTAssertEqual(StoredKey.streakIntroShown.rawValue, "tl_streak_intro_shown")
    }

    func testOnlyTrueCountsAsShown() throws {
        XCTAssertFalse(StreakIntroShown.isShown(in: store))
        for raw in ["false", "null", "", "1", "\"true\"", "not json"] {
            try store.setText(raw, forKey: StoredKey.streakIntroShown.rawKey, origin: .web)
            XCTAssertFalse(StreakIntroShown.isShown(in: store), raw)
        }
        try StreakIntroShown.markShown(in: store)
        XCTAssertTrue(StreakIntroShown.isShown(in: store))
        XCTAssertEqual(try store.text(forKey: StoredKey.streakIntroShown.rawKey), "true")
    }

    func testItIsAbsentInBothEarlierReleasesDataWhereItReadsAsNotShown() throws {
        for name in ["preferences-1.0.json", "preferences-1.1.json"] {
            let dump = try XCTUnwrap(JSONSerialization.jsonObject(with: try SharedFixture.data(named: name)) as? [String: String])
            XCTAssertNil(dump[StoredKey.streakIntroShown.rawKey], name)
            for (key, text) in dump { try store.setText(text, forKey: key, origin: .web) }
            XCTAssertFalse(StreakIntroShown.isShown(in: store), name)
            defaults.removePersistentDomain(forName: suite)
            store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        }
    }

    func testTheFirstCheckOffShowsItOnceAfterTheRowSettles() throws {
        try FirstRunFlags.set(.onboarded, in: store)
        try setDailies([daily("a")])
        let model = makeModel()
        XCTAssertNil(model.pending)

        try setDailies([daily("a", done: [today])])
        XCTAssertEqual(model.pending, .firstCheckOff)
        XCTAssertNil(model.presented, "not over the check-off's own animation")
        XCTAssertEqual(later.count, 1)
        runLater()

        XCTAssertEqual(model.presented, .firstStreakUnlocked)
        XCTAssertEqual(model.streak, 1)
        XCTAssertTrue(StreakIntroShown.isShown(in: store))
        XCTAssertEqual(events("streak_intro_viewed", "state"), [.string("first_streak_unlocked")])

        model.finish(held: true)
        XCTAssertNil(model.presented)
        XCTAssertEqual(events("streak_intro_completed", "held"), [.bool(true)])

        try setDailies([daily("a")])
        try setDailies([daily("a", done: [today])])
        model.foreground()
        runLater()
        XCTAssertNil(model.presented)
        XCTAssertNil(model.pending)
        XCTAssertEqual(events("streak_intro_viewed", "state").count, 1)
    }

    func testNothingDuringTheOnboarding() throws {
        try setDailies([daily("a")])
        let model = makeModel()
        try setDailies([daily("a", done: [today])])
        model.foreground()
        runLater()
        XCTAssertNil(model.pending)
        XCTAssertNil(model.presented)
        XCTAssertFalse(StreakIntroShown.isShown(in: store))
        XCTAssertTrue(sink.events.filter { $0.event.hasPrefix("streak_intro") }.isEmpty)
    }

    func testAUserWithAStreakSeesItAtTheNextForeground() throws {
        try FirstRunFlags.set(.onboarded, in: store)
        try setDailies([daily("a", done: ["2026-12-03", "2026-12-04", "2026-12-05"])])
        let model = makeModel()
        XCTAssertNil(model.pending, "not at launch by itself")
        model.foreground()
        XCTAssertEqual(model.pending, .existingStreak)
        runLater()
        XCTAssertEqual(model.presented, .finished)
        XCTAssertEqual(model.streak, 3)
        XCTAssertEqual(events("streak_intro_viewed", "state"), [.string("finished")])
        model.finish(held: false)
        XCTAssertEqual(events("streak_intro_completed", "held"), [.bool(false)])
        model.foreground()
        XCTAssertNil(model.pending)
        XCTAssertTrue(later.isEmpty)
    }

    func testAUserWithNoStreakSeesNothingAtAForeground() throws {
        try FirstRunFlags.set(.onboarded, in: store)
        try setDailies([daily("a", done: ["2026-11-20"])])
        let model = makeModel()
        model.foreground()
        XCTAssertNil(model.pending)
        XCTAssertTrue(later.isEmpty)
    }

    func testItWaitsWhileSomethingElseIsOnScreenAndShowsTheStreakAsItIsThen() throws {
        try FirstRunFlags.set(.onboarded, in: store)
        try setDailies([daily("a")])
        let model = makeModel()
        canPresent = false
        try setDailies([daily("a", done: [today])])
        runLater()
        XCTAssertNil(model.presented)
        XCTAssertFalse(StreakIntroShown.isShown(in: store), "not marked while it could not show")
        XCTAssertEqual(later.count, 1, "asked again shortly")
        try setDailies([daily("a")])
        canPresent = true
        runLater()
        XCTAssertEqual(model.presented, .noStreak)
        XCTAssertEqual(model.streak, 0)
        XCTAssertEqual(events("streak_intro_viewed", "state"), [.string("no_streak")])
    }

    func testItStopsAskingAfterAWhileAndTriesAgainAtTheNextForeground() throws {
        try FirstRunFlags.set(.onboarded, in: store)
        try setDailies([daily("a")])
        let model = makeModel()
        canPresent = false
        try setDailies([daily("a", done: [today])])
        var rounds = 0
        while !later.isEmpty, rounds < 100 {
            runLater()
            rounds += 1
        }
        XCTAssertEqual(rounds, StreakIntroModel.maxRetries + 1)
        XCTAssertEqual(model.pending, .firstCheckOff)
        canPresent = true
        model.foreground()
        runLater()
        XCTAssertEqual(model.presented, .firstStreakUnlocked)
    }

    func testOneShownElsewhereIsNotShownAgain() throws {
        try FirstRunFlags.set(.onboarded, in: store)
        try setDailies([daily("a")])
        let model = makeModel()
        try setDailies([daily("a", done: [today])])
        try StreakIntroShown.markShown(in: store)
        runLater()
        XCTAssertNil(model.presented)
        XCTAssertNil(model.pending)
    }
}

final class PaywallStructureTests: XCTestCase {
    private func product(_ price: Double = 29.99, priceString: String = "$29.99", period: String? = "P1Y", trialDays: Int? = 7, currency: String? = "USD") -> PaywallProduct {
        PaywallProduct(
            identifier: "p", title: nil, priceString: priceString, price: price, subscriptionPeriod: period,
            introPrice: trialDays.map { PaywallIntroPrice(price: 0, priceString: "$0.00", cycles: 1, periodUnit: "DAY", periodNumberOfUnits: $0) },
            currencyCode: currency
        )
    }

    private func package(_ id: String, _ type: String, _ product: PaywallProduct) -> PaywallPackage {
        PaywallPackage(identifier: id, packageType: type, product: product)
    }

    private let us = Locale(identifier: "en_US")

    func testDaysInAPeriod() {
        XCTAssertEqual(PaywallSavings.days(in: BillingPeriod(count: 1, unit: "YEAR")), 365)
        XCTAssertEqual(PaywallSavings.days(in: BillingPeriod(count: 1, unit: "MONTH")), 30)
        XCTAssertEqual(PaywallSavings.days(in: BillingPeriod(count: 3, unit: "MONTH")), 90)
        XCTAssertEqual(PaywallSavings.days(in: BillingPeriod(count: 1, unit: "WEEK")), 7)
        XCTAssertEqual(PaywallSavings.days(in: BillingPeriod(count: 1, unit: "DAY")), 1)
        XCTAssertNil(PaywallSavings.days(in: BillingPeriod(count: 0, unit: "YEAR")))
        XCTAssertNil(PaywallSavings.days(in: BillingPeriod(count: 1, unit: "FORTNIGHT")))
        XCTAssertNil(PaywallSavings.days(in: nil))
    }

    func testThePerDayPriceIsRoundedToTheCent() throws {
        XCTAssertEqual(try XCTUnwrap(PaywallSavings.perDay(price: 29.99, period: BillingPeriod(count: 1, unit: "YEAR"))), 0.08, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(PaywallSavings.perDay(price: 9.99, period: BillingPeriod(count: 1, unit: "MONTH"))), 0.33, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(PaywallSavings.perDay(price: 3999.99, period: BillingPeriod(count: 1, unit: "YEAR"))), 10.96, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(PaywallSavings.perDay(price: 1.99, period: BillingPeriod(count: 1, unit: "WEEK"))), 0.28, accuracy: 0.0001)
        XCTAssertNil(PaywallSavings.perDay(price: 0, period: BillingPeriod(count: 1, unit: "YEAR")))
        XCTAssertNil(PaywallSavings.perDay(price: 29.99, period: nil))
        XCTAssertNil(PaywallSavings.perDay(price: 1, period: BillingPeriod(count: 1, unit: "YEAR")))
    }

    func testThePerDayPriceIsWrittenInTheProductsCurrency() {
        XCTAssertEqual(PaywallSavings.perDayString(product(), locale: us), "$0.08")
        XCTAssertEqual(PaywallSavings.perDayString(product(9.99, period: "P1M"), locale: us), "$0.33")
        XCTAssertTrue(PaywallSavings.perDayString(product(currency: "EUR"), locale: Locale(identifier: "de_DE"))?.contains("0,08") == true)
        XCTAssertNil(PaywallSavings.perDayString(product(currency: nil), locale: us))
        XCTAssertNil(PaywallSavings.perDayString(product(currency: ""), locale: us))
        XCTAssertNil(PaywallSavings.perDayString(product(period: nil), locale: us))
        XCTAssertNil(PaywallSavings.perDayString(product(0), locale: us))
    }

    func testTheCurrencyIsEncodedOnlyWhenPresent() throws {
        let without = try JSONSerialization.jsonObject(with: JSONEncoder().encode(product(currency: nil))) as? [String: Any]
        XCTAssertNil(without?["currencyCode"])
        let with = try JSONSerialization.jsonObject(with: JSONEncoder().encode(product())) as? [String: Any]
        XCTAssertEqual(with?["currencyCode"] as? String, "USD")
    }

    func testATrialIsDescribedOnlyWhenConfirmed() {
        XCTAssertEqual(PaywallStructure.trialDays(product(), .eligible), 7)
        XCTAssertTrue(PaywallStructure.hasTrial(product(), .eligible))
        for eligibility in [IntroOfferEligibility.ineligible, .unknown, nil] {
            XCTAssertNil(PaywallStructure.trialDays(product(), eligibility))
            XCTAssertFalse(PaywallStructure.hasTrial(product(), eligibility))
            XCTAssertNil(PaywallStructure.trialRow(product(), eligibility))
        }
        XCTAssertNil(PaywallStructure.trialDays(product(trialDays: nil), .eligible))
        let row = PaywallStructure.trialRow(product(), .eligible)
        XCTAssertEqual(row?.title, PaywallMessage("paywall.card.trial.other", ["count": "7"]))
        XCTAssertEqual(row?.detail, PaywallMessage("paywall.card.trial.detail"))
        XCTAssertEqual(PaywallStructure.trialRow(product(trialDays: 1), .eligible)?.title, PaywallMessage("paywall.card.trial.one", ["count": "1"]))
    }

    func testTheLeadPageFollowsTheSource() {
        XCTAssertEqual(PaywallStructure.leadBody(source: "settings"), PaywallMessage("paywall.lead.body"))
        XCTAssertEqual(PaywallStructure.leadBody(source: "locking"), PaywallMessage("paywall.lead.body.limit"))
        XCTAssertEqual(PaywallStructure.leadBody(source: "daily"), PaywallMessage("paywall.lead.body.limit"))
        XCTAssertEqual(PaywallStructure.leadBody(source: "first_unlock"), PaywallMessage("paywall.header.just_unlocked"))
        XCTAssertEqual(PaywallStructure.leadCheck(source: "settings", stoppedThisWeek: nil), PaywallMessage("paywall.lead.check"))
        XCTAssertEqual(PaywallStructure.leadCheck(source: "settings", stoppedThisWeek: 0), PaywallMessage("paywall.lead.check"))
        XCTAssertEqual(PaywallStructure.leadCheck(source: "first_unlock", stoppedThisWeek: 12), PaywallMessage("paywall.header.stopped_week.other", ["count": "12"]))
        XCTAssertEqual(PaywallStructure.leadCheck(source: "stats", stoppedThisWeek: 1), PaywallMessage("paywall.header.stopped_week.one", ["count": "1"]))
        XCTAssertNil(PaywallStructure.leadCheck(source: "locking", stoppedThisWeek: 12))
        XCTAssertNil(PaywallStructure.leadCheck(source: "daily", stoppedThisWeek: nil))
    }

    func testTheSavingIsTheStoresOwnPrices() {
        let yearly = product(39.99)
        let monthly = product(7.99, period: "P1M")
        XCTAssertEqual(PaywallStructure.savingsBadge(yearly, among: [yearly, monthly]), PaywallMessage("paywall.card.save", ["percent": "58"]))
        XCTAssertNil(PaywallStructure.savingsBadge(monthly, among: [yearly, monthly]))
        XCTAssertNil(PaywallStructure.savingsBadge(yearly, among: [yearly]))
        XCTAssertNil(PaywallStructure.savingsBadge(yearly, among: [yearly, product(3, period: "P1M")]), "No saving, no badge")
        XCTAssertNil(PaywallStructure.savingsBadge(yearly, among: [yearly, product(7.99, period: "P1M", currency: "EUR")]))
    }

    func testTheTrialLeadSaysTheDaysTheReminderAndTheBilledPrice() {
        let copy = SubscriptionCopy.offerCopy(product(), .eligible)
        let beats = PaywallStructure.leadBeats(product(), copy, .eligible, reminderDaysBefore: 2)
        XCTAssertEqual(beats.map(\.title), [
            PaywallMessage("paywall.lead.today"),
            PaywallMessage("paywall.lead.reminder.other", ["count": "2"]),
            PaywallMessage("paywall.lead.after.other", ["count": "7", "price": "$29.99", "cadence": copy.cadence]),
        ])
        XCTAssertEqual(beats.map(\.detail), [
            PaywallMessage("paywall.card.trial.detail"),
            PaywallMessage("paywall.lead.reminder.detail"),
            PaywallMessage("paywall.lead.after.detail"),
        ])
        XCTAssertEqual(PaywallStructure.leadBeats(product(), copy, .eligible, reminderDaysBefore: nil).count, 2, "No reminder is promised where none can be sent")
    }

    func testTheLeadPromisesNoTrialThatIsNotConfirmed() {
        for eligibility in [IntroOfferEligibility.ineligible, .unknown, nil] {
            XCTAssertTrue(PaywallStructure.leadBeats(product(), SubscriptionCopy.offerCopy(product(), eligibility), eligibility, reminderDaysBefore: 2).isEmpty)
        }
        let none = product(trialDays: nil)
        XCTAssertTrue(PaywallStructure.leadBeats(none, SubscriptionCopy.offerCopy(none, .eligible), .eligible, reminderDaysBefore: 2).isEmpty)
        let unpriced = product(period: nil)
        XCTAssertTrue(PaywallStructure.leadBeats(unpriced, SubscriptionCopy.offerCopy(unpriced, .eligible), .eligible, reminderDaysBefore: 2).isEmpty, "A price with no period is not a billed amount to show")
    }

    func testTheTrialLeadsBodyKeepsWhatTheSourceHasToSay() {
        XCTAssertEqual(PaywallStructure.trialLeadBody(source: "onboarding", stoppedThisWeek: nil, trialDays: 7), PaywallMessage("paywall.lead.trial.other", ["count": "7"]))
        XCTAssertEqual(PaywallStructure.trialLeadBody(source: "settings", stoppedThisWeek: 12, trialDays: 7), PaywallMessage("paywall.header.stopped_week.other", ["count": "12"]))
        XCTAssertEqual(PaywallStructure.trialLeadBody(source: "locking", stoppedThisWeek: 12, trialDays: 7), PaywallMessage("paywall.lead.body.limit"))
        XCTAssertEqual(PaywallStructure.trialLeadBody(source: "daily", stoppedThisWeek: nil, trialDays: 7), PaywallMessage("paywall.lead.body.limit"))
        XCTAssertEqual(PaywallStructure.trialLeadBody(source: "first_unlock", stoppedThisWeek: nil, trialDays: 7), PaywallMessage("paywall.header.just_unlocked"))
    }

    func testTheCardShowsTheFirstPlanAndTheSheetTheRest() {
        let annual = package("a", "ANNUAL", product())
        let monthly = package("m", "MONTHLY", product(9.99, priceString: "$9.99", period: "P1M", trialDays: nil))
        XCTAssertEqual(PaywallStructure.headline([annual, monthly]), annual)
        XCTAssertEqual(PaywallStructure.otherPlans([annual, monthly]), [monthly])
        XCTAssertEqual(PaywallStructure.otherPlans([annual]), [])
        XCTAssertNil(PaywallStructure.headline([]))
        XCTAssertEqual(PaywallStructure.perDayLine(product(), locale: us), PaywallMessage("paywall.card.per_day", ["perDay": "$0.08"]))
        XCTAssertNil(PaywallStructure.perDayLine(product(currency: nil), locale: us))
    }

    func testTheStartPillStatesTheBilledAmount() {
        let copy = SubscriptionCopy.offerCopy(product(), .eligible)
        let trial = PaywallStructure.startLines(copy, trial: true, purchasing: false)
        XCTAssertEqual(trial.first, PaywallMessage("paywall.cta.trial"))
        XCTAssertEqual(trial.second, PaywallMessage("paywall.cta.trial_price", ["price": "$29.99", "cadence": copy.cadence]))
        let plain = PaywallStructure.startLines(copy, trial: false, purchasing: false)
        XCTAssertEqual(plain.first, PaywallMessage("paywall.cta.subscribe"))
        XCTAssertEqual(plain.second, PaywallMessage("paywall.cta.subscribe_price", ["price": "$29.99", "cadence": copy.cadence]))
        let busy = PaywallStructure.startLines(copy, trial: true, purchasing: true)
        XCTAssertEqual(busy.first, PaywallMessage("paywall.cta.waiting"))
        XCTAssertNil(busy.second)
        XCTAssertEqual(PaywallStructure.startLines(nil, trial: false, purchasing: false).first, PaywallMessage("paywall.cta.subscribe"))
    }

    func testTheFinePrintNamesTheTrialOnlyWhenThereIsOne() {
        let copy = SubscriptionCopy.offerCopy(product(), .eligible)
        XCTAssertEqual(PaywallStructure.finePrint(copy, trialDays: 7), PaywallMessage("paywall.fine.trial.other", ["count": "7", "price": "$29.99", "cadence": copy.cadence]))
        XCTAssertEqual(PaywallStructure.finePrint(copy, trialDays: nil), PaywallMessage("paywall.fine.renews"))
        XCTAssertEqual(PaywallStructure.finePrint(nil, trialDays: 7), PaywallMessage("paywall.fine.renews"))
        let noPeriod = SubscriptionCopy.offerCopy(product(period: nil), .eligible)
        XCTAssertEqual(PaywallStructure.finePrint(noPeriod, trialDays: 7), PaywallMessage("paywall.fine.renews"))
    }

    private var lifetime: PaywallProduct {
        PaywallProduct(identifier: "tasklock_lifetime", title: "Lifetime", priceString: "$79.99", price: 79.99, subscriptionPeriod: nil, currencyCode: "USD", oneTime: true)
    }

    func testTheLifetimePlanNeverSpeaksOfRenewingOrATrial() {
        let copy = SubscriptionCopy.offerCopy(lifetime, .eligible)
        XCTAssertTrue(copy.oneTime)
        let lines = PaywallStructure.startLines(copy, trial: false, purchasing: false)
        XCTAssertEqual(lines.first, PaywallMessage("paywall.cta.lifetime"))
        XCTAssertEqual(lines.second, PaywallMessage("paywall.cta.lifetime_price", ["price": "$79.99"]))
        XCTAssertEqual(PaywallStructure.startLines(copy, trial: false, purchasing: true).first, PaywallMessage("paywall.cta.waiting"))
        XCTAssertEqual(PaywallStructure.finePrint(copy, trialDays: nil), PaywallMessage("paywall.fine.lifetime"))
        XCTAssertEqual(PaywallStructure.finePrint(copy, trialDays: 7), PaywallMessage("paywall.fine.lifetime"))
        XCTAssertFalse(PaywallStructure.hasTrial(lifetime, .eligible))
        XCTAssertNil(PaywallStructure.trialRow(lifetime, .eligible))
        XCTAssertNil(PaywallStructure.perDayLine(lifetime, locale: us))
        let row = PaywallStructure.sheetRow(lifetime, copy, .eligible, locale: us)
        XCTAssertEqual(row.title, PaywallMessage("paywall.sheet.row", ["plan": "Lifetime", "price": "$79.99"]))
        XCTAssertEqual(row.detail, PaywallMessage("paywall.sheet.lifetime"))
        XCTAssertNil(row.perDay)
        XCTAssertNil(row.badge)
    }

    func testASheetRowCarriesTheBadgeOnlyForAConfirmedTrial() {
        let monthly = product(9.99, priceString: "$9.99", period: "P1M", trialDays: nil)
        let copy = SubscriptionCopy.offerCopy(monthly, .eligible)
        let row = PaywallStructure.sheetRow(monthly, copy, .eligible, locale: us)
        XCTAssertEqual(row.title, PaywallMessage("paywall.sheet.row", ["plan": copy.planName, "price": "$9.99"]))
        XCTAssertEqual(row.detail, PaywallMessage("paywall.sheet.renews", ["cadence": copy.cadence]))
        XCTAssertEqual(row.perDay, PaywallMessage("paywall.sheet.per_day", ["perDay": "$0.33"]))
        XCTAssertNil(row.badge)

        let withTrial = product(9.99, priceString: "$9.99", period: "P1M", trialDays: 7)
        let eligible = PaywallStructure.sheetRow(withTrial, SubscriptionCopy.offerCopy(withTrial, .eligible), .eligible, locale: us)
        XCTAssertEqual(eligible.badge, PaywallMessage("paywall.sheet.badge.other", ["count": "7"]))
        XCTAssertEqual(eligible.detail, PaywallMessage("paywall.sheet.trial.other", ["count": "7"]))
        let unconfirmed = PaywallStructure.sheetRow(withTrial, SubscriptionCopy.offerCopy(withTrial, nil), nil, locale: us)
        XCTAssertNil(unconfirmed.badge)
        XCTAssertEqual(unconfirmed.detail?.key, "paywall.sheet.renews")
    }

    func testTheReminderStepComesOnlyForATrialWithAReminderDayAndAnAskablePermission() throws {
        let utc = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let now = 1_766_311_200_000.0
        let timeline = try XCTUnwrap(PaywallStructure.reminderStep(product(), .eligible, permission: .prompt, now: now, timeZone: utc))
        XCTAssertEqual(timeline.reminderDayIndex, 4)
        XCTAssertEqual(PaywallStructure.daysBefore(timeline), 3)
        XCTAssertNotNil(PaywallStructure.reminderStep(product(), .eligible, permission: .granted, now: now, timeZone: utc))
        XCTAssertNil(PaywallStructure.reminderStep(product(), .eligible, permission: .denied, now: now, timeZone: utc))
        let two = try XCTUnwrap(PaywallStructure.reminderStep(product(), .eligible, permission: .prompt, now: now, daysBefore: 2, timeZone: utc))
        XCTAssertEqual(two.reminderDayIndex, 5)
        XCTAssertEqual(PaywallStructure.daysBefore(two), 2)
        let choices = PaywallStructure.reminderChoices(product(), .eligible, now: now, timeZone: utc)
        XCTAssertEqual(choices.map(\.daysBefore), [2, 3])
        XCTAssertEqual(choices[1].remindAt - choices[0].remindAt, -TrialTimeline.dayMs, accuracy: 3_600_000)
        XCTAssertTrue(PaywallStructure.reminderChoices(product(), nil, now: now, timeZone: utc).isEmpty)
        XCTAssertEqual(PaywallStructure.reminderChoices(product(trialDays: 3), .eligible, now: now, timeZone: utc).map(\.daysBefore), [2])
        XCTAssertNil(PaywallStructure.reminderStep(product(), .ineligible, permission: .prompt, now: now, timeZone: utc))
        XCTAssertNil(PaywallStructure.reminderStep(product(), nil, permission: .prompt, now: now, timeZone: utc))
        XCTAssertNil(PaywallStructure.reminderStep(product(trialDays: nil), .eligible, permission: .prompt, now: now, timeZone: utc))
        XCTAssertEqual(PaywallStructure.reminderStep(product(trialDays: 3), .eligible, permission: .prompt, now: now, timeZone: utc).flatMap(PaywallStructure.daysBefore), 2)
        XCTAssertNil(PaywallStructure.reminderStep(product(trialDays: 2), .eligible, permission: .prompt, now: now, timeZone: utc))
    }

    func testTheLeadReadsAsThreeUnlessTwoWasChosen() throws {
        XCTAssertEqual(TrialReminderLead.sanitize(nil), 3)
        XCTAssertEqual(TrialReminderLead.sanitize(2), 2)
        XCTAssertEqual(TrialReminderLead.sanitize(3), 3)
        XCTAssertEqual(TrialReminderLead.sanitize(5), 3)
        XCTAssertEqual(TrialReminderLead.sanitize(0), 3)
        XCTAssertEqual(TrialReminderLead.choices(trialDays: 7), [2, 3])
        XCTAssertEqual(TrialReminderLead.choices(trialDays: 3), [2])
        XCTAssertEqual(TrialReminderLead.choices(trialDays: 2), [])
        XCTAssertEqual(StoredKey.trialReminderLead.rawValue, "tl_trial_reminder_lead")
        XCTAssertEqual(try TaskLockFixture.text(StoredKey.trialReminderLead.rawKey), "2")
    }

    func testAnInstallFromBeforeTheChoiceKeepsItsDayFiveReminder() throws {
        let suite = "test.tasklock.trial-reminder-lead"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        let old = try TaskLockFixture.text(StoredKey.trialReminder.rawKey)
        try store.setText(old, forKey: StoredKey.trialReminder.rawKey, origin: .native)
        XCTAssertNotNil(TrialReminder.Record.parse(try store.text(forKey: StoredKey.trialReminder.rawKey)))
        XCTAssertEqual(TrialReminderLead.read(store), 3)
        let utc = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let start = 1_766_311_200_000.0
        let ends = TrialTimeline.trialEndsAt(startedAt: start, trialDays: 7, timeZone: utc)
        XCTAssertEqual(TrialTimeline.timeline(startedAt: start, endsAt: ends, now: start, daysBefore: TrialReminderLead.read(store), timeZone: utc).reminderDayIndex, 4)
        try TrialReminderLead.write(2, to: store)
        XCTAssertEqual(TrialReminderLead.read(store), 2)
        XCTAssertEqual(try store.text(forKey: StoredKey.trialReminderLead.rawKey), "2")
        try TrialReminderLead.write(9, to: store)
        XCTAssertEqual(TrialReminderLead.read(store), 2)
        XCTAssertEqual(TrialTimeline.timeline(startedAt: start, endsAt: ends, now: start, daysBefore: 2, timeZone: utc).reminderDayIndex, 5)
    }

    func testTheFiveDottedPagesInTheirOrder() {
        XCTAssertEqual(PaywallStructure.Page.allCases, [.plan, .tasks, .week, .passes, .shield])
    }
}
