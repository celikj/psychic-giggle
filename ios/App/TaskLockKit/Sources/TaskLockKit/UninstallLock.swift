import Observation
import SwiftUI

// "Prevent uninstall while blocking" (roadmap P3-20): while it is on and a
// shield is up (the task lock, a scheduled block or a focus session), iOS
// refuses to delete apps, this one included, so the lock cannot be undone by
// deleting the app. The setting lives in `tl_uninstall_lock`; the App target's
// shield coordinator copies it to the App Group and puts
// `application.denyAppRemoval` on each shield store that shields, and every
// shield lifted takes it with it (`TaskLockShared.clearShield`), so it never
// outlives its shield or the setting.
//
// Switching it off follows Strict Mode's rule: refused, with the reason,
// while a shield is up. That is the point of the setting (a user who could
// switch it off mid-block could also delete the app), and it can never trap
// anyone for long: every shield has a way down (the day's locking items
// done, a block's window over, a focus session over or cancelled, or the
// blocker switched off where Strict Mode allows it), and then it can be
// switched off. Switching it on takes effect at once.
//
// Premium only (P3-27): without it the switch shows off and opens the paywall,
// and the lock does not hold. The stored setting stays, so it holds again when
// Premium comes back.

/// `tl_uninstall_lock`: only JSON `true` counts as on, so absent (every install before P3-20), `false` or unreadable read as off.
public enum UninstallLock {
    public static func read(in store: PersistedStore) -> Bool {
        store.value(Bool.self, for: .uninstallLock) == true
    }

    /// Whether the lock holds: switched on, and Premium. Until the store has answered (`premium` nil, at launch), `before` stands: what held last.
    public static func holds(stored: Bool, premium: Bool?, before: Bool) -> Bool {
        stored && (premium ?? before)
    }

    /// Whether switching from `on` to `value` is allowed now: switching on always; switching off only while no shield is up.
    public static func canChange(from on: Bool, to value: Bool, shieldUp: Bool) -> Bool {
        value || !on || !shieldUp
    }

    /// `uninstall_lock_changed` for a real change; nil for the value it already had.
    public static func event(before: Bool, value: Bool) -> BlockerRules.Event? {
        before == value ? nil : BlockerRules.Event(event: .uninstallLockChanged, props: ["enabled": .bool(value)])
    }

    /// Writes the setting (JSON `true` or `false`) and answers its event.
    @discardableResult
    public static func set(_ value: Bool, in store: PersistedStore) throws -> BlockerRules.Event? {
        let before = read(in: store)
        try store.write(value, for: .uninstallLock)
        return event(before: before, value: value)
    }
}

/// The Profile tab's row model: the setting as stored, whether a shield is up (read from the App target's closure), and the refusal.
@MainActor
@Observable
public final class UninstallLockModel {
    /// The setting as it holds: stored on, and Premium.
    public private(set) var isOn: Bool
    /// Premium, as last read; true until the store has answered, so a subscriber never sees the switch go off at launch.
    public private(set) var allowed: Bool
    /// A shield was up at the last reading.
    public private(set) var shieldUp: Bool
    /// The refusal of a switch-off while a shield is up is on screen.
    public var refused = false

    private let store: PersistedStore
    private let telemetry: Telemetry
    private let readShieldUp: @MainActor () -> Bool
    private let readPremium: @MainActor () -> Bool?
    private let showPaywall: @MainActor () -> Void
    @ObservationIgnored private var observation: PersistedStore.Observation?

    /// - Parameters:
    ///   - premium: Whether this user has Premium; nil until the store has answered.
    ///   - showPaywall: Opens Premium, for a user without it who switches the lock on.
    ///   - shieldUp: Whether any shield store shields now (the App target reads the stores).
    public init(store: PersistedStore = .shared, telemetry: Telemetry = .shared, premium: @escaping @MainActor () -> Bool?, showPaywall: @escaping @MainActor () -> Void, shieldUp: @escaping @MainActor () -> Bool) {
        self.store = store
        self.telemetry = telemetry
        self.readShieldUp = shieldUp
        self.readPremium = premium
        self.showPaywall = showPaywall
        let allowed = premium() ?? true
        self.allowed = allowed
        isOn = allowed && UninstallLock.read(in: store)
        self.shieldUp = shieldUp()
        observation = store.observe { [weak self] change in
            guard change.key == StoredKey.uninstallLock.rawValue else { return }
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.refresh() }
            } else {
                Task { @MainActor in self?.refresh() }
            }
        }
    }

    /// Reads the setting, Premium and the shields again (the row appeared, a shield or Premium changed, a reset).
    public func refresh() {
        allowed = readPremium() ?? true
        isOn = allowed && UninstallLock.read(in: store)
        shieldUp = readShieldUp()
    }

    /// Off while it holds: the switch looks locked, and a tap explains.
    public var locked: Bool { isOn && shieldUp }

    /// The switch: without Premium it opens the paywall and stores nothing. A switch-off while a shield is up is refused with the reason (the shields are read again at the tap, so a shield that just came down does not hold it); anything else is stored and reported.
    public func set(_ value: Bool) {
        refresh()
        guard allowed else {
            showPaywall()
            return
        }
        guard UninstallLock.canChange(from: isOn, to: value, shieldUp: shieldUp) else {
            Haptic.error()
            refused = true
            return
        }
        if let event = try? UninstallLock.set(value, in: store) {
            telemetry.track(event)
        }
        refresh()
    }
}

enum UninstallLockText {
    static let title = String(localized: "uninstall.lock.title", defaultValue: "Prevent uninstall while blocking")
    static let detailOff = String(localized: "uninstall.lock.detail.off", defaultValue: "While apps are blocked, no app can be deleted, this one included.")
    static let detailOn = String(localized: "uninstall.lock.detail.on", defaultValue: "On: apps can't be deleted while a block is running.")
    static let detailLocked = String(localized: "uninstall.lock.detail.locked", defaultValue: "Active now. It can be turned off once apps are unblocked.")
    static let refusedTitle = String(localized: "uninstall.lock.refused.title", defaultValue: "Apps are blocked right now")
    static let refusedMessage = String(localized: "uninstall.lock.refused.message", defaultValue: "This setting can't be turned off while a block, a focus session or your task lock is running. Try again once your apps are unblocked.")
    static let ok = String(localized: "uninstall.lock.ok", defaultValue: "OK")
}

/// The Profile tab's switch for the setting, with its line and the refusal's alert. Placed in a `Section` of the tab's list.
public struct UninstallLockRow: View {
    @Bindable var model: UninstallLockModel

    public init(model: UninstallLockModel) {
        self.model = model
    }

    public var body: some View {
        Toggle(isOn: Binding(get: { model.isOn }, set: { model.set($0) })) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(UninstallLockText.title)
                    if !model.allowed { SettingsTag(text: SettingsText.premiumBadge, tint: Palette.accentText, symbol: "sparkles") }
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } icon: {
                AppIcon.image(model.locked ? "lock.fill" : "trash.slash")
            }
        }
        .onAppear { model.refresh() }
        .alert(UninstallLockText.refusedTitle, isPresented: $model.refused) {
            Button(UninstallLockText.ok, role: .cancel) {}
        } message: {
            Text(UninstallLockText.refusedMessage)
        }
    }

    private var detail: String {
        if model.locked { return UninstallLockText.detailLocked }
        return model.isOn ? UninstallLockText.detailOn : UninstallLockText.detailOff
    }
}
