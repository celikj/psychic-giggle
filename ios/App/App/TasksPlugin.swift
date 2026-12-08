import Capacitor
import Foundation
import TaskLockKit

/// The native half of the `Tasks` bridge (roadmap P3-01b): `src/native/tasks.ts`.
///
/// `apply({ action })` carries out one of the web layer's task actions on iOS,
/// where native code is the only writer of `tl_tasks`. The action is
/// `TaskRules.Action`, decoded from the JSON the web layer sends (a type or a
/// member this build does not know is refused); it is applied to the stored
/// list through `TaskRules.apply(_:to:)`, which reads, changes and stores the
/// list in one step; and the events it causes are sent once through
/// `Telemetry`, here and never by the web layer (docs/research/native-tasks-plan.md,
/// section 2).
///
/// The work is done on the main thread: `Telemetry` is main thread only, and
/// the native Tasks screen's model, which shows the change, is main actor. The
/// call resolves once the new list is stored. It rejects, with nothing
/// written, when the action is not one this build knows or the stored list
/// could not be fully read; the web layer drops such a call and never writes
/// the key itself (`src/lib/taskWriter.ts`).
///
/// Registered by hand in `MainViewController.capacitorDidLoad()`.
@objc(TasksPlugin)
public class TasksPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "TasksPlugin"
    public let jsName = "Tasks"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "apply", returnType: CAPPluginReturnPromise),
    ]

    /// `apply({ action })`: resolves once the new list is stored; rejects with `INVALID_ACTION` or `TASKS_LIST_UNREADABLE`, with nothing written.
    @objc func apply(_ call: CAPPluginCall) {
        let action: TaskRules.Action
        do {
            guard let members = call.getObject("action") else {
                throw DecodingError.dataCorrupted(DecodingError.Context(codingPath: [], debugDescription: "a task action is needed"))
            }
            action = try JSONDecoder().decode(TaskRules.Action.self, from: try JSONSerialization.data(withJSONObject: members))
        } catch {
            // The error names the member that was missing or mis-typed, never what was typed.
            call.reject("Not a task action this build could read", "INVALID_ACTION", error)
            return
        }
        Task { @MainActor in
            do {
                let result = try TaskRules.apply(action, to: PersistedStore.shared)
                Telemetry.shared.track(result)
                call.resolve()
            } catch {
                call.reject("The to-do list could not be changed", "TASKS_LIST_UNREADABLE", error)
            }
        }
    }
}

/// The native half of the `Items` bridge (roadmap P3-02): `src/native/items.ts`.
///
/// `apply({ kind, action })` carries out one of the web store's daily, habit
/// or emergency-pass requests on iOS, where native code is the only writer of
/// `tl_dailies`, `tl_habits` and `tl_emergency_pass`. A thin adapter over
/// `ItemsBridge` (TaskLockKit), which decodes the request, applies it through
/// the one writer of its key and sends the events it causes, once. Rejects,
/// with nothing written, when the request is not one this build knows
/// (`INVALID_ACTION`) or the stored value could not be fully read
/// (`ITEMS_UNREADABLE`); the web layer drops such a call and never writes the
/// key itself (`src/lib/itemWriter.ts`).
///
/// In this file, next to `TasksPlugin`, so the App target needs no new file.
/// Registered by hand in `MainViewController.capacitorDidLoad()`.
@objc(ItemsPlugin)
public class ItemsPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "ItemsPlugin"
    public let jsName = "Items"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "apply", returnType: CAPPluginReturnPromise),
    ]

    /// `apply({ kind, action? })`: resolves once the new value is stored; rejects with `INVALID_ACTION` or `ITEMS_UNREADABLE`, with nothing written.
    @objc func apply(_ call: CAPPluginCall) {
        let request: ItemsBridge.Request
        do {
            let action = try call.getObject("action").map { try JSONSerialization.data(withJSONObject: $0) }
            request = try ItemsBridge.request(kind: call.getString("kind"), action: action)
        } catch {
            // The error names the member that was missing or mis-typed, never what was typed.
            call.reject("Not an item request this build could read", "INVALID_ACTION", error)
            return
        }
        Task { @MainActor in
            do {
                try ItemsBridge.carryOut(request)
                call.resolve()
            } catch {
                call.reject("The item could not be changed", "ITEMS_UNREADABLE", error)
            }
        }
    }
}

