import Foundation

#if canImport(FamilyControls)
import FamilyControls
import ManagedSettings
import SwiftUI
#endif

import TaskLockKit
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

    private static func remembered(besides key: String) -> [ApplicationToken] {
        let others = [TaskLockShared.selectionKey, TaskLockShared.focusSelectionKey]
            .filter { $0 != key }
            .compactMap { TaskLockShared.loadSelection(key: $0)?.applicationTokens }
            .flatMap(AppTokens.sorted)
        return AppListRules.remembered(chosen: TaskLockShared.loadRecentApps(), before: others, older: [])
    }

    static func presentPicker(key: String, addsOnly: Bool = false, from presenter: UIViewController?, completion: @escaping (Int) -> Void) {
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
                TaskLockShared.saveRecentApps(AppListRules.remembered(
                    chosen: AppTokens.sorted(result.applicationTokens),
                    before: AppTokens.sorted(initial.applicationTokens),
                    older: TaskLockShared.loadRecentApps()
                ))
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
        let host = UIHostingController(rootView: AppListHost(
            title: key == TaskLockShared.focusSelectionKey ? AppListText.focusTitle : AppListText.mainTitle,
            selection: initial,
            remembered: remembered(besides: key),
            addsOnly: addsOnly,
            onCatalog: {
                guard let panel = sheet?.sheetPresentationController else { return }
                panel.animateChanges { panel.selectedDetentIdentifier = .large }
            },
            onFinish: finish
        ))
        host.modalPresentationStyle = .formSheet
        host.sheetPresentationController?.detents = [.medium(), .large()]
        host.sheetPresentationController?.prefersGrabberVisible = true
        host.sheetPresentationController?.prefersEdgeAttachedInCompactHeight = true
        sheet = host
        let sheetDelegate = PickerSheetDelegate { finish(nil) }
        pickerSheetDelegate = sheetDelegate
        host.presentationController?.delegate = sheetDelegate
        guard let presenter else {
            finish(nil)
            return
        }
        presenter.present(host, animated: true)
        if presenter.presentedViewController !== host { finish(nil) }
    }
}

enum AppTokens {
    static func id<Token: Encodable>(_ token: Token) -> String {
        (try? JSONEncoder().encode(token))?.base64EncodedString() ?? ""
    }

    static func sorted(_ tokens: Set<ApplicationToken>) -> [ApplicationToken] {
        tokens.map { (id($0), $0) }.sorted { $0.0 < $1.0 }.map(\.1)
    }

    static func item(_ token: ApplicationToken) -> AppListItem {
        AppListItem(id: id(token), icon: AnyView(Label(token).labelStyle(.iconOnly)), name: AnyView(Label(token).labelStyle(.titleOnly)))
    }

    static func item(_ token: ActivityCategoryToken) -> AppListItem {
        AppListItem(id: id(token), icon: AnyView(Label(token).labelStyle(.iconOnly)), name: AnyView(Label(token).labelStyle(.titleOnly)))
    }

    static func item(_ token: WebDomainToken) -> AppListItem {
        AppListItem(id: id(token), icon: AnyView(Label(token).labelStyle(.iconOnly)), name: AnyView(Label(token).labelStyle(.titleOnly)))
    }

    static func items(_ selection: FamilyActivitySelection, added: [String] = []) -> [AppListItem] {
        let all = selection.applicationTokens.map(item) + selection.categoryTokens.map(item) + selection.webDomainTokens.map(item)
        let byId = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return AppListRules.ordered(Set(byId.keys), added: added).compactMap { byId[$0] }
    }

    static func adding(_ kept: FamilyActivitySelection, to selection: FamilyActivitySelection) -> FamilyActivitySelection {
        var whole = selection
        whole.applicationTokens.formUnion(kept.applicationTokens)
        whole.categoryTokens.formUnion(kept.categoryTokens)
        whole.webDomainTokens.formUnion(kept.webDomainTokens)
        return whole
    }

    static func remove(_ id: String, from selection: inout FamilyActivitySelection) {
        selection.applicationTokens = selection.applicationTokens.filter { Self.id($0) != id }
        selection.categoryTokens = selection.categoryTokens.filter { Self.id($0) != id }
        selection.webDomainTokens = selection.webDomainTokens.filter { Self.id($0) != id }
    }
}

@MainActor
enum LockedApps {
    static let builder = LockedAppsBuilder { items() }

    private static var cache: (data: Data, items: [AppListItem])?

    private static func items() -> [AppListItem] {
        guard let data = TaskLockShared.defaults?.data(forKey: TaskLockShared.selectionKey) else { return [] }
        if let cache, cache.data == data { return cache.items }
        guard let selection = TaskLockShared.loadSelection() else { return [] }
        let items = AppTokens.items(selection)
        cache = (data, items)
        return items
    }
}

private struct AppListHost: View {
    let title: String
    let remembered: [ApplicationToken]
    let onCatalog: @MainActor () -> Void
    let onFinish: (FamilyActivitySelection?) -> Void
    private let startsEmpty: Bool
    private let kept: FamilyActivitySelection

    @State private var draft: FamilyActivitySelection
    @State private var added: [String] = []

    init(title: String, selection: FamilyActivitySelection, remembered: [ApplicationToken], addsOnly: Bool, onCatalog: @escaping @MainActor () -> Void, onFinish: @escaping (FamilyActivitySelection?) -> Void) {
        self.title = title
        self.remembered = remembered
        self.onCatalog = onCatalog
        self.onFinish = onFinish
        kept = addsOnly ? selection : FamilyActivitySelection()
        startsEmpty = ScreenTimeAccess.selectionCount(selection) == 0
        _draft = State(initialValue: selection)
    }

    private var suggestions: [ApplicationToken] {
        AppListRules.suggestions(remembered: remembered, chosen: draft.applicationTokens)
    }

    var body: some View {
        AppListScreen(
            title: title,
            items: AppTokens.items(draft, added: added),
            suggestions: suggestions.map(AppTokens.item),
            kept: Set(AppTokens.items(kept).map(\.id)),
            startsInCatalog: startsEmpty && remembered.isEmpty,
            add: { id in
                guard let token = suggestions.first(where: { AppTokens.id($0) == id }) else { return }
                draft.applicationTokens.insert(token)
            },
            remove: { AppTokens.remove($0, from: &draft) },
            cancel: { onFinish(nil) },
            save: { onFinish(AppTokens.adding(kept, to: draft)) },
            catalogOpened: onCatalog
        ) {
            FamilyActivityPicker(selection: $draft)
        }
        .onChange(of: draft) { before, now in
            let whole = AppTokens.adding(kept, to: now)
            guard whole == now else {
                draft = whole
                return
            }
            let known = Set(AppTokens.items(before).map(\.id))
            let current = AppTokens.items(now).map(\.id)
            added = added.filter(current.contains) + current.filter { !known.contains($0) && !added.contains($0) }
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
