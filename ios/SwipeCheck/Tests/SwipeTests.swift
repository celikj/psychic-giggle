import XCTest

final class SwipeTests: XCTestCase {
    private var lines: [String] = []

    private func say(_ line: String) {
        lines.append(line)
        print("[swipe] \(line)")
    }

    private func drag(_ app: XCUIApplication, _ y: CGFloat, hold: TimeInterval, speed: CGFloat, from: CGFloat = 0.3) {
        app.coordinate(withNormalizedOffset: CGVector(dx: from, dy: y)).press(forDuration: hold, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: y)), withVelocity: XCUIGestureVelocity(speed), thenHoldForDuration: 0)
    }

    private func pages(tab: String, _ names: [(String, String)]) {
        let app = XCUIApplication()
        app.launchEnvironment["TAB"] = tab
        app.launch()
        sleep(2)
        for (words, bar) in names {
            var results: [String] = []
            for way in ["a", "b", "c", "d", "e", "f", "g"] {
                let row = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", words)).firstMatch
                if !row.waitForExistence(timeout: 3) || !row.isHittable { app.swipeUp(); sleep(1) }
                guard row.exists else { say("\(tab)/\(words): no such row"); break }
                row.tap()
                let title = app.navigationBars[bar]
                guard title.waitForExistence(timeout: 4) else { say("\(tab)/\(words): not opened, bars \(app.navigationBars.allElementsBoundByIndex.map(\.identifier))"); break }
                usleep(900_000)
                switch way {
                case "a": drag(app, 0.45, hold: 0, speed: 900)
                case "b": drag(app, 0.45, hold: 0, speed: 2500)
                case "c": drag(app, 0.45, hold: 0, speed: 300)
                case "d": drag(app, 0.75, hold: 0, speed: 900)
                case "e": drag(app, 0.9, hold: 0, speed: 900)
                case "f": app.swipeRight()
                default: drag(app, 0.25, hold: 0, speed: 900)
                }
                usleep(1_000_000)
                results.append(way + (title.exists ? "-" : "+"))
                if title.exists { title.buttons.firstMatch.tap(); usleep(800_000) }
            }
            say("\(tab)/\(words): \(results.joined(separator: " "))")
        }
    }

    func testPushedPages() {
        pages(tab: "control", [("List", "List"), ("Scroll", "Scroll"), ("Short", "Short"), ("Cards", "Cards")])
        pages(tab: "blocks", [("Focus", "Focus Session"), ("Sleep", "Sleep lock"), ("Scheduled", "Scheduled Blocks"), ("Strict", "Strict Mode"), ("Calendar", "Calendar lock"), ("Waiting", "Waiting room")])
        pages(tab: "stats", [("Screen time", "Screen time"), ("held you back", "Block statistics"), ("milestones earned", "Milestones")])
        pages(tab: "profile", [("Notifications", "Notifications"), ("Backup", "Backup & Data"), ("About", "About")])
        XCTFail("RESULTS\n" + lines.joined(separator: "\n"))
    }
}