/// The native half of the `Blocker` bridge (roadmap P3-04b):
/// `src/native/blocker.ts`.
///
/// `apply({ kind, ... })` carries out, on iOS, the onboarding channel's
/// `start_focus`, `end_focus` and `apps_chosen` and the React intro's
/// fallback for the same three: a thin adapter over `BlockerBridge`
/// (TaskLockKit), which decodes the request, writes the key through its one
/// writer, reaches the shield coordinator and sends the events it causes,
/// once. Rejects, with nothing written, when the request is not one this
/// build knows (`INVALID_REQUEST`) or the stored value could not be fully
/// read (`BLOCKER_UNREADABLE`); the web layer drops such a call.
///
/// `takeFirstShield` hands over the context of the first shield the
/// coordinator applied (plan section 7), once: the web layer records it as
/// the RevenueCat milestone, whose writer it stays. The `firstShield` event
/// only says there is one to take.
///
/// In this file, next to `ItemsPlugin`, so the App target needs no new file.
/// Registered by hand in `MainViewController.capacitorDidLoad()`.
@objc(BlockerPlugin)
public class BlockerPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "BlockerPlugin"
    public let jsName = "Blocker"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "apply", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "takeFirstShield", returnType: CAPPluginReturnPromise),
    ]

    /**
     * Listener event: the coordinator applied the install's first shield
     * (P1-14) and kept its context for the web layer to record. Carries
     * `{ context }`; the web layer calls `takeFirstShield` when it arrives.
     */
    static let firstShieldEvent = "firstShield"

    /// Keeps the one registered instance, for the coordinator's nudge.
    private static weak var current: BlockerPlugin?

    override public func load() {
        BlockerPlugin.current = self
    }

    /// `apply({ kind, ... })`: resolves with `{ started }` for a start, with nothing for the rest; rejects with `INVALID_REQUEST` or `BLOCKER_UNREADABLE`, with nothing written.
    @objc func apply(_ call: CAPPluginCall) {
        let request: BlockerBridge.Request
        do {
            // The request's members, as the web layer sent them; what the kind does not read is ignored.
            var members: [String: Any] = [:]
            for key in ["minutes", "tryNow", "reason", "count", "hadSelection"] {
                if let value = call.options[key] { members[key] = value }
            }
            request = try BlockerBridge.request(kind: call.getString("kind"), fields: JSONSerialization.data(withJSONObject: members))
        } catch {
            // The error names the member that was missing or mis-typed, never what was typed.
            call.reject("Not a blocker request this build could read", "INVALID_REQUEST", error)
            return
        }
        Task { @MainActor in
            do {
                switch try BlockerBridge.carryOut(request, shield: ShellBlockerScreenTime.shared) {
                case let .started(started): call.resolve(["started": started])
                case .done: call.resolve()
                }
            } catch {
                call.reject("The blocker key could not be changed", "BLOCKER_UNREADABLE", error)
            }
        }
    }

    /// The coordinator's nudge: the web layer takes the context when it is ready.
    static func firstShieldApplied(context: String) {
        current?.notifyListeners(firstShieldEvent, data: ["context": context])
    }

    /// `takeFirstShield()`: resolves with `{ context }`, or with nothing when none is kept.
    @objc func takeFirstShield(_ call: CAPPluginCall) {
        Task { @MainActor in
            call.resolve(ShieldCoordinator.shared.takeFirstShield().map { context in ["context": context] as [String: Any] } ?? [:])
        }
    }
}
