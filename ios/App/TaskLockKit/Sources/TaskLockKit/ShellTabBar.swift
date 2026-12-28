import Observation
import SwiftUI

public struct ShellTabBar: View {
    let selection: ShellTab
    let select: @MainActor (ShellTab) -> Void
    let title: (ShellTab) -> String
    let symbol: (ShellTab) -> String
    let activeColour: (ShellTab) -> Color
    let badgeCount: (ShellTab) -> Int
    let spokenLabel: (ShellTab) -> String
    let accessory: AnyView?

    public init(
        selection: ShellTab,
        select: @escaping @MainActor (ShellTab) -> Void,
        title: @escaping (ShellTab) -> String,
        symbol: @escaping (ShellTab) -> String,
        activeColour: @escaping (ShellTab) -> Color,
        badgeCount: @escaping (ShellTab) -> Int,
        spokenLabel: @escaping (ShellTab) -> String,
        accessory: AnyView? = nil
    ) {
        self.selection = selection
        self.select = select
        self.title = title
        self.symbol = symbol
        self.activeColour = activeColour
        self.badgeCount = badgeCount
        self.spokenLabel = spokenLabel
        self.accessory = accessory
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var track = SlideTrack()
    @GestureState private var touching = false
    @State private var rowSize: CGSize = .zero
    @State private var hovered: ShellTab?
    @State private var ticks = 0
    @State private var slideEnded: Date = .distantPast

    private static let slideThreshold: CGFloat = 8

    private var shown: ShellTab { hovered ?? selection }

    public var body: some View {
        if #available(iOS 26.0, *) {
            HStack(spacing: 10) {
                row
                    .padding(.horizontal, 6)
                    .padding(.vertical, 6)
                    .glassEffect(.regular.interactive(), in: .capsule)
                accessory
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 2)
        } else {
            HStack(spacing: 10) {
                row
                accessory
            }
            .padding(.leading, 4)
            .padding(.trailing, accessory == nil ? 4 : 12)
            .padding(.top, 10)
            .padding(.bottom, 4)
                .frame(maxWidth: .infinity)
                .background(.bar)
                .overlay(alignment: .top) { Divider() }
        }
    }

    private var row: some View {
        HStack(spacing: 0) {
            ForEach(ShellTab.allCases) { tab in
                button(tab)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .background {
            TabPill(
                track: track,
                resting: TabSlide.centre(of: ShellTab.allCases.firstIndex(of: selection) ?? 0, width: rowSize.width, count: ShellTab.allCases.count),
                width: rowSize.width / CGFloat(ShellTab.allCases.count),
                colour: activeColour(shown),
                visible: glassBar || hovered != nil
            )
        }
        .background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { rowSize = proxy.size }
                    .onChange(of: proxy.size) { _, size in rowSize = size }
            }
        }
        .simultaneousGesture(slide)
        .onChange(of: touching) { _, down in
            guard !down, hovered != nil else { return }
            Task { @MainActor in
                guard !touching, hovered != nil else { return }
                hovered = nil
                track.x = nil
            }
        }
        .sensoryFeedback(.selection, trigger: ticks)
        .animation(hovered == nil ? nil : Motion.adjusted(Motion.press, reduceMotion: reduceMotion), value: shown)
    }

    private func tab(at x: CGFloat) -> ShellTab? {
        TabSlide.index(at: x, width: rowSize.width, count: ShellTab.allCases.count).map { ShellTab.allCases[$0] }
    }

