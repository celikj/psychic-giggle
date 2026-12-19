import Foundation

#if canImport(FamilyControls)
import FamilyControls
import ManagedSettings
import SwiftUI
#endif

import UIKit

/// What the block screen, the native onboarding and the coordinator share:
/// the authorization status, the saved selection's size, and the app picker.
/// The file is `ScreenTimePlugin.swift` renamed (P3-08): the Capacitor plugin
/// that shared this file was the web layer's way in, and it went with the web
/// layer; only the pieces native code calls remain.
///
/// The plugin methods that were here until P3-04b (the shield and schedule
/// setters) are `ShieldCoordinator`'s, which drives them from the store and
/// from the native Blocker screen; the read-only plugin methods that remained
/// (status, authorization, the picker, the review prompt) were the web
/// layer's calls and went with it in P3-08.
#if canImport(FamilyControls)
enum ScreenTimeAccess {
    /// Keeps the sheet's delegate alive for as long as the sheet is up (a
    /// `UIAdaptivePresentationControllerDelegate` is held weakly by UIKit).
    private static var pickerSheetDelegate: PickerSheetDelegate?

    /// Stable, PII-free code for a failed authorization request. The `code`
    /// of the `screen_time_auth_denied`/`_failed` events, as the web layer's
    /// screenTimeAuth.ts classified it; the fixture
    /// (`src/lib/__fixtures__/screen-time-auth.json`, generated when the web
    /// build existed) holds the classifier to the same list.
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

    /// `approved`, `denied` or `notDetermined`, as the plugin's `getStatus`
    /// reported it.
    static var authorization: String {
        switch AuthorizationCenter.shared.authorizationStatus {
        case .approved: return "approved"
        case .denied: return "denied"
        default: return "notDetermined"
        }
    }

    static func selectionCount(_ selection: FamilyActivitySelection) -> Int {
        selection.applicationTokens.count + selection.categoryTokens.count + selection.webDomainTokens.count
    }

    /// How many apps, categories and sites the main selection holds.
    static var mainSelectionCount: Int {
        TaskLockShared.loadSelection().map(selectionCount) ?? 0
    }

    /// Presents the picker for the selection saved under `key`. Only Done
    /// with a change saves; `completion` gets the selection's size afterwards
    /// (the unchanged one after Cancel or a swipe down). Main thread only.
    static func presentPicker(key: String, from presenter: UIViewController?, completion: @escaping (Int) -> Void) {
        // A light tap as the picker opens, as the other app gives (P3-18).
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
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
                    // A first selection, or a changed one, is an event of
                    // the schedules' sync (P3-04b, step 4) and of the shields'
                    // (step 5). Every picker comes through here: the native
                    // onboarding's and the Blocker screen's.
                    MainActor.assumeIsolated { ShieldCoordinator.shared.selectionSaved() }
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
/// It does not use `.familyActivityPicker(isPresented:)`, which only reports
/// that the system sheet closed, not whether the user tapped Cancel or Done,
/// so every close would save the selection again (Cancel included). Embedding
/// `FamilyActivityPicker` in our own sheet removes the guesswork: the picker
/// writes into `draft` as the user taps, and Cancel simply drops it. It also
/// avoids presenting the system sheet on top of a sheet of ours, which iOS
/// 18.4 and later dismiss together.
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
