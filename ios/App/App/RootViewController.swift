import SwiftUI
import TaskLockKit
import UIKit

final class RootViewController: UIViewController {
    private let shell: ShellModel
    private let models: ShellModels
    private let drivers: ItemsDrivers

    required init?(coder: NSCoder) {
        let shell = ShellModel.shared
        self.shell = shell
        models = TasksEnvironment.makeModels(shell: shell)
        drivers = ItemsDrivers(shell: shell, dailies: models.dailies, firstUnlock: models.firstUnlock)
        super.init(coder: coder)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PaletteToken.page.uiColor
        NativeRouter.shell = self

        models.tasks.startClock()
        drivers.start()
        ShieldCoordinator.shared.start()

        let host = UIHostingController(rootView: ShellView(shell: shell, models: models))
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        host.didMove(toParent: self)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        NativeBarcodeScanner.presentKept()
        FirstRunLaunch.run(from: self)
    }
}
