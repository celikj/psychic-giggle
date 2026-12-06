import { registerPlugin } from '@capacitor/core';
import type { DailyAction, HabitAction } from '../lib/itemActions';

/**
 * The web layer's way to the native writers of `tl_dailies`, `tl_habits`
 * and `tl_emergency_pass` (roadmap P3-02;
 * docs/research/native-dailies-habits-plan.md, section 1).
 *
 * On iOS native code is the only writer of those keys. The web store's daily
 * and habit actions and its `startEmergencyPass` keep their API
 * (`useStore.ts`) but hand the matching request over here instead of
 * writing, so the React tabs, the starter builder, the onboarding bridge's
 * first daily and the widget drain all reach the one writer. Native reads
 * the key, applies the action and stores the result in one step, then sends
 * the events the action causes: the web layer sends none of them there, so
 * each is sent once. A web caller sees the write through the `Store` change
 * event, not in its own render.
 *
 * In the browser build (dev, e2e) nothing here runs: there is no native
 * side, and the web store writes as before. `src/lib/itemWriter.ts` decides.
 *
 * Native impl: an `Items` plugin in the App target (P3-02's wiring), a thin
 * adapter over `ItemsBridge` in the `TaskLockKit` package. A native build
 * without the plugin cannot edit dailies or habits: the call is refused as
 * unimplemented, and the edit does not apply.
 */
export type ItemRequest =
  | { kind: 'daily'; action: DailyAction }
  | { kind: 'habit'; action: HabitAction }
  /** Once per day; native reads `tl_strict` and the day itself. */
  | { kind: 'emergency_pass' };

export interface NativeItemsApi {
  /**
   * Carries one request out. Resolves once the new value is stored; rejects,
   * with nothing written, when the request is not one native knows or the
   * stored value could not be fully read.
   */
  apply(request: ItemRequest): Promise<void>;
}

export const NativeItems = registerPlugin<NativeItemsApi>('Items');
