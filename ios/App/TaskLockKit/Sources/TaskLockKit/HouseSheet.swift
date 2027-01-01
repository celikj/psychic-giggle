import SwiftUI
import UIKit

enum HouseSheetSize {
    static let firstHeight: CGFloat = 420
    static let padWidth: CGFloat = 440
}

struct HouseSheetPage<Content: View>: View {
    let onHeight: @MainActor (CGFloat) -> Void
    let content: Content

    init(onHeight: @escaping @MainActor (CGFloat) -> Void, @ViewBuilder content: () -> Content) {
        self.onHeight = onHeight
        self.content = content()
    }

    var body: some View {
        ZStack {
            Palette.house.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    Capsule()
                        .fill(Palette.houseScreen.opacity(0.3))
                        .frame(width: 36, height: 5)
                        .padding(.top, 8)
                        .accessibilityHidden(true)
                    content
                }
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self) { $0.size.height.rounded(.up) } action: { onHeight($0) }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .tint(Palette.accent)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

struct HouseNoteField: View {
    @Binding var text: String
    let placeholder: String
    @FocusState.Binding var writing: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(placeholder)
                    .foregroundStyle(Palette.houseScreen.opacity(0.55))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 8)
                    .accessibilityHidden(true)
            }
            TextEditor(text: $text)
                .foregroundStyle(Palette.houseScreen)
                .scrollContentBackground(.hidden)
                .focused($writing)
                .accessibilityLabel(placeholder)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .frame(height: 120)
        .background(Palette.houseRaised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

public class HouseSheetHost<Content: View>: UIHostingController<Content> {
    private final class Relay {
        var changed: (@MainActor (CGFloat) -> Void)?
    }

    public private(set) var contentHeight = HouseSheetSize.firstHeight

    init(page: (@escaping @MainActor (CGFloat) -> Void) -> Content) {
        let relay = Relay()
        super.init(rootView: page { relay.changed?($0) })
        relay.changed = { [weak self] in self?.fit($0) }
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = PaletteToken.house.uiColor
        modalPresentationStyle = .formSheet
        preferredContentSize = CGSize(width: HouseSheetSize.padWidth, height: contentHeight)
        guard let sheet = sheetPresentationController else { return }
        sheet.detents = [.custom(identifier: .init("content")) { [weak self] context in
            min(self?.contentHeight ?? HouseSheetSize.firstHeight, context.maximumDetentValue)
        }]
        sheet.prefersGrabberVisible = false
        sheet.preferredCornerRadius = 28
        sheet.prefersEdgeAttachedInCompactHeight = true
        sheet.widthFollowsPreferredContentSizeWhenEdgeAttached = true
    }

    public required init?(coder: NSCoder) {
        return nil
    }

    private func fit(_ height: CGFloat) {
        guard height > 0, height != contentHeight else { return }
        contentHeight = height
        preferredContentSize = CGSize(width: HouseSheetSize.padWidth, height: height)
        guard let sheet = sheetPresentationController else { return }
        guard viewIfLoaded?.window != nil, !UIAccessibility.isReduceMotionEnabled else {
            sheet.invalidateDetents()
            return
        }
        sheet.animateChanges { sheet.invalidateDetents() }
    }
}
