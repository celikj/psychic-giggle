import { registerPlugin } from '@capacitor/core';
import type { TaskAction } from '../lib/taskActions';

/**
 * The web layer's way to the native writer of `tl_tasks` (roadmap P3-01b;
 * docs/research/native-tasks-plan.md, section 2).
 *
 * On iOS native code is the only writer of the to-do list. The web store's
 * task actions keep their API (`useStore.ts`) but hand the matching
 * `TaskAction` over here instead of writing, so the React intro, the
 * onboarding bridge's first item and the widget drain all reach the one
 * writer. Native reads `tl_tasks`, applies the action and stores the result
 * in one step, then sends the events the action causes: the web layer sends
 * none of them there, so each is sent once. A web caller sees the write
 * through the `Store` change event, not in its own render.
 *
 * In the browser build (dev, e2e) nothing here runs: there is no native
 * side, and the web store writes as before. `src/lib/taskWriter.ts` decides.
 *
 * Native impl: `ios/App/App/TasksPlugin.swift` (phase B of P3-01b), over
 * `TaskRules.apply(_:to:)` and `Telemetry.track(_:)` in the `TaskLockKit`
 * package. A native build without the plugin cannot edit to-dos: the call
 * is refused as unimplemented, and the edit does not apply.
 */
export interface NativeTasksApi {
  /**
   * Carries one task action out. Resolves once the new list is stored;
   * rejects, with nothing written, when the action is not one native knows
   * or the stored list could not be fully read.
   */
  apply(options: { action: TaskAction }): Promise<void>;
}

export const NativeTasks = registerPlugin<NativeTasksApi>('Tasks');
