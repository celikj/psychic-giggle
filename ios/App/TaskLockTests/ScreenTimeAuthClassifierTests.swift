import Foundation
import XCTest
import TaskLockKit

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
        let general = "something.went.wrong.while.asking.for.screen"
        XCTAssertEqual(ScreenTimeAuthClassifier.failureMessageKey("aNewCode"), general)
        XCTAssertEqual(ScreenTimeAuthClassifier.failureMessageKey(nil), general)
        XCTAssertEqual(ScreenTimeAuthClassifier.messageKey(for: ScreenTimeAuthResult(outcome: .failed)), general)
        XCTAssertEqual(ScreenTimeAuthClassifier.messageKey(for: ScreenTimeAuthResult(outcome: .unavailable, code: "network")), keys["unavailable"])
        XCTAssertEqual(ScreenTimeAuthClassifier.messageKey(for: ScreenTimeAuthResult(outcome: .denied, code: "canceled")), ScreenTimeAuthClassifier.deniedMessageKey)
        XCTAssertEqual(ScreenTimeAuthClassifier.messageKey(for: ScreenTimeAuthClassifier.deniedResult(appName: "Example")), ScreenTimeAuthClassifier.deniedMessageKey)
        XCTAssertNil(ScreenTimeAuthClassifier.messageKey(for: ScreenTimeAuthResult(outcome: .granted)))
    }
}
