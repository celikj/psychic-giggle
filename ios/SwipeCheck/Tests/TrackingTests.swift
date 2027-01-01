import XCTest

final class TrackingTests: XCTestCase {
    private var app = XCUIApplication()
    private let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() { continueAfterFailure = true }

    private func shot(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/swipe-shots/\(name).png"))
    }

    private func say(_ line: String) { print("[dialog] \(line)") }

    private func launch(_ environment: [String: String], language: String = "en") {
        app = XCUIApplication()
        app.resetAuthorizationStatus(for: .userTracking)
        app.launchEnvironment = environment
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", language]
        app.launch()
        sleep(3)
    }

    private var alert: XCUIElement { board.alerts.firstMatch }

    private func press(_ title: String) {
        let button = app.buttons[title].firstMatch
        guard button.waitForExistence(timeout: 6) else {
            XCTFail("MISSING \(title)")
            print(app.debugDescription.prefix(3000))
            return
        }
        button.tap()
    }

    private func pressWidgetDone() {
        let buttons = app.buttons.allElementsBoundByIndex
        say("widget buttons \(buttons.map(\.label))")
        press("Done")
    }

    private func expectPrompt(_ name: String, within seconds: TimeInterval = 8) {
        let asked = Date()
        let there = alert.waitForExistence(timeout: 30)
        XCTAssertTrue(there, "\(name): no prompt")
        say("\(name): prompt \(there) after \(Int(Date().timeIntervalSince(asked))) s")
        sleep(1)
        shot(name)
    }

    private func expectNoPrompt(_ name: String, for seconds: TimeInterval = 7) {
        let there = alert.waitForExistence(timeout: seconds)
        XCTAssertFalse(there, "\(name): a prompt")
        say("\(name): no prompt \(!there)")
        shot(name)
    }

    private func answer(allow: Bool) {
        let button = alert.buttons.element(boundBy: allow ? 1 : 0)
        say("answer \(button.label)")
        button.tap()
        sleep(2)
    }

    func testInSetup() {
        for allow in [true, false] {
            let name = allow ? "allow" : "refuse"
            launch(["STEP": "attribution"])
            shot("\(name)-1-question")
            expectNoPrompt("\(name)-2-before", for: 5)
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Instagram'")).firstMatch.tap()
            press("Continue")
            expectPrompt("\(name)-3-prompt")
            answer(allow: allow)
            shot("\(name)-4-after")
            XCTAssertTrue(app.buttons["Continue"].firstMatch.isHittable)
            press("Continue")
            sleep(2)
            shot("\(name)-5-permission")
            if app.buttons["Continue"].firstMatch.exists { press("Continue") } else { say("buttons \(app.buttons.allElementsBoundByIndex.map(\.label))") }
            press("Close paywall")
            sleep(2)
            shot("\(name)-6-later")
        }
    }

    func testSkipped() {
        launch(["STEP": "attribution"])
        press("Skip")
        expectNoPrompt("skip-1-paywall")
        for (group, starter) in [("free", "0"), ("free", "1"), ("hard", "0")] {
            let name = "close-\(group)-\(starter)"
            launch(["STEP": "widget", "SKIPPED": "1", "GROUP": group, "STARTER": starter])
            expectNoPrompt("\(name)-1-last-step", for: 4)
            pressWidgetDone()
            if group == "hard" {
                expectNoPrompt("\(name)-2-required")
                press("Start trial")
            }
            if starter == "1" {
                expectNoPrompt("\(name)-2-starter")
                press("Finish starter")
            }
            expectPrompt("\(name)-3-prompt")
            answer(allow: false)
            expectNoPrompt("\(name)-4-once", for: 5)
            say("\(name): \(app.staticTexts["shell"].label)")
        }
    }

    func testNever() {
        launch(["STEP": "attribution", "INSTALL": "old"])
        press("Continue")
        expectNoPrompt("old-install")
        launch(["STEP": "attribution", "KEY": "none"])
        press("Continue")
        expectNoPrompt("no-key")
    }

    func testSystemLanguage() {
        app = XCUIApplication()
        app.resetAuthorizationStatus(for: .userTracking)
        app.launchEnvironment = ["STEP": "attribution"]
        app.launch()
        sleep(3)
        let titles = ["Devam et", "Weiter", "Continuar", "Continuer"]
        press(titles.first { app.buttons[$0].exists } ?? "Continue")
        expectPrompt("system")
        say("text \(alert.staticTexts.allElementsBoundByIndex.map(\.label)) \(alert.buttons.allElementsBoundByIndex.map(\.label))")
    }

    func testLanguages() {
        for (language, next) in ["tr": "Devam et", "de": "Weiter", "es": "Continuar", "fr": "Continuer"] {
            launch(["STEP": "attribution"], language: language)
            press(next)
            expectPrompt("lang-\(language)")
            answer(allow: false)
        }
    }
}
