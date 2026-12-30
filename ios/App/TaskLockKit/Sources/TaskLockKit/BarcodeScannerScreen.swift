import SwiftUI

enum BarcodeScannerText {
    static let close = String(localized: "scanner.close", defaultValue: "Close scanner")
    static let enterManually = String(localized: "scanner.enter_manually", defaultValue: "Enter code manually")
    static let typeCode = String(localized: "scanner.type_code", defaultValue: "Type the code on the item…")
    static let mismatch = String(localized: "scanner.mismatch", defaultValue: "That's not the registered code. Find the right item.")
    static let cameraUnavailable = String(localized: "scanner.camera_unavailable", defaultValue: "Camera unavailable")
    static let cameraBody = String(localized: "scanner.camera_body", defaultValue: "Allow camera access in Settings, or type the code printed on the item below.")
    static let ok = String(localized: "scanner.ok", defaultValue: "OK")
}

enum ScannerTheme {
    static let page = Color(red: 10 / 255, green: 10 / 255, blue: 15 / 255)
    static let dim = page.opacity(0.35)
    static let black40 = Color.black.opacity(0.4)
    static let white70 = Color.white.opacity(0.7)
    static let white60 = Color.white.opacity(0.6)
    static let white40 = Color.white.opacity(0.4)
    static let white30 = Color.white.opacity(0.3)
    static let white15 = Color.white.opacity(0.15)
    static let white10 = Color.white.opacity(0.1)
    static let red500 = Color(red: 239 / 255, green: 68 / 255, blue: 68 / 255)
    static let red400 = Color(red: 248 / 255, green: 113 / 255, blue: 113 / 255)
    static let red300 = Color(red: 252 / 255, green: 165 / 255, blue: 165 / 255)
}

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
                    header
                        .padding(.top, max(0, 20 - proxy.safeAreaInsets.top))
                }
                if model.showsViewfinder {
                    viewfinderBand
                }
                ZStack(alignment: .bottom) {
                    backdrop
                    statusAndActions
                        .padding(.bottom, max(0, 28 - proxy.safeAreaInsets.bottom))
                }
            }
        }
    }

    private var backdrop: some View {
        Rectangle().fill(model.cameraUnavailable ? ScannerTheme.page : ScannerTheme.dim)
    }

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

    private var closeButton: some View {
        Button {
            model.close()
        } label: {
            AppIcon.image("xmark")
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

    private static let cornerRadius: CGFloat = 16
    private static let widest: CGFloat = 280
    private static let sideMargin: CGFloat = 40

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

    private static func frameSize(in size: CGSize) -> CGSize {
        let width = min(widest, max(0, size.width - sideMargin * 2))
        return CGSize(width: width, height: width * 2 / 3)
    }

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

    private var unavailable: some View {
        VStack(spacing: 0) {
            AppIcon.image("barcode.viewfinder")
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

    private var manualToggle: some View {
        Button {
            model.showManualEntry()
        } label: {
            Label {
                Text(BarcodeScannerText.enterManually)
            } icon: {
                AppIcon.image("keyboard")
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

    private var typedRow: some View {
        HStack(spacing: 8) {
            TextField(BarcodeScannerText.typeCode, text: Binding(get: { model.typedCode }, set: { model.setTypedCode($0) }))
                .keyboardType(.numbersAndPunctuation)
                .font(.subheadline)
                .fontDesign(.default)
                .foregroundStyle(.white)
                .tint(.white)
                .padding(.horizontal, 16)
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
                    .foregroundStyle(Palette.onAccent)
                    .padding(.horizontal, 20)
                    .frame(minHeight: 48)
                    .background(RoundedRectangle(cornerRadius: 12).fill(ItemsTheme.accent))
            }
            .buttonStyle(.plain)
            .disabled(!model.canSubmitTypedCode)
            .opacity(model.canSubmitTypedCode ? 1 : 0.3)
        }
    }
}
