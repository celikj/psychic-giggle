import SwiftUI

// The barcode scanner cover (roadmap P3-05): the layout of
// src/components/BarcodeScanner.tsx over `BarcodeScannerModel`. The camera is
// not drawn here: the App target (ios/App/App/BarcodeScanner.swift) puts
// VisionKit's data scanner behind this screen, which is clear where the
// viewfinder is. Formatting and layout only: every decision is the model's.
// In the kit, as the Dailies and Habits screens, so it needs no project file
// entry; it imports SwiftUI and no camera framework.
//
// The copy is P2-07's String Catalog: the web layer's text, verbatim, in the
// five languages (scripts/native-strings/barcode.json). The title and the
// body of the two modes are `DailiesText`'s (dailies.json).
//
// Top to bottom, over the camera: the title, its body and Close; the
// viewfinder, a 3:2 frame at most 280 points wide, centred between the header
// and the actions, in a dim that is clear where the frame is; then the
// mismatch notice, the camera-unavailable note, and the typed row or the
// button that brings it. Everything scales with Dynamic Type: the text wraps
// and the viewfinder keeps its size.

// MARK: - Copy

/// The scanner's copy, by catalog key. The title and the body are `DailiesText`'s.
enum BarcodeScannerText {
    /// The Close button's accessibility label.
    static let close = String(localized: "scanner.close", defaultValue: "Close scanner")
    static let enterManually = String(localized: "scanner.enter_manually", defaultValue: "Enter code manually")
    /// The typed row's placeholder.
    static let typeCode = String(localized: "scanner.type_code", defaultValue: "Type the code on the item…")
    /// The notice under a wrong code.
    static let mismatch = String(localized: "scanner.mismatch", defaultValue: "That's not the registered code — find the right item.")
    static let cameraUnavailable = String(localized: "scanner.camera_unavailable", defaultValue: "Camera unavailable")
    static let cameraBody = String(localized: "scanner.camera_body", defaultValue: "Allow camera access in Settings, or type the code printed on the item below.")
    static let ok = String(localized: "scanner.ok", defaultValue: "OK")
}

/// The scanner's palette (BarcodeScanner.tsx): white over the camera, whatever the system's appearance, and Tailwind's reds for the mismatch.
enum ScannerTheme {
    /// The page's background, `#0a0a0f`.
    static let page = Color(red: 10 / 255, green: 10 / 255, blue: 15 / 255)
    /// Over the camera: `rgba(10,10,15,0.35)`.
    static let dim = page.opacity(0.35)
    static let black40 = Color.black.opacity(0.4)
    static let white70 = Color.white.opacity(0.7)
    static let white60 = Color.white.opacity(0.6)
    static let white40 = Color.white.opacity(0.4)
    static let white30 = Color.white.opacity(0.3)
    static let white15 = Color.white.opacity(0.15)
    static let white10 = Color.white.opacity(0.1)
    /// Tailwind's `red-500`, `red-400` and `red-300`.
    static let red500 = Color(red: 239 / 255, green: 68 / 255, blue: 68 / 255)
    static let red400 = Color(red: 248 / 255, green: 113 / 255, blue: 113 / 255)
    static let red300 = Color(red: 252 / 255, green: 165 / 255, blue: 165 / 255)
}

// MARK: - The screen

/// The scanner cover's view. Clear where the camera should show: the App target puts it behind.
public struct BarcodeScannerScreen: View {
    let model: BarcodeScannerModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(model: BarcodeScannerModel) {
        self.model = model
    }

