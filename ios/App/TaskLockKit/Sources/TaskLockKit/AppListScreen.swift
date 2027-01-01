import SwiftUI

public struct AppListItem: Identifiable {
    public let id: String
    public let icon: AnyView
    public let name: AnyView

    public init(id: String, icon: AnyView, name: AnyView) {
        self.id = id
        self.icon = icon
        self.name = name
    }
}

public struct LockedAppsBuilder {
    public let items: @MainActor () -> [AppListItem]

    public init(items: @escaping @MainActor () -> [AppListItem]) {
        self.items = items
    }
}

private struct LockedAppsKey: EnvironmentKey {
    static let defaultValue: LockedAppsBuilder? = nil
}

public extension EnvironmentValues {
    var lockedApps: LockedAppsBuilder? {
        get { self[LockedAppsKey.self] }
        set { self[LockedAppsKey.self] = newValue }
    }
}

public enum AppListText {
    public static let mainTitle = String(localized: "applist.title", defaultValue: "Locked apps")
    public static let focusTitle = String(localized: "applist.title.focus", defaultValue: "Focus apps")
    public static let add = String(localized: "applist.add", defaultValue: "Add an app or website")
    public static let empty = String(localized: "applist.empty", defaultValue: "Nothing is locked yet.")
    public static let suggested = String(localized: "applist.suggested", defaultValue: "Picked before")
    public static let done = String(localized: "applist.done", defaultValue: "Done")
    public static let cancel = String(localized: "applist.cancel", defaultValue: "Cancel")
    public static let remove = String(localized: "applist.remove", defaultValue: "Remove from the list")
    public static let addsOnly = String(localized: "applist.adds_only", defaultValue: "Strict Mode is active. You can add apps, but the ones already here stay until your locking items are done.")
    public static let addBack = String(localized: "applist.add_back", defaultValue: "Add to the list")
}

public enum AppListRules {
    public static let suggestionLimit = 8
    public static let memoryLimit = 24

    public static func ordered(_ ids: Set<String>, added: [String]) -> [String] {
        let late = added.filter(ids.contains)
        return ids.subtracting(late).sorted() + late
    }

    public static func remembered<App: Hashable>(chosen: [App], before: [App], older: [App]) -> [App] {
        var seen = Set<App>()
        return Array((chosen + before + older).filter { seen.insert($0).inserted }.prefix(memoryLimit))
    }

    public static func suggestions<App: Hashable>(remembered: [App], chosen: Set<App>) -> [App] {
        Array(remembered.filter { !chosen.contains($0) }.prefix(suggestionLimit))
    }

    public static func strip(count: Int, room: Int) -> (shown: Int, more: Int) {
        count <= room ? (count, 0) : (room - 1, count - room + 1)
    }
}

struct FittedAppIcon: View {
    let icon: AnyView
    let size: CGFloat
    @State private var natural: CGFloat = 0

    var body: some View {
        icon
            .fixedSize()
            .background {
                GeometryReader { proxy in
                    let side = max(proxy.size.width, proxy.size.height)
                    Color.clear.onChange(of: side, initial: true) { _, now in natural = now }
                }
            }
            .scaleEffect(natural > 0 ? size / natural : 1)
            .frame(width: size, height: size)
    }
}

struct LockedAppsStrip: View {
    let size: CGFloat
    let room: Int
    @Environment(\.lockedApps) private var lockedApps

    var body: some View {
        if let items = lockedApps?.items(), !items.isEmpty {
            let split = AppListRules.strip(count: items.count, room: room)
            HStack(spacing: 6) {
                ForEach(items.prefix(split.shown)) { item in
                    FittedAppIcon(icon: item.icon, size: size)
                }
                if split.more > 0 {
                    Text(verbatim: "+\(split.more)")
                        .font(.footnote.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Palette.textSecondary)
                }
            }
            .accessibilityHidden(true)
        }
    }
}

public struct AppListScreen<Catalog: View>: View {
    enum Step: Hashable {
        case catalog
    }

    let title: String
    let items: [AppListItem]
    let suggestions: [AppListItem]
    let kept: Set<String>
    let add: @MainActor (String) -> Void
    let remove: @MainActor (String) -> Void
    let cancel: @MainActor () -> Void
    let save: @MainActor () -> Void
    let catalogOpened: @MainActor () -> Void
    let catalog: () -> Catalog

