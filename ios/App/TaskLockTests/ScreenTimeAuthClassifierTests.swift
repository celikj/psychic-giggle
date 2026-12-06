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
}
