import UIKit

/// Color themes for the block screen. The free default is "ember"; the others
/// are a Premium extra (decision D4), which the app gates before writing the
/// theme id into the snapshot.
///
/// Mirrors SHIELD_THEMES in src/lib/shieldThemes.ts (what Settings shows);
/// src/lib/shieldSnapshot.test.ts parses the `ShieldTheme(id: ...)` lines
/// below and fails if the two lists drift. Keep one theme per line.
struct ShieldTheme {
    let id: String
    /// Icon tint and button background.
    let accent: UIColor
    let background: UIColor
    let buttonText: UIColor
    let title: UIColor
    let subtitle: UIColor

    init(id: String, accent: UInt32, background: UInt32, buttonText: UInt32) {
        self.id = id
        self.accent = UIColor(rgb: accent)
        self.background = UIColor(rgb: background)
        self.buttonText = UIColor(rgb: buttonText)
        self.title = .white
        self.subtitle = UIColor.white.withAlphaComponent(0.72)
    }

    static let defaultId = "ember"

    static let all: [ShieldTheme] = [
        ShieldTheme(id: "ember", accent: 0xF86430, background: 0x0A0A0F, buttonText: 0xFFFFFF),
        ShieldTheme(id: "ocean", accent: 0x38BDF8, background: 0x07131F, buttonText: 0x04111C),
        ShieldTheme(id: "forest", accent: 0x4ADE80, background: 0x07140C, buttonText: 0x05140A),
        ShieldTheme(id: "dusk", accent: 0xC4B5FD, background: 0x110C1D, buttonText: 0x140C24),
        ShieldTheme(id: "mono", accent: 0xF4F4F5, background: 0x000000, buttonText: 0x0A0A0A),
    ]

    /// The theme with this id, or the default for nil / unknown ids.
    static func named(_ id: String?) -> ShieldTheme {
        if let id = id, let theme = all.first(where: { $0.id == id }) { return theme }
        return all.first(where: { $0.id == defaultId }) ?? all[0]
    }
}

private extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}
