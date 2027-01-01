import SwiftUI

public struct ShellChrome {
    public let showsPremium: Bool
    public let wear: LockWear
    public let openPremium: @MainActor () -> Void
    public let openProfile: @MainActor () -> Void

    public init(showsPremium: Bool, wear: LockWear, openPremium: @escaping @MainActor () -> Void, openProfile: @escaping @MainActor () -> Void) {
        self.showsPremium = showsPremium
        self.wear = wear
        self.openPremium = openPremium
        self.openProfile = openProfile
    }
}

private struct ShellChromeKey: EnvironmentKey {
    static let defaultValue: ShellChrome? = nil
}

public extension EnvironmentValues {
    var shellChrome: ShellChrome? {
        get { self[ShellChromeKey.self] }
        set { self[ShellChromeKey.self] = newValue }
    }
}

public enum ChromeText {
    public static let getPremium = String(localized: "chrome.get_premium", defaultValue: "Get Premium")
    public static let profile = String(localized: "chrome.profile", defaultValue: "Profile")
}

struct ChromeButtons: View {
    var premium = true
    @Environment(\.shellChrome) private var chrome

    var body: some View {
        if let chrome {
            HStack(spacing: 8) {
                if premium, chrome.showsPremium {
                    Button {
                        Haptic.light()
                        chrome.openPremium()
                    } label: {
                        Text(ChromeText.getPremium)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Palette.accentText)
                            .lineLimit(1)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 32)
                            .background(Capsule().fill(Palette.accent.opacity(0.16)))
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    Haptic.light()
                    chrome.openProfile()
                } label: {
                    HouseLock(size: 28, mood: .started, wear: chrome.wear)
                        .withHeadroom()
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Palette.card))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(ChromeText.profile)
            }
            .fixedSize()
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
    }
}

struct ScreenHeader: View {
    let title: String
    @Binding var collapsed: Bool

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.largeTitle.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            ChromeButtons()
        }
        .frame(minHeight: 44)
        .collapses($collapsed)
    }
}

enum CollapsingPage {
    static let space = "collapsing.page"
    static let threshold: CGFloat = 8

    static func isPast(end: CGFloat) -> Bool { end < threshold }

    static func opacity(offset: CGFloat) -> Double { Double(min(1, max(0, 1 + offset / 150))) }

    static func scale(offset: CGFloat) -> CGFloat { min(1, max(0.7, 1 + offset / 450)) }
}

private struct Collapses: ViewModifier {
    @Binding var collapsed: Bool
    @Environment(\.barState) private var bar

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(CollapsingPage.space)).maxY.rounded() } action: { end in
                let past = CollapsingPage.isPast(end: end)
                if collapsed != past { collapsed = past }
                bar?.moved(to: end, atTop: !past)
            }
            .onDisappear { bar?.grow() }
    }
}

private struct CompactBar: ViewModifier {
    let title: String
    let fraction: Double?
    let shown: Bool

    func body(content: Content) -> some View {
        content
            .coordinateSpace(.named(CollapsingPage.space))
            .overlay(alignment: .top) {
                if shown {
                    HStack(spacing: 12) {
                        Text(title)
                            .font(.headline)
                            .lineLimit(1)
                        if let fraction {
                            UnlockLine(fraction: fraction)
                        } else {
                            Spacer(minLength: 0)
                        }
                        ChromeButtons(premium: false)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(.bar, ignoresSafeAreaEdges: .top)
                    .accessibilityHidden(true)
                    .transition(.opacity)
                }
            }
            .animation(Motion.fade, value: shown)
    }
}

extension View {
    func collapses(_ collapsed: Binding<Bool>) -> some View {
        modifier(Collapses(collapsed: collapsed))
    }

    func compactBar(_ title: String, fraction: Double? = nil, shown: Bool) -> some View {
        modifier(CompactBar(title: title, fraction: fraction, shown: shown))
    }

    func shrinksOnScroll(reduceMotion: Bool) -> some View {
        visualEffect { content, proxy in
            let offset = proxy.frame(in: .named(CollapsingPage.space)).minY
            return content
                .scaleEffect(reduceMotion ? 1 : CollapsingPage.scale(offset: offset), anchor: .topLeading)
                .opacity(CollapsingPage.opacity(offset: offset))
        }
    }
}
