import SwiftUI
import TaskLockKit
import UIKit

final class RootViewController: UIViewController {
    private var models: ShellModels?
    private var drivers: ItemsDrivers?
    private var appeared = false

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        StorageGate.shared.whenOpen { [weak self] in self?.makeModels() }
    }

    private func makeModels() {
        let models = TasksEnvironment.makeModels(shell: ShellModel.shared)
        self.models = models
        drivers = ItemsDrivers(shell: ShellModel.shared, dailies: models.dailies, firstUnlock: models.firstUnlock)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PaletteToken.page.uiColor
        StorageGate.shared.whenOpen { [weak self] in self?.showShell() }
    }

    private func showShell() {
        guard let models, let drivers else { return }
        NativeRouter.shell = self

        models.tasks.startClock()
        drivers.start()
        ShieldCoordinator.shared.start()

        let host = UIHostingController(rootView: ShellView(shell: ShellModel.shared, models: models))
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
        if appeared { startFirstRun() }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        appeared = true
        if NativeRouter.shell === self { startFirstRun() }
    }

    private func startFirstRun() {
        NativeBarcodeScanner.presentKept()
        FirstRunLaunch.run(from: self)
    }
}
