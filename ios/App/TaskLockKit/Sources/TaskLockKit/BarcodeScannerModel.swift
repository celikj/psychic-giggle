import Foundation
import Observation

/// The barcode scanner cover's view model (roadmap P3-05): the decisions of
/// `BarcodeScanner.tsx` (`handleCode`, the typed row, the mismatch) without
/// its camera. The App target (ios/App/App/BarcodeScanner.swift) puts
/// VisionKit's data scanner behind `BarcodeScannerScreen` and hands this model
/// what it read; a typed code goes through the same rule as a scanned one.
///
/// As `WeeklyReportModel`: `@Observable` and main actor, with no UIKit and no
/// camera framework. The answer is `completion`, and it runs exactly once:
/// with the code as `BarcodeRules` stores it when a read was accepted, nil
/// when the cover was closed. After the answer nothing else is accepted, a
/// later frame of the same barcode or a tap on Close during the dismissal.
@Observable
@MainActor
public final class BarcodeScannerModel {
    /// Why the scanner opened, and for `.verify` the only code it accepts.
    public let purpose: DailyScanPurpose

    /// "Enter code manually" was tapped, or there is no camera: the typed row shows in place of the button.
    public private(set) var manual = false
    /// The typed row's text.
    public private(set) var typedCode = ""
    /// A wrong code was read: the frame is red for `mismatchSeconds`.
    public private(set) var mismatch = false
    /// The camera cannot be used (access denied or restricted, the device unsupported, or the start failed): no viewfinder and no manual button; the typed row is the only way.
    public private(set) var cameraUnavailable = false
    /// The answer was given: nothing else is accepted.
    public private(set) var isFinished = false

    /// Told once, just before the completion, when the answer is given: the App target's cover tells the router and dismisses itself.
    public var onAnswered: (@MainActor () -> Void)?

    /// How long the frame stays red after a wrong code, as the web's 2500 ms.
    public static let defaultMismatchSeconds: TimeInterval = 2.5

    private let hapticWarning: @MainActor () -> Void
    private let completion: @MainActor (String?) -> Void
    private let mismatchSeconds: TimeInterval
    @ObservationIgnored private var mismatchJob: ItemsJob?
    /// The typed row is up because the camera went away, not because it was asked for: the camera coming back takes it down again.
    @ObservationIgnored private var manualFromFailure = false

    /// `hapticWarning` is the web's (`hapticWarning` in src/lib/haptics.ts): the warning haptic for a wrong code. `mismatchSeconds` is what a test shortens.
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

    // MARK: What the screen shows

    /// The code a read must match for `.verify`, as the web's `expectedCode`; nil for `.register`, when any code is accepted.
    public var expected: String? {
        if case let .verify(_, expected) = purpose { return expected }
        return nil
    }

    /// The viewfinder shows while the camera may be used.
    public var showsViewfinder: Bool { !cameraUnavailable }

    /// "Enter code manually" shows while the camera may be used and the typed row is not up yet.
    public var showsManualToggle: Bool { !cameraUnavailable && !manual }

    /// OK is enabled once something other than whitespace is typed.
    public var canSubmitTypedCode: Bool { !TaskRules.trimmed(typedCode).isEmpty }

    // MARK: What the screen does

    /// A code was read, by the camera or typed: `handleCode`. A code of nothing is ignored. For `.verify` a wrong code shows the mismatch and keeps the cover up; the first right code is the answer, as stored. After the answer, nothing.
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

    /// Close: the answer is nil, once.
    public func close() {
        guard !isFinished else { return }
        answer(nil)
    }

    /// "Enter code manually": the typed row takes the button's place. Nothing to do without a camera, where the row is already up.
    public func showManualEntry() {
        guard !isFinished, !cameraUnavailable else { return }
        manual = true
    }

    public func setTypedCode(_ code: String) {
        guard !isFinished else { return }
        typedCode = code
    }

    /// Enter or OK on the typed row: the same rule as a scanned code.
    public func submitTypedCode() {
        read(typedCode)
    }

    /// The App target says the camera cannot be used: the viewfinder and the button go, and the typed row shows (the web's `cameraError`, which set `manual` too). A code can still be typed.
    public func cameraBecameUnavailable() {
        guard !isFinished else { return }
        cameraUnavailable = true
        // A second report (the delegate's and a restart's, at a denied prompt) keeps what the first one noted: a row the failure raised stays the failure's (review 6236089994, finding 3).
        manualFromFailure = manualFromFailure || !manual
        manual = true
        clearMismatch()
    }

    /// The App target says the camera can be used again (the cover came back to the foreground and the system says it is available, as after "Allow" at a first-run prompt, review 6234282138, finding 2): the viewfinder and its button return, and the typed row goes down again if the camera's going away had raised it. One the user asked for stays, with its text. Nothing once the answer is given, and nothing while the camera never went away.
    public func cameraAvailableAgain() {
        guard !isFinished, cameraUnavailable else { return }
        cameraUnavailable = false
        if manualFromFailure {
            manual = false
            manualFromFailure = false
        }
    }

    // MARK: The mismatch and the answer

    /// The web's warning haptic and red frame. While the frame is already red a repeated wrong code only keeps it red: one haptic per wrong code, not one per frame of it.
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
