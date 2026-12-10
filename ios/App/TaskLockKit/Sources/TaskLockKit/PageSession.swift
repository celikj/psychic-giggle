import Foundation

// The web view's own record of one page load (roadmap P1-13), which told the
// next load whether the web view was reloaded and put the screen back.
// `src/lib/webviewReload.ts` owned the rules; this file mirrored them so that
// Swift could read and write the same record.
//
// Nothing uses the record since the web view went with P3-08: no screen has
// a page session, and only the tests read this file. The stored key
// `tl_page_session` stays in `StoredKey`, and this model with it, because an
// install still holds the stored value and a key's name and format never
// change (decision D16): the old record reads leniently, and nothing writes
// over it.
//
// Privacy: every value here is an enum, a boolean or a time. Nothing the user
// typed is ever in it, on either side.

/// One of the app's tabs.
public enum PageTab: String, Codable, Hashable, CaseIterable {
    case tasks, dailies, habits, blocker, settings
}

/// Where the user was: a tab, or one of the first-run screens.
public enum PageScreen: String, Codable, Hashable, CaseIterable {
    case tasks, dailies, habits, blocker, settings
    case onboarding
    case starter
}

/// A step the page went through. The user's last one is reported with a reload.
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

/// A native Screen Time call, by what it does (`src/native/screenTime.ts` maps plugin methods to these).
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

/// Why the page was reloaded on purpose. Every reload the app asks for goes through one call.
public enum ReloadReason: String, Codable, Hashable, CaseIterable {
    case backupRestore = "backup_restore"
    case backupImport = "backup_import"
    case errorReload = "error_reload"
    case errorReset = "error_reset"
}

/// A reload the app asked for, and when.
public struct ReloadIntent: Codable, Equatable, Hashable {
    public var reason: ReloadReason
    /// Epoch milliseconds.
    public var at: Double

    public init(reason: ReloadReason, at: Double) {
        self.reason = reason
        self.at = at
    }
}

/// What the first-run intro produced so far (P1-14), so a reload on a later step still reports and lands on the first item.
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

    /// Only set when there was a first item.
    public var firstItemKind: ItemKind?

    /// Not set until the try-now step decided it.
    public var tryNow: TryNow?

    public init(firstItem: FirstItem, firstItemKind: ItemKind? = nil, tryNow: TryNow? = nil) {
        self.firstItem = firstItem
        self.firstItemKind = firstItemKind
        self.tryNow = tryNow
    }

    private enum CodingKeys: String, CodingKey {
        case firstItem, firstItemKind, tryNow
    }

    /// Lenient as `parseFirstRun`: a kind is only read for a first item that has one, and a value that is not one of the known ones is left out.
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

/// UI state worth putting back after a reload. Only values the user chose are stored; a missing field means "nothing to put back".
public struct UiSnapshot: Codable, Equatable, Hashable {
    public var tab: PageTab?

    /// The first-run intro's step. Not set once the intro is closed.
    public var onboardingStep: Int?

    /// The first-run routine questions were open.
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

    /// Lenient as `parseUi`: anything that is not a known tab, a small whole number or exactly `true` is left out.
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

/// One page load's record, persisted on every change so the next load can read it.
public struct PageSessionRecord: Codable, Equatable {
    public static let supportedVersion = 1

    /// The intro's step is kept only when it is a whole number below this; a larger or negative value is not a step.
    public static let maximumOnboardingStep = 20

    public var loadedAt: Double

    /// Last sign of life: any recorded change, including going to the background.
    public var aliveAt: Double
    public var visible: Bool
    public var screen: PageScreen?
    public var lastAction: Breadcrumb?
    public var lastActionAt: Double?
    public var lastNative: NativeCall?

    /// Native calls started and not yet finished, oldest first.
    public var inFlight: [NativeCall]
    public var ui: UiSnapshot

    /// Restores in a row with no user activity since. The crash-loop guard.
    public var restoreCount: Int

    /// Reload-kind loads in a row ending with this one (0 for an ordinary launch).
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

    /// The record of a fresh page, as `newPageSession` makes it.
    public static func fresh(now: Double, visible: Bool = true) -> PageSessionRecord {
        PageSessionRecord(loadedAt: now, aliveAt: now, visible: visible)
    }

    /// Strict where `parsePageSession` is (the version and the two times must be readable) and lenient where it is (everything else is dropped or defaulted rather than refused).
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
        // As `parsePageSession`: the time of an action is kept only with an action this build knows.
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
        // The web layer keeps these keys with `null` in its record, so the text is written the same way.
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

    /// What the web layer makes of the stored text: the record, or nil for anything it cannot use.
    public static func reading(_ text: String?) -> PageSessionRecord? {
        StoredJSON.decode(PageSessionRecord.self, text)
    }
}

private extension KeyedEncodingContainer {
    /// `null` for a value that is missing, as the web layer writes its record.
    mutating func encodeNilOr<T: Encodable>(_ value: T?, forKey key: Key) throws {
        if let value = value {
            try encode(value, forKey: key)
        } else {
            try encodeNil(forKey: key)
        }
    }
}
