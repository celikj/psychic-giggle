import { init as aptabaseInit, trackEvent as aptabaseTrack } from '@aptabase/web';
import { Preferences } from '@capacitor/preferences';
import pkgJson from '../../package.json';

/**
 * The app's single analytics entry point. Components and hooks call
 * `telemetry.track(event, props)` and nothing else — no analytics SDK is
 * imported anywhere outside this file, so swapping or adding a provider is a
 * one-file change (implement TelemetryProvider, add it to `providers`).
 *
 * Privacy rules for every event:
 * - no personal data, no free text the user typed (task/habit titles), and no
 *   app names (Screen Time only ever hands the app opaque tokens anyway)
 * - error reporting sends an error's *name* (e.g. "TypeError"), never its
 *   message, since engine messages can quote the data that failed to parse
 */

export type TelemetryValue = string | number | boolean;
export type TelemetryProps = Record<string, TelemetryValue | null | undefined>;

export interface TelemetryProvider {
  readonly name: string;
  /** Returns false when the provider can't run (e.g. no key in this build). */
  init(): boolean;
  track(event: string, props?: Record<string, TelemetryValue>): void | Promise<void>;
}

/**
 * Activation and monetization funnel, in the order a new user moves through
 * it. Kept as one list so the dashboard funnel and the code can't drift.
 */
export const FUNNEL_EVENTS = [
  'onboarding_started',
  'onboarding_step_viewed',
  'onboarding_skipped',
  'screen_time_auth_requested',
  'screen_time_auth_granted',
  'screen_time_auth_denied',
  'screen_time_auth_failed',
  'screen_time_apps_selected',
  'screen_time_apps_picker_dismissed',
  'blocking_enabled',
  'blocking_disabled',
  'onboarding_completed',
  'starter_setup_completed',
  'starter_setup_skipped',
  'first_block_created',
  'first_shield_applied',
  'paywall_viewed',
  // Reserved for PR #18's empty-offerings report (named offeringsUnavailable
  // there; rename that call when merging).
  'offerings_unavailable',
  'paywall_dismissed',
  'purchase_started',
  'trial_started',
  'purchase_completed',
  'purchase_cancelled',
  'purchase_pending',
  'purchase_failed',
  'restore_started',
  'restore_completed',
  'restore_failed',
] as const;

export type FunnelEvent = typeof FUNNEL_EVENTS[number];

/** Engagement events that predate the funnel naming; kept for continuity. */
export type LegacyEvent =
  | 'appLaunched'
  | 'addTask'
  | 'completeTask'
  | 'addHabit'
  | 'checkoffHabit'
  | 'addDaily'
  | 'checkoffDaily'
  | 'applyFreeze';

/**
 * Block screen settings (P1-03): `{ setting: 'theme', theme }` or
 * `{ setting: 'message', has_message }`. Never the message text.
 */
export type ShieldEvent = 'shield_customized';

export type TelemetryEvent = FunnelEvent | LegacyEvent | ShieldEvent | 'app_error';

const MAX_STRING = 100;

/** Drops empty values and clamps strings, so a stray long value can't bloat an event. */
export function sanitizeProps(props?: TelemetryProps): Record<string, TelemetryValue> | undefined {
  if (!props) return undefined;
  const out: Record<string, TelemetryValue> = {};
  for (const [k, v] of Object.entries(props)) {
    if (v === null || v === undefined) continue;
    if (typeof v === 'number' && !Number.isFinite(v)) continue;
    out[k] = typeof v === 'string' ? v.slice(0, MAX_STRING) : v;
  }
  return Object.keys(out).length > 0 ? out : undefined;
}

// ---- Providers ----

// Injected at build time from the VITE_APTABASE_APP_KEY env var (set from a
// GitHub Actions secret in the release build). Empty when unset — Aptabase
// then stays disabled, which is the correct behaviour for dev/web/CI builds.
const APTABASE_APP_KEY = import.meta.env.VITE_APTABASE_APP_KEY ?? '';

const aptabaseProvider: TelemetryProvider = {
  name: 'aptabase',
  init() {
    if (!APTABASE_APP_KEY || APTABASE_APP_KEY.includes('YOUR')) return false;
    // isDebug must be explicit: the SDK otherwise infers it from
    // `location.hostname === "localhost"`, and Capacitor serves the app from
    // capacitor://localhost — so every production event was being flagged
    // as debug and hidden from the dashboard's default (release) view.
    aptabaseInit(APTABASE_APP_KEY, { appVersion: pkgJson.version, isDebug: import.meta.env.DEV });
    return true;
  },
  track(event, props) {
    // trackEvent is async; never let a network failure surface as an
    // unhandled rejection.
    return aptabaseTrack(event, props).catch(() => { /* best effort */ });
  },
};

/** Dev-only: echoes events to the console so funnels can be checked locally. */
const consoleProvider: TelemetryProvider = {
  name: 'console',
  init() {
    return import.meta.env.DEV && import.meta.env.MODE !== 'test';
  },
  track(event, props) {
    console.debug('[telemetry]', event, props ?? {});
  },
};

const providers: TelemetryProvider[] = [aptabaseProvider, consoleProvider];

// ---- Core ----

let active: TelemetryProvider[] = [];
let initialized = false;

const ONCE_KEY = 'tl_telemetry_once';
let oncePromise: Promise<Set<string>> | null = null;

function loadOnceSet(): Promise<Set<string>> {
  if (!oncePromise) {
    oncePromise = Preferences.get({ key: ONCE_KEY })
      .then(({ value }) => {
        const parsed = value ? JSON.parse(value) : [];
        return new Set<string>(Array.isArray(parsed) ? parsed : []);
      })
      .catch(() => new Set<string>());
  }
  return oncePromise;
}

/** Error kinds already reported this session — one report per kind is plenty. */
const reportedErrors = new Set<string>();

export const telemetry = {
  init() {
    if (initialized) return;
    initialized = true;
    active = providers.filter(p => {
      try {
        return p.init();
      } catch {
        return false; // a provider that fails to start just stays off
      }
    });
    // Providers never send anything on their own — without an explicit first
    // event, sessions/DAU would show zero activity.
    this.track('appLaunched');
  },

  track(event: TelemetryEvent, props?: TelemetryProps) {
    if (active.length === 0) return;
    const clean = sanitizeProps(props);
    for (const p of active) {
      try {
        void p.track(event, clean);
      } catch {
        /* one provider failing must not affect the others or the app */
      }
    }
  },

  /**
   * Fire an event at most once per install (persisted), for funnel
   * milestones like the first locking item — so a user who repeats a step
   * counts once, not once per repetition.
   */
  async trackOnce(event: TelemetryEvent, props?: TelemetryProps) {
    const seen = await loadOnceSet();
    if (seen.has(event)) return;
    seen.add(event);
    Preferences.set({ key: ONCE_KEY, value: JSON.stringify([...seen]) }).catch(() => { /* best effort */ });
    this.track(event, props);
  },

  /** Privacy-safe crash signal: the error's name only, once per kind per session. */
  trackError(kind: 'boundary' | 'unhandled_rejection' | 'window_error', error: unknown) {
    const name = error instanceof Error ? error.name : typeof error;
    const key = `${kind}:${name}`;
    if (reportedErrors.has(key)) return;
    reportedErrors.add(key);
    this.track('app_error', { kind, name });
  },
};

/** Test-only: reset module state between tests. */
export function __resetTelemetryForTests(withProviders: TelemetryProvider[] = []) {
  active = withProviders;
  initialized = withProviders.length > 0;
  oncePromise = null;
  reportedErrors.clear();
}
