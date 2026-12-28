import Foundation

public enum PageTab: String, Codable, Hashable, CaseIterable {
    case tasks, dailies, habits, blocker, settings
}

public enum PageScreen: String, Codable, Hashable, CaseIterable {
    case tasks, dailies, habits, blocker, settings
    case onboarding
    case starter
}

public enum Breadcrumb: String, Codable, Hashable, CaseIterable {
    case lockingTick = "locking_tick"
    case unlock
    case lockingAdded = "locking_added"
    case tabChange = "tab_change"
    case onboardingStep = "onboarding_step"
    case starterOpen = "starter_open"
    case starterClosed = "starter_closed"
    case background
    case foreground
}

public enum NativeCall: String, Codable, Hashable, CaseIterable {
    case screenTimeAuth = "screen_time_auth"
    case appPicker = "app_picker"
    case setShields = "set_shields"
    case stopBlocking = "stop_blocking"
    case updateSchedule = "update_schedule"
    case updateWidget = "update_widget"
    case updateShieldState = "update_shield_state"
    case focusStart = "focus_start"
    case focusCancel = "focus_cancel"
    case scheduledBlocks = "scheduled_blocks"
    case emergencyPass = "emergency_pass"
}

public enum ReloadReason: String, Codable, Hashable, CaseIterable {
    case backupRestore = "backup_restore"
    case backupImport = "backup_import"
    case errorReload = "error_reload"
    case errorReset = "error_reset"
}

public struct ReloadIntent: Codable, Equatable, Hashable {
    public var reason: ReloadReason
    public var at: Double

    public init(reason: ReloadReason, at: Double) {
        self.reason = reason
        self.at = at
    }
}

public struct FirstRunRecord: Codable, Equatable, Hashable {
    public enum FirstItem: String, Codable, Hashable, CaseIterable {
        case typed, suggestion, none
    }

    public enum ItemKind: String, Codable, Hashable, CaseIterable {
        case task, daily
    }

    public enum TryNow: String, Codable, Hashable, CaseIterable {
        case started, declined
        case lockedByItem = "locked_by_item"
        case unavailable
    }

    public var firstItem: FirstItem

    public var firstItemKind: ItemKind?

    public var tryNow: TryNow?

    public init(firstItem: FirstItem, firstItemKind: ItemKind? = nil, tryNow: TryNow? = nil) {
        self.firstItem = firstItem
        self.firstItemKind = firstItemKind
        self.tryNow = tryNow
    }

    private enum CodingKeys: String, CodingKey {
        case firstItem, firstItemKind, tryNow
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let item = Lenient.string(container, .firstItem).flatMap(FirstItem.init(rawValue:)) else {
            throw DecodingError.dataCorruptedError(
                forKey: .firstItem, in: container, debugDescription: "Not a first-run record."
            )
        }
        firstItem = item
        let kind = Lenient.string(container, .firstItemKind).flatMap(ItemKind.init(rawValue:))
        firstItemKind = item == .none ? nil : kind
        tryNow = Lenient.string(container, .tryNow).flatMap(TryNow.init(rawValue:))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(firstItem, forKey: .firstItem)
        try container.encodeIfPresent(firstItemKind, forKey: .firstItemKind)
        try container.encodeIfPresent(tryNow, forKey: .tryNow)
    }
}

public struct UiSnapshot: Codable, Equatable, Hashable {
    public var tab: PageTab?

    public var onboardingStep: Int?

    public var starterOpen: Bool?

    public var firstRun: FirstRunRecord?

    public init(tab: PageTab? = nil, onboardingStep: Int? = nil, starterOpen: Bool? = nil, firstRun: FirstRunRecord? = nil) {
        self.tab = tab
        self.onboardingStep = onboardingStep
        self.starterOpen = starterOpen
        self.firstRun = firstRun
    }

    public static let none = UiSnapshot()

    private enum CodingKeys: String, CodingKey {
        case tab, onboardingStep, starterOpen, firstRun
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        tab = Lenient.string(container, .tab).flatMap(PageTab.init(rawValue:))
        if let step = Lenient.integer(container, .onboardingStep), step >= 0, step < PageSessionRecord.maximumOnboardingStep {
            onboardingStep = step
        } else {
            onboardingStep = nil
        }
        starterOpen = Lenient.boolean(container, .starterOpen) == true ? true : nil
        firstRun = try? container.decodeIfPresent(FirstRunRecord.self, forKey: .firstRun)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(tab, forKey: .tab)
        try container.encodeIfPresent(onboardingStep, forKey: .onboardingStep)
        try container.encodeIfPresent(starterOpen, forKey: .starterOpen)
        try container.encodeIfPresent(firstRun, forKey: .firstRun)
    }
}

