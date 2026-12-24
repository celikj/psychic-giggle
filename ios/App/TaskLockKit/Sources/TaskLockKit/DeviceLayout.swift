import SwiftUI
import UIKit

// iPad and Mac. On an iPad in full screen or a large split the shell swaps the
// bottom tab bar for a sidebar (`ShellSplitView`) and the list screens take
// more of the width (`readableWidth`). A compact width (every iPhone, an iPad
// in Slide Over or a narrow split) keeps the phone layout exactly. On a Mac
// ("Designed for iPad") Screen Time cannot block apps, so the Blocker tab and
// the onboarding's setup step say so (`MacNoticeCard`) instead of asking for
// an access that can only fail. On an iPad the To-Dos tab shows, once, that
// the app runs on the iPhone too (`IPadTipCard`, `IPadTip`).
//
// In the kit so the screenshot tests can draw it; the App target decides
// when it shows.

// MARK: - The device

/// Which kind of device the app runs on.
public enum DeviceKind {
    /// The iPad app running on a Mac with Apple silicon. Screen Time's blocking does not work there.
    public static var isMac: Bool { ProcessInfo.processInfo.isiOSAppOnMac }

    /// An iPad, and not the iPad app on a Mac (which reports the iPad idiom too).
    @MainActor
    public static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad && !isMac }

    /// Whether a window of this size class gets the wide layout: a regular width on the iPad idiom (an iPad, or the iPad app on a Mac). An iPhone in landscape can read regular too, and keeps its phone layout.
    @MainActor
    public static func usesWideLayout(_ sizeClass: UserInterfaceSizeClass?) -> Bool {
        sizeClass == .regular && UIDevice.current.userInterfaceIdiom == .pad
    }
}

// MARK: - Content width

private struct WideLayoutKey: EnvironmentKey {
    static let defaultValue = false
}

public extension EnvironmentValues {
    /// True under the shell's wide layout (`DeviceKind.usesWideLayout`): the list screens may use more of the width. False everywhere else, which is the phone layout.
    var wideLayout: Bool {
        get { self[WideLayoutKey.self] }
        set { self[WideLayoutKey.self] = newValue }
    }
}

/// How wide a screen's column may grow.
public enum ContentWidth {
    /// The wide layout's cap: two thirds of a 13-inch iPad in landscape, so rows stay readable beside the sidebar.
    public static let wide: CGFloat = 820
    /// A full-screen cover's column on an iPad (the onboarding, the paywall): a form, so narrower.
    public static let cover: CGFloat = 640
}

private struct ReadableWidth: ViewModifier {
    let compact: CGFloat?
    let alignment: Alignment
    @Environment(\.wideLayout) private var wide

    func body(content: Content) -> some View {
        if wide {
            content
                .frame(maxWidth: ContentWidth.wide, alignment: alignment)
                .frame(maxWidth: .infinity)
        } else if let compact {
            content
                .frame(maxWidth: compact, alignment: alignment)
                .frame(maxWidth: .infinity)
        } else {
            content
        }
    }
}

private struct PadColumn: ViewModifier {
    let width: CGFloat

    func body(content: Content) -> some View {
        if UIDevice.current.userInterfaceIdiom == .pad {
            content
                .frame(maxWidth: width)
                .frame(maxWidth: .infinity)
        } else {
            content
        }
    }
}

public extension View {
    /// On the iPad idiom (an iPad, or the iPad app on a Mac), caps a full-screen cover's column at `width`, centred. Nothing changes on an iPhone.
    func padColumn(_ width: CGFloat = ContentWidth.cover) -> some View {
        modifier(PadColumn(width: width))
    }

    /// Caps the column at `compact` in the phone layout (nil: no cap, as before) and at `ContentWidth.wide` in the wide one, centred.
    func readableWidth(_ compact: CGFloat?, alignment: Alignment = .center) -> some View {
        modifier(ReadableWidth(compact: compact, alignment: alignment))
    }
}

// MARK: - The sidebar

/// The shell's wide layout: the five tabs in a sidebar, the tab's screen beside it. The same selection as the bottom bar (`select` is the bar's `ShellModel.navigate`), the same icons, and the Blocker's badge as a count on its row.
public struct ShellSplitView<Detail: View>: View {
    let selection: ShellTab
    let select: @MainActor (ShellTab) -> Void
    let title: String
    let label: (ShellTab) -> String
    let symbol: (ShellTab) -> String
    let tint: (ShellTab) -> Color
    let badge: (ShellTab) -> Int
    let accessibilityLabel: (ShellTab) -> String
    let detail: () -> Detail

    /// - Parameters:
    ///   - title: The sidebar's title (the app's display name).
    ///   - tint: A row's icon colour.
    ///   - badge: A row's count; 0 shows none.
    ///   - accessibilityLabel: What VoiceOver reads for a row (the bar's label, with its badge).
    public init(
        selection: ShellTab,
        select: @escaping @MainActor (ShellTab) -> Void,
        title: String,
        label: @escaping (ShellTab) -> String,
        symbol: @escaping (ShellTab) -> String,
        tint: @escaping (ShellTab) -> Color,
        badge: @escaping (ShellTab) -> Int,
        accessibilityLabel: @escaping (ShellTab) -> String,
        @ViewBuilder detail: @escaping () -> Detail
    ) {
        self.selection = selection
        self.select = select
        self.title = title
        self.label = label
        self.symbol = symbol
        self.tint = tint
        self.badge = badge
        self.accessibilityLabel = accessibilityLabel
        self.detail = detail
    }

