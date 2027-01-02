import AdSupport
import AppTrackingTransparency
import StoreKit
import TaskLockKit
import UIKit

@MainActor
final class AdAttribution {
    static let shared = AdAttribution()

    private static let momentInterval = Duration.seconds(1)

    private var measurement: AdMeasurement?
    private var asking: Task<Void, Never>?
    private var touches: TouchWatch?
    private var setupJustClosed = false

    private init() {}

    func start(sdkKey: String?) {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        guard measurement == nil, let partner = AdPartnerClient(
            sdkKey: sdkKey,
            bundleId: Bundle.main.bundleIdentifier,
            osVersion: "\(version.majorVersion).\(version.minorVersion)",
            transport: MessagingURLTransport()
        ) else { return }
        let measurement = AdMeasurement(
            partner: partner,
            defaults: .standard,
            store: .shared,
            permission: { Self.permission },
            device: { Self.device },
            postback: { await Self.updatePostback($0) }
        )
        self.measurement = measurement
        Task { await measurement.launched() }
        if UIApplication.shared.applicationState == .active { appBecameActive() }
    }

    func reached(_ conversion: AdConversion, buying purchase: AdPurchase? = nil) {
        guard let measurement else { return }
        Task { await measurement.reached(conversion, buying: purchase) }
    }

    func trialBecamePaid() {
        guard let measurement else { return }
        Task { await measurement.trialBecamePaid() }
    }

    func askInSetup() {
        guard let measurement, measurement.wantsToAsk else { return }
        Task { await ask(measurement) }
    }

    func setupClosed() {
        setupJustClosed = measurement?.wantsToAsk == true
    }

    func appBecameActive() {
        guard let measurement, asking == nil else { return }
        asking = Task { [weak self] in
            await measurement.deliver()
            await self?.askAtTheRightMoment(measurement)
            self?.forgetTouches()
        }
    }

    func appEnteredBackground() {
        asking?.cancel()
        asking = nil
        setupJustClosed = false
        forgetTouches()
    }

    private func askAtTheRightMoment(_ measurement: AdMeasurement) async {
        while !Task.isCancelled, measurement.wantsToAsk {
            watchTouches()
            if !AccessGate.shared.closed, FeedbackPresenter.shared.isRightMoment(touches: touches, invited: setupJustClosed) {
                setupJustClosed = false
                await ask(measurement)
                return
            }
            try? await Task.sleep(for: Self.momentInterval)
        }
    }

    private func ask(_ measurement: AdMeasurement) async {
        ReviewPrompter.shared.setQuestionOpen(true)
        _ = await ATTrackingManager.requestTrackingAuthorization()
        ReviewPrompter.shared.setQuestionOpen(false)
        await measurement.deliver()
    }

    private func watchTouches() {
        guard touches == nil, let window = NativeRouter.shell?.view.window else { return }
        let watch = TouchWatch(target: nil, action: nil)
        window.addGestureRecognizer(watch)
        touches = watch
    }

    private func forgetTouches() {
        if let touches { touches.view?.removeGestureRecognizer(touches) }
        touches = nil
    }

    private static var permission: AdMeasurement.Permission {
        switch ATTrackingManager.trackingAuthorizationStatus {
        case .authorized: return .allowed
        case .notDetermined: return .undecided
        case .denied, .restricted: return .refused
        @unknown default: return .refused
        }
    }

    private static var device: AdDevice? {
        AdDevice(
            advertisingId: ASIdentifierManager.shared().advertisingIdentifier.uuidString,
            vendorId: UIDevice.current.identifierForVendor?.uuidString
        )
    }

    private static func updatePostback(_ conversion: AdConversion) async -> Bool {
        let coarse: SKAdNetwork.CoarseConversionValue
        switch conversion.coarse {
        case .low: coarse = .low
        case .medium: coarse = .medium
        case .high: coarse = .high
        }
        do {
            try await SKAdNetwork.updatePostbackConversionValue(conversion.postbackValue, coarseValue: coarse, lockWindow: false)
            return true
        } catch {
            return false
        }
    }
}
