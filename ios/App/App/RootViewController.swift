import SwiftUI
import TaskLockKit
import UIKit

/// The storyboard's initial view controller (roadmap P3-01b): a UIKit root
/// that hosts the SwiftUI shell (`ShellView`) and, inside it, the Capacitor
/// view controller for the tabs that are still web (ADR 0001, section 1,
/// option B).
///
/// Capacitor's lifecycle is unchanged. `MainViewController.loadView` still
/// makes the bridge and `capacitorDidLoad` still registers the local plugins,
/// as when that controller was the root itself, and its `viewDidLoad` still
/// loads the page: at launch, whichever tab is in front. The web view stays
/// in the view hierarchy under the native Tasks tab, as under a cover: out of
/// sight, alive for the web layer's effects.
///
/// Nothing here waits for the web view: the shell reads the store, which is
/// read synchronously at launch, so the Tasks tab renders before the web boots.
final class RootViewController: UIViewController {
    private let shell: ShellModel
    /// The native tabs' models (Tasks, and from P3-02 Dailies and Habits); the shell badge's lock state is the Tasks model's.
    private let models: ShellModels
    /// The freeze driver and the widget taps' drain (P3-02), and the first-unlock watch (P3-02b), native on iOS.
    private let drivers: ItemsDrivers
    /// The Capacitor view controller. It is made here: the storyboard's scene is this class's now.
    private let web = MainViewController()

    required init?(coder: NSCoder) {
        let shell = ShellModel.shared
        self.shell = shell
        models = TasksEnvironment.makeModels(shell: shell)
        drivers = ItemsDrivers(shell: shell, dailies: models.dailies, firstUnlock: models.firstUnlock)
        super.init(coder: coder)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        // Covers present over the whole shell from now on: the router asks for it.
        NativeRouter.shell = self

        // The web boots now, as it did when its controller was the root: the bridge, the plugins, the page.
        web.loadViewIfNeeded()
        // The shell's day and badge stay current while the app is open, on every tab.
        models.tasks.startClock()
        // The day's automatic streak freezes and the widgets' queued taps, now and at every foreground.
        drivers.start()
        // The Screen Time drivers, native from P3-04b: the widgets' snapshot and the block screen's (step 3), the schedules (step 4), the shield stores (step 5), from the store: now, on every change of what they read, at every foreground.
        ShieldCoordinator.shared.start()

        let host = UIHostingController(rootView: ShellView(shell: shell, models: models, web: web))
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
        // The shell's view is in a window from here on: a scan asked for before it was (a widget tap on a barcode daily at a cold start, P3-05) is presented now.
        NativeBarcodeScanner.presentKept()
        // The first run's backup check (P3-06), once per process: the question, a failed restore's note, or the onboarding, shown now that the shell's root can present.
        FirstRunLaunch.run(from: self)
    }

    // The status bar stays Capacitor's to style, as when its controller was the root (the StatusBar plugin asks for it).
    override var childForStatusBarStyle: UIViewController? { web }
    override var childForStatusBarHidden: UIViewController? { web }
}