public struct PageSessionRecord: Codable, Equatable {
    public static let supportedVersion = 1

    public static let maximumOnboardingStep = 20

    public var loadedAt: Double

    public var aliveAt: Double
    public var visible: Bool
    public var screen: PageScreen?
    public var lastAction: Breadcrumb?
    public var lastActionAt: Double?
    public var lastNative: NativeCall?

    public var inFlight: [NativeCall]
    public var ui: UiSnapshot

    public var restoreCount: Int

    public var chain: Int
    public var reloadIntent: ReloadIntent?

    public init(
        loadedAt: Double,
        aliveAt: Double,
        visible: Bool = true,
        screen: PageScreen? = nil,
        lastAction: Breadcrumb? = nil,
        lastActionAt: Double? = nil,
        lastNative: NativeCall? = nil,
        inFlight: [NativeCall] = [],
        ui: UiSnapshot = UiSnapshot.none,
        restoreCount: Int = 0,
        chain: Int = 0,
        reloadIntent: ReloadIntent? = nil
    ) {
        self.loadedAt = loadedAt
        self.aliveAt = aliveAt
        self.visible = visible
        self.screen = screen
        self.lastAction = lastAction
        self.lastActionAt = lastActionAt
        self.lastNative = lastNative
        self.inFlight = inFlight
        self.ui = ui
        self.restoreCount = restoreCount
        self.chain = chain
        self.reloadIntent = reloadIntent
    }

    private enum CodingKeys: String, CodingKey {
        case v, loadedAt, aliveAt, visible, screen, lastAction, lastActionAt, lastNative, inFlight, ui, restoreCount, chain, reloadIntent
    }

    public static func fresh(now: Double, visible: Bool = true) -> PageSessionRecord {
        PageSessionRecord(loadedAt: now, aliveAt: now, visible: visible)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard Lenient.integer(container, .v) == PageSessionRecord.supportedVersion,
              let loadedAt = Lenient.number(container, .loadedAt),
              let aliveAt = Lenient.number(container, .aliveAt) else {
            throw DecodingError.dataCorruptedError(
                forKey: .loadedAt, in: container, debugDescription: "Not a page record of the version this build reads."
            )
        }
        self.loadedAt = loadedAt
        self.aliveAt = aliveAt
        visible = Lenient.boolean(container, .visible) ?? true
        screen = Lenient.string(container, .screen).flatMap(PageScreen.init(rawValue:))
        lastAction = Lenient.string(container, .lastAction).flatMap(Breadcrumb.init(rawValue:))
        lastActionAt = lastAction == nil ? nil : Lenient.number(container, .lastActionAt)
        lastNative = Lenient.string(container, .lastNative).flatMap(NativeCall.init(rawValue:))
        let calls = (try? container.decodeIfPresent([Lenient.Text].self, forKey: .inFlight)) ?? []
        inFlight = calls.compactMap { if case .text(let raw) = $0 { return NativeCall(rawValue: raw) } else { return nil } }
        ui = (try? container.decodeIfPresent(UiSnapshot.self, forKey: .ui)) ?? UiSnapshot.none
        restoreCount = Lenient.count(container, .restoreCount)
        chain = Lenient.count(container, .chain)
        reloadIntent = try? container.decodeIfPresent(ReloadIntent.self, forKey: .reloadIntent)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(PageSessionRecord.supportedVersion, forKey: .v)
        try container.encode(loadedAt, forKey: .loadedAt)
        try container.encode(aliveAt, forKey: .aliveAt)
        try container.encode(visible, forKey: .visible)
        try container.encodeNilOr(screen, forKey: .screen)
        try container.encodeNilOr(lastAction, forKey: .lastAction)
        try container.encodeNilOr(lastActionAt, forKey: .lastActionAt)
        try container.encodeNilOr(lastNative, forKey: .lastNative)
        try container.encode(inFlight, forKey: .inFlight)
        try container.encode(ui, forKey: .ui)
        try container.encode(restoreCount, forKey: .restoreCount)
        try container.encode(chain, forKey: .chain)
        try container.encodeNilOr(reloadIntent, forKey: .reloadIntent)
    }

    public static func reading(_ text: String?) -> PageSessionRecord? {
        StoredJSON.decode(PageSessionRecord.self, text)
    }
}

private extension KeyedEncodingContainer {
    mutating func encodeNilOr<T: Encodable>(_ value: T?, forKey key: Key) throws {
        if let value = value {
            try encode(value, forKey: key)
        } else {
            try encodeNil(forKey: key)
        }
    }
}
