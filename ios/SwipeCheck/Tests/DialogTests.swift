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

    func test1Backup() {
        launch("backup")
        ask("reset", any("label == %@ AND elementType == 9", "Reset app data"), answer: "Reset")
        press("Reset")
        say("after reset: \(log)")
        launch("backup")
        ask("import", app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Import data")).firstMatch, answer: "OK")
        press("OK")
        sleep(2)
        shot("import-after")
        say("after import: \(log)")
        launch("backup")
        let export = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Export data")).firstMatch
        let from = export.frame
        export.tap()
        sleep(4)
        shot("export")
        let pop = app.popovers.firstMatch
        say("export: button \(box(from)); popover \(pop.exists ? box(pop.frame) : "-"); \(log)")
    }

    func test2Blocks() {
        for room in [false, true] {
            launch("blocks", room: room)
            ask("emergency-\(room)", app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "emergency")).firstMatch, answer: "Unlock")
            press("Unlock")
            sleep(1)
            shot("emergency-after-\(room)")
            say("after unlock room=\(room): \(log); texts \(app.staticTexts.allElementsBoundByIndex.prefix(12).map(\.label))")
        }
    }

    func test3Strict() {
        launch("blocks")
        let tile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Strict Mode")).firstMatch
        if !tile.isHittable { app.swipeUp(); sleep(1) }
        tile.tap()
        sleep(2)
        let knob = any("label == %@ AND (value == %@ OR value == %@)", "Strict Mode", "Off", "On")
        ask("strict", knob, answer: "Enable")
        press("Enable")
        say("after enable: value \(String(describing: knob.value))")
        shot("strict-after")
    }

    func test4Schedules() {
        launch("blocks")
        let tile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Scheduled")).firstMatch
        if !tile.isHittable { app.swipeUp(); sleep(1) }
        tile.tap()
        sleep(2)
        func trash(_ name: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@ AND label CONTAINS %@", "Delete", name)).firstMatch }
        ask("schedule-first", trash("Work"), answer: "Delete it for good")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.06)).tap()
        sleep(2)
        say("dismissed: dialog \(app.buttons["Delete it for good"].exists), Work \(trash("Work").exists)")
        ask("schedule-last", trash("Dinner"), answer: "Pause it for a while")
        press("Pause it for a while")
        say("after pause: picker \(app.staticTexts["Pause for how long?"].exists)")
        shot("schedule-pause")
        press("Cancel")
        ask("schedule-last-again", trash("Dinner"), answer: "Delete it for good")
        press("Delete it for good")
        shot("schedule-after")
        say("after delete: Work \(trash("Work").exists) Study \(trash("Study").exists) Dinner \(trash("Dinner").exists)")
    }

    func test5Today() {
        launch("today")
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Water the plants")).firstMatch
        row.swipeLeft()
        sleep(1)
        shot("today-swiped")
        let delete = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", "Delete")).allElementsBoundByIndex.first { $0.isHittable }
        say("today row \(box(row.frame)) delete \(delete.map { box($0.frame) } ?? "none")")
        delete?.tap()
        sleep(2)
        shot("today")
        let pop = app.popovers.firstMatch
        say("today: popover \(pop.exists ? box(pop.frame) : "-")")
    }
}