    @State private var path: [Step]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        title: String,
        items: [AppListItem],
        suggestions: [AppListItem],
        kept: Set<String> = [],
        startsInCatalog: Bool,
        add: @escaping @MainActor (String) -> Void,
        remove: @escaping @MainActor (String) -> Void,
        cancel: @escaping @MainActor () -> Void,
        save: @escaping @MainActor () -> Void,
        catalogOpened: @escaping @MainActor () -> Void,
        @ViewBuilder catalog: @escaping () -> Catalog
    ) {
        self.title = title
        self.items = items
        self.suggestions = suggestions
        self.kept = kept
        self.add = add
        self.remove = remove
        self.cancel = cancel
        self.save = save
        self.catalogOpened = catalogOpened
        self.catalog = catalog
        _path = State(initialValue: startsInCatalog ? [.catalog] : [])
    }

    public var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if !kept.isEmpty {
                        BlockerTheme.notice(AppListText.addsOnly, systemImage: "exclamationmark.shield.fill", color: Palette.accentText)
                    }
                    list
                    if !suggestions.isEmpty {
                        suggested
                            .transition(.opacity)
                    }
                }
                .padding(16)
                .readableWidth(nil)
            }
            .background(Palette.groupedPage)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: cancel) { AppIcon.image("xmark") }
                        .accessibilityLabel(AppListText.cancel)
                }
                doneItem
            }
            .navigationDestination(for: Step.self) { _ in
                catalog()
                    .keepsBackSwipeOverSystemView()
                    .navigationTitle(AppListText.add)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { doneItem }
                    .onAppear { catalogOpened() }
            }
        }
        .tint(Palette.accent)
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: items.map(\.id))
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: suggestions.map(\.id))
    }

    private var doneItem: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button(action: save) { AppIcon.image("checkmark").fontWeight(.semibold) }
                .accessibilityLabel(AppListText.done)
        }
    }

    private var list: some View {
        VStack(spacing: 0) {
            NavigationLink(value: Step.catalog) {
                HStack(spacing: 14) {
                    AppIcon.image("plus")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Palette.accentText)
                        .frame(width: 34, height: 34)
                    Text(AppListText.add)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Palette.accentText)
                    Spacer(minLength: 8)
                    AppIcon.image("chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Palette.textTertiary)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 56)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if items.isEmpty {
                Divider().padding(.leading, 62)
                Text(AppListText.empty)
                    .font(.subheadline)
                    .foregroundStyle(Palette.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 56)
            }
            ForEach(items) { item in
                VStack(spacing: 0) {
                    Divider().padding(.leading, 62)
                    HStack(spacing: 14) {
                        FittedAppIcon(icon: item.icon, size: 34)
                            .accessibilityHidden(true)
                        item.name
                            .font(.body)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if !kept.contains(item.id) {
                            removeButton(item)
                        }
                    }
                    .padding(.leading, 14)
                    .padding(.trailing, 7)
                    .frame(minHeight: 56)
                }
                .accessibilityElement(children: .contain)
                .transition(.opacity)
            }
        }
        .background(CardSurface(radius: 20))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func removeButton(_ item: AppListItem) -> some View {
        Button {
            Haptic.light()
            remove(item.id)
        } label: {
            AppIcon.image("xmark")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Palette.textSecondary)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Palette.control))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(AppListText.remove)
    }

    private var suggested: some View {
        VStack(alignment: .leading, spacing: 10) {
            ItemsSectionLabel(text: AppListText.suggested)
                .padding(.leading, 4)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(suggestions) { item in
                        Button {
                            Haptic.light()
                            add(item.id)
                        } label: {
                            FittedAppIcon(icon: item.icon, size: 52)
                                .overlay(alignment: .bottomTrailing) {
                                    AppIcon.image("plus")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(Palette.onAccent)
                                        .frame(width: 22, height: 22)
                                        .background(Circle().fill(Palette.accent))
                                        .offset(x: 5, y: 5)
                                }
                                .padding(5)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(AppListText.addBack)
                        .background {
                            item.name
                                .font(.caption2)
                                .lineLimit(1)
                                .frame(width: 40, height: 20)
                                .clipped()
                                .allowsHitTesting(false)
                                .accessibilitySortPriority(1)
                        }
                        .accessibilityElement(children: .contain)
                        .transition(.opacity)
                    }
                }
            }
        }
    }
}
