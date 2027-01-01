import XCTest

final class DialogTests: XCTestCase {
    private var lines: [String] = []
    private var app = XCUIApplication()

    override func setUp() { continueAfterFailure = true }

    private func shot(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/swipe-shots/\(name).png"))
    }

    private func say(_ line: String) { print("[dialog] \(line)") }

    private func launch(_ tab: String, room: Bool = false) {
        app = XCUIApplication()
        app.launchEnvironment = ["TAB": tab, "ROOM": room ? "1" : "0"]
        app.launch()
        sleep(3)
    }

    private func any(_ format: String, _ args: CVarArg...) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: format, argumentArray: args)).firstMatch
    }

    private func box(_ f: CGRect) -> String { "x\(Int(f.minX))-\(Int(f.maxX)) y\(Int(f.minY))-\(Int(f.maxY))" }

    private func ask(_ name: String, _ button: XCUIElement, answer: String) {
        guard button.waitForExistence(timeout: 4) else { say("\(name): NO BUTTON"); shot("\(name)-missing"); print(app.debugDescription.prefix(4000)); return }
        let from = button.frame
        button.tap()
        let reply = app.buttons[answer].firstMatch
        let shown = reply.waitForExistence(timeout: 4)
        usleep(900_000)
        shot(name)
        let pop = app.popovers.firstMatch
        let sheet = app.sheets.firstMatch
        say("\(name): button \(box(from)); answer \(shown ? box(reply.frame) : "MISSING"); popover \(pop.exists ? box(pop.frame) : "-"); sheet \(sheet.exists ? box(sheet.frame) : "-"); window \(box(app.frame))")
    }

    private func press(_ answer: String) {
        let b = app.buttons[answer].firstMatch
        if b.exists { b.tap() } else { say("press \(answer): MISSING") }
        sleep(2)
    }

    private var log: String { app.staticTexts.matching(identifier: "log").allElementsBoundByIndex.last?.label ?? "no log" }

    private func row(_ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND NOT label CONTAINS[c] %@", name, "done")).firstMatch
    }

    private func form(_ name: String) {
        launch("today")
        row(name).tap()
        sleep(2)
        let trash = app.buttons["Delete"].firstMatch
        let from = trash.frame
        trash.tap()
        sleep(2)
        shot("form-\(name.prefix(4))")
        let pop = app.popovers.firstMatch, sheet = app.sheets.firstMatch
        say("form \(name): trash \(box(from)); popover \(pop.exists ? box(pop.frame) : "-"); sheet \(sheet.exists ? box(sheet.frame) : "-")")
        if app.buttons["Cancel"].firstMatch.exists, sheet.exists, !pop.exists { sheet.buttons["Cancel"].firstMatch.tap() } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.04)).tap() }
        sleep(2)
        say("after no: \(log); form open \(app.textFields.firstMatch.exists)")
        app.buttons["Delete"].firstMatch.tap()
        sleep(2)
        let yes = pop.exists ? pop.buttons["Delete"].firstMatch : sheet.buttons["Delete"].firstMatch
        if yes.exists { yes.tap() } else { say("no yes") }
        sleep(2)
        shot("gone-\(name.prefix(4))")
        say("after yes: \(log); form open \(app.textFields.firstMatch.exists); row there \(row(name).exists)")
    }

    func test1Task() { form("Call the dentist") }
    func test2Daily() { form("Make the bed") }

    func test3Swipe() {
        launch("today")
        let r = row("Pay the bill")
        r.swipeLeft(velocity: .fast)
        sleep(2)
        shot("swipe")
        let pop = app.popovers.firstMatch, sheet = app.sheets.firstMatch
        say("swipe: row \(box(r.frame)); popover \(pop.exists ? box(pop.frame) : "-"); sheet \(sheet.exists ? box(sheet.frame) : "-")")
    }
}
