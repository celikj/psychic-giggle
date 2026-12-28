import SwiftUI

public enum AppIcon {
    public static func image(_ name: String) -> Image {
        guard let drawn = drawn[name] else { return Image(systemName: name) }
        return Image(drawn, bundle: .module).symbolRenderingMode(.hierarchical)
    }
}

public extension Label where Title == Text, Icon == Image {
    init(_ title: String, icon: String) {
        self.init { Text(title) } icon: { AppIcon.image(icon) }
    }
}
