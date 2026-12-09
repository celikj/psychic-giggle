import Foundation

/// What a screen says, and what `app_error` gets, when `PersistedStore` refuses
/// one of its writes (a follow-up of the final migration audit). One rule for
/// every tab: a list that holds an element this build cannot read is refused
/// wherever it is changed, and the refusal is said the same way each time, with
/// the two ways out (a backup, or "Reset app data" in Settings).
public enum SaveRefusal {
    /// The message the screen shows for a refused write.
    public enum Message: Equatable {
        /// The list holds an element this build cannot read, or is no list at all
        /// (`PersistedStore.StoreError.listNotFullyReadable`): nothing in it can be
        /// changed on this device until a backup is imported or the app data is
        /// reset. The screen's alert offers the Settings tab.
        case listNotReadable
        /// Any other refusal: nothing was saved.
        case couldNotSave
    }

    /// `app_error`'s `kind` for a write the store refused.
    public static let errorKind = "store"

    /// Which message a screen shows for a refused write.
    public static func message(for error: Error) -> Message {
        if let refusal = error as? PersistedStore.StoreError, case .listNotFullyReadable = refusal {
            return .listNotReadable
        }
        return .couldNotSave
    }

    /// `app_error`'s `name` for a refused write: the store's own case, never what
    /// it carries (no key, no count).
    public static func errorName(for error: Error) -> String {
        guard let refusal = error as? PersistedStore.StoreError else { return "other" }
        switch refusal {
        case .listNotFullyReadable: return "list_not_fully_readable"
        case .valueNotReadable: return "value_not_readable"
        case .notOwnedKey, .useUpdateList: return "other"
        }
    }

    /// Reports a refused write through `Telemetry.trackError`: `app_error` with
    /// the kind and the name above, once per kind and name per session, and the
    /// review prompt's error reading. No typed content: a refusal carries a key
    /// and a count, and neither is sent.
    public static func report(_ error: Error, to telemetry: Telemetry) {
        telemetry.trackError(kind: errorKind, name: errorName(for: error))
    }
}
