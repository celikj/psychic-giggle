import Foundation
import Capacitor

#if canImport(FamilyControls)
import FamilyControls
import ManagedSettings
import SwiftUI
#endif

#if canImport(DeviceActivity)
import DeviceActivity
#endif

#if canImport(WidgetKit)
import WidgetKit
#endif

import StoreKit

/// Native bridge to Apple's Screen Time (Family Controls) framework.
///
/// Lets the web layer request authorization, pick which apps/categories to
/// block via the system picker, and shield/unshield them. TaskLock uses this
/// to keep distracting apps locked until the day's locking tasks are done.
/// The app targets iOS 17+, above the iOS 16 floor for individual Family
/// Controls authorization, so no runtime availability checks are needed.
///
/// Since P3-04b the plugin is the bridge and nothing else: every method that
/// changes a shield, a schedule or the extensions' snapshots reads its
/// payload and makes one call to `ShieldCoordinator`, which holds the bodies.
@objc(ScreenTimePlugin)
public class ScreenTimePlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "ScreenTimePlugin"
    public let jsName = "ScreenTime"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "isSupported", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getStatus", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "requestAuthorization", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "selectApps", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "setShields", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "stopBlocking", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "updateSchedule", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "updateWidgetState", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "startEmergencyPass", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "startFocus", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "cancelFocus", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "updateScheduledBlocks", returnType: CAPPluginReturnPromise),
        // Implemented in ShieldStateBridge.swift (P1-03, P1-04, P1-05).
        CAPPluginMethod(name: "updateShieldState", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getBlockedAttempts", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "takePendingCompletions", returnType: CAPPluginReturnPromise),
        // App Store review prompt (P1-17); not Screen Time, but this is the
        // app's one local plugin, so no project file change is needed.
        CAPPluginMethod(name: "requestReview", returnType: CAPPluginReturnPromise),
    ]

    /**
     * Listener event: a widget's "mark done" button was tapped (P1-05). Carries
     * no data; the web layer asks for the tap with `takePendingCompletions`.
     */
    static let widgetCompletionEvent = "widgetCompletion"

    /// Hands the old single shield store over to the named ones (P1-06)
    /// before the web layer reads or changes any shield.
    override public func load() {
        // A widget's "mark done" tap, queued in this process by
        // MarkLockingItemDoneIntent (P1-05): tell the web layer at once when
        // it is already loaded. A page that loads later asks for the queue
        // itself, so nothing depends on this event arriving.
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(self.widgetMarkDoneReceived),
            name: .tasklockWidgetMarkDone,
            object: nil
        )
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        TaskLockShared.migrateLegacyShieldIfNeeded(scheduleActive: { TaskLockShared.scheduledBlockActive() })
        #endif
    }

    /// Hands iOS a request for the App Store review prompt (P1-17). The web
    /// layer decides when (src/lib/reviewPrompt.ts); iOS decides whether a
    /// prompt is actually shown and never says, so `requested` only means
    /// there was an active window scene to ask in.
    @objc func requestReview(_ call: CAPPluginCall) {
        Task { @MainActor in
            let scene = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .first { $0.activationState == .foregroundActive }
            guard let scene else {
                call.resolve(["requested": false])
                return
            }
            AppStore.requestReview(in: scene)
            call.resolve(["requested": true])
        }
    }

    /// A call that changes something of Screen Time's. Plugin calls arrive on
    /// the bridge's queue; the body, which reads the payload and is one call
    /// to the coordinator, runs on the main actor, where the coordinator
    /// lives. The call is answered with the body's result, or rejected with
    /// the error's text (the texts are the plugin's own; the coordinator
    /// keeps them, P3-04b). Not private: `ShieldStateBridge.swift` uses it too.
    func coordinate(_ call: CAPPluginCall, _ body: @escaping @MainActor (CAPPluginCall) throws -> [String: Any]) {
        Task { @MainActor in
            do {
                call.resolve(try body(call))
            } catch {
                call.reject(error.localizedDescription)
            }
        }
    }

    #if canImport(FamilyControls)
    /// Stable, PII-free code for a failed authorization request. Read by
    /// src/lib/screenTimeAuth.ts (AUTH_ERROR_CODES), and sent as the `code`
    /// of the screen_time_auth_denied/_failed events. Keep the strings in
    /// sync with it: screenTimeAuth.test.ts compares the two lists.
    static func authorizationErrorCode(_ error: Error) -> String {
        guard let familyControlsError = error as? FamilyControlsError else { return "unknown" }
        switch familyControlsError {
        case .authorizationCanceled: return "canceled"
        case .restricted: return "restricted"
        case .unavailable: return "unavailable"
        case .invalidAccountType: return "invalidAccountType"
        case .invalidArgument: return "invalidArgument"
        case .authorizationConflict: return "conflict"
        case .networkError: return "network"
        case .authenticationMethodUnavailable: return "noPasscode"
        // Added in the iOS 26.4 SDK. Matching the case needs no #available
        // check (an older OS can never produce it), but it does need Xcode
        // 26.4 or later to compile; CI and release builds use the runner's
        // current Xcode.
        case .unauthorized: return "unauthorized"
        @unknown default: return "unknown"
        }
    }
    #endif

    @objc func isSupported(_ call: CAPPluginCall) {
        #if canImport(FamilyControls)
        call.resolve(["supported": true])
        #else
        call.resolve(["supported": false])
        #endif
    }

    @objc func getStatus(_ call: CAPPluginCall) {
        #if canImport(FamilyControls)
        let status: String
        switch AuthorizationCenter.shared.authorizationStatus {
        case .approved: status = "approved"
        case .denied: status = "denied"
        default: status = "notDetermined"
        }
        let selection = ShieldCoordinator.loadSelection()
        call.resolve([
            "supported": true,
            "authorization": status,
            "selectionCount": selection.map { ShieldCoordinator.selectionCount($0) } ?? 0,
            "blocking": ShieldCoordinator.isMainShielded(),
            "tasksBlocking": TaskLockShared.isShielding(.tasks),
            "scheduleBlocking": TaskLockShared.isShielding(.schedule),
            "focusBlocking": TaskLockShared.isShielding(.focus),
        ])
        #else
        call.resolve([
            "supported": false, "authorization": "unavailable", "selectionCount": 0, "blocking": false,
            "tasksBlocking": false, "scheduleBlocking": false, "focusBlocking": false,
        ])
        #endif
    }

    @objc func requestAuthorization(_ call: CAPPluginCall) {
        #if canImport(FamilyControls)
        Task {
            do {
                try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
                call.resolve(["authorization": "approved"])
            } catch {
                // The code lets the web layer tell "the user tapped Don't
                // Allow" apart from a device that can't grant access at all
                // (no passcode, restrictions, another app in control): each
                // needs different guidance, and a different funnel event.
                call.reject(
                    "Screen Time permission was not granted. Enable it in Settings › Screen Time. (\(error.localizedDescription))",
                    ScreenTimePlugin.authorizationErrorCode(error)
                )
            }
        }
        #else
        call.reject("Screen Time is unavailable on this platform.")
        #endif
    }

    @objc func selectApps(_ call: CAPPluginCall) {
        #if canImport(FamilyControls)
        // "focus" saves into a separate selection used only by focus sessions;
        // everything else edits the main (tasks/scheduled-block) selection.
        let key = (call.getString("type") == "focus")
            ? TaskLockShared.focusSelectionKey
            : TaskLockShared.selectionKey
        DispatchQueue.main.async {
            ScreenTimeAccess.presentPicker(key: key, from: self.bridge?.viewController) { count in
                call.resolve(["count": count])
            }
        }
        #else
        call.reject("Screen Time is unavailable on this platform.")
        #endif
    }

    /// Puts each shield store in the state the web layer computed
    /// (`ShieldCoordinator.setShields`, src/lib/shieldSync.ts). The answer is
    /// whether the main selection is shielded.
    @objc func setShields(_ call: CAPPluginCall) {
        #if canImport(FamilyControls)
        coordinate(call) { ["blocking": ShieldCoordinator.shared.setShields(tasks: $0.getBool("tasks") ?? false, schedule: $0.getBool("schedule") ?? false, focus: $0.getBool("focus"))] }
        #else
        call.reject("Screen Time is unavailable on this platform.")
        #endif
    }

    /// "Lock until tasks done" was switched off (`ShieldCoordinator.stopBlocking`).
    @objc func stopBlocking(_ call: CAPPluginCall) {
        #if canImport(FamilyControls)
        coordinate(call) { _ in ShieldCoordinator.shared.stopBlocking(); return ["blocking": false] }
        #else
        call.reject("Screen Time is unavailable on this platform.")
        #endif
    }

    /// Syncs the native re-arm schedules (`ShieldCoordinator.updateSchedule`).
    @objc func updateSchedule(_ call: CAPPluginCall) {
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        coordinate(call) {
            let monitoring = try ShieldCoordinator.shared.updateSchedule(dates: $0.getArray("dates", String.self) ?? [], enabled: $0.getBool("enabled") ?? false, timedDates: ShieldCoordinator.timedDates($0.getObject("timedDates")))
            return ["monitoring": monitoring]
        }
        #else
        call.resolve(["monitoring": false])
        #endif
    }

    /// Stores today's lock-state snapshot for the home screen widget and asks
    /// WidgetKit to redraw (`ShieldCoordinator.updateWidgetState`).
    @objc func updateWidgetState(_ call: CAPPluginCall) {
        coordinate(call) { payload in
            ShieldCoordinator.shared.updateWidgetState(TaskLockWidgetState(
                date: payload.getString("date") ?? TaskLockShared.localDateString(),
                lockingLeft: payload.getInt("lockingLeft") ?? 0,
                allLockingDone: payload.getBool("allLockingDone") ?? true,
                hasLockingToday: payload.getBool("hasLockingToday") ?? false
            ))
            return [:]
        }
    }

    /// Start a focus session (`ShieldCoordinator.startFocus`).
    @objc func startFocus(_ call: CAPPluginCall) {
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        coordinate(call) { payload in try ShieldCoordinator.shared.startFocus(id: payload.getString("id"), endsAt: payload.getString("endsAt"), seedFromMain: payload.getBool("seedFromMain") ?? false); return ["success": true] }
        #else
        call.resolve(["success": false])
        #endif
    }

    /// Cancel a running focus session (`ShieldCoordinator.cancelFocus`).
    @objc func cancelFocus(_ call: CAPPluginCall) {
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        coordinate(call) { _ in ShieldCoordinator.shared.cancelFocus(); return ["success": true] }
        #else
        call.resolve(["success": false])
        #endif
    }

    /// Sync scheduled blocks to native (`ShieldCoordinator.updateScheduledBlocks`).
    @objc func updateScheduledBlocks(_ call: CAPPluginCall) {
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        coordinate(call) { ["success": ShieldCoordinator.shared.updateScheduledBlocks(enabled: $0.getBool("enabled") ?? true, blocks: $0.getArray("blocks", [String: Any].self) ?? [])] }
        #else
        call.resolve(["success": false])
        #endif
    }

    /// Emergency pass: pause the task lock and scheduled blocks, and schedule
    /// the re-lock (`ShieldCoordinator.startEmergencyPass`).
    @objc func startEmergencyPass(_ call: CAPPluginCall) {
        #if canImport(FamilyControls) && canImport(DeviceActivity)
        coordinate(call) { payload in ShieldCoordinator.shared.startEmergencyPass(minutes: payload.getInt("durationMinutes") ?? 5); return ["success": true] }
        #else
        call.resolve(["success": false])
        #endif
    }
}

