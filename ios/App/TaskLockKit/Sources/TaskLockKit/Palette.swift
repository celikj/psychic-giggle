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
    case lock
    case lockText
    case peek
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

    public var dark: PaletteRGB {
        switch self {
        case .page, .groupedPage: return PaletteRGB(0x12100F)
        case .surface, .card: return PaletteRGB(0x211D1C)
        case .inset, .control: return PaletteRGB(0x2E2827)
        case .mark: return PaletteRGB(0x3A3332)
        case .accent, .accentText: return PaletteRGB(0xFF6B7D)
        case .lock: return PaletteRGB(0xD4213D)
        case .lockText: return PaletteRGB(0xFFB3BC)
        case .peek: return PaletteRGB(0xE5304C)
        case .orange: return PaletteRGB(0xF97316)
        case .done: return PaletteRGB(0x34D399)
        case .warning: return PaletteRGB(0xF59E0B)
        case .danger: return PaletteRGB(0xEF4444)
        case .streak: return PaletteRGB(0xFB923C)
        case .sky: return PaletteRGB(0x38BDF8)
        case .amber, .alert, .caution: return PaletteRGB(0xFBBF24)
        case .purple: return PaletteRGB(0xA855F7)
        case .muted: return PaletteRGB(0x6B7280)
        case .onAccent: return PaletteRGB(0x1E0A11)
        case .house: return PaletteRGB(0x12100F)
        case .houseRaised: return PaletteRGB(0x211D1C)
        case .houseScreen: return PaletteRGB(0xFBF1E8)
        case .visitor: return PaletteRGB(0xFFD27A)
        case .visitorGlow: return PaletteRGB(0xF59A4A)
        }
    }

    public var light: PaletteRGB {
        switch self {
        case .page, .groupedPage: return PaletteRGB(0xE8E5E3)
        case .inset: return PaletteRGB(0xDFDAD7)
        case .control: return PaletteRGB(0xEFEDEB)
        case .mark: return PaletteRGB(0xCAC4C1)
        case .surface, .card, .lockText: return PaletteRGB(0xFFFFFF)
        case .accent, .lock, .peek: return PaletteRGB(0xD4213D)
        case .accentText: return PaletteRGB(0xB3152F)
        case .orange: return PaletteRGB(0xEA580C)
        case .done: return PaletteRGB(0x046C4E)
        case .warning, .amber, .alert, .caution: return PaletteRGB(0x92400E)
        case .danger: return PaletteRGB(0xB91C1C)
        case .streak: return PaletteRGB(0x9A3412)
        case .sky: return PaletteRGB(0x075985)
        case .purple: return PaletteRGB(0x7E22CE)
        case .muted: return PaletteRGB(0x4B5160)
        case .onAccent: return PaletteRGB(0xFFFFFF)
        case .house, .houseRaised, .houseScreen, .visitor, .visitorGlow: return dark
        }
    }

    public func resolved(with traits: UITraitCollection) -> UIColor {
        (traits.userInterfaceStyle == .dark ? dark : light).uiColor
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

    public static let lightSecondary = PaletteRGB(0x5E5355)
    public static let lightTertiary = PaletteRGB(0x675B5E)
    public static let darkSecondary = PaletteRGB(0xBDB0AB)
    public static let darkTertiary = PaletteRGB(0xA3968F)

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
    public static let lock = PaletteToken.lock.color
    public static let lockText = PaletteToken.lockText.color
    public static let peek = PaletteToken.peek.color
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
