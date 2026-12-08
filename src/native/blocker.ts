import { registerPlugin, type PluginListenerHandle } from '@capacitor/core';

/**
 * The web layer's way to the native writers of `tl_focus`,
 * `tl_focus_telemetry` and `tl_screentime_enabled` (roadmap P3-04b;
 * docs/research/native-blocker-plan.md, section 7).
 *
 * On iOS native code drives every Screen Time effect, and the native Blocker
 * tab writes the Blocker keys. Two web callers remain on a device, the
 * onboarding channel's handlers of `start_focus`, `end_focus` and
 * `apps_chosen` and the React intro's fallback for the same three, and both
 * come through here: the request is applied to the stored value, the focus
 * shield goes to the coordinator, and the events are sent natively, once.
 * The web layer writes nothing and sends nothing for it; it shows the result
 * through the `Store` change event.
 *
 * In the browser build (dev, e2e) nothing here runs: there is no native
 * side, and the web store writes as before. `src/lib/blockerWriter.ts`
 * decides.
 *
 * Native impl: a `Blocker` plugin in the App target (`TasksPlugin.swift`),
 * a thin adapter over `BlockerBridge` in the `TaskLockKit` package. A native
 * build without the plugin cannot start a session or turn blocking on: the
 * call is refused as unimplemented, and the web layer drops it.
 */
export type BlockerRequest =
  /** A session of `minutes`; `tryNow` is the first run's one-off lock (P1-14). */
  | { kind: 'start_focus'; minutes: number; tryNow: boolean }
  /** `cancelled` by the user, or `start_failed` when native refused a start. */
  | { kind: 'cancel_focus'; reason: 'cancelled' | 'start_failed' }
  /** Apple's picker closed with `count` selected; `hadSelection`: whether the main selection had anything before it opened. Native applies the first-selection rule itself. */
  | { kind: 'apps_chosen'; count: number; hadSelection: boolean };

/** What native answers: `{ started }` for a start, nothing (`{}` or `undefined`) for the rest. */
export type BlockerOutcome = { started?: boolean } | undefined;

/** The context of the install's first shield (P1-14), as `first_shield_applied` names it. */
export type FirstShieldContext = 'tasks' | 'schedule' | 'focus';

export interface NativeBlockerApi {
  /**
   * Carries one request out. Resolves once the new value is stored; rejects,
   * with nothing written, when the request is not one native knows or the
   * stored value could not be fully read.
   */
  apply(request: BlockerRequest): Promise<BlockerOutcome>;
  /**
   * The context of the first shield native applied, once: the web layer
   * records it as the RevenueCat milestone (`tl_rc_attributes` stays its
   * key). Resolves with nothing when none is kept. The `firstShield` event
   * only says there is one to take: it is taken when the page is ready, after
   * a reload, and when the event arrives.
   */
  takeFirstShield(): Promise<{ context?: FirstShieldContext }>;
  /** Fired when the coordinator applied the install's first shield and kept its context. */
  addListener(eventName: 'firstShield', listener: (data: { context: FirstShieldContext }) => void): Promise<PluginListenerHandle>;
}

export const NativeBlocker = registerPlugin<NativeBlockerApi>('Blocker');
