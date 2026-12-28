import Foundation

public enum ShieldSettingsRules {
    public struct Theme: Equatable, Identifiable {
        public let id: String
        public let accent: String
        public let background: String
        public let buttonText: String

        public init(id: String, accent: String, background: String, buttonText: String) {
            self.id = id
            self.accent = accent
            self.background = background
            self.buttonText = buttonText
        }
    }

    public static let themes: [Theme] = [
        Theme(id: "ember", accent: "#F86430", background: "#0A0A0F", buttonText: "#FFFFFF"),
        Theme(id: "ocean", accent: "#38BDF8", background: "#07131F", buttonText: "#04111C"),
        Theme(id: "forest", accent: "#4ADE80", background: "#07140C", buttonText: "#05140A"),
        Theme(id: "dusk", accent: "#C4B5FD", background: "#110C1D", buttonText: "#140C24"),
        Theme(id: "mono", accent: "#F4F4F5", background: "#000000", buttonText: "#0A0A0A"),
    ]

    public static var defaultThemeId: String { ShieldSnapshotBuilder.defaultThemeId }

    public static var messageMax: Int { ShieldSnapshotBuilder.messageMax }

    public static func theme(id: String) -> Theme? {
        themes.first { $0.id == id }
    }

    public static func isPremiumTheme(_ id: String) -> Bool {
        id != ShieldSnapshotBuilder.defaultThemeId
    }

    public static func canUseTheme(_ id: String, isPremium: Bool) -> Bool {
        theme(id: id) != nil && (!isPremiumTheme(id) || ShieldSnapshotBuilder.hasPremiumExtras(isPremium: isPremium))
    }

    public static func canSetMessage(isPremium: Bool) -> Bool {
        ShieldSnapshotBuilder.hasPremiumExtras(isPremium: isPremium)
    }

    public struct Prefs: Equatable {
        public var theme: String
        public var message: String

        public init(theme: String, message: String) {
            self.theme = theme
            self.message = message
        }
    }

    public static let defaultPrefs = Prefs(theme: ShieldSnapshotBuilder.defaultThemeId, message: "")

    public static let writtenKeys: [StoredKey] = [.shieldTheme, .shieldMessage]

    public static func readPrefs(in store: PersistedStore) -> Prefs {
        Prefs(
            theme: store.value(String.self, for: .shieldTheme) ?? ShieldSnapshotBuilder.defaultThemeId,
            message: store.value(String.self, for: .shieldMessage) ?? ""
        )
    }

    public static func shownTheme(_ prefs: Prefs, isPremium: Bool) -> String {
        canUseTheme(prefs.theme, isPremium: isPremium) ? prefs.theme : ShieldSnapshotBuilder.defaultThemeId
    }

    public static func shownMessage(_ prefs: Prefs, isPremium: Bool) -> String {
        canSetMessage(isPremium: isPremium) ? prefs.message : ""
    }

    public struct Event: Equatable {
        public let event: TelemetryEvent
        public let props: [String: TelemetryProp]

        public init(event: TelemetryEvent, props: [String: TelemetryProp]) {
            self.event = event
            self.props = props
        }
    }

    public static func setTheme(_ id: String, in store: PersistedStore) throws -> Event {
        try store.write(id, for: .shieldTheme)
        return Event(event: .shieldCustomized, props: ["setting": .string("theme"), "theme": .string(id)])
    }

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
    public func track(_ event: ShieldSettingsRules.Event?) {
        if let event { track(event.event, event.props.mapValues { Optional($0) }) }
    }
}
