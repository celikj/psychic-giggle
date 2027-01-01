@testable import TaskLockKit
import SwiftUI
import UIKit

@main
final class HostApp: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        if ProcessInfo.processInfo.environment["BIG"] == "1" { window.traitOverrides.preferredContentSizeCategory = .accessibilityExtraLarge }
        window.rootViewController = Root()
        window.makeKeyAndVisible()
        self.window = window
        return true
    }
}

final class Root: UIViewController {
    private weak var sheet: UIViewController?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PaletteToken.groupedPage.uiColor
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard sheet == nil else { return }
        let env = ProcessInfo.processInfo.environment
        if env["RATING"] == "1" {
            let model = PreRatingModel(appName: "Steadlock", version: "1.3.0", requestReview: { true }, openURL: { _ in }, close: { [weak self] in self?.sheet?.dismiss(animated: true) })
            let host = PreRatingHost(model: model, wear: .hat)
            present(host, animated: true)
            sheet = host
            return
        }
        let object = (try? JSONSerialization.jsonObject(with: Data((env["PAYLOAD"] ?? "{}").utf8))) as? [String: Any] ?? [:]
        guard let prompt = FeedbackPrompt.read(payload: object) else { return }
        let model = FeedbackPromptModel(
            prompt: prompt, giftUntil: Date(timeIntervalSince1970: 1_832_965_199), appName: "Steadlock", version: "1.3.0",
            openURL: { _ in env["MAIL"] != "0" }, copyText: { _ in },
            close: { [weak self] in self?.sheet?.dismiss(animated: true) }
        )
        let host = FeedbackPromptHost(model: model, wear: LockWear(rawValue: env["WEAR"] ?? "hat") ?? .hat)
        present(host, animated: true)
        sheet = host
    }
}
