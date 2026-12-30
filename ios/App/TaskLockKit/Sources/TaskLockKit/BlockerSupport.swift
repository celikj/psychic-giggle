import Foundation

public struct BlockerAuthAnswer: Equatable {
    public var approved: Bool
    public var errorCode: String?
    public var statusAfter: ScreenTimeAuthorization?

    public init(approved: Bool, errorCode: String? = nil, statusAfter: ScreenTimeAuthorization? = nil) {
        self.approved = approved
        self.errorCode = errorCode
        self.statusAfter = statusAfter
    }
}

@MainActor
public protocol BlockerFocusShield: AnyObject {
    func startFocus(id: String, endsAt: String, tryNow: Bool) -> Bool
    func cancelFocus(id: String)
}

@MainActor
public protocol BlockerScreenTime: BlockerFocusShield {
    func status() -> ShieldSync.Status

    func requestAccess(completion: @escaping @MainActor (BlockerAuthAnswer) -> Void)

    func chooseApps(type: BlockerRules.PickerType, addsOnly: Bool, completion: @escaping @MainActor (Int) -> Void)

    func setEnabled(_ value: Bool)
    func startEmergencyPass(minutes: Int)
}

@MainActor
public protocol BlockerHaptics: AnyObject {
    func hapticTick()
    func hapticWarning()
}
