import XCTest

final class RatingTests: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() { continueAfterFailure = true }

    private func shot(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/swipe-shots/\(name).png"))
    }

    private func say(_ line: String) { print("[dialog] \(line)") }

    private func launch(_ style: String, big: Bool = false, language: String = "en", wear: String = "hat") {
        app = XCUIApplication()
        app.launchEnvironment = ["STYLE": style, "BIG": big ? "1" : "0", "WEAR": wear, "HOLD": "3"]
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", language]
        app.launch()
        sleep(3)
    }

    private func star(_ n: Int) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(n) ")).firstMatch
    }

    private func press(_ title: String) {
        let b = app.buttons[title].firstMatch
        if b.waitForExistence(timeout: 4) { b.tap() } else { say("MISSING \(title)"); print(app.debugDescription.prefix(3000)) }
    }

    private func happy(_ name: String) {
        shot("\(name)-1-rating")
        let b = star(5)
        guard b.waitForExistence(timeout: 4) else { say("NO STAR \(name)"); print(app.debugDescription.prefix(4000)); return }
        b.tap()
        usleep(700_000)
        shot("\(name)-2-lit")
        sleep(5)
        shot("\(name)-3-thanks")
    }

    private func low(_ name: String) {
        star(2).tap()
        sleep(6)
        shot("\(name)-6-feedback")
        app.textViews.firstMatch.tap()
        app.textViews.firstMatch.typeText("The lock stayed on.")
        sleep(1)
        shot("\(name)-7-typed")
        app.buttons["Send"].firstMatch.tap()
        sleep(2)
        shot("\(name)-8-sent")
    }

    func testFlow() {
        for style in ["light"] {
            launch(style)
            happy(style)
            press("Rate on the App Store")
            sleep(3)
            shot("\(style)-4-apple")
            let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            for place in [app, board] {
                let no = place.buttons["Not Now"].firstMatch
                if no.exists { no.tap(); break }
            }
            sleep(2)
            shot("\(style)-5-comment")
            launch(style)
            low(style)
        }
    }

    func testFaces() {
        for n in 1...5 {
            launch("light", wear: n == 4 ? "nothing" : "hat")
            star(n).tap()
            usleep(700_000)
            shot("face-\(n)")
        }
        launch("light", wear: "nothing")
        star(1).tap()
        star(5).tap()
        sleep(6)
        say("second tap wins: \(app.buttons["Rate on the App Store"].exists)")
        app.buttons["Not now"].firstMatch.tap()
        sleep(2)
        say("closed: \(!app.buttons["Not now"].exists)")
    }

    func testLanguages() {
        for language in ["tr", "de", "es", "fr"] {
            launch("light", language: language)
            happy(language)
            press(["tr": "App Store'da puanla", "de": "Im App Store bewerten", "es": "Valorar en el App Store", "fr": "Noter sur l'App Store"][language]!)
            sleep(3)
            for place in [app, XCUIApplication(bundleIdentifier: "com.apple.springboard")] { for no in ["Not Now", "Şimdi Değil", "Später", "Ahora no", "Plus tard"] where place.alerts.buttons[no].exists { place.alerts.buttons[no].tap() } }
            sleep(2)
            shot("\(language)-5-comment")
        }
    }
}
