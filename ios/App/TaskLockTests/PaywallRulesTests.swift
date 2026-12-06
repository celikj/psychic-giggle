import Foundation
import XCTest
import TaskLockKit

/// `PurchaseRules`, `IntroOfferEligibility` and `PaywallActions` answer as
/// src/lib/purchases.ts, src/lib/introEligibility.ts and src/lib/paywallActions.ts
/// do (roadmap P2-05b2); the cases follow their Vitest files.
final class PaywallRulesTests: XCTestCase {
    private let trial = PurchaseRules.Entitlement(periodType: "TRIAL")
    private let paid = PurchaseRules.Entitlement(periodType: "NORMAL")

    // MARK: purchases.ts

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

    // MARK: introEligibility.ts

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
        XCTAssertEqual(IntroOfferEligibility.afterError(productIds: ["a", "b"]), ["a": .unknown, "b": .unknown])
        XCTAssertEqual(IntroOfferEligibility.productIdsToCheck(["a", nil, "", "b", "a"]), ["a", "b"])
    }

    // MARK: paywallActions.ts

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
        // Cancel wins over pending, as isCancel is checked first.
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
        XCTAssertNil(PaywallActions.settle(PaywallActions.Resolution(outcome: .failed)))
        XCTAssertEqual(
            PaywallActions.settle(PaywallActions.Resolution(outcome: .dismissed, via: .withoutLocking, purchasePending: true)),
            PaywallActions.Settled(outcome: .dismissed, via: .withoutLocking, purchaseInFlight: false, purchasePending: true)
        )
    }
}
