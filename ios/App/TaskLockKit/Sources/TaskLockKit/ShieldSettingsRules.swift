import Foundation

// The block screen's settings (roadmap P3-06): the gate of
// `src/lib/shieldThemes.ts` the kit lacked (`shieldThemeById`,
// `isPremiumShieldTheme`, `canUseShieldTheme`, `canSetShieldMessage`), the
// saved choices as `useShieldSettings` reads them, and the two writers
// (`setTheme`, `setMessage`) with their event. The message's normalisation,
// the Premium rule and the effective style are `ShieldSnapshotBuilder`'s
// already. `ShieldCoordinator` (App target) observes both keys and rebuilds
// the block screen's snapshot when either changes, so the screen needs no
// second path to the shield.
//
// `src/lib/__fixtures__/settings.json` (`themes`) is generated from the
// TypeScript, and `StoredValueLeniencyTests` holds this port to it.

public enum ShieldSettingsRules {
    /// A theme as Settings shows it. The colors are the web layer's (`SHIELD_THEMES`), which the ShieldConfig extension has its own copy of in ios/App/ShieldConfig/ShieldTheme.swift; the snapshot only ever carries the id.
    public struct Theme: Equatable, Identifiable {
        public let id: String
        /// Icon tint and button background, `#RRGGBB`.
        public let accent: String
        /// The block screen's background.
        public let background: String
        /// The button label; dark on light accents so it stays readable.
        public let buttonText: String

        public init(id: String, accent: String, background: String, buttonText: String) {
            self.id = id
            self.accent = accent
            self.background = background
            self.buttonText = buttonText
        }
    }

    /// `SHIELD_THEMES`, in their order. The names are the catalog's (`SettingsText`).
    public static let themes: [Theme] = [
        Theme(id: "ember", accent: "#F86430", background: "#0A0A0F", buttonText: "#FFFFFF"),
        Theme(id: "ocean", accent: "#38BDF8", background: "#07131F", buttonText: "#04111C"),
        Theme(id: "forest", accent: "#4ADE80", background: "#07140C", buttonText: "#05140A"),
        Theme(id: "dusk", accent: "#C4B5FD", background: "#110C1D", buttonText: "#140C24"),
        Theme(id: "mono", accent: "#F4F4F5", background: "#000000", buttonText: "#0A0A0A"),
    ]

    /// `DEFAULT_SHIELD_THEME_ID`.
    public static var defaultThemeId: String { ShieldSnapshotBuilder.defaultThemeId }

    /// `SHIELD_MESSAGE_MAX`: the longest custom shield message, in characters.
    public static var messageMax: Int { ShieldSnapshotBuilder.messageMax }

    /// `shieldThemeById`: nil for an id that is not one of the themes (the web layer answers the default theme for any id; the screen asks first).
    public static func theme(id: String) -> Theme? {
        themes.first { $0.id == id }
    }

    /// `isPremiumShieldTheme`: every theme but the default is a Premium extra. Unknown ids count as Premium (never free by accident).
    public static func isPremiumTheme(_ id: String) -> Bool {
        id != ShieldSnapshotBuilder.defaultThemeId
    }

    /// `canUseShieldTheme`: a theme the app has, and Premium for one of the Premium ones.
    public static func canUseTheme(_ id: String, isPremium: Bool) -> Bool {
        theme(id: id) != nil && (!isPremiumTheme(id) || ShieldSnapshotBuilder.hasPremiumExtras(isPremium: isPremium))
    }

    /// `canSetShieldMessage`.
    public static func canSetMessage(isPremium: Bool) -> Bool {
        ShieldSnapshotBuilder.hasPremiumExtras(isPremium: isPremium)
    }

    // MARK: The saved choices

    /// `ShieldPrefs`: the user's saved choices.
    public struct Prefs: Equatable {
        public var theme: String
        public var message: String

        public init(theme: String, message: String) {
            self.theme = theme
            self.message = message
        }
    }

    /// `DEFAULT_SHIELD_PREFS`.
    public static let defaultPrefs = Prefs(theme: ShieldSnapshotBuilder.defaultThemeId, message: "")

    /// The keys this type writes.
    public static let writtenKeys: [StoredKey] = [.shieldTheme, .shieldMessage]

    /// The stored choices as `useShieldSettings` holds them: anything but a string reads as the default.
    public static func readPrefs(in store: PersistedStore) -> Prefs {
        Prefs(
            theme: store.value(String.self, for: .shieldTheme) ?? ShieldSnapshotBuilder.defaultThemeId,
            message: store.value(String.self, for: .shieldMessage) ?? ""
        )
    }

    /// `activeThemeId`: the theme the screen shows, the saved one when this user may use it, else the default. Free users see (and get) the default, whatever an old subscription saved.
    public static func shownTheme(_ prefs: Prefs, isPremium: Bool) -> String {
        canUseTheme(prefs.theme, isPremium: isPremium) ? prefs.theme : ShieldSnapshotBuilder.defaultThemeId
    }

    /// `savedMessage`: the message the editor starts from: nothing for a user who may not set one.
    public static func shownMessage(_ prefs: Prefs, isPremium: Bool) -> String {
        canSetMessage(isPremium: isPremium) ? prefs.message : ""
    }

    // MARK: The writers

    /// An event a write caused, to send from where the change was made.
    public struct Event: Equatable {
        public let event: TelemetryEvent
        public let props: [String: TelemetryProp]

        public init(event: TelemetryEvent, props: [String: TelemetryProp]) {
            self.event = event
            self.props = props
        }
    }

    /// `setTheme`: writes `tl_shield_theme` and answers `shield_customized` with `setting: theme` and the theme. The screen offers only a theme this user may use, and asks for a write only when it is not the one shown; the event goes out with every write, as the hook sends it.
    public static func setTheme(_ id: String, in store: PersistedStore) throws -> Event {
        try store.write(id, for: .shieldTheme)
        return Event(event: .shieldCustomized, props: ["setting": .string("theme"), "theme": .string(id)])
    }

    /// `setMessage`: the message as the shield will show it (`normalizeShieldMessage`), written to `tl_shield_message` when it differs from what is stored; nil when it does not, and then nothing is written and nothing sent. The event is `shield_customized` with `setting: message` and `has_message`: never the text itself.
    ///
    /// Read and written under the store's lock. A stored value that does not read as text cannot be a message the user typed, and reads as the default on the web layer too, so the write replaces it (`replacingUnreadable`); and an unchanged message is left without a write at all, as the hook's early return leaves it, so no change reaches the web layer's listeners.
    public static func setMessage(_ raw: String, in store: PersistedStore) throws -> Event? {
        let next = ShieldSnapshotBuilder.normalizeShieldMessage(raw)
        if next == (store.value(String.self, for: .shieldMessage) ?? "") { return nil }
        var event: Event?
        try store.update(String.self, for: .shieldMessage, replacingUnreadable: true) { stored in
            guard next != (stored ?? "") else { return }
            stored = next
            event = Event(event: .shieldCustomized, props: ["setting": .string("message"), "has_message": .bool(!next.isEmpty)])
        }
        return event
    }
}

extension Telemetry {
    /// Sends a block screen setting's event, once, from where the change was made and never from a view body.
    public func track(_ event: ShieldSettingsRules.Event?) {
        if let event { track(event.event, event.props.mapValues { Optional($0) }) }
    }
}
