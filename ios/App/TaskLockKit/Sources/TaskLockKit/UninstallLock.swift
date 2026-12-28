import Observation
import SwiftUI

public enum UninstallLock {
    public static func read(in store: PersistedStore) -> Bool {
        store.value(Bool.self, for: .uninstallLock) == true
    }

    public static func holds(stored: Bool, premium: Bool?, before: Bool) -> Bool {
        stored && (premium ?? before)
    }

    public static func canChange(from on: Bool, to value: Bool, shieldUp: Bool) -> Bool {
        value || !on || !shieldUp
    }

    public static func event(before: Bool, value: Bool) -> BlockerRules.Event? {
        before == value ? nil : BlockerRules.Event(event: .uninstallLockChanged, props: ["enabled": .bool(value)])
    }

    @discardableResult
    public static func set(_ value: Bool, in store: PersistedStore) throws -> BlockerRules.Event? {
        let before = read(in: store)
        try store.write(value, for: .uninstallLock)
        return event(before: before, value: value)
    }
}

@MainActor
@Observable
public final class UninstallLockModel {
    public private(set) var isOn: Bool
    public private(set) var allowed: Bool
    public private(set) var shieldUp: Bool
    public var refused = false

    private let store: PersistedStore
    private let telemetry: Telemetry
    private let readShieldUp: @MainActor () -> Bool
    private let readPremium: @MainActor () -> Bool?
    private let showPaywall: @MainActor () -> Void
    @ObservationIgnored private var observation: PersistedStore.Observation?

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

    public func refresh() {
        allowed = readPremium() ?? true
        isOn = allowed && UninstallLock.read(in: store)
        shieldUp = readShieldUp()
    }

    public var locked: Bool { isOn && shieldUp }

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