    public var body: some View {
        // Both columns always: the sidebar is the app's navigation, as the bar is on a phone, so it is never folded away (no toggle, in portrait too).
        NavigationSplitView(columnVisibility: .constant(.all)) {
            List(selection: Binding<ShellTab?>(get: { selection }, set: { tab in if let tab { select(tab) } })) {
                ForEach(ShellTab.allCases) { tab in
                    Label(label(tab), systemImage: symbol(tab))
                        .badge(badge(tab))
                        .listItemTint(tint(tab))
                        .tag(tab)
                        .accessibilityLabel(accessibilityLabel(tab))
                }
            }
            .navigationTitle(title)
            .toolbar(removing: .sidebarToggle)
            .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 320)
        } detail: {
            // Today's lists draw their own headers, so the column's empty bar is hidden there. Not for the other tabs (P3-19): each has its own navigation stack inside, with the title and the back buttons of its pages, and hiding the bar from out here would hide those too.
            detail()
                .toolbar(selection == .today ? .hidden : .automatic, for: .navigationBar)
        }
        .navigationSplitViewStyle(.balanced)
        .tint(Palette.accent)
    }
}

// MARK: - Copy

/// The Mac notice's and the iPad tip's copy, by catalog key.
public enum DeviceText {
    public static let macTitle = String(localized: "device.mac_notice.title", defaultValue: "Blocking works on iPhone and iPad")
    public static let macBody = String(localized: "device.mac_notice.body", defaultValue: "Mac can't block apps with Screen Time. Keep your lists here, and blocking runs on your iPhone.")
    public static let padTipTitle = String(localized: "device.ipad_tip.title", defaultValue: "Use it on your iPhone too")
    public static let padTipBody = String(localized: "device.ipad_tip.body", defaultValue: "Sign in with the same Apple ID and Premium works there as well. Each device blocks its own apps.")
    public static let dismiss = String(localized: "device.ipad_tip.dismiss", defaultValue: "Dismiss")
}

// MARK: - Once per session

/// Events sent at most once per app session (a process), whatever the screen that sends them: `mac_notice_viewed`.
@MainActor
public final class SessionOnce {
    public static let shared = SessionOnce()
    private var sent: Set<TelemetryEvent> = []

    public init() {}

    /// Sends the event unless this session already did. Answers whether it was sent.
    @discardableResult
    public func track(_ event: TelemetryEvent, _ props: [String: TelemetryProp?] = [:], with telemetry: Telemetry) -> Bool {
        guard !sent.contains(event) else { return false }
        sent.insert(event)
        telemetry.track(event, props)
        return true
    }
}

// MARK: - The Mac notice

/// "Blocking works on iPhone and iPad": on a Mac, where the Blocker tab and the onboarding's setup step would otherwise ask for Screen Time access that cannot be given. `appeared` runs when it shows: the screen sends `mac_notice_viewed` through `SessionOnce`, with where it showed.
public struct MacNoticeCard: View {
    let appeared: @MainActor () -> Void

    public init(appeared: @escaping @MainActor () -> Void = {}) {
        self.appeared = appeared
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "iphone")
                .font(.title3)
                .foregroundStyle(Palette.accent)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 10).fill(Palette.accent.opacity(0.15)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(DeviceText.macTitle)
                    .font(.subheadline.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(DeviceText.macBody)
                    .font(.footnote)
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.card))
        .accessibilityElement(children: .combine)
        .onAppear { appeared() }
    }
}

// MARK: - The iPad tip

/// `tl_ipad_tip_dismissed`: whether the iPad tip was closed on this install. Native's alone; only JSON `true` counts, so an absent, `false` or unreadable value shows the tip.
public enum IPadTip {
    /// The text written.
    public static let written = "true"

    public static func isDismissed(in store: PersistedStore) -> Bool {
        store.value(Bool.self, for: .ipadTipDismissed) == true
    }

    /// The tip was closed: stored, then `ipad_tip_dismissed`. A store that refuses the write still sends the event; the tip then shows again at the next launch.
    @MainActor
    public static func dismiss(in store: PersistedStore, telemetry: Telemetry) {
        try? store.write(true, for: .ipadTipDismissed)
        telemetry.track(.ipadTipDismissed)
    }
}

/// "Use it on your iPhone too": a card with a close button, shown on an iPad until it is closed once.
public struct IPadTipCard: View {
    let dismiss: @MainActor () -> Void

    public init(dismiss: @escaping @MainActor () -> Void) {
        self.dismiss = dismiss
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "iphone.and.arrow.forward")
                .font(.title3)
                .foregroundStyle(Palette.accent)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 10).fill(Palette.accent.opacity(0.15)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(DeviceText.padTipTitle)
                    .font(.subheadline.weight(.semibold))
                Text(DeviceText.padTipBody)
                    .font(.footnote)
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            Button(action: dismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.textSecondary)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(DeviceText.dismiss)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.card))
    }
}
