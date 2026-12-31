import XCTest

final class SwipeTests: XCTestCase {
    private var lines: [String] = []

    private func say(_ line: String) {
        lines.append(line)
        print("[swipe] \(line)")
        NSLog("[swipe] %@", line)
    }

    private func drag(_ app: XCUIApplication, from: CGVector, to: CGVector) {
        app.coordinate(withNormalizedOffset: from).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: to), withVelocity: 900, thenHoldForDuration: 0)
    }

    private func link(_ app: XCUIApplication, _ words: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", words)).firstMatch
    }

    private func pages(tab: String, _ names: [(String, String)]) {
        for (words, bar) in names {
            for (kind, from) in [("edge", CGVector(dx: 0.0, dy: 0.45)), ("content", CGVector(dx: 0.3, dy: 0.45)), ("content-low", CGVector(dx: 0.3, dy: 0.72))] {
                let app = XCUIApplication()
                app.launchEnvironment["TAB"] = tab
                app.launch()
                let row = link(app, words)
                guard row.waitForExistence(timeout: 15) else { say("\(tab)/\(words) \(kind): no such row. \(app.buttons.allElementsBoundByIndex.map(\.label))"); continue }
                if !row.isHittable { app.swipeUp() }
                row.tap()
                let title = app.navigationBars[bar]
                guard title.waitForExistence(timeout: 5) else { say("\(tab)/\(words) \(kind): page did not open, bars \(app.navigationBars.allElementsBoundByIndex.map(\.identifier))"); continue }
                sleep(1)
                drag(app, from: from, to: CGVector(dx: 0.95, dy: from.dy))
                sleep(1)
                say("\(tab)/\(words) \(kind): \(title.exists ? "STAYED" : "left")")
            }
        }
    }

    func testPushedPages() {
        pages(tab: "blocks", [("Focus", "Focus Session"), ("Sleep", "Sleep lock"), ("Scheduled", "Scheduled Blocks"), ("Strict", "Strict Mode"), ("Calendar", "Calendar lock"), ("Waiting", "Waiting room")])
        pages(tab: "stats", [("Screen time", "Screen time"), ("held you back", "Block statistics"), ("milestones earned", "Milestones")])
        pages(tab: "profile", [("Notifications", "Notifications"), ("Backup", "Backup & Data"), ("About", "About")])
        XCTFail("RESULTS\n" + lines.joined(separator: "\n"))
    }
}
