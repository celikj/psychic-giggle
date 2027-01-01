@testable import TaskLockKit
import StoreKit
import SwiftUI
import UIKit

@main
final class HostApp: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        let env = ProcessInfo.processInfo.environment
        window.overrideUserInterfaceStyle = env["STYLE"] == "dark" ? .dark : .light
        if env["BIG"] == "1" { window.traitOverrides.preferredContentSizeCategory = .accessibilityExtraLarge }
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
        let model = PreRatingModel(
            appName: "Steadlock", version: "1.3.0",
            requestReview: {
                guard let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene else { return false }
                AppStore.requestReview(in: scene)
                return true
            },
            openURL: { _ in },
            close: { [weak self] in self?.sheet?.dismiss(animated: true) }
        )
        let host = UIHostingController(rootView: PreRatingSheet(model: model))
        host.modalPresentationStyle = .pageSheet
        if let sheet = host.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = false
            sheet.preferredCornerRadius = 28
        }
        present(host, animated: true)
        sheet = host
    }
}
