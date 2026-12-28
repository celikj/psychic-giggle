import SwiftUI
import UIKit

public enum AppearanceChoice: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case system
    case light
    case dark

    public static let fallback: AppearanceChoice = .system

    public init(from decoder: Decoder) throws {
        let raw = (try? decoder.singleValueContainer().decode(String.self)) ?? ""
        self = AppearanceChoice(rawValue: raw) ?? AppearanceChoice.fallback
    }

    public static func parse(_ text: String?) -> AppearanceChoice {
        StoredJSON.decode(AppearanceChoice.self, text) ?? fallback
    }

    public static func read(in store: PersistedStore) -> AppearanceChoice {
        store.value(AppearanceChoice.self, for: .appearance) ?? fallback
    }

    public static func write(_ choice: AppearanceChoice, in store: PersistedStore) throws {
        try store.write(choice, for: .appearance)
    }

    public var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: return .unspecified
        case .light: return .light
        case .dark: return .dark
        }
    }

    public var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}
