import SwiftUI
import UIKit

public struct PaletteRGB: Equatable, Hashable, Sendable, CustomStringConvertible {
    public let red: UInt8
    public let green: UInt8
    public let blue: UInt8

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

public enum PaletteDarkValue: Equatable, Sendable {
    case rgb(PaletteRGB)
    case system(PaletteSystemColor)
}

public enum PaletteToken: String, CaseIterable, Sendable {
    case page
    case groupedPage
    case surface
    case card
    case inset
    case control
    case mark

    case accent
    case accentText
    case glow
    case orange
    case done
    case warning
    case danger
    case streak
    case sky
    case amber
    case purple
    case muted
    case onAccent
    case alert
    case caution

    case house
    case houseRaised
    case houseScreen
    case visitor
    case visitorGlow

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
        case .visitor: return .rgb(PaletteRGB(0xFFC056))
        case .visitorGlow: return .rgb(PaletteRGB(0xFF9933))
        }
    }

    public var light: PaletteRGB {
        switch self {
        case .page, .groupedPage: return PaletteRGB(0xE6E2DA)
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
        case .house: return PaletteRGB(0x0B0908)
        case .houseRaised: return PaletteRGB(0x1C1917)
        case .houseScreen: return PaletteRGB(0xF4F3F0)
        case .visitor: return PaletteRGB(0xFFC056)
        case .visitorGlow: return PaletteRGB(0xFF9933)
        }
    }

    public func resolved(with traits: UITraitCollection) -> UIColor {
        guard traits.userInterfaceStyle == .dark else { return light.uiColor }
        switch dark {
        case .rgb(let rgb): return rgb.uiColor
        case .system(let system): return system.uiColor.resolvedColor(with: traits)
        }
    }

    public var uiColor: UIColor {
        let token = self
        return UIColor { token.resolved(with: $0) }
    }

    public var color: Color { Color(uiColor: uiColor) }
}

public struct PaletteText: ShapeStyle {
    public enum Rank: Sendable {
        case secondary
        case tertiary
        case secondaryColor
    }

    public let rank: Rank

    public init(rank: Rank) {
        self.rank = rank
    }

    public static let lightSecondary = PaletteRGB(0x45434A)
    public static let lightTertiary = PaletteRGB(0x55535A)
    public static let darkSecondary = PaletteRGB(0xB5B4BC)
    public static let darkTertiary = PaletteRGB(0x9A99A2)

    public func resolve(in environment: EnvironmentValues) -> Color {
        let dark = environment.colorScheme == .dark
        switch rank {
        case .secondary, .secondaryColor: return Color(uiColor: (dark ? Self.darkSecondary : Self.lightSecondary).uiColor)
        case .tertiary: return Color(uiColor: (dark ? Self.darkTertiary : Self.lightTertiary).uiColor)
        }
    }
}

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
    public static let visitor = PaletteToken.visitor.color
    public static let visitorGlow = PaletteToken.visitorGlow.color
    public static let textSecondary = PaletteText(rank: .secondary)
    public static let textTertiary = PaletteText(rank: .tertiary)
    public static let textSecondaryColor = PaletteText(rank: .secondaryColor)
}
