import SwiftUI
import UIKit

// The app's one palette (roadmap P3-10). Until P3-10 the app was dark only
// (`UIUserInterfaceStyle` = `Dark` in Info.plist) and every screen kept its
// own copy of the web layer's colours; now each colour is one token here,
// with a dark and a light value, and the screens' theme enums only name
// tokens.
//
// Dark: exactly what the screens drew before P3-10, so dark mode is
// unchanged. A brand or status colour's dark value is the web palette's
// literal; a neutral's dark value is the system colour the screen used
// (`Color(.secondarySystemGroupedBackground)` and so on), resolved with the
// same traits, so elevation and Increase Contrast still apply in dark.
//
// Light: designed for P3-10, its contrast raised in P3-26. A warm stone page
// (`#E6E2DA`) under white cards: the off-white it had until P3-26 (`#F4F3F0`)
// was 1.1:1 against a card, so a tab read as one pale sheet. The brand orange
// deepened to `#CC400B` for fills, icons and tints, and the status colours
// taken darker, so each keeps its hue on the darker page. An empty mark (a day
// with nothing done, a bar's track) is `mark`, a control's fill `control`: the
// system's translucent fills all but vanished on white.
// Every token that colours text passes WCAG AA (4.5:1) on both the light
// page and a light card; where the accent is small text (Undo, See Premium,
// today's labels, the Premium tags) it is `accentText`, `#A03608`. White on
// any accent or status fill reads better in light than it does in dark.
//
// `PaletteTests` (in `TaskLockKitTests.swift`) holds the dark values to the
// literals they replaced and the light values to this file.
//
// The house (P3-22) is the first run's own three tokens: `house`, `houseRaised`
// and `houseScreen`, the same in dark and light. The first run takes the
// category's standard skeleton in the atmosphere of a dark cinema (the
// direction brief under `.impeccable/surfaces/`): the near-black ground, the
// warm off-white of its text and its one button, and the brand orange of the
// accent for the light. Its screens name these tokens and the accent, glow
// and done tokens; they hold no literal of their own.

/// An sRGB colour, 8 bits a channel.
public struct PaletteRGB: Equatable, Hashable, Sendable, CustomStringConvertible {
    public let red: UInt8
    public let green: UInt8
    public let blue: UInt8

    /// `0xRRGGBB`.
    public init(_ hex: UInt32) {
        red = UInt8((hex >> 16) & 0xFF)
        green = UInt8((hex >> 8) & 0xFF)
        blue = UInt8(hex & 0xFF)
    }

    public var uiColor: UIColor {
        UIColor(red: CGFloat(red) / 255, green: CGFloat(green) / 255, blue: CGFloat(blue) / 255, alpha: 1)
    }

    public var description: String { String(format: "#%02X%02X%02X", red, green, blue) }
}

/// The system colours the screens drew their neutrals with before P3-10.
public enum PaletteSystemColor: String, CaseIterable, Sendable {
    case systemBackground
    case systemGroupedBackground
    case secondarySystemBackground
    case secondarySystemGroupedBackground
    case tertiarySystemBackground
    case tertiarySystemFill
    case systemRed
    case systemOrange

    public var uiColor: UIColor {
        switch self {
        case .systemBackground: return .systemBackground
        case .systemGroupedBackground: return .systemGroupedBackground
        case .secondarySystemBackground: return .secondarySystemBackground
        case .secondarySystemGroupedBackground: return .secondarySystemGroupedBackground
        case .tertiarySystemBackground: return .tertiarySystemBackground
        case .tertiarySystemFill: return .tertiarySystemFill
        case .systemRed: return .systemRed
        case .systemOrange: return .systemOrange
        }
    }
}

/// Where a token's dark value comes from.
public enum PaletteDarkValue: Equatable, Sendable {
    /// A fixed colour: the web palette's literal.
    case rgb(PaletteRGB)
    /// The system colour the screen used, resolved with the view's own traits.
    case system(PaletteSystemColor)
}

/// Every colour of the palette.
public enum PaletteToken: String, CaseIterable, Sendable {
    // Neutrals
    /// A screen's background (was `systemBackground`).
    case page
    /// A grouped screen's background: Settings, Blocker (was `systemGroupedBackground`).
    case groupedPage
    /// A card on a modal screen: the paywall, the weekly report, onboarding (was `secondarySystemBackground`).
    case surface
    /// A card on a tab (was `secondarySystemGroupedBackground`).
    case card
    /// A field inside a surface (was `tertiarySystemBackground`).
    case inset
    /// A control's fill: a chip, a field, a quiet button (was `tertiarySystemFill`).
    case control
    /// An empty mark: a day with nothing done, a bar's track, a switch that is off (was `tertiarySystemFill`).
    case mark

