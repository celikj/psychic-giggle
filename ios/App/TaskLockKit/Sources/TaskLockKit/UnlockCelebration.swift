import SwiftUI

public enum UnlockText {
    static let title = String(localized: "shell.celebration.title", defaultValue: "Apps Unlocked!")
    static let subtitle = String(localized: "shell.celebration.subtitle", defaultValue: "All locking tasks done")
}

public enum UnlockPath {
    public static func offset(from lock: CGRect?, in size: CGSize) -> CGSize? {
        guard let lock, CGRect(origin: .zero, size: size).contains(CGPoint(x: lock.midX, y: lock.midY)) else { return nil }
        return CGSize(width: lock.midX - size.width / 2, height: lock.midY - size.height / 2)
    }
}

private struct UnlockLockKey: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

public extension View {
    func unlocksFromHere() -> some View {
        anchorPreference(key: UnlockLockKey.self, value: .bounds) { $0 }
    }

    func unlockCelebration(isShown: Bool, wear: LockWear = .nothing) -> some View {
        modifier(UnlockCelebrationLayer(isShown: isShown, wear: wear))
    }
}

private struct UnlockCelebrationLayer: ViewModifier {
    let isShown: Bool
    let wear: LockWear
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.overlayPreferenceValue(UnlockLockKey.self) { lock in
            GeometryReader { proxy in
                ZStack {
                    if isShown {
                        UnlockCelebration(wear: wear)
                            .transition(transition(UnlockPath.offset(from: lock.map { proxy[$0] }, in: proxy.size)))
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .allowsHitTesting(false)
            .animation(Motion.adjusted(isShown ? Motion.unlock : Motion.slide, reduceMotion: reduceMotion), value: isShown)
        }
    }

    private func transition(_ offset: CGSize?) -> AnyTransition {
        guard !reduceMotion else { return .fade }
        guard let offset else { return .opacity.combined(with: .scale(scale: 0.9)) }
        return .opacity.combined(with: .modifier(
            active: UnlockFlight(offset: offset, scale: 0.2),
            identity: UnlockFlight(offset: .zero, scale: 1)
        ))
    }
}

private struct UnlockFlight: ViewModifier {
    let offset: CGSize
    let scale: CGFloat

    func body(content: Content) -> some View {
        content.scaleEffect(scale).offset(offset)
    }
}

private struct UnlockCelebration: View {
    let wear: LockWear
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 10) {
            HouseLock(size: 52, lit: open ? 1 : 0, open: open, wear: wear)
            Text(UnlockText.title)
                .font(.title2.weight(.bold))
            Text(UnlockText.subtitle)
                .font(.subheadline)
                .foregroundStyle(Palette.done)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 32)
        .padding(.vertical, 28)
        .glassSurface(in: RoundedRectangle(cornerRadius: 24), fallback: .ultraThinMaterial)
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Palette.done.opacity(0.4)))
        .accessibilityElement(children: .combine)
        .task {
            if !reduceMotion {
                try? await Task.sleep(for: .seconds(Motion.unlockOpenSeconds))
                guard !Task.isCancelled else { return }
            }
            open = true
            Haptic.light()
        }
    }
}
