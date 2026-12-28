import Foundation

public enum SaveRefusal {
    public enum Message: Equatable {
        case listNotReadable
        case couldNotSave
    }

    public static let errorKind = "store"

    public static func message(for error: Error) -> Message {
        if let refusal = error as? PersistedStore.StoreError, case .listNotFullyReadable = refusal {
            return .listNotReadable
        }
        return .couldNotSave
    }

    public static func errorName(for error: Error) -> String {
        guard let refusal = error as? PersistedStore.StoreError else { return "other" }
        switch refusal {
        case .listNotFullyReadable: return "list_not_fully_readable"
        case .valueNotReadable: return "value_not_readable"
        case .notOwnedKey, .useUpdateList: return "other"
        }
    }

    public static func report(_ error: Error, to telemetry: Telemetry) {
        telemetry.trackError(kind: errorKind, name: errorName(for: error))
    }
}
