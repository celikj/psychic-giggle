import Foundation
import XCTest
import TaskLockKit

/// `ScreenTimeAuthClassifier` answers as `classifyAuthResult` in
/// `src/lib/screenTimeAuth.ts` does, with the same English text: both are held
/// to `src/lib/__fixtures__/screen-time-auth.json` (roadmap P2-04b3).
final class ScreenTimeAuthClassifierTests: XCTestCase {
    private func string(_ value: JSONValue?) -> String? {
        if case .string(let text)? = value { return text }
        return nil
    }

    private func members(_ value: JSONValue?) -> [String: JSONValue] {
        if case .object(let members)? = value { return members }
        return [:]
    }

    func testEveryCaseMatchesTheReference() throws {
        let text = String(decoding: try SharedFixture.data(named: "screen-time-auth.json"), as: UTF8.self)
        let fixture = members(try XCTUnwrap(JSONValue.parse(text), "screen-time-auth.json is not JSON"))
        let appName = try XCTUnwrap(string(fixture["appName"]))
        guard case .array(let cases)? = fixture["cases"] else { return XCTFail("The fixture has no cases") }
        XCTAssertGreaterThan(cases.count, 50)

        for testCase in cases {
            let input = members(testCase)
            guard case .bool(let approved)? = input["approved"] else { return XCTFail("approved") }
            let errorCode = string(input["errorCode"])
            let statusText = string(input["statusAfter"])
            let statusAfter = statusText.map { ScreenTimeAuthorization(rawValue: $0) }
            if let statusText { XCTAssertNotNil(statusAfter ?? nil, "unknown status \(statusText)") }

            let result = ScreenTimeAuthClassifier.classify(approved: approved, errorCode: errorCode, statusAfter: statusAfter ?? nil, appName: appName)
            var json: [String: JSONValue] = ["outcome": .string(result.outcome.rawValue)]
            if let code = result.code { json["code"] = .string(code) }
            if let message = result.message { json["message"] = .string(message) }
            XCTAssertEqual(JSONValue.object(json), input["expect"], "approved \(approved), code \(errorCode ?? "nil"), status \(statusText ?? "nil")")
        }
    }

    func testTheDisplayNameIsAnArgument() {
        XCTAssertTrue(ScreenTimeAuthClassifier.deniedMessage(appName: "Example").contains("so Example can't block apps"))
        XCTAssertTrue(ScreenTimeAuthClassifier.failureMessage("unauthorized", appName: "Example").contains("authorized Example on"))
    }

    /// The Blocker tab shows the onboarding's translated messages: the rule names each result's catalog key, chosen as the onboarding chooses its text. `scripts/native-strings-parity.test.mjs` holds each key to the onboarding's literal and to the English the classifier gives it.
    func testTheMessageKeyNamesTheOnboardingSKeyOfEachResult() {
        XCTAssertEqual(ScreenTimeAuthClassifier.deniedMessageKey, "screen.time.access.wasn.t.allowed.so")
        let keys = [
            "noPasscode": "apple.requires.a.device.passcode.before.granting",
            "unauthorized": "screen.time.hasn.t.authorized.on.this",
            "restricted": "screen.time.access.is.restricted.on.this",
            "conflict": "screen.time.is.already.being.managed.by",
            "invalidAccountType": "screen.time.access.needs.you.to.be",
            "network": "couldn.t.reach.apple.to.confirm.screen",
            "unavailable": "screen.time.isn.t.available.on.this",
        ]
        for (code, key) in keys {
            XCTAssertEqual(ScreenTimeAuthClassifier.failureMessageKey(code), key, code)
            XCTAssertEqual(ScreenTimeAuthClassifier.messageKey(for: ScreenTimeAuthResult(outcome: .failed, code: code)), key, code)
        }
        // A code this build does not know, or none: the general text.
        let general = "something.went.wrong.while.asking.for.screen"
        XCTAssertEqual(ScreenTimeAuthClassifier.failureMessageKey("aNewCode"), general)
        XCTAssertEqual(ScreenTimeAuthClassifier.failureMessageKey(nil), general)
        XCTAssertEqual(ScreenTimeAuthClassifier.messageKey(for: ScreenTimeAuthResult(outcome: .failed)), general)
        // An unavailable device has its own text, whatever the code was.
        XCTAssertEqual(ScreenTimeAuthClassifier.messageKey(for: ScreenTimeAuthResult(outcome: .unavailable, code: "network")), keys["unavailable"])
        // A denial, and the one the Blocker tab explains for a denied status.
        XCTAssertEqual(ScreenTimeAuthClassifier.messageKey(for: ScreenTimeAuthResult(outcome: .denied, code: "canceled")), ScreenTimeAuthClassifier.deniedMessageKey)
        XCTAssertEqual(ScreenTimeAuthClassifier.messageKey(for: ScreenTimeAuthClassifier.deniedResult(appName: "Example")), ScreenTimeAuthClassifier.deniedMessageKey)
        // A grant has nothing to explain.
        XCTAssertNil(ScreenTimeAuthClassifier.messageKey(for: ScreenTimeAuthResult(outcome: .granted)))
    }
}
