import SwiftUI
import TaskLockKit
import UIKit
import Vision
import VisionKit

@MainActor
final class NativeBarcodeScanner: DailiesScanner {
    private let hapticWarning: @MainActor () -> Void

    init(hapticWarning: @escaping @MainActor () -> Void) {
        self.hapticWarning = hapticWarning
    }

    func scan(_ purpose: DailyScanPurpose, completion: @escaping @MainActor (String?) -> Void) {
        Self.open(purpose: purpose, hapticWarning: hapticWarning, completion: completion)
    }

    static func presentKept() {
        guard let scan = kept else { return }
        kept = nil
        guard let presenter = presenterOnScreen() else {
            kept = scan
            return
        }
        present(purpose: scan.purpose, hapticWarning: scan.hapticWarning, completion: scan.completion, from: presenter)
    }

    private static weak var cover: UIViewController?
    private static var kept: KeptScan?

    private struct KeptScan {
        let purpose: DailyScanPurpose
        let hapticWarning: @MainActor () -> Void
        let completion: @MainActor (String?) -> Void
    }

    private static func open(purpose: DailyScanPurpose, hapticWarning: @escaping @MainActor () -> Void, completion: @escaping @MainActor (String?) -> Void) {
        guard cover == nil else {
            completion(nil)
            return
        }
        kept?.completion(nil)
        kept = nil
        guard let presenter = presenterOnScreen() else {
            kept = KeptScan(purpose: purpose, hapticWarning: hapticWarning, completion: completion)
            return
        }
        present(purpose: purpose, hapticWarning: hapticWarning, completion: completion, from: presenter)
    }

    private static func presenterOnScreen() -> UIViewController? {
        guard let presenter = NativeRouter.presenter(), presenter.view.window != nil, !presenter.isUnderPullDownCover else { return nil }
        return presenter
    }

    private static func present(purpose: DailyScanPurpose, hapticWarning: @escaping @MainActor () -> Void, completion: @escaping @MainActor (String?) -> Void, from presenter: UIViewController) {
        let model = BarcodeScannerModel(purpose: purpose, hapticWarning: hapticWarning, completion: completion)
        let host: UIViewController
        if DataScannerViewController.isSupported {
            host = ScannerCover(model: model)
        } else {
            host = plainCover(model)
        }
        cover = host
        model.onTyped = { [weak host] typed in host?.isModalInPresentation = typed }
        model.onAnswered = { [weak host] in
            if let host { NativeRouter.didDismiss(host) }
            if cover === host { cover = nil }
            host?.dismiss(animated: true)
        }
        NativeRouter.present(host, from: presenter) { shown in
            guard !shown else { return }
            model.close()
        }
    }

    private static func plainCover(_ model: BarcodeScannerModel) -> UIViewController {
        model.cameraBecameUnavailable()
        let host = PullDownHost(BarcodeScannerScreen(model: model)) { [weak model] in model?.close() }
        host.overrideUserInterfaceStyle = .dark
        return host
    }
}

@MainActor
private final class ScannerCover: UIViewController, PullDownCover, DataScannerViewControllerDelegate, UIAdaptivePresentationControllerDelegate {
    private let model: BarcodeScannerModel
    private let camera: DataScannerViewController
    private let screen: UIHostingController<BarcodeScannerScreen>
    private var onScreen = false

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
        asPullDownSheet()
        overrideUserInterfaceStyle = .dark
        camera.delegate = self
        if !DataScannerViewController.isAvailable {
            model.cameraBecameUnavailable()
        }
    }

    required init?(coder: NSCoder) {
        return nil
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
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

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        presentationController?.delegate = self
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        model.close()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        onScreen = true
        start()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        onScreen = false
        stop()
    }

    @objc private func wentToBackground() {
        stop()
    }

    @objc private func cameToForeground() {
        if DataScannerViewController.isAvailable { model.cameraAvailableAgain() }
        if onScreen { start() }
    }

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

    private func cameraFailed() {
        stop()
        model.cameraBecameUnavailable()
    }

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
