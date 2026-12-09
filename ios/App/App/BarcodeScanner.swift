import SwiftUI
import TaskLockKit
import UIKit
import Vision
import VisionKit

// The Dailies tab's barcode scanner (roadmap P3-05): VisionKit's data
// scanner as a cover over the shell, with the kit's `BarcodeScannerScreen`
// above it. From here nothing goes through the web layer for a scan on a
// device (the `Shell` relay's `scan` kind of P3-02 ends with the commit that
// takes it out of the web layer); the React `BarcodeScanner.tsx` stays for
// the browser build until P3-08. The screen and its decisions are the kit's
// (`BarcodeScannerModel`, `BarcodeRules`); this file is the camera, the
// presentation and the lifecycle.
//
// Presented through `NativeRouter`, as `PaywallPresenter` and
// `WeeklyReportPresenter` present theirs: one cover at a time, over whatever
// the shell has on screen. Those present a `UIHostingController`; here the
// cover is a plain controller that holds VisionKit's own as a child, with
// the SwiftUI screen as a second, transparent child on top that takes the
// touches. The scanner has the one initializer of its own, so a subclass
// would have to restate `init?(coder:)` for it; as a child it needs none,
// and it runs the same.

/// `DailiesScanner` over VisionKit's data scanner: the Dailies tab's scanner from P3-05 on. From P3-07 the cover's wrong-code haptic is whatever `hapticWarning` the environment hands in - `TasksEnvironment.makeModels` builds it over the app's one `UIKitHaptics` - so no generator of the cover's own is constructed anywhere.
@MainActor
final class NativeBarcodeScanner: DailiesScanner {
    private let hapticWarning: @MainActor () -> Void

    init(hapticWarning: @escaping @MainActor () -> Void) {
        self.hapticWarning = hapticWarning
    }

    func scan(_ purpose: DailyScanPurpose, completion: @escaping @MainActor (String?) -> Void) {
        Self.open(purpose: purpose, hapticWarning: hapticWarning, completion: completion)
    }

    /// The shell's view is in a window now (`RootViewController.viewDidAppear`): the scan kept for that moment is presented.
    static func presentKept() {
        guard let scan = kept else { return }
        kept = nil
        guard let presenter = presenterOnScreen() else {
            kept = scan
            return
        }
        present(purpose: scan.purpose, hapticWarning: scan.hapticWarning, completion: scan.completion, from: presenter)
    }

    // MARK: One request at a time

    /// The cover on screen or on its way there.
    private static var cover: UIViewController?
    /// A scan asked for before the shell's view was in a window: `ItemsDrivers.start()` runs in `RootViewController.viewDidLoad`, so a widget tap at a cold start asks then. `presentKept` presents it once the shell is on screen; a newer request answers it nil.
    private static var kept: KeptScan?

    private struct KeptScan {
        let purpose: DailyScanPurpose
        let hapticWarning: @MainActor () -> Void
        let completion: @MainActor (String?) -> Void
    }

    private static func open(purpose: DailyScanPurpose, hapticWarning: @escaping @MainActor () -> Void, completion: @escaping @MainActor (String?) -> Void) {
        // One at a time: a scan asked for while one is up ends at once (the model ignores nil).
        guard cover == nil else {
            completion(nil)
            return
        }
        // A request still kept is replaced by this one, and answered nil.
        kept?.completion(nil)
        kept = nil
        guard let presenter = presenterOnScreen() else {
            kept = KeptScan(purpose: purpose, hapticWarning: hapticWarning, completion: completion)
            return
        }
        present(purpose: purpose, hapticWarning: hapticWarning, completion: completion, from: presenter)
    }

    /// The shell's root, once its view is in a window: the one to present from. The router walks up from it to whatever is on screen.
    private static func presenterOnScreen() -> UIViewController? {
        guard let presenter = NativeRouter.presenter(), presenter.view.window != nil else { return nil }
        return presenter
    }

    /// Makes the cover and presents it through the router. The `completion` runs once, from the model: the code read, or nil when the cover was closed or never came.
    private static func present(purpose: DailyScanPurpose, hapticWarning: @escaping @MainActor () -> Void, completion: @escaping @MainActor (String?) -> Void, from presenter: UIViewController) {
        // `hapticWarning` (src/lib/haptics.ts) as the environment built it over the app's one `UIKitHaptics`: not a generator of the cover's own (P3-07).
        let model = BarcodeScannerModel(purpose: purpose, hapticWarning: hapticWarning, completion: completion)
        // Never instantiate the data scanner where it is not supported (the simulator): there the cover is the screen alone, saying the camera is unavailable.
        let host: UIViewController
        if DataScannerViewController.isSupported {
            host = ScannerCover(model: model)
        } else {
            host = plainCover(model)
        }
        cover = host
        model.onAnswered = { [weak host] in
            // As the presenters: the router is told first, then the answer is given (the completion follows at once), and the cover goes.
            if let host { NativeRouter.didDismiss(host) }
            if cover === host { cover = nil }
            host?.dismiss(animated: true)
        }
        NativeRouter.present(host, from: presenter) { shown in
            guard !shown else { return }
            // Refused (another cover, the onboarding, nobody to present from, or iOS said no): the scan ends at once with nil, once. The hook above then finds nothing on screen to dismiss.
            model.close()
        }
    }

