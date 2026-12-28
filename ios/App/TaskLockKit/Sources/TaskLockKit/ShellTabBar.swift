import Observation
import SwiftUI

public struct ShellTabBar<Accessory: View>: View {
    let selection: ShellTab
    let select: @MainActor (ShellTab) -> Void
    let title: (ShellTab) -> String
    let symbol: (ShellTab) -> String
    let activeColour: (ShellTab) -> Color
    let badgeCount: (ShellTab) -> Int
    let spokenLabel: (ShellTab) -> String
    let accessory: Accessory

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var width: CGFloat = 0
    @State private var held: Held?
    @State private var lens: CGFloat?
    @GestureState private var touching = false

    private struct Held: Equatable {
        let from: ShellTab
        var over: ShellTab
        var slides = false
    }

    private let tabs = ShellTab.allCases

    public init(
        selection: ShellTab,
        select: @escaping @MainActor (ShellTab) -> Void,
        title: @escaping (ShellTab) -> String,
        symbol: @escaping (ShellTab) -> String,
        activeColour: @escaping (ShellTab) -> Color,
        badgeCount: @escaping (ShellTab) -> Int,
        spokenLabel: @escaping (ShellTab) -> String,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.selection = selection
        self.select = select
        self.title = title
        self.symbol = symbol
        self.activeColour = activeColour
        self.badgeCount = badgeCount
        self.spokenLabel = spokenLabel
        self.accessory = accessory()
    }

    public var body: some View {
        HStack(spacing: 10) {
            row
                .padding(BarSize.inset)
                .barGlass(in: Capsule(style: .circular))
            accessory
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 2)
        .background(alignment: .bottom) { ScrollEdge() }
    }

    private var shown: ShellTab { held?.over ?? selection }

    private var cell: CGFloat { width / CGFloat(tabs.count) }

    private func centre(_ tab: ShellTab) -> CGFloat {
        TabSlide.centre(of: tabs.firstIndex(of: tab) ?? 0, width: width, count: tabs.count)
    }

    private var row: some View {
        HStack(spacing: 0) {
            ForEach(tabs) { tab in
                TabCell(
                    title: title(tab),
                    symbol: symbol(tab),
                    colour: shown == tab ? activeColour(tab) : nil,
                    badge: badgeCount(tab)
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spokenLabel(tab))
                .accessibilityAddTraits(selection == tab ? [.isButton, .isSelected] : .isButton)
                .accessibilityAction { select(tab) }
            }
        }
        .background(alignment: .leading) {
            Capsule()
                .fill(Color.primary.opacity(0.1))
                .frame(width: max(0, cell))
                .scaleEffect(held != nil && !reduceMotion ? 1.06 : 1)
                .offset(x: (lens ?? centre(shown)) - cell / 2)
                .accessibilityHidden(true)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .contentShape(Rectangle())
        .gesture(touch)
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: held?.over)
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: held == nil)
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: selection)
        .onChange(of: touching) { _, down in
            guard !down else { return }
            Task { @MainActor in
                guard !touching, held != nil else { return }
                held = nil
                lens = nil
            }
        }
    }

    private var touch: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .updating($touching) { _, down, _ in down = true }
            .onChanged(moved)
            .onEnded(ended)
    }

    private func moved(_ value: DragGesture.Value) {
        var now = held ?? Held(from: tab(at: value.startLocation.x), over: tab(at: value.startLocation.x))
        if TabSlide.leaves(value.translation.height) {
            now.over = selection
            now.slides = false
            lens = nil
        } else if now.slides || abs(value.translation.width) >= TabSlide.slop {
            now.slides = true
            let finger = centre(now.from) + value.translation.width
            now.over = tab(at: finger)
            withAnimation(Motion.adjusted(Motion.follow, reduceMotion: reduceMotion)) {
                lens = TabSlide.lens(at: finger, width: width, count: tabs.count)
            }
        } else {
            now.over = now.from
        }
        if held == nil {
            if now.over != selection { Haptic.light() }
        } else if held?.over != now.over {
            Haptic.selection()
        }
        held = now
    }

    private func ended(_ value: DragGesture.Value) {
        guard let last = held else { return }
        var target = last.over
        if last.slides {
            target = tab(at: centre(last.from) + value.translation.width + TabSlide.carry(value.velocity.width))
            if target != last.over { Haptic.selection() }
        }
        let gap = (lens ?? centre(last.over)) - centre(target)
        withAnimation(Motion.adjusted(ReleaseSpring.home(from: gap, finger: value.velocity.width), reduceMotion: reduceMotion)) {
            held = nil
            lens = nil
            select(target)
        }
    }

    private func tab(at x: CGFloat) -> ShellTab {
        TabSlide.index(at: x, width: width, count: tabs.count).map { tabs[$0] } ?? selection
    }
}

private struct TabCell: View {
    let title: String
    let symbol: String
    let colour: Color?
    let badge: Int
    @Environment(\.barIsSmall) private var small
    @ScaledMetric(relativeTo: .caption2) private var words: CGFloat = 13

