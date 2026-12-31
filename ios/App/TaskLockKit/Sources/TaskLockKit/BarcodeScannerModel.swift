import Foundation
import Observation

@Observable
@MainActor
public final class BarcodeScannerModel {
    public let purpose: DailyScanPurpose

    public private(set) var manual = false
    public private(set) var typedCode = ""
    public private(set) var mismatch = false
    public private(set) var cameraUnavailable = false
    public private(set) var isFinished = false

    public var onAnswered: (@MainActor () -> Void)?
    public var onTyped: (@MainActor (Bool) -> Void)?

    public static let defaultMismatchSeconds: TimeInterval = 2.5

    private let hapticWarning: @MainActor () -> Void
    private let completion: @MainActor (String?) -> Void
    private let mismatchSeconds: TimeInterval
    @ObservationIgnored private var mismatchJob: ItemsJob?
    @ObservationIgnored private var manualFromFailure = false

    public init(
        purpose: DailyScanPurpose,
        hapticWarning: @escaping @MainActor () -> Void = {},
        mismatchSeconds: TimeInterval = BarcodeScannerModel.defaultMismatchSeconds,
        completion: @escaping @MainActor (String?) -> Void
    ) {
        self.purpose = purpose
        self.hapticWarning = hapticWarning
        self.mismatchSeconds = mismatchSeconds
        self.completion = completion
    }

    public var expected: String? {
        if case let .verify(_, expected) = purpose { return expected }
        return nil
    }

    public var showsViewfinder: Bool { !cameraUnavailable }

    public var showsManualToggle: Bool { !cameraUnavailable && !manual }

    public var canSubmitTypedCode: Bool { !TaskRules.trimmed(typedCode).isEmpty }

    public func read(_ code: String) {
        guard !isFinished else { return }
        let code = BarcodeRules.normalize(code)
        guard !code.isEmpty else { return }
        if let expected, !BarcodeRules.matches(code, expected) {
            showMismatch()
            return
        }
        answer(code)
    }

    public func close() {
        guard !isFinished else { return }
        answer(nil)
    }

    public func showManualEntry() {
        guard !isFinished, !cameraUnavailable else { return }
        manual = true
    }

    public func setTypedCode(_ code: String) {
        guard !isFinished else { return }
        typedCode = code
        onTyped?(canSubmitTypedCode)
    }

    public func submitTypedCode() {
        read(typedCode)
    }

    public func cameraBecameUnavailable() {
        guard !isFinished else { return }
        cameraUnavailable = true
        manualFromFailure = manualFromFailure || !manual
        manual = true
        clearMismatch()
    }

    public func cameraAvailableAgain() {
        guard !isFinished, cameraUnavailable else { return }
        cameraUnavailable = false
        if manualFromFailure {
            manual = false
            manualFromFailure = false
        }
    }

    private func showMismatch() {
        if !mismatch { hapticWarning() }
        mismatch = true
        mismatchJob = ItemsJob(after: mismatchSeconds) { [weak self] in self?.mismatch = false }
    }

    private func clearMismatch() {
        mismatch = false
        mismatchJob = nil
    }

    private func answer(_ code: String?) {
        guard !isFinished else { return }
        isFinished = true
        clearMismatch()
        onAnswered?()
        completion(code)
    }
}
