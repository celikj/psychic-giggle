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
    /// The shell's root, for whoever presents a cover over the whole of it: the router's presenter from P3-01 on, where it was the web view's controller.
    static weak var current: RootViewController?

    private let shell: ShellModel
    /// The Tasks tab's model, and the shell badge's lock state.
    private let tasks: TasksModel
    /// The Capacitor view controller. It is made here: the storyboard's scene is this class's now.
    private let web = MainViewController()

    required init?(coder: NSCoder) {
        let shell = ShellModel.shared
        self.shell = shell
        tasks = TasksEnvironment.makeModel(shell: shell)
        super.init(coder: coder)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        Self.current = self

        // The web boots now, as it did when its controller was the root: the bridge, the plugins, the page.
        web.loadViewIfNeeded()
        // The shell's day and badge stay current while the app is open, on every tab.
        tasks.startClock()

        let host = UIHostingController(rootView: ShellView(shell: shell, tasks: tasks, web: web))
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

    // The status bar stays Capacitor's to style, as when its controller was the root (the StatusBar plugin asks for it).
    override var childForStatusBarStyle: UIViewController? { web }
    override var childForStatusBarHidden: UIViewController? { web }
}