    var body: some View {
        VStack(spacing: small ? 0 : 2) {
            AppIcon.image(symbol)
                .font(.system(size: 21, weight: .medium))
                .frame(height: 26)
                .overlay(alignment: .topTrailing) {
                    if badge > 0 {
                        Text(verbatim: String(badge))
                            .font(.system(size: 10, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(Palette.houseScreen)
                            .padding(.horizontal, 5)
                            .frame(minWidth: 17, minHeight: 17)
                            .background(Capsule().fill(Palette.lock))
                            .fixedSize()
                            .offset(x: 11, y: -5)
                    }
                }
            Text(title)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(height: small ? 0 : words)
                .opacity(small ? 0 : 1)
        }
        .foregroundStyle(colour.map(AnyShapeStyle.init) ?? AnyShapeStyle(Color.primary))
        .frame(maxWidth: .infinity)
        .padding(.vertical, BarSize.cellPadding)
        .contentShape(Rectangle())
    }
}

enum BarSize {
    static let inset: CGFloat = 5
    static let cellPadding: CGFloat = 6
    static let button: CGFloat = 63
    static let smallButton: CGFloat = 48
}

private struct ScrollEdge: View {
    var body: some View {
        LinearGradient(colors: [Palette.page.opacity(0), Palette.page.opacity(0.85)], startPoint: .top, endPoint: .bottom)
            .padding(.top, -28)
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct BarGlass<S: InsettableShape>: ViewModifier {
    let shape: S
    let tint: Color?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(tint.map { .regular.tint($0).interactive() } ?? .regular.interactive(), in: shape)
        } else {
            content
                .background {
                    if let tint {
                        shape.fill(tint)
                    } else if solid {
                        shape.fill(Palette.card)
                    } else {
                        shape.fill(.ultraThinMaterial)
                    }
                }
                .overlay { shape.stroke(edge, lineWidth: contrast == .increased ? 1.5 : 0.5) }
                .shadow(color: .black.opacity(scheme == .dark ? 0.4 : 0.12), radius: 16, y: 6)
        }
    }

    private var edge: Color {
        if contrast == .increased { return .primary }
        return scheme == .dark ? .white.opacity(0.16) : .black.opacity(0.08)
    }
}

extension View {
    func barGlass(in shape: some InsettableShape, tint: Color? = nil) -> some View {
        modifier(BarGlass(shape: shape, tint: tint))
    }
}

public enum TabSlide {
    public static let slop: CGFloat = 8
    public static let escape: CGFloat = 70
    public static let deceleration: CGFloat = 0.99

    public static func index(at x: CGFloat, width: CGFloat, count: Int) -> Int? {
        guard width > 0, count > 0 else { return nil }
        return min(count - 1, max(0, Int(x / (width / CGFloat(count)))))
    }

    public static func centre(of index: Int, width: CGFloat, count: Int) -> CGFloat {
        guard count > 0 else { return 0 }
        return width / CGFloat(count) * (CGFloat(index) + 0.5)
    }

    public static func lens(at x: CGFloat, width: CGFloat, count: Int) -> CGFloat {
        guard count > 0, width > 0 else { return 0 }
        let half = width / CGFloat(count) / 2
        let inside = min(max(x, half), width - half)
        return inside + RubberBand.give(x - inside, dimension: half / 4)
    }

    public static func carry(_ velocity: CGFloat) -> CGFloat {
        velocity / 1000 * deceleration / (1 - deceleration)
    }

    public static func leaves(_ height: CGFloat) -> Bool { abs(height) > escape }
}

public struct BarScroll: Equatable {
    public static let away: CGFloat = 24
    public static let back: CGFloat = 12

    public private(set) var isSmall = false
    private var turn: CGFloat?

    public init() {}

    public mutating func moved(to y: CGFloat, atTop: Bool) {
        if atTop {
            isSmall = false
            turn = y
            return
        }
        guard let from = turn else {
            turn = y
            return
        }
        if isSmall {
            turn = min(from, y)
            if y - min(from, y) >= Self.back {
                isSmall = false
                turn = y
            }
        } else {
            turn = max(from, y)
            if max(from, y) - y >= Self.away {
                isSmall = true
                turn = y
            }
        }
    }
}

@MainActor @Observable
public final class BarState {
    public private(set) var isSmall = false
    @ObservationIgnored private var scroll = BarScroll()

    public init() {}

    func moved(to y: CGFloat, atTop: Bool) {
        scroll.moved(to: y, atTop: atTop)
        if isSmall != scroll.isSmall { isSmall = scroll.isSmall }
    }

    public func grow() {
        scroll = BarScroll()
        if isSmall { isSmall = false }
    }
}

private struct BarStateKey: EnvironmentKey {
    static let defaultValue: BarState? = nil
}

private struct BarIsSmallKey: EnvironmentKey {
    static let defaultValue = false
}

public extension EnvironmentValues {
    var barState: BarState? {
        get { self[BarStateKey.self] }
        set { self[BarStateKey.self] = newValue }
    }

    var barIsSmall: Bool {
        get { self[BarIsSmallKey.self] }
        set { self[BarIsSmallKey.self] = newValue }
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
    @State private var state = BarState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        GeometryReader { proxy in
            let keyboardUp = proxy.safeAreaInsets.bottom > ShellPhoneLayout.keyboardInset
            content
                .contentMargins(.bottom, (keyboardUp ? 0 : barHeight + proxy.safeAreaInsets.bottom) + ShellPhoneLayout.scrollEndRoom, for: .scrollContent)
                .environment(\.shellBarHeight, keyboardUp ? 0 : barHeight)
                .environment(\.barState, state)
                .frame(width: proxy.size.width, height: proxy.size.height)
                .overlay(alignment: .bottom) {
                    bar
                        .background {
                            GeometryReader { barProxy in
                                Color.clear
                                    .onChange(of: barProxy.size.height, initial: true) { _, height in
                                        barHeight = max(barHeight, height)
                                    }
                            }
                        }
                        .environment(\.barIsSmall, state.isSmall)
                        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: state.isSmall)
                        .opacity(keyboardUp ? 0 : 1)
                        .allowsHitTesting(!keyboardUp)
                        .accessibilityHidden(keyboardUp)
                }
        }
    }
}
