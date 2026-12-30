import SwiftUI
import UIKit

public enum DeviceKind {
    public static var isMac: Bool { ProcessInfo.processInfo.isiOSAppOnMac }

    @MainActor
    public static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad && !isMac }

    @MainActor
    public static func usesWideLayout(_ sizeClass: UserInterfaceSizeClass?) -> Bool {
        sizeClass == .regular && UIDevice.current.userInterfaceIdiom == .pad
    }
}

private struct WideLayoutKey: EnvironmentKey {
    static let defaultValue = false
}

public extension EnvironmentValues {
    var wideLayout: Bool {
        get { self[WideLayoutKey.self] }
        set { self[WideLayoutKey.self] = newValue }
    }
}

private struct TabVisibleKey: EnvironmentKey {
    static let defaultValue = true
}

public extension EnvironmentValues {
    var tabVisible: Bool {
        get { self[TabVisibleKey.self] }
        set { self[TabVisibleKey.self] = newValue }
    }
}

public enum ContentWidth {
    public static let wide: CGFloat = 820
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
    func padColumn(_ width: CGFloat = ContentWidth.cover) -> some View {
        modifier(PadColumn(width: width))
    }

    func readableWidth(_ compact: CGFloat?, alignment: Alignment = .center) -> some View {
        modifier(ReadableWidth(compact: compact, alignment: alignment))
    }
}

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
        NavigationSplitView(columnVisibility: .constant(.all)) {
            List(selection: Binding<ShellTab?>(get: { selection }, set: { tab in if let tab { select(tab) } })) {
                ForEach(ShellTab.allCases) { tab in
                    Label(label(tab), icon: symbol(tab))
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
            detail()
                .toolbar(selection == .today ? .hidden : .automatic, for: .navigationBar)
        }
        .navigationSplitViewStyle(.balanced)
        .tint(Palette.accent)
    }
}

public enum DeviceText {
    public static let macTitle = String(localized: "device.mac_notice.title", defaultValue: "Blocking works on iPhone and iPad")
    public static let macBody = String(localized: "device.mac_notice.body", defaultValue: "Mac can't block apps with Screen Time. Keep your lists here, and blocking runs on your iPhone.")
    public static let padTipTitle = String(localized: "device.ipad_tip.title", defaultValue: "Use it on your iPhone too")
    public static let padTipBody = String(localized: "device.ipad_tip.body", defaultValue: "Sign in with the same Apple ID and Premium works there as well. Each device blocks its own apps.")
    public static let dismiss = String(localized: "device.ipad_tip.dismiss", defaultValue: "Dismiss")
}

@MainActor
public final class SessionOnce {
    public static let shared = SessionOnce()
    private var sent: Set<TelemetryEvent> = []

    public init() {}

    @discardableResult
    public func track(_ event: TelemetryEvent, _ props: [String: TelemetryProp?] = [:], with telemetry: Telemetry) -> Bool {
        guard !sent.contains(event) else { return false }
        sent.insert(event)
        telemetry.track(event, props)
        return true
    }
}

public struct MacNoticeCard: View {
    let appeared: @MainActor () -> Void

    public init(appeared: @escaping @MainActor () -> Void = {}) {
        self.appeared = appeared
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 12) {
            AppIcon.image("iphone")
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
        .background(CardSurface(radius: 12))
        .accessibilityElement(children: .combine)
        .onAppear { appeared() }
    }
}

public enum IPadTip {
    public static let written = "true"

    public static func isDismissed(in store: PersistedStore) -> Bool {
        store.value(Bool.self, for: .ipadTipDismissed) == true
    }

    @MainActor
    public static func dismiss(in store: PersistedStore, telemetry: Telemetry) {
        try? store.write(true, for: .ipadTipDismissed)
        telemetry.track(.ipadTipDismissed)
    }
}

public struct IPadTipCard: View {
    let dismiss: @MainActor () -> Void

    public init(dismiss: @escaping @MainActor () -> Void) {
        self.dismiss = dismiss
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 12) {
            AppIcon.image("iphone.and.arrow.forward")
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
                AppIcon.image("xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.textSecondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                    .padding(-6)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(DeviceText.dismiss)
        }
        .padding(14)
        .background(CardSurface(radius: 12))
    }
}
