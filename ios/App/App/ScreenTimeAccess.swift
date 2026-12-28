import Foundation

#if canImport(FamilyControls)
import FamilyControls
import ManagedSettings
import SwiftUI
#endif

import UIKit

#if canImport(FamilyControls)
enum ScreenTimeAccess {
    private static var pickerSheetDelegate: PickerSheetDelegate?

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
        case .unauthorized: return "unauthorized"
        @unknown default: return "unknown"
        }
    }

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

    static var mainSelectionCount: Int {
        TaskLockShared.loadSelection().map(selectionCount) ?? 0
    }

    static func presentPicker(key: String, from presenter: UIViewController?, completion: @escaping (Int) -> Void) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let initial = TaskLockShared.loadSelection(key: key) ?? FamilyActivitySelection()
        var finished = false
        weak var sheet: UIViewController?
        let finish: (FamilyActivitySelection?) -> Void = { result in
            guard !finished else { return }
            finished = true
            if let sheet = sheet, sheet.presentingViewController != nil, !sheet.isBeingDismissed {
                sheet.dismiss(animated: true)
            }
            pickerSheetDelegate = nil
            if let result = result, result != initial {
                TaskLockShared.saveSelection(result, key: key)
                if key == TaskLockShared.selectionKey {
                    for context in [ShieldContext.tasks, .schedule] where TaskLockShared.isShielding(context) {
                        TaskLockShared.setShield(context, on: true, selection: result)
                    }
                    MainActor.assumeIsolated { ShieldCoordinator.shared.selectionSaved() }
                }
                completion(selectionCount(result))
            } else {
                completion(selectionCount(initial))
            }
        }
        let host = UIHostingController(rootView: FamilyActivityPickerHost(selection: initial, onFinish: finish))
        host.modalPresentationStyle = .formSheet
        sheet = host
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

private final class PickerSheetDelegate: NSObject, UIAdaptivePresentationControllerDelegate {
    private let onDismiss: () -> Void

    init(onDismiss: @escaping () -> Void) {
        self.onDismiss = onDismiss
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        onDismiss()
    }
}