    // Brand and status
    /// `#FF6B35`, the brand orange.
    case accent
    /// The accent as small text: the brand orange in dark, a deeper orange in light.
    case accentText
    /// `#FF9933`: the paywall's badge gradient end.
    case glow
    /// `#F97316` (`orange-500`): the upgrade card's gradient end.
    case orange
    /// `#34D399`: done, unlocked, the barcode.
    case done
    /// `#F59E0B`: overdue, the medium priority.
    case warning
    /// `#EF4444`: locking, the high priority, errors.
    case danger
    /// `#FB923C`: a streak.
    case streak
    /// `#38BDF8`: time, a streak freeze, the backup.
    case sky
    /// `#FBBF24`: the emergency pass, the best weekday.
    case amber
    /// `#A855F7`: focus.
    case purple
    /// `#6B7280`: the low priority.
    case muted
    /// White: text and glyphs on an accent or status fill, in both modes.
    case onAccent
    /// An error line, a destructive row (was the system red).
    case alert
    /// A caution tag (was the system orange).
    case caution

    // The first run's house (P3-22)
    /// `#0B0908`: the first run's ground, a near-black with a little warmth. The same value in both appearances: the first run is dark whatever the Appearance setting says (Ali's choice of 2026-12-20), and its cover is shown in the dark style.
    case house
    /// `#1C1917`: a row or a field on the house ground.
    case houseRaised
    /// `#F4F3F0`: the screen: text on the house, and the one button of each of its screens. A warm off-white.
    case houseScreen

    public var dark: PaletteDarkValue {
        switch self {
        case .page: return .system(.systemBackground)
        case .groupedPage: return .system(.systemGroupedBackground)
        case .surface: return .system(.secondarySystemBackground)
        case .card: return .system(.secondarySystemGroupedBackground)
        case .inset: return .system(.tertiarySystemBackground)
        case .control, .mark: return .system(.tertiarySystemFill)
        case .accent, .accentText: return .rgb(PaletteRGB(0xFF6B35))
        case .glow: return .rgb(PaletteRGB(0xFF9933))
        case .orange: return .rgb(PaletteRGB(0xF97316))
        case .done: return .rgb(PaletteRGB(0x34D399))
        case .warning: return .rgb(PaletteRGB(0xF59E0B))
        case .danger: return .rgb(PaletteRGB(0xEF4444))
        case .streak: return .rgb(PaletteRGB(0xFB923C))
        case .sky: return .rgb(PaletteRGB(0x38BDF8))
        case .amber: return .rgb(PaletteRGB(0xFBBF24))
        case .purple: return .rgb(PaletteRGB(0xA855F7))
        case .muted: return .rgb(PaletteRGB(0x6B7280))
        case .onAccent: return .rgb(PaletteRGB(0xFFFFFF))
        case .alert: return .system(.systemRed)
        case .caution: return .system(.systemOrange)
        case .house: return .rgb(PaletteRGB(0x0B0908))
        case .houseRaised: return .rgb(PaletteRGB(0x1C1917))
        case .houseScreen: return .rgb(PaletteRGB(0xF4F3F0))
        }
    }

    public var light: PaletteRGB {
        switch self {
        case .page, .groupedPage: return PaletteRGB(0xE6E2DA)
        // A box inside a page or a card (the paywall's reminder question): a shade darker than the page, so it keeps an edge on both, with the secondary and tertiary text still at AA on it.
        case .inset: return PaletteRGB(0xDED9CF)
        case .control: return PaletteRGB(0xEAE6DF)
        case .mark: return PaletteRGB(0xCFC8BC)
        case .surface, .card: return PaletteRGB(0xFFFFFF)
        case .accent: return PaletteRGB(0xCC400B)
        case .accentText: return PaletteRGB(0xA03608)
        case .glow: return PaletteRGB(0xEA580C)
        case .orange: return PaletteRGB(0xEA580C)
        case .done: return PaletteRGB(0x046C4E)
        case .warning: return PaletteRGB(0x92400E)
        case .danger, .alert: return PaletteRGB(0xB91C1C)
        case .streak: return PaletteRGB(0x9A3412)
        case .sky: return PaletteRGB(0x075985)
        case .amber, .caution: return PaletteRGB(0x92400E)
        case .purple: return PaletteRGB(0x7E22CE)
        case .muted: return PaletteRGB(0x4B5160)
        case .onAccent: return PaletteRGB(0xFFFFFF)
        // The house is dark in both appearances: the same values as in dark.
        case .house: return PaletteRGB(0x0B0908)
        case .houseRaised: return PaletteRGB(0x1C1917)
        case .houseScreen: return PaletteRGB(0xF4F3F0)
        }
    }