    public var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                ZStack(alignment: .top) {
                    backdrop
                    // The header sits `max(safe-area-inset-top, 20)` from the top: inside the safe area, that is what is left of the 20.
                    header
                        .padding(.top, max(0, 20 - proxy.safeAreaInsets.top))
                }
                if model.showsViewfinder {
                    viewfinderBand
                }
                ZStack(alignment: .bottom) {
                    backdrop
                    // The actions end `max(safe-area-inset-bottom, 28)` from the bottom.
                    statusAndActions
                        .padding(.bottom, max(0, 28 - proxy.safeAreaInsets.bottom))
                }
            }
        }
        // The cover's own root, so the cover reads rounded over the camera as every screen does off it. Only the typed code keeps the default design: a product code is code-like digits (P3-07's one exception).
        .fontDesign(.rounded)
    }

    /// Over the camera: the dim. Without a camera: the page's background, opaque (the web shows none of its video then).
    private var backdrop: some View {
        Rectangle().fill(model.cameraUnavailable ? ScannerTheme.page : ScannerTheme.dim)
    }

    // MARK: Header

    private var title: String {
        switch model.purpose {
        case .register: return DailiesText.registerBarcode
        case let .verify(title, _): return DailiesText.verify(title)
        }
    }

    private var subtitle: String {
        switch model.purpose {
        case .register: return DailiesText.registerBarcodeBody
        case .verify: return DailiesText.verifyBody
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(ScannerTheme.white70)
                    .frame(maxWidth: 240, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 8)
            Spacer(minLength: 0)
            closeButton
        }
        .padding(.horizontal, 20)
    }

    /// Close, top right.
    private var closeButton: some View {
        Button {
            model.close()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 12).fill(ScannerTheme.black40))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(BarcodeScannerText.close)
        .padding(.top, 4)
    }

    // MARK: Viewfinder

    /// The frame's corner radius (`rounded-2xl`).
    private static let cornerRadius: CGFloat = 16
    /// The frame's widest (`max-w-[280px]`).
    private static let widest: CGFloat = 280
    /// What the frame leaves free on each side (`px-10`).
    private static let sideMargin: CGFloat = 40

    /// The band of the viewfinder: the dim with a clear hole where the frame is, and the frame, red while a wrong code shows. The band is as tall as the widest frame, so the frame is centred in it, and the band centred between the header and the actions.
    private var viewfinderBand: some View {
        GeometryReader { proxy in
            let size = Self.frameSize(in: proxy.size)
            let frame = CGRect(x: (proxy.size.width - size.width) / 2, y: (proxy.size.height - size.height) / 2, width: size.width, height: size.height)
            ZStack {
                Path { path in
                    path.addRect(CGRect(origin: .zero, size: proxy.size))
                    path.addRoundedRect(in: frame, cornerSize: CGSize(width: Self.cornerRadius, height: Self.cornerRadius))
                }
                .fill(ScannerTheme.dim, style: FillStyle(eoFill: true))
                RoundedRectangle(cornerRadius: Self.cornerRadius)
                    .strokeBorder(model.mismatch ? ScannerTheme.red400 : ScannerTheme.white70, lineWidth: 2)
                    .frame(width: size.width, height: size.height)
                    .position(x: frame.midX, y: frame.midY)
                    .animation(Motion.adjusted(.easeInOut(duration: Motion.quickSeconds), reduceMotion: reduceMotion), value: model.mismatch)
            }
        }
        .frame(height: Self.widest * 2 / 3)
        .accessibilityHidden(true)
    }

    /// The frame's size in a band of `size`: 3:2, at most 280 wide, leaving 40 on each side.
    private static func frameSize(in size: CGSize) -> CGSize {
        let width = min(widest, max(0, size.width - sideMargin * 2))
        return CGSize(width: width, height: width * 2 / 3)
    }

    // MARK: Status and actions

    private var statusAndActions: some View {
        VStack(spacing: 12) {
            if model.mismatch {
                mismatchNotice
            }
            if model.cameraUnavailable {
                unavailable
            }
            if model.manual {
                typedRow
            } else if model.showsManualToggle {
                manualToggle
            }
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
    }

    /// The notice under a wrong code.
    private var mismatchNotice: some View {
        Text(BarcodeScannerText.mismatch)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(ScannerTheme.red300)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: 320)
            .background(RoundedRectangle(cornerRadius: 12).fill(ScannerTheme.red500.opacity(0.2)))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(ScannerTheme.red400.opacity(0.4)))
    }

    /// Without a camera: the icon and what to do instead.
    private var unavailable: some View {
        VStack(spacing: 0) {
            Image(systemName: "barcode.viewfinder")
                .font(.largeTitle)
                .foregroundStyle(ScannerTheme.white30)
                .accessibilityHidden(true)
            Text(BarcodeScannerText.cameraUnavailable)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(ScannerTheme.white70)
                .padding(.top, 12)
            Text(BarcodeScannerText.cameraBody)
                .font(.caption)
                .foregroundStyle(ScannerTheme.white40)
                .frame(maxWidth: 260)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
        }
        .padding(.top, 32)
    }

    /// "Enter code manually": the typed row takes its place.
    private var manualToggle: some View {
        Button {
            model.showManualEntry()
        } label: {
            Label {
                Text(BarcodeScannerText.enterManually)
            } icon: {
                Image(systemName: "keyboard")
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(ScannerTheme.white60)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 12).fill(ScannerTheme.black40))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// The code typed on the item, and OK. Enter and OK are the same rule as a scanned code; OK waits for something to be typed. The keyboard is numbers and punctuation, not a number pad: digits first, and the letters a Code 128 or a QR text carries one key away, as the web's text field could type them (review 6234282138, finding 5).
    private var typedRow: some View {
        HStack(spacing: 8) {
            TextField(BarcodeScannerText.typeCode, text: Binding(get: { model.typedCode }, set: { model.setTypedCode($0) }))
                .keyboardType(.numbersAndPunctuation)
                .font(.subheadline)
                // The one text that stays default: the typed code's digits read better plain (P3-07's exception).
                .fontDesign(.default)
                .foregroundStyle(.white)
                .tint(.white)
                .padding(.horizontal, 16)
                // The field grows with the text size, so a large typed code is never clipped (the final audit's F19).
                .frame(minHeight: 48)
                .background(RoundedRectangle(cornerRadius: 12).fill(ScannerTheme.white10))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(ScannerTheme.white15))
                .submitLabel(.done)
                .onSubmit { model.submitTypedCode() }
            Button {
                model.submitTypedCode()
            } label: {
                Text(BarcodeScannerText.ok)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20)
                    // The button grows with the text size, so a large label is never clipped (the final audit's F19).
                    .frame(minHeight: 48)
                    .background(RoundedRectangle(cornerRadius: 12).fill(ItemsTheme.accent))
            }
            .buttonStyle(.plain)
            .disabled(!model.canSubmitTypedCode)
            .opacity(model.canSubmitTypedCode ? 1 : 0.3)
        }
    }
}