#if canImport(FamilyControls)
/// What the web layer's plugin and the native onboarding (P2-04b3) share:
/// the authorization status, the saved selection's size, and the app picker.
enum ScreenTimeAccess {
    /// Keeps the open app picker's sheet delegate alive (UIKit holds it weakly).
    private static var pickerSheetDelegate: PickerSheetDelegate?

    static func selectionCount(_ selection: FamilyActivitySelection) -> Int {
        selection.applicationTokens.count + selection.categoryTokens.count + selection.webDomainTokens.count
    }

    /// `approved`, `denied` or `notDetermined`, as `getStatus` reports it.
    static var authorization: String {
        switch AuthorizationCenter.shared.authorizationStatus {
        case .approved: return "approved"
        case .denied: return "denied"
        default: return "notDetermined"
        }
    }

    /// How many apps, categories and sites the main selection holds.
    static var mainSelectionCount: Int {
        TaskLockShared.loadSelection().map(selectionCount) ?? 0
    }

    /// Presents the picker for the selection saved under `key`. Only Done
    /// with a change saves; `completion` gets the selection's size afterwards
    /// (the unchanged one after Cancel or a swipe down). Main thread only.
    static func presentPicker(key: String, from presenter: UIViewController?, completion: @escaping (Int) -> Void) {
        let initial = TaskLockShared.loadSelection(key: key) ?? FamilyActivitySelection()
        // Called once, by Done (the edited selection), or by Cancel or a
        // swipe down (nil). Cancel used to save the selection again: the
        // old host only knew that the system sheet had closed, not how.
        var finished = false
        weak var sheet: UIViewController?
        let finish: (FamilyActivitySelection?) -> Void = { result in
            guard !finished else { return }
            finished = true
            // Still on screen after Cancel or Done; already gone after a swipe.
            if let sheet = sheet, sheet.presentingViewController != nil, !sheet.isBeingDismissed {
                sheet.dismiss(animated: true)
            }
            pickerSheetDelegate = nil
            if let result = result, result != initial {
                TaskLockShared.saveSelection(result, key: key)
                // A new main selection replaces the one the task lock or a
                // scheduled block is shielding right now. (Focus apps can't
                // be changed during a session.)
                if key == TaskLockShared.selectionKey {
                    for context in [ShieldContext.tasks, .schedule] where TaskLockShared.isShielding(context) {
                        TaskLockShared.setShield(context, on: true, selection: result)
                    }
                }
                completion(selectionCount(result))
            } else {
                // Cancelled, or Done without a change: nothing to save.
                completion(selectionCount(initial))
            }
        }
        let host = UIHostingController(rootView: FamilyActivityPickerHost(selection: initial, onFinish: finish))
        host.modalPresentationStyle = .formSheet
        sheet = host
        // A swipe down closes the sheet without Cancel or Done: discard.
        let sheetDelegate = PickerSheetDelegate { finish(nil) }
        pickerSheetDelegate = sheetDelegate
        host.presentationController?.delegate = sheetDelegate
        guard let presenter else {
            finish(nil)
            return
        }
        presenter.present(host, animated: true)
    }
}

