import Observation
import SwiftUI

// The phone's tab bar and where it sits (the App target's ShellView until
// now): here in the kit so the TaskLockTests bundle can draw a tab's screen
// with the real bar over it, in every language, and check that no row ends
// under the bar (ShellLayoutTests).

/// The phone's tab bar: the five tabs, a badge on a tab that has a count (the Blocks tab: the locking items left).
///
/// A tap selects a tab, as it always did. Pressing on the bar and sliding sideways moves the highlight with the finger, point by point, with a selection tick each time the tab under it changes, and selects that tab on release, through the same `navigate` as a tap. The finger may leave the bar, above or below: the highlight keeps following it sideways, as on the system's bar. VoiceOver activates the buttons as before; with Reduce Motion the highlight moves without a spring or a lift.
public struct ShellTabBar: View {
    let selection: ShellTab
    let select: @MainActor (ShellTab) -> Void
    let title: (ShellTab) -> String
    let symbol: (ShellTab) -> String
    let activeColour: (ShellTab) -> Color
    let badgeCount: (ShellTab) -> Int
    let spokenLabel: (ShellTab) -> String

    /// - Parameters:
    ///   - select: Opens a tab, after a tap or at the end of a slide.
    ///   - activeColour: A tab's colour while it is the active one (the others are dimmed).
    ///   - badgeCount: A tab's count; 0 shows none.
    ///   - spokenLabel: What VoiceOver reads for a tab (its label, with its badge).
    public init(
        selection: ShellTab,
        select: @escaping @MainActor (ShellTab) -> Void,
        title: @escaping (ShellTab) -> String,
        symbol: @escaping (ShellTab) -> String,
        activeColour: @escaping (ShellTab) -> Color,
        badgeCount: @escaping (ShellTab) -> Int,
        spokenLabel: @escaping (ShellTab) -> String
    ) {
        self.selection = selection
        self.select = select
        self.title = title
        self.symbol = symbol
        self.activeColour = activeColour
        self.badgeCount = badgeCount
        self.spokenLabel = spokenLabel
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Where the finger is. Only the pill reads it, so a moving finger redraws the pill and not the five buttons.
    @State private var track = SlideTrack()
    /// Whether a finger is on the bar; it also turns false when the system takes the touch away, which ends no gesture.
    @GestureState private var touching = false
    /// The row's size, for the tab under the finger.
    @State private var rowSize: CGSize = .zero
    /// The tab under the finger while sliding; nil when no slide is under way (a tap, or nothing).
    @State private var hovered: ShellTab?
    /// Bumped each time the hovered tab changes: the selection tick.
    @State private var ticks = 0
    /// When the last slide ended. A button under the finger may report its own tap around the same moment; the slide's choice stands.
    @State private var slideEnded: Date = .distantPast

    /// How far the finger moves sideways before a press becomes a slide; less is a tap, left to the button.
    private static let slideThreshold: CGFloat = 8

    /// The tab the bar shows as active: the hovered one while sliding, else the shell's.
    private var shown: ShellTab { hovered ?? selection }

    public var body: some View {
        if #available(iOS 26.0, *) {
            // Liquid Glass: a floating capsule over the content, as the system tab bar is on iOS 26.
            row
                .padding(.horizontal, 6)
                .padding(.vertical, 6)
                .glassEffect(.regular.interactive(), in: .capsule)
                .padding(.horizontal, 12)
                .padding(.bottom, 2)
        } else {
            row
                .padding(.horizontal, 4)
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
        // The bar's text stops growing at xxxLarge, as UIKit's own tab bar's does, so five labels keep their cells at the largest sizes (the final audit's F19).
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .background {
            // The active pill: on iOS 26 always, before only while sliding.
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
        // Alongside the buttons, not instead of them: a tap is still the button's.
        .simultaneousGesture(slide)
        .onChange(of: touching) { _, down in
            // The touch was taken away without an end: nothing is selected, and the pill goes back. One turn later, so that a release's `onEnded` comes first whichever order the system reports the two in.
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

    /// The tab nearest to a sideways place on the row.
    private func tab(at x: CGFloat) -> ShellTab? {
        TabSlide.index(at: x, width: rowSize.width, count: ShellTab.allCases.count).map { ShellTab.allCases[$0] }
    }

    private var slide: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .updating($touching) { _, down, _ in down = true }
            .onChanged { value in
                // A press that has not moved sideways yet is a tap in the making: the button's.
                guard hovered != nil || abs(value.translation.width) >= Self.slideThreshold else { return }
                // Only the sideways place counts, however far above or below the bar the finger is.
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
                // The same path as a tap; the pill settles on the tab from where the finger left it.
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
            // A tap, or VoiceOver's activation. Not the release of a slide, which selects the tab under the finger itself.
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
                                .foregroundStyle(Palette.onAccent)
                                .padding(4)
                                .background(Circle().fill(Palette.danger))
                                .offset(x: 7, y: -7)
                                .accessibilityHidden(true)
                        }
                    }
                Text(label)
                    .font(.caption2.weight(.semibold))
                    // Two lines, centred, as the web bar's labels wrapped (BottomNav.tsx): French "Tâches quotidiennes" needs more than its cell on a 393 pt phone even at 70 % (the final audit's F19).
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

    /// The iOS 26 glass bar, whose active tab always has its pill.
    private var glassBar: Bool {
        if #available(iOS 26.0, *) { return true }
        return false
    }

    /// The active tab in its colour; the others are dimmed.
    private func colour(_ tab: ShellTab, active: Bool) -> AnyShapeStyle {
        active ? AnyShapeStyle(activeColour(tab)) : AnyShapeStyle(Palette.textSecondary)
    }
}

/// The place of a slide on the bar.
@MainActor @Observable
private final class SlideTrack {
    /// The pill's centre while a finger slides, in the row's points; nil when none does.
    var x: CGFloat?
}

/// The highlight behind the active tab: under the finger point by point while it slides, on the active tab otherwise.
private struct TabPill: View {
    let track: SlideTrack
    /// The active tab's centre.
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
            // Tight behind the finger (it also catches up from a far tab), softer when it settles. A new row width makes a new pill (`id`), so a layout never slides it.
            .animation(Motion.adjusted(track.x == nil ? Motion.slide : .interactiveSpring(response: 0.12, dampingFraction: 0.9), reduceMotion: reduceMotion), value: centre)
            .accessibilityHidden(true)
            .id(width)
    }
}

/// The bar's cells: equal shares of the row's width.
public enum TabSlide {
    /// The cell a sideways place is in; a place beyond an end counts as the end's cell. Nil before the row has a width.
    public static func index(at x: CGFloat, width: CGFloat, count: Int) -> Int? {
        guard width > 0, count > 0 else { return nil }
        return min(count - 1, max(0, Int(x / (width / CGFloat(count)))))
    }

    /// A cell's centre.
    public static func centre(of index: Int, width: CGFloat, count: Int) -> CGFloat {
        guard count > 0 else { return 0 }
        return width / CGFloat(count) * (CGFloat(index) + 0.5)
    }

    /// The pill's centre under a finger: the finger's place, held so that the pill stays inside the row.
    public static func pillCentre(finger x: CGFloat, width: CGFloat, count: Int) -> CGFloat {
        guard count > 0 else { return 0 }
        let half = width / CGFloat(count) / 2
        return min(max(x, half), max(half, width - half))
    }
}

/// Where the phone's bar sits under a tab's screen.
public enum ShellPhoneLayout {
    /// The room between the end of a tab's content, scrolled as far as it goes, and the top of the bar.
    public static let scrollEndRoom: CGFloat = 16
    /// A bottom inset above this is a keyboard: the home indicator's is 34 points, and the bar a hardware keyboard shows about twice that.
    static let keyboardInset: CGFloat = 120
}

public extension View {
    /// The phone's bar over the bottom of this tab's screen, and room for it at the end of every scroll in the screen.
    ///
    /// The bar floats over the content (on iOS 26 as glass, before as the solid bar), and the room is given explicitly, as content margins of the bar's measured height, the home indicator's inset and `scrollEndRoom`: content margins reach every scroll view in the screen, lists inside a NavigationStack included. The bar used to sit in the bottom safe area inset instead, which a Form or ScrollView inside a tab's NavigationStack did not receive (ShellLayoutTests measured their bottom inset at 46 points, the 40 of the old room and no bar): their last row, scrolled to the end, stayed under the bar. A page short enough to need no scroll hid nothing, so the Stats tab was fine in English and not in Turkish, whose longer lines make the page scroll (Ali, 2026-12-21).
    func shellPhoneBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        modifier(ShellPhoneBar(bar: bar()))
    }
}

private struct ShellBarHeightKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
    /// The height the phone's bar covers at the bottom of a tab's screen; 0 where there is none (the sidebar, the keyboard up).
    var shellBarHeight: CGFloat {
        get { self[ShellBarHeightKey.self] }
        set { self[ShellBarHeightKey.self] = newValue }
    }
}

public extension View {
    /// Something that floats at the bottom of a tab's screen (the undo message), above the phone's bar. The content margins only move what scrolls.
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
    /// The bar's height, as laid out (it grows with the text size).
    @State private var barHeight: CGFloat = 0

    func body(content: Content) -> some View {
        GeometryReader { proxy in
            // The bottom inset is the keyboard's height while it is up. The bar goes then, as the system's stays behind the keyboard, and the scroll's end needs no room for either: the keyboard's height given again as a margin made a focused field scroll off the top, and the bar covered the form.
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
