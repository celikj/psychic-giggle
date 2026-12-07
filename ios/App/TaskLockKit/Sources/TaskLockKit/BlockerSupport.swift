import Foundation

// What the Blocker screen needs from the App target (plan section 5.6), behind
// small protocols in the pattern of `TasksPaywall`, `DailiesScanner` and
// `TasksHaptics`: the App target implements them in `TasksEnvironment.swift`
// over `ScreenTimeAccess` and `ShieldCoordinator`, so the model never names a
// Screen Time type and the kit imports no Screen Time framework. The
// confirmations and refusals (the emergency pass, Strict Mode) are the kit
// view's own alerts and dialogs, as `DailiesScreen.swift`'s are, so there is
// no `BlockerAlerts`: the plan allows either, and a protocol would only pass a
// title and a body across.

/// What an authorization request came back with, before it is classified (`requestPermission` in src/hooks/useScreenTime.ts hands the same four to `classifyAuthResult`).
public struct BlockerAuthAnswer: Equatable {
    /// Whether `AuthorizationCenter.requestAuthorization` returned without an error.
    public var approved: Bool
    /// The native error code, when the request was rejected.
    public var errorCode: String?
    /// The status read again after the request, as `refresh()` did.
    public var statusAfter: ScreenTimeAuthorization?

    public init(approved: Bool, errorCode: String? = nil, statusAfter: ScreenTimeAuthorization? = nil) {
        self.approved = approved
        self.errorCode = errorCode
        self.statusAfter = statusAfter
    }
}

/// The two focus calls the screen and the `Blocker` bridge make on the shield coordinator (`useScreenTime`'s `startFocus` and `cancelFocus`), as `App.tsx` and `FocusCard.tsx` made them. The App target implements it over `ShieldCoordinator`.
@MainActor
public protocol BlockerFocusShield: AnyObject {
    /// Starts the focus shield for the session. False when native refused it (no focus apps chosen, so nothing would be blocked). `tryNow`: the first run's one-off lock (P1-14), which may use the apps chosen for the task lock.
    func startFocus(id: String, endsAt: String, tryNow: Bool) -> Bool
    /// Ends the focus shield of the session.
    func cancelFocus(id: String)
}

/// The Blocker tab's one way to Screen Time and to the shield coordinator: what the web layer had in `useScreenTime` and the `ScreenTime` plugin.
@MainActor
public protocol BlockerScreenTime: BlockerFocusShield {
    /// `ScreenTime.getStatus` as `useScreenTime` holds it: the authorization, the size of the main selection, and whether each of the three stores is shielding now.
    func status() -> ShieldSync.Status

    /// Asks for access (`requestAuthorization`, presented from the screen's own view controller) and reads the status again. `completion` runs once with what the request came back with; the model classifies it (`ScreenTimeAuthClassifier`) and sends the events.
    func requestAccess(completion: @escaping @MainActor (BlockerAuthAnswer) -> Void)

    /// Opens Apple's picker for a selection (`selectApps`): the main one, which the task lock and the blocks shield, or the focus one. `completion` runs once, on the main actor, with how many apps, categories and sites the selection holds after the picker closed (as it was, after Cancel or Done without a change).
    func chooseApps(type: BlockerRules.PickerType, completion: @escaping @MainActor (Int) -> Void)

    /// The screen's own actions, forwarded to the coordinator, as `useScreenTime`'s were.

    /// Turning the switch off releases the task lock and the blocks at once (`stopBlocking`); turning it on needs nothing, the coordinator's sync applies it.
    func setEnabled(_ value: Bool)
    /// Lifts the task lock and the blocks for the pass's minutes, armed exactly once.
    func startEmergencyPass(minutes: Int)
}

/// The screen's haptics, as the web's `hapticTick` and a warning impact (`Unlock`).
@MainActor
public protocol BlockerHaptics: AnyObject {
    /// The Advanced disclosure's toggle.
    func hapticTick()
    /// Before the emergency pass unlocks the apps.
    func hapticWarning()
}
