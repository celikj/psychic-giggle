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
        app.coordinate(withNormalizedOffset: CGVector(dx: from, dy: y)).press(forDuration: ProcessInfo.processInfo.operatingSystemVersion.majorVersion < 26 ? 0.05 : hold, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: y)), withVelocity: XCUIGestureVelocity(speed), thenHoldForDuration: 0)
    }

    private func pages(tab: String, _ names: [(String, String)]) {
        let app = XCUIApplication()
        app.launchEnvironment["TAB"] = tab
        app.launch()
        sleep(2)
        for (words, bar) in names {
            var results: [String] = []
            for way in ["edge2", "edge8", "edge15", "fast8", "slow8", "middle"] {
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

    private func sheet(bare: Bool) {
        let app = XCUIApplication()
        app.launchEnvironment = ["TAB": "sheet", "BARE": bare ? "1" : "0"]
        app.launch()
        sleep(4)
        let bar = app.navigationBars.firstMatch
        let before = bar.frame.minY
        let name = bar.identifier
        shot("sheet-\(bare)")
        let x = 8 / app.frame.width
        app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.35)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.98)), withVelocity: 1500, thenHoldForDuration: 0)
        sleep(2)
        say("sheet bare=\(bare) \(name): top before \(before), after a pull on the edge \(bar.exists ? "\(bar.frame.minY)" : "closed")")
        guard !bare, bar.exists else { return }
        drag(app, 0.6, hold: 0, speed: 900, from: x)
        sleep(2)
        say("sheet back swipe: bar now \(app.navigationBars.allElementsBoundByIndex.map(\.identifier))")
    }

    func testPushedPages() {
        pages(tab: "control", ["BarePhotos", "KeptPhotos", "BareFamily", "KeptFamily"].map { ($0, $0) })
        pages(tab: "stats", [("Screen time", "Screen time"), ("milestones earned", "Milestones")])
        sheet(bare: true)
        sheet(bare: false)
        XCTFail("RESULTS\n" + lines.joined(separator: "\n"))
    }
}
