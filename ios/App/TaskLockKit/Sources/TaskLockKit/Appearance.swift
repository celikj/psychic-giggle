import SwiftUI
import UIKit

/// The app's look (roadmap P3-10): `tl_appearance`, the Settings tab's
/// Appearance row. Native's alone: the web layer never had a light theme.
///
/// Stored as a JSON string, as `tl_shield_theme` and `tl_locale` are:
/// `"system"`, `"light"` or `"dark"`. Lenient the way those are: an absent key
/// (every install before P3-10), `null`, a value that is no JSON, and any
/// value that is not one of the three read as `system`, so the app follows
/// the iPhone's Light or Dark Mode unless the user picked one.
public enum AppearanceChoice: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case system
    case light
    case dark

    /// What an install without a readable choice gets: the system's setting.
    public static let fallback: AppearanceChoice = .system

    public init(from decoder: Decoder) throws {
        let raw = (try? decoder.singleValueContainer().decode(String.self)) ?? ""
        self = AppearanceChoice(rawValue: raw) ?? AppearanceChoice.fallback
    }

    /// The stored text read as a choice; anything unreadable is `fallback`.
    public static func parse(_ text: String?) -> AppearanceChoice {
        StoredJSON.decode(AppearanceChoice.self, text) ?? fallback
    }

    /// The saved choice, or `fallback`.
    public static func read(in store: PersistedStore) -> AppearanceChoice {
        store.value(AppearanceChoice.self, for: .appearance) ?? fallback
    }

    /// Saves the choice. The App target's observer applies it to the window.
    public static func write(_ choice: AppearanceChoice, in store: PersistedStore) throws {
        try store.write(choice, for: .appearance)
    }

    /// For the window (`overrideUserInterfaceStyle`): `.unspecified` follows the system. Every sheet, cover and alert presented in the window inherits it.
    public var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: return .unspecified
        case .light: return .light
        case .dark: return .dark
        }
    }

    /// For SwiftUI (`preferredColorScheme`): nil follows the system.
    public var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}
