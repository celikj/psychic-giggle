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

    private var failed: Bool { app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "could not")).firstMatch.exists }

    func test1Export() {
        launch("backup")
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Export data")).firstMatch.tap()
        sleep(4)
        say("export: \(log); failure text \(failed)")
        shot("export")
    }

    func test2Import() {
        launch("backup")
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Import data")).firstMatch.tap()
        sleep(2)
        press("OK")
        sleep(3)
        say("import: \(log)")
        shot("picker")
        let cancel = app.buttons["Cancel"].firstMatch
        say("cancel there: \(cancel.exists)")
        if cancel.exists { cancel.tap() }
        sleep(3)
        say("after cancel: state \(app.state.rawValue) \(app.state == .runningForeground ? log : "NOT RUNNING")")
        shot("picker-after")
    }

    func test3Today() {
        launch("today")
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Pay the bill")).firstMatch
        let y = row.frame.midY
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let w = app.frame.width
        origin.withOffset(CGVector(dx: w * 0.8, dy: y)).press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: w * 0.15, dy: y)), withVelocity: 500, thenHoldForDuration: 0.1)
        sleep(2)
        shot("today")
        let pop = app.popovers.firstMatch
        say("today: row y \(y); popover \(pop.exists ? box(pop.frame) : "-"); sheet \(app.sheets.firstMatch.exists ? box(app.sheets.firstMatch.frame) : "-")")
    }
}
