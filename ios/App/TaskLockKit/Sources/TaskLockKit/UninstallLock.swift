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
// switched off. Switching it on is always allowed, and takes effect at once.

/// `tl_uninstall_lock`: only JSON `true` counts as on, so absent (every install before P3-20), `false` or unreadable read as off.
public enum UninstallLock {
    public static func read(in store: PersistedStore) -> Bool {
        store.value(Bool.self, for: .uninstallLock) == true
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
    public private(set) var isOn: Bool
    /// A shield was up at the last reading.
    public private(set) var shieldUp: Bool
    /// The refusal of a switch-off while a shield is up is on screen.
    public var refused = false

    private let store: PersistedStore
    private let telemetry: Telemetry
    private let readShieldUp: @MainActor () -> Bool
    @ObservationIgnored private var observation: PersistedStore.Observation?

    /// - Parameter shieldUp: Whether any shield store shields now (the App target reads the stores).
    public init(store: PersistedStore = .shared, telemetry: Telemetry = .shared, shieldUp: @escaping @MainActor () -> Bool) {
        self.store = store
        self.telemetry = telemetry
        self.readShieldUp = shieldUp
        isOn = UninstallLock.read(in: store)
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

    /// Reads the setting and the shields again (the row appeared, a shield changed, a reset).
    public func refresh() {
        isOn = UninstallLock.read(in: store)
        shieldUp = readShieldUp()
    }

    /// Off while it holds: the switch looks locked, and a tap explains.
    public var locked: Bool { isOn && shieldUp }

    /// The switch: a switch-off while a shield is up is refused with the reason (the shields are read again at the tap, so a shield that just came down does not hold it); anything else is stored and reported.
    public func set(_ value: Bool) {
        shieldUp = readShieldUp()
        guard UninstallLock.canChange(from: isOn, to: value, shieldUp: shieldUp) else {
            Haptic.error()
            refused = true
            return
        }
        if let event = try? UninstallLock.set(value, in: store) {
            telemetry.track(event)
        }
        isOn = UninstallLock.read(in: store)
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
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } icon: {
                Image(systemName: model.locked ? "lock.fill" : "trash.slash")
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