    /// The cover where the data scanner is not supported: the screen alone, saying the camera is unavailable.
    private static func plainCover(_ model: BarcodeScannerModel) -> UIViewController {
        model.cameraBecameUnavailable()
        let host = UIHostingController(rootView: BarcodeScannerScreen(model: model))
        host.modalPresentationStyle = .fullScreen
        // Dark in every appearance, as the camera cover is (P3-10): the screen's palette is white on the dark page.
        host.overrideUserInterfaceStyle = .dark
        return host
    }
}

/// The cover: VisionKit's data scanner full screen, with the kit's screen over it as a transparent child that takes the touches.
@MainActor
private final class ScannerCover: UIViewController, DataScannerViewControllerDelegate {
    private let model: BarcodeScannerModel
    private let camera: DataScannerViewController
    private let screen: UIHostingController<BarcodeScannerScreen>
    /// Between `viewDidAppear` and `viewDidDisappear`: the cover is on screen.
    private var onScreen = false

    /// The formats the web scanner read (zxing's `POSSIBLE_FORMATS`). UPC-A is an EAN-13 that begins with "0", which `BarcodeRules` reads as the 12 digits the web layer stored. zxing's ITF read the Interleaved 2 of 5 codes and the 14-digit case codes (GTIN-14): Vision's `i2of5` and its own `itf14` (review 6234282138, finding 1). One item at a time, no guidance, no highlight, no pinch zoom: the web decoded the whole frame. `.accurate`, because a product barcode at arm's length is small in the frame.
    private static let symbologies: [VNBarcodeSymbology] = [.ean13, .ean8, .upce, .code128, .code39, .i2of5, .itf14, .qr]

    init(model: BarcodeScannerModel) {
        self.model = model
        camera = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: Self.symbologies)],
            qualityLevel: .accurate,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isPinchToZoomEnabled: false,
            isGuidanceEnabled: false,
            isHighlightingEnabled: false
        )
        screen = UIHostingController(rootView: BarcodeScannerScreen(model: model))
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
        // White over the camera in every appearance (P3-10): its alerts and controls stay dark too.
        overrideUserInterfaceStyle = .dark
        camera.delegate = self
        // Access denied or restricted before the cover was asked for: it opens straight into the camera-unavailable state.
        if !DataScannerViewController.isAvailable {
            model.cameraBecameUnavailable()
        }
    }

    required init?(coder: NSCoder) {
        return nil
    }

    // The scanner is always dark: the status bar is light over it.
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    // MARK: The views

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        // The camera, then the screen over it: added last, it takes the touches.
        embed(camera)
        embed(screen)
        screen.view.backgroundColor = .clear
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(wentToBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
        center.addObserver(self, selector: #selector(cameToForeground), name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    private func embed(_ child: UIViewController) {
        addChild(child)
        child.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(child.view)
        NSLayoutConstraint.activate([
            child.view.topAnchor.constraint(equalTo: view.topAnchor),
            child.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            child.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            child.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        child.didMove(toParent: self)
    }

    // MARK: Lifecycle

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        onScreen = true
        start()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        onScreen = false
        stop()
    }

    /// The app went to the background: the camera stops with the cover still up.
    @objc private func wentToBackground() {
        stop()
    }

    /// The app is active again: the camera starts again while the cover is up. (The permission prompt makes the app inactive, not a background app, so this also reads the answer once it was given.) A camera that went away while the prompt was up is taken back if the system says it is available now, so "Allow" restarts the feed instead of leaving the cover in its camera-unavailable state for good (review 6234282138, finding 2).
    @objc private func cameToForeground() {
        if DataScannerViewController.isAvailable { model.cameraAvailableAgain() }
        if onScreen { start() }
    }

    // MARK: The camera

    /// Starts the camera while the cover is on screen. Access not decided yet: the system prompt comes with the first start, and a refusal arrives as `dataScanner(_:becameUnavailableWithError:)`. A camera that cannot be used, or a start that throws, puts the screen in its camera-unavailable state, which `cameToForeground` takes back once the system says the camera is there. Once the answer is given there is nothing left to read.
    private func start() {
        guard !model.cameraUnavailable, !model.isFinished, !camera.isScanning else { return }
        guard DataScannerViewController.isAvailable else {
            cameraFailed()
            return
        }
        do {
            try camera.startScanning()
        } catch {
            cameraFailed()
        }
    }

    private func stop() {
        if camera.isScanning {
            camera.stopScanning()
        }
    }

    /// The camera cannot be used: the session stops, and the screen says so with its typed row.
    private func cameraFailed() {
        stop()
        model.cameraBecameUnavailable()
    }

    // MARK: What was read

    /// Each code the items carry goes through the model's rule: the first accepted one is the answer, and the rest are ignored. From then the camera stops: the cover is on its way out.
    private func read(_ items: [RecognizedItem]) {
        for item in items {
            if case let .barcode(barcode) = item, let code = barcode.payloadStringValue {
                model.read(code)
            }
        }
        if model.isFinished {
            stop()
        }
    }

    func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
        read(allItems)
    }

    func dataScanner(_ dataScanner: DataScannerViewController, didUpdate updatedItems: [RecognizedItem], allItems: [RecognizedItem]) {
        read(allItems)
    }

    func dataScanner(_ dataScanner: DataScannerViewController, becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) {
        cameraFailed()
    }
}
