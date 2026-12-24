import SwiftUI

/// The app's icon set: Phosphor Icons (MIT, `Resources/Phosphor-LICENSE.txt`) as symbol images of the kit, in one drawing style. Outline icons have a pale second layer; filled ones are solid. The code keeps naming an icon by its SF Symbols name, and a name the set does not draw (chevrons, crosses, checks) stays the SF Symbol.
///
/// They size with the font and take the tint as SF Symbols do. They have one weight, so a font's weight does not change them. The set is written by scripts/build-icons.mjs.
public enum AppIcon {
    public static func image(_ name: String) -> Image {
        guard let drawn = drawn[name] else { return Image(systemName: name) }
        return Image(drawn, bundle: .module).symbolRenderingMode(.hierarchical)
    }
}

public extension Label where Title == Text, Icon == Image {
    /// A label with an icon of the app's set (`AppIcon`).
    init(_ title: String, icon: String) {
        self.init { Text(title) } icon: { AppIcon.image(icon) }
    }
}