    /// The colour for these traits: the dark value in dark, the light value otherwise.
    public func resolved(with traits: UITraitCollection) -> UIColor {
        guard traits.userInterfaceStyle == .dark else { return light.uiColor }
        switch dark {
        case .rgb(let rgb): return rgb.uiColor
        case .system(let system): return system.uiColor.resolvedColor(with: traits)
        }
    }

    /// A dynamic colour, for UIKit.
    public var uiColor: UIColor {
        let token = self
        return UIColor { token.resolved(with: $0) }
    }

    /// A dynamic colour, for SwiftUI.
    public var color: Color { Color(uiColor: uiColor) }
}

/// Text of the second and third rank: the hierarchical `.secondary` and
/// `.tertiary` in dark, exactly as the screens drew them before P3-10, and
/// colours that pass WCAG AA in light, where the system's secondary grey on
/// white does not (about 3.5:1): `#45434A` (7.5:1 on the light page) and, for
/// what the screens already de-emphasised, `#55535A` (5.9:1). `secondaryColor` is
/// for the places that drew `Color.secondary` (a colour, not the
/// hierarchical style): that in dark, `#45434A` in light.
public struct PaletteText: ShapeStyle {
    public enum Rank: Sendable {
        case secondary
        case tertiary
        /// Was `Color.secondary`.
        case secondaryColor
    }

    public let rank: Rank

    public init(rank: Rank) {
        self.rank = rank
    }

    public static let lightSecondary = PaletteRGB(0x45434A)
    public static let lightTertiary = PaletteRGB(0x55535A)

    public func resolve(in environment: EnvironmentValues) -> AnyShapeStyle {
        switch (environment.colorScheme, rank) {
        case (.dark, .secondary): return AnyShapeStyle(HierarchicalShapeStyle.secondary)
        case (.dark, .tertiary): return AnyShapeStyle(HierarchicalShapeStyle.tertiary)
        case (.dark, .secondaryColor): return AnyShapeStyle(Color.secondary)
        case (_, .secondary), (_, .secondaryColor): return AnyShapeStyle(Color(uiColor: Self.lightSecondary.uiColor))
        case (_, .tertiary): return AnyShapeStyle(Color(uiColor: Self.lightTertiary.uiColor))
        }
    }
}

/// The palette by name, for the screens: `Palette.card`, `Palette.accent`, `Palette.textSecondary`.
public enum Palette {
    public static let page = PaletteToken.page.color
    public static let groupedPage = PaletteToken.groupedPage.color
    public static let surface = PaletteToken.surface.color
    public static let card = PaletteToken.card.color
    public static let inset = PaletteToken.inset.color
    public static let control = PaletteToken.control.color
    public static let mark = PaletteToken.mark.color
    public static let accent = PaletteToken.accent.color
    public static let accentText = PaletteToken.accentText.color
    public static let glow = PaletteToken.glow.color
    public static let orange = PaletteToken.orange.color
    public static let done = PaletteToken.done.color
    public static let warning = PaletteToken.warning.color
    public static let danger = PaletteToken.danger.color
    public static let streak = PaletteToken.streak.color
    public static let sky = PaletteToken.sky.color
    public static let amber = PaletteToken.amber.color
    public static let purple = PaletteToken.purple.color
    public static let muted = PaletteToken.muted.color
    public static let onAccent = PaletteToken.onAccent.color
    public static let alert = PaletteToken.alert.color
    public static let caution = PaletteToken.caution.color
    public static let house = PaletteToken.house.color
    public static let houseRaised = PaletteToken.houseRaised.color
    public static let houseScreen = PaletteToken.houseScreen.color
    public static let textSecondary = PaletteText(rank: .secondary)
    public static let textTertiary = PaletteText(rank: .tertiary)
    public static let textSecondaryColor = PaletteText(rank: .secondaryColor)
}
