import XCTest

final class SwipeTests: XCTestCase {
    private var lines: [String] = []

    private func shot(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/swipe-shots/\(name).png"))
    }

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
            for way in ["edge2", "edge8", "edge15", "fast8", "slow8", "low8", "x26", "middle"] {
                let row = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", words)).firstMatch
                if !row.waitForExistence(timeout: 3) || !row.isHittable { app.swipeUp(); sleep(1) }
                guard row.exists else { say("\(tab)/\(words): no such row"); break }
                row.tap()
                let title = app.navigationBars[bar]
                guard title.waitForExistence(timeout: 4) else { say("\(tab)/\(words): not opened, bars \(app.navigationBars.allElementsBoundByIndex.map(\.identifier))"); break }
                usleep(2_500_000)
                if way == "edge2" { shot("\(tab)-\(bar)") }
                let w = app.frame.width
                switch way {
                case "edge2": drag(app, 0.5, hold: 0, speed: 900, from: 2 / w)
                case "edge8": drag(app, 0.5, hold: 0, speed: 900, from: 8 / w)
                case "edge15": drag(app, 0.5, hold: 0, speed: 900, from: 15 / w)
                case "fast8": drag(app, 0.6, hold: 0, speed: 2500, from: 8 / w)
                case "slow8": drag(app, 0.4, hold: 0, speed: 300, from: 8 / w)
                case "low8": drag(app, 0.8, hold: 0, speed: 900, from: 8 / w)
                case "x26": drag(app, 0.5, hold: 0, speed: 900, from: 26 / w)
                default: drag(app, 0.5, hold: 0, speed: 900, from: 0.4)
                }
                usleep(1_000_000)
                results.append(way + (title.exists ? "-" : "+"))
                if title.exists { title.buttons.firstMatch.tap(); usleep(800_000) }
            }
            say("\(tab)/\(words): \(results.joined(separator: " "))")
        }
    }

    func testPushedPages() {
        pages(tab: "control", ["BarePhotos", "KeptPhotos", "BareFamily", "KeptFamily"].map { ($0, $0) })
        pages(tab: "stats", [("Screen time", "Screen time"), ("milestones earned", "Milestones")])
        XCTFail("RESULTS\n" + lines.joined(separator: "\n"))
    }
}