/// Apple's app picker with our own Cancel and Done, editing a draft of the
/// selection so that only Done keeps changes.
///
/// It used to present the picker with `.familyActivityPicker(isPresented:)`,
/// which only reports that the system sheet closed, not whether the user
/// tapped Cancel or Done, so every close saved the selection again (Cancel
/// included). Embedding `FamilyActivityPicker` in our own sheet removes the
/// guesswork: the picker writes into `draft` as the user taps, and Cancel
/// simply drops it. It also avoids presenting the system sheet on top of a
/// sheet of ours, which iOS 18.4 and later dismiss together.
private struct FamilyActivityPickerHost: View {
    @State private var draft: FamilyActivitySelection
    let onFinish: (FamilyActivitySelection?) -> Void

    init(selection: FamilyActivitySelection, onFinish: @escaping (FamilyActivitySelection?) -> Void) {
        _draft = State(initialValue: selection)
        self.onFinish = onFinish
    }

    var body: some View {
        NavigationStack {
            FamilyActivityPicker(selection: $draft)
                .navigationTitle("Choose Apps")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { onFinish(nil) }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { onFinish(draft) }
                    }
                }
        }
    }
}
#endif

/// Reports a swipe-down dismissal of the app picker sheet, which closes it
/// without Cancel or Done; the picker treats it as Cancel.
private final class PickerSheetDelegate: NSObject, UIAdaptivePresentationControllerDelegate {
    private let onDismiss: () -> Void

    init(onDismiss: @escaping () -> Void) {
        self.onDismiss = onDismiss
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        onDismiss()
    }
}
