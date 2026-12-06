/**
 * The native provider (P2-08b): on a device the web layer's events, once
 * milestones, plan, identity and person properties are handed to the native
 * `Telemetry` (ios/App/TaskLockKit) through `src/native/telemetry.ts`, which
 * sends them to Aptabase and to PostHog and adds what every event carries.
 * With this provider there is one Aptabase SDK and one session per process,
 * and no event is sent by both layers.
 *
 * This file is the only module besides `telemetry.ts` and `firstSession.ts`
 * that talks to the native side. It adds nothing to an event: the properties
 * arrive sanitized from `telemetry.ts` and go on as they are, and the person
 * properties are checked against the same allowlist the web provider used.
 *
 * Failure isolation: a call is never awaited by the app and never rejects
 * into it. If the hand-over of the keys fails, the provider switches itself
 * off for the page load, and `trackOnce` then answers false rather than
 * pretending an event was sent.
 *
 * Order: the bridge carries calls out in the order they were made. Events
 * tracked before the hand-over reached native wait there (at most 50), after
 * the launch's own events, so nothing is lost and `appLaunched` stays first.
 */
import type { TelemetryProvider, TelemetryValue } from './telemetry';
import { sanitizePersonProperties, type PersonProperties } from './telemetryPostHog';
import { isRevenueCatAnonymousId } from './analyticsIdentity';
import type { NativeTelemetryApi, NativeTelemetryConfig, NativeTelemetryContext } from '../native/telemetry';

/** Past this the build context is left out of the hand-over rather than held for. */
export const CONTEXT_WAIT_MS = 3000;

export interface NativeTelemetryProviderDeps {
  plugin: NativeTelemetryApi;
  /** The keys and the flags of this build. */
  config: () => NativeTelemetryConfig;
  /** `build`, `ios_major` and `distribution` (src/native/buildInfo.ts). */
  loadContext: () => Promise<NativeTelemetryContext>;
}

export interface NativeTelemetryProvider extends TelemetryProvider {
  /** Required here, optional in `TelemetryProvider`: native keeps a person. */
  identify(id: string): void;
  setPersonProperties(props: PersonProperties, once: boolean): void;
  /** Resolves true when native sent the event now, false when it had been already (or cannot send). */
  trackOnce(event: string, props?: Record<string, TelemetryValue>): Promise<boolean>;
  setPlan(plan: 'free' | 'trial' | 'premium' | 'unknown'): void;
  /** `2026-W49`, `pre` or `unknown`, as native settled it. */
  installWeek(): Promise<string>;
}

function withTimeout<T>(promise: Promise<T>, ms: number): Promise<T | null> {
  return new Promise(resolve => {
    const timer = setTimeout(() => resolve(null), ms);
    promise.then(
      value => { clearTimeout(timer); resolve(value); },
      () => { clearTimeout(timer); resolve(null); },
    );
  });
}

/** Best effort, like every provider: a rejected call is dropped, never thrown. */
function attempt(run: () => Promise<unknown>): void {
  try {
    void run().catch(() => { /* best effort */ });
  } catch {
    /* best effort */
  }
}

export function createNativeTelemetryProvider(deps: NativeTelemetryProviderDeps): NativeTelemetryProvider {
  let started = false;
  let failed = false;

  return {
    name: 'native',

    init(): boolean {
      if (started) return !failed;
      started = true;
      try {
        void withTimeout(deps.loadContext(), CONTEXT_WAIT_MS)
          .then(context => deps.plugin.configure({ ...deps.config(), ...(context ? { context } : {}) }))
          .catch(() => { failed = true; });
      } catch {
        failed = true;
      }
      return true;
    },

    track(event, props) {
      if (failed) return;
      attempt(() => deps.plugin.track({ event, ...(props ? { props } : {}) }));
    },

    trackOnce(event, props) {
      if (failed) return Promise.resolve(false);
      try {
        return deps.plugin.trackOnce({ event, ...(props ? { props } : {}) })
          .then(result => result.sent === true)
          .catch(() => false);
      } catch {
        return Promise.resolve(false);
      }
    },

    setPlan(plan) {
      if (failed) return;
      attempt(() => deps.plugin.setPlan({ plan }));
    },

    identify(id) {
      if (failed || !isRevenueCatAnonymousId(id)) return;
      attempt(() => deps.plugin.identify({ id }));
    },

    setPersonProperties(props: PersonProperties, once: boolean) {
      if (failed) return;
      const clean = sanitizePersonProperties(props);
      if (Object.keys(clean).length === 0) return;
      attempt(() => deps.plugin.setPersonProperties({ props: clean, once }));
    },

    installWeek() {
      // Asked whatever became of the hand-over: native records the install date even in a build that sends nothing.
      try {
        return deps.plugin.getInstallWeek()
          .then(result => (typeof result.week === 'string' ? result.week : 'unknown'))
          .catch(() => 'unknown');
      } catch {
        return Promise.resolve('unknown');
      }
    },
  };
}