    private var slide: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .updating($touching) { _, down, _ in down = true }
            .onChanged { value in
                guard hovered != nil || abs(value.translation.width) >= Self.slideThreshold else { return }
                track.x = TabSlide.pillCentre(finger: value.location.x, width: rowSize.width, count: ShellTab.allCases.count)
                let next = tab(at: value.location.x) ?? selection
                if next != hovered {
                    if hovered != nil || next != selection { ticks += 1 }
                    hovered = next
                }
            }
            .onEnded { value in
                guard hovered != nil else { return }
                slideEnded = Date()
                if let target = tab(at: value.location.x) { select(target) }
                hovered = nil
                track.x = nil
            }
    }

    private func button(_ tab: ShellTab) -> some View {
        let active = shown == tab
        let lifted = hovered == tab && !reduceMotion
        let label = title(tab)
        let count = badgeCount(tab)
        let badge = count > 0
        return Button {
            guard hovered == nil, Date().timeIntervalSince(slideEnded) > 0.3 else { return }
            if tab != selection { Haptic.light() }
            select(tab)
        } label: {
            VStack(spacing: 3) {
                AppIcon.image(symbol(tab))
                    .font(.system(size: 22))
                    .overlay(alignment: .topTrailing) {
                        if badge {
                            Text(verbatim: String(count))
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(Palette.houseScreen)
                                .padding(4)
                                .background(Circle().fill(Palette.lock))
                                .offset(x: 7, y: -7)
                                .accessibilityHidden(true)
                        }
                    }
                Text(label)
                    .font(.caption2.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(colour(tab, active: active))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .scaleEffect(lifted && glassBar ? 1.08 : 1)
            .offset(y: lifted && glassBar ? -2 : 0)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spokenLabel(tab))
        .accessibilityAddTraits(selection == tab ? [.isSelected] : [])
    }

    private var glassBar: Bool {
        if #available(iOS 26.0, *) { return true }
        return false
    }

    private func colour(_ tab: ShellTab, active: Bool) -> AnyShapeStyle {
        active ? AnyShapeStyle(activeColour(tab)) : AnyShapeStyle(Palette.textSecondary)
    }
}

@MainActor @Observable
private final class SlideTrack {
    var x: CGFloat?
}

private struct TabPill: View {
    let track: SlideTrack
    let resting: CGFloat
    let width: CGFloat
    let colour: Color
    let visible: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let centre = track.x ?? resting
        Capsule()
            .fill(colour.opacity(0.14))
            .frame(width: max(0, width))
            .offset(x: centre - width / 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(visible ? 1 : 0)
            .animation(Motion.adjusted(track.x == nil ? Motion.slide : .interactiveSpring(response: 0.12, dampingFraction: 0.9), reduceMotion: reduceMotion), value: centre)
            .accessibilityHidden(true)
            .id(width)
    }
}

public enum TabSlide {
    public static func index(at x: CGFloat, width: CGFloat, count: Int) -> Int? {
        guard width > 0, count > 0 else { return nil }
        return min(count - 1, max(0, Int(x / (width / CGFloat(count)))))
    }

    public static func centre(of index: Int, width: CGFloat, count: Int) -> CGFloat {
        guard count > 0 else { return 0 }
        return width / CGFloat(count) * (CGFloat(index) + 0.5)
    }

    public static func pillCentre(finger x: CGFloat, width: CGFloat, count: Int) -> CGFloat {
        guard count > 0 else { return 0 }
        let half = width / CGFloat(count) / 2
        return min(max(x, half), max(half, width - half))
    }
}

public enum ShellPhoneLayout {
    public static let scrollEndRoom: CGFloat = 16
    static let keyboardInset: CGFloat = 120
}

public extension View {
    func shellPhoneBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        modifier(ShellPhoneBar(bar: bar()))
    }
}

private struct ShellBarHeightKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
    var shellBarHeight: CGFloat {
        get { self[ShellBarHeightKey.self] }
        set { self[ShellBarHeightKey.self] = newValue }
    }
}

public extension View {
    func bottomToast<Toast: View>(@ViewBuilder _ toast: () -> Toast) -> some View {
        modifier(BottomToast(toast: toast()))
    }
}

private struct BottomToast<Toast: View>: ViewModifier {
    let toast: Toast
    @Environment(\.shellBarHeight) private var barHeight

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) { toast.padding(.bottom, barHeight) }
    }
}

private struct ShellPhoneBar<Bar: View>: ViewModifier {
    let bar: Bar
    @State private var barHeight: CGFloat = 0

    func body(content: Content) -> some View {
        GeometryReader { proxy in
            let keyboardUp = proxy.safeAreaInsets.bottom > ShellPhoneLayout.keyboardInset
            content
                .contentMargins(.bottom, (keyboardUp ? 0 : barHeight + proxy.safeAreaInsets.bottom) + ShellPhoneLayout.scrollEndRoom, for: .scrollContent)
                .environment(\.shellBarHeight, keyboardUp ? 0 : barHeight)
                .frame(width: proxy.size.width, height: proxy.size.height)
                .overlay(alignment: .bottom) {
                    bar
                        .background {
                            GeometryReader { barProxy in
                                Color.clear
                                    .onAppear { barHeight = barProxy.size.height }
                                    .onChange(of: barProxy.size.height) { _, height in barHeight = height }
                            }
                        }
                        .opacity(keyboardUp ? 0 : 1)
                        .allowsHitTesting(!keyboardUp)
                        .accessibilityHidden(keyboardUp)
                }
        }
    }
}
