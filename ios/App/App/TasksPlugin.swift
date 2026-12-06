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
