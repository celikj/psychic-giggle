import UIKit
import XCTest

final class SwipeTests: XCTestCase {
    private var lines: [String] = []

    private func say(_ line: String) {
        lines.append(line)
        print("[swipe] \(line)")
    }

    private func drag(_ app: XCUIApplication, from: CGVector, to: CGVector) {
        app.coordinate(withNormalizedOffset: from).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: to), withVelocity: 1200, thenHoldForDuration: 0)
    }

    private func picture(_ name: String) {
        let full = XCUIScreen.main.screenshot().image
        let size = CGSize(width: 300, height: 300 * full.size.height / full.size.width)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in full.draw(in: CGRect(origin: .zero, size: size)) }
        guard let text = small.jpegData(compressionQuality: 0.5)?.base64EncodedString() else { return }
        var rest = Substring(text)
        var index = 0
        while !rest.isEmpty {
            print("[pic] \(name) \(index) \(rest.prefix(900))")
            rest = rest.dropFirst(900)
            index += 1
        }
    }

    func testCovers() {
        for cover in ["report", "paywall", "scanner", "intro"] {
            for way in ["pull-top", "pull-middle", "short-pull", "sideways", "cross", "landscape"] {
                let app = XCUIApplication()
                app.launchEnvironment["COVER"] = cover
                app.launch()
                XCUIDevice.shared.orientation = way == "landscape" ? .landscapeLeft : .portrait
                sleep(4)
                if way == "landscape" { picture(cover + "-landscape") }
                if way == "pull-top" { picture(cover) }
                switch way {
                case "pull-top": drag(app, from: CGVector(dx: 0.5, dy: 0.1), to: CGVector(dx: 0.5, dy: 0.95))
                case "landscape": drag(app, from: CGVector(dx: 0.5, dy: 0.12), to: CGVector(dx: 0.5, dy: 0.98))
                case "pull-middle": drag(app, from: CGVector(dx: 0.5, dy: 0.45), to: CGVector(dx: 0.5, dy: 0.98))
                case "short-pull":
                    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)), withVelocity: 150, thenHoldForDuration: 0.6)
                case "sideways": drag(app, from: CGVector(dx: 0.8, dy: 0.45), to: CGVector(dx: 0.1, dy: 0.45))
                default:
                    let cross = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Close' OR label == 'Dismiss'")).firstMatch
                    if cross.exists { cross.tap() } else { say("\(cover) cross: none"); continue }
                }
                sleep(2)
                let notes = app.staticTexts["notes"]
                say("\(cover) \(way): \(notes.exists ? notes.label : "covered")")
            }
        }
        XCTFail("RESULTS\n" + lines.joined(separator: "\n"))
    }
}
