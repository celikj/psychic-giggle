import { init as aptabaseInit, trackEvent as aptabaseTrack } from '@aptabase/web';
import { Store } from './store';
import { App as CapApp } from '@capacitor/app';
import { Capacitor } from '@capacitor/core';
import pkgJson from '../../package.json';
import { loadBuildContext, type BuildContext } from '../native/buildInfo';
import { createUsageTracker, installProps, UNKNOWN_INSTALL, type KeyValueStore } from './telemetryUsage';
import { toLocalDateStr } from './date';
import { bucketForegroundTime } from './telemetryBuckets';
import { createPostHogProvider, sanitizePersonProperties, type PostHogClient, type PersonProperties } from './telemetryPostHog';
import { isRevenueCatAnonymousId } from './analyticsIdentity';
import { createNativeTelemetryProvider, type NativeTelemetryProvider } from './telemetryNative';
import { NativeTelemetry } from '../native/telemetry';

/**
 * The app's single analytics entry point. Components and hooks call
 * `telemetry.track(event, props)` and nothing else — no analytics SDK is
 * imported anywhere outside this file and the provider modules it owns
 * (src/lib/telemetryPostHog.ts), so swapping or adding a provider is a
 * small, local change (implement TelemetryProvider, add it to `providers`).
 *
 * Two providers send: Aptabase (anonymous, aggregate) and, since P1-18,
 * PostHog (the same events and props, per install, on RevenueCat's
 * anonymous app user ID). Both run in exactly the same builds; see
 * `postHogGate`.
 *
 * On a device (P2-08b) neither runs: the events, the once milestones, the
 * plan, the identity and the person properties are handed to the native
 * `Telemetry` (`ios/App/TaskLockKit`), which sends them to both providers,
 * adds the properties every event carries, and owns the launch events, the
 * once-set, the install date and the usage counters. So there is one
 * Aptabase session per process and no event is sent twice. This file stays
 * the single entry point; `telemetryNative.ts` is the only bridge.
 *
 * Privacy rules for every event:
 * - no personal data, no free text the user typed (task/habit titles), and no
 *   app names (Screen Time only ever hands the app opaque tokens anyway)
 * - error reporting sends an error's *name* (e.g. "TypeError"), never its
 *   message, since engine messages can quote the data that failed to parse
 * - counts, durations and dates go out as coarse buckets
 *   (telemetryBuckets.ts), never as raw values
 * - no identifiers: no item, session or device ids
 *
 * Every event also carries `build`, `ios_major` and `distribution` (see
 * src/native/buildInfo.ts), and the install cohort, `install_week` and
 * `days_since_install` (P1-17). Aptabase's anonymous id rotates daily, so
 * these coarse cohort labels, not a persistent id, are what lets a
 * dashboard follow an install week across days. The full event table is
 * docs/telemetry.md.
 */

export type TelemetryValue = string | number | boolean;
export type TelemetryProps = Record<string, TelemetryValue | null | undefined>;

export interface TelemetryProvider {
  readonly name: string;
  /** Returns false when the provider can't run (e.g. no key in this build). */
  init(): boolean;
  track(event: string, props?: Record<string, TelemetryValue>): void | Promise<void>;
  /** Per-person providers only (PostHog): RevenueCat's anonymous app user ID. */
  identify?(id: string): void;
  /** Per-person providers only: coarse person properties (`once`: first value wins). */
  setPersonProperties?(props: PersonProperties, once: boolean): void;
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

/**
 * Revenue learning (P1-17): why the paywall was closed (one optional tap,
 * once per install) and when the system review prompt was asked for. Props
 * in docs/telemetry.md.
 *
 * `weekly_report_viewed` (P2-06b): the native weekly report appeared, from
 * the day-7 offer or from Settings, a funnel step before the paywall it
 * opens. Sent by native code only (`WeeklyReportModel` in TaskLockKit).
 */
export type RevenueEvent = 'paywall_dismiss_reason' | 'review_prompt_requested' | 'weekly_report_viewed';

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

/**
 * True opens and closes (P1-11). `app_open` has `trigger` (`cold_start` |
 * `resume`), `since_last_open` and `session_index`; `app_background` has
 * `foreground`. `appLaunched` (a LegacyEvent) and the cold-start `app_open`
 * carry `reload: true` when the page was loaded by a reload (P1-13). Sent
 * from this file only.
 */
export type LifecycleEvent = 'app_open' | 'app_background';

/**
 * Web view reloads (P1-13): which kind of reload, what the page that went
 * away was doing, and whether its UI was put back. Sent once per load that
 * was a reload, from src/lib/pageSession.ts only.
 */
export type ReloadEvent = 'webview_reloaded';

/** Item lifecycle (P1-11): `type` (task/daily/habit) and `is_locking`. */
export type ItemEvent = 'item_unchecked' | 'item_edited' | 'item_deleted' | 'item_delete_undone';

/** Low-volume feature use (P1-11). Props in docs/telemetry.md. */
export type FeatureEvent =
  | 'notification_permission_result'
  | 'focus_started'
  | 'focus_ended'
  | 'scheduled_block_changed'
  | 'strict_mode_changed'
  | 'emergency_pass_used'
  | 'widget_mark_done';

export type TelemetryEvent = FunnelEvent | LegacyEvent | ShieldEvent | LifecycleEvent | ItemEvent | FeatureEvent | ReloadEvent | RevenueEvent | 'app_error';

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

/**
 * On a device the native telemetry sends (P2-08b): the Aptabase and the
 * PostHog provider below stay off there, and `telemetryNative.ts` forwards.
 * In a browser, and in e2e, they run as before.
 */
const nativeSends = Capacitor.isNativePlatform();

// Injected at build time from the VITE_APTABASE_APP_KEY env var (set from a
// GitHub Actions secret in the release build). Empty when unset — Aptabase
// then stays disabled, which is the correct behaviour for dev/web/CI builds.
const APTABASE_APP_KEY = import.meta.env.VITE_APTABASE_APP_KEY ?? '';

const aptabaseProvider: TelemetryProvider = {
  name: 'aptabase',
  init() {
    if (nativeSends) return false;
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

// PostHog (P1-18). The project key is PostHog's *public* client key, meant
// to ship in apps (it can only send events, not read them), so it lives in
// code. EU cloud: events are stored in the EU.
export const POSTHOG_PROJECT_KEY = 'phc_wmf3DvLyLeJoV8QgpMydnZ2W9wFxkgdaNCfdcD8VgzmN';
export const POSTHOG_API_HOST = 'https://eu.i.posthog.com';

export interface PostHogGateEnv {
  native: boolean;
  screenshotMode: boolean;
  /** Vite dev server or Vitest. */
  dev: boolean;
  /** Web/e2e only: `window.__tlPostHogTestHost`, the mock host a test routes. */
  testHost: unknown;
}

/**
 * Where the web PostHog provider may run: never in screenshot mode or a dev
 * server, never on a device (since P2-08b the native telemetry sends to
 * PostHog there, in the same builds as its Aptabase: the ones with the key),
 * and in a browser only when an e2e test asks for it with a mock host, which
 * must not be PostHog's: tests never reach PostHog.
 */
export function postHogGate(env: PostHogGateEnv): { apiHost: string; e2e?: boolean } | null {
  if (env.screenshotMode || env.dev || env.native) return null;
  if (typeof env.testHost !== 'string' || !/^https?:\/\//.test(env.testHost)) return null;
  if (/posthog\.com/i.test(env.testHost)) return null;
  // e2e: uncompressed, so the test can read what would be sent (postHogConfig).
  return { apiHost: env.testHost, e2e: true };
}

function afterFirstPaint(run: () => void) {
  // Loading the SDK must not compete with the first render.
  if (typeof requestAnimationFrame === 'function') requestAnimationFrame(() => setTimeout(run, 0));
  else setTimeout(run, 0);
}

const postHogProvider: TelemetryProvider = createPostHogProvider({
  token: POSTHOG_PROJECT_KEY,
  enabled: () => postHogGate({
    native: Capacitor.isNativePlatform(),
    screenshotMode: import.meta.env.VITE_SCREENSHOT_MODE === 'true',
    dev: import.meta.env.DEV || import.meta.env.MODE === 'test',
    testHost: typeof window === 'undefined' ? undefined : (window as { __tlPostHogTestHost?: unknown }).__tlPostHogTestHost,
  }),
  // The slim build without external script loading: no autocapture,
  // recording, surveys or heatmaps code in the bundle at all. A separate
  // chunk, loaded after the first paint.
  load: () => import('posthog-js/dist/module.slim.no-external').then(m => m.default as unknown as PostHogClient),
  schedule: afterFirstPaint,
});

/**
 * The native side (P2-08b). On a device, and only there, it gets the keys and
 * the flags of this build, and the build context once
 * `src/native/buildInfo.ts` has read it, and from then on everything this
 * module is asked to track. In a browser, and in e2e, it is never started:
 * the web providers below send, as before.
 */
const nativeForwarder = createNativeTelemetryProvider({
  plugin: NativeTelemetry,
  config: () => ({
    aptabaseKey: APTABASE_APP_KEY,
    isDebug: import.meta.env.DEV,
    appVersion: pkgJson.version,
    postHogKey: POSTHOG_PROJECT_KEY,
    postHogHost: POSTHOG_API_HOST,
  }),
  loadContext: loadBuildContext,
});
const nativeProvider: NativeTelemetryProvider = {
  ...nativeForwarder,
  init: () => nativeSends && nativeForwarder.init(),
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

/**
 * Web/CI only: records events on `window.__tlTelemetryEvents` when a test
 * sets `window.__tlRecordTelemetry = true` before the app loads (Playwright's
 * `addInitScript`), so e2e tests can check what would be sent. Never active
 * on a device.
 */
const e2eRecorderProvider: TelemetryProvider = {
  name: 'e2e-recorder',
  init() {
    if (Capacitor.isNativePlatform() || typeof window === 'undefined') return false;
    return (window as { __tlRecordTelemetry?: unknown }).__tlRecordTelemetry === true;
  },
  track(event, props) {
    const w = window as { __tlTelemetryEvents?: { event: string; props: Record<string, TelemetryValue> }[] };
    (w.__tlTelemetryEvents ??= []).push({ event, props: props ?? {} });
  },
};

const providers: TelemetryProvider[] = [nativeProvider, aptabaseProvider, postHogProvider, consoleProvider, e2eRecorderProvider];

// ---- Core ----

let active: TelemetryProvider[] = [];
let initialized = false;

/** Whether the events of this page leave through the native telemetry. */
function usesNative(): boolean {
  return active.includes(nativeProvider);
}

/** `build`, `ios_major`, `distribution`: merged into every event once known. */
let contextProps: Record<string, TelemetryValue> = {};
/**
 * The install date the launch settled on (`YYYY-MM-DD`, `pre` or
 * `unknown`); `install_week` and `days_since_install` are derived from it
 * for every event at send time. Null until the launch has read it.
 */
let installDate: string | null = null;
let clock: () => number = Date.now;
/** Callbacks waiting for the launch to settle the install week (RevenueCat's `tl_install_week`). */
let installWeekWaiters: ((week: string) => void)[] = [];

/**
 * `plan` on every event (P1-17): `free` · `trial` · `premium`, from the
 * RevenueCat entitlement (src/lib/purchases.ts `planFromCustomerInfo`), or
 * `unknown` until the monetization state has set it (the launch starts it
 * at `unknown`, so it is on every event). Null only in unit tests that skip
 * the launch.
 */
export type PlanStatus = 'free' | 'trial' | 'premium' | 'unknown';
let plan: PlanStatus | null = null;

/** When the last app error was reported this session (any kind), for the review prompt's rules. */
let lastErrorAt: number | null = null;

/**
 * `install_week` and `days_since_install` for an event sent now. Nothing is
 * sent before the launch has settled the date (events wait in `queued`), so
 * `installDate` is only null in unit tests that skip the launch.
 */
function cohortProps(): Record<string, TelemetryValue> {
  if (installDate === null) return {};
  return installProps(installDate, toLocalDateStr(new Date(clock())));
}
/**
 * Events tracked before the build context and launch counters are read
 * (a few ms on device) wait here, so every event carries the context and
 * `appLaunched` stays the first event of a launch.
 */
let contextReady = false;
let queued: { event: TelemetryEvent; props?: TelemetryProps }[] = [];
const MAX_QUEUED = 50;
/** Past this, events go out without whatever context hasn't arrived. */
const CONTEXT_WAIT_MS = 3000;

function send(event: TelemetryEvent, props?: TelemetryProps) {
  // Native adds the cohort, the plan and the context itself, under its own lock.
  if (usesNative()) {
    nativeProvider.track(event, sanitizeProps(props));
    return;
  }
  // Context last, so no event can overwrite it.
  const clean = sanitizeProps({ ...props, ...cohortProps(), ...(plan ? { plan } : {}), ...contextProps });
  for (const p of active) {
    try {
      void p.track(event, clean);
    } catch {
      /* one provider failing must not affect the others or the app */
    }
  }
}

function withTimeout<T>(promise: Promise<T>, ms: number): Promise<T | null> {
  return new Promise(resolve => {
    const timer = setTimeout(() => resolve(null), ms);
    promise.then(
      v => { clearTimeout(timer); resolve(v); },
      () => { clearTimeout(timer); resolve(null); },
    );
  });
}

/** What the app's entry point tells `init()` about this page load. */
export interface LaunchDeps {
  /**
   * This page was loaded by a reload rather than a fresh navigation (P1-13's
   * `isReloadNavigation`). The page session sends its own events through
   * this module, so it hands the answer in instead of being imported here.
   */
  isReload: () => boolean;
}

export interface LifecycleDeps extends LaunchDeps {
  storage: KeyValueStore;
  loadContext: () => Promise<BuildContext>;
  /** Subscribes to the App plugin's `pause` / `resume` (app backgrounded / foregrounded). */
  onAppState: (event: 'pause' | 'resume', handler: () => void) => void;
  /** Whether the page is loading in the foreground (not, e.g., a web view reload while the app is away). */
  isVisible: () => boolean;
  now: () => number;
}

const defaultLifecycleDeps = (): Omit<LifecycleDeps, keyof LaunchDeps> => ({
  storage: Store,
  loadContext: loadBuildContext,
  onAppState: (event, handler) => {
    const subscribed = event === 'pause' ? CapApp.addListener('pause', handler) : CapApp.addListener('resume', handler);
    subscribed.catch(() => { /* plugin unavailable: no lifecycle events */ });
  },
  // Same test as P1-13's page session (`loadVisible`).
  isVisible: () => typeof document === 'undefined' || document.visibilityState !== 'hidden',
  now: Date.now,
});

/**
 * The launch: reads the context and counters, sends `appLaunched` and the
 * cold-start `app_open`, then anything queued meanwhile; from then on sends
 * `app_background` / `app_open` on each pause / resume. Runs even with no
 * provider, so the install date is on record from this build's first run.
 *
 * A page that loads in the background (the web view reloaded while the app
 * was away) sends `appLaunched` but no open: the next `resume` is the open,
 * reported as `resume`.
 *
 * A page loaded by a reload (the web view's content process died, or the app
 * asked for one) sends `appLaunched`, and in the foreground the cold-start
 * `app_open`, a second time. Both then carry `reload: true`, so a dashboard
 * can leave reloads out of launches and opens. It is a navigation-type hint:
 * `webview_reloaded` is the exact report of a reload and its kind.
 */
function startLifecycle(deps: LifecycleDeps): Promise<void> {
  const usage = createUsageTracker(deps.storage, () => new Date(deps.now()));
  clock = deps.now;
  // `plan` is on every event from the start: `unknown` until the
  // monetization state sets it (P1-17).
  plan ??= 'unknown';
  const loadedVisible = deps.isVisible();
  const reloadTag = deps.isReload() ? { reload: true } : {};
  let inForeground = loadedVisible;
  let foregroundSince = deps.now();

  deps.onAppState('pause', () => {
    if (!inForeground) return;
    inForeground = false;
    telemetry.track('app_background', { foreground: bucketForegroundTime(deps.now() - foregroundSince) });
  });
  deps.onAppState('resume', () => {
    if (inForeground) return;
    inForeground = true;
    foregroundSince = deps.now();
    usage.resume()
      .then(props => telemetry.track('app_open', { trigger: 'resume', ...props }))
      .catch(() => { /* best effort */ });
  });

  return Promise.all([
    withTimeout(deps.loadContext(), CONTEXT_WAIT_MS),
    withTimeout(usage.launch(loadedVisible), CONTEXT_WAIT_MS),
  ]).then(([context, launch]) => {
    contextProps = context ? { ...context } : {};
    installDate = launch?.installDate ?? UNKNOWN_INSTALL;
    const week = installProps(installDate, toLocalDateStr(new Date(deps.now()))).install_week;
    setPerson({ install_week: week }, false);
    const waiting = installWeekWaiters;
    installWeekWaiters = [];
    for (const w of waiting) w(week);
    contextReady = true;
    if (active.length === 0) return;
    send('appLaunched', { ...launch?.launch, ...reloadTag });
    if (loadedVisible) send('app_open', { trigger: 'cold_start', ...launch?.open, ...reloadTag });
    const pending = queued;
    queued = [];
    for (const q of pending) send(q.event, q.props);
  });
}

/** Forwards coarse person properties to the providers that keep persons (PostHog). */
function setPerson(props: Record<string, unknown>, once: boolean) {
  const clean = sanitizePersonProperties(props);
  if (Object.keys(clean).length === 0) return;
  for (const p of active) {
    try {
      p.setPersonProperties?.(clean, once);
    } catch {
      /* best effort */
    }
  }
}

const ONCE_KEY = 'tl_telemetry_once';
let oncePromise: Promise<Set<string>> | null = null;

function loadOnceSet(): Promise<Set<string>> {
  if (!oncePromise) {
    oncePromise = Store.get({ key: ONCE_KEY })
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
  init(launch: LaunchDeps) {
    if (initialized) return;
    initialized = true;
    active = providers.filter(p => {
      try {
        return p.init();
      } catch {
        return false; // a provider that fails to start just stays off
      }
    });
    exposeE2eHooks();
    if (usesNative()) {
      // Native owns the launch (P2-08b): it sends `appLaunched` once per
      // process and the opens, and keeps the install date. Nothing to wait for.
      plan ??= 'unknown';
      contextReady = true;
      return;
    }
    // Providers never send anything on their own — without an explicit first
    // event (appLaunched, sent by the lifecycle once the context is read),
    // sessions/DAU would show zero activity.
    void startLifecycle({ ...defaultLifecycleDeps(), ...launch });
  },

  track(event: TelemetryEvent, props?: TelemetryProps) {
    if (active.length === 0) return;
    if (!contextReady) {
      if (queued.length < MAX_QUEUED) queued.push({ event, props });
      return;
    }
    send(event, props);
  },

  /**
   * Fire an event at most once per install (persisted), for funnel
   * milestones like the first locking item — so a user who repeats a step
   * counts once, not once per repetition.
   */
  /** Resolves true when the event was sent now, false when it had been already. */
  async trackOnce(event: TelemetryEvent, props?: TelemetryProps): Promise<boolean> {
    if (usesNative()) return nativeProvider.trackOnce(event, sanitizeProps(props));
    const seen = await loadOnceSet();
    if (seen.has(event)) return false;
    seen.add(event);
    Store.set({ key: ONCE_KEY, value: JSON.stringify([...seen]) }).catch(() => { /* best effort */ });
    this.track(event, props);
    return true;
  },

  /**
   * The subscription state that goes out as `plan` on every later event
   * (P1-17). Coarse on purpose: no product, price or renewal details.
   */
  setPlan(next: PlanStatus) {
    plan = next;
    if (usesNative()) {
      // Native puts it on every later event and on PostHog's person.
      nativeProvider.setPlan(next);
      return;
    }
    // P1-18: also PostHog's `plan` person property (`unknown` is left out).
    setPerson({ plan: next }, false);
  },

  /**
   * RevenueCat's anonymous app user ID, once RevenueCat is configured and
   * whenever it may have changed (P1-18). Only PostHog uses it, as its
   * distinct_id; anything that isn't a RevenueCat anonymous id is ignored
   * (src/lib/analyticsIdentity.ts). Never throws.
   */
  identify(revenueCatAppUserId: unknown) {
    if (!isRevenueCatAnonymousId(revenueCatAppUserId)) return;
    for (const p of active) {
      try {
        p.identify?.(revenueCatAppUserId);
      } catch {
        /* best effort */
      }
    }
  },

  /**
   * Coarse person properties for PostHog (P1-18): the enums in
   * `PERSON_PROPERTY_VALUES` and the install week, nothing else. `once`:
   * the first value wins (milestones). Never throws.
   */
  setPersonProperties(props: PersonProperties, opts: { once: boolean }) {
    setPerson(props, opts.once);
  },

  /**
   * The install week (`2026-W49`, `pre` or `unknown`) once the launch has
   * read the install date; at once if it already has. For RevenueCat's
   * `tl_install_week`, so both layers use the same label.
   */
  installWeek(): Promise<string> {
    if (usesNative()) return nativeProvider.installWeek();
    if (installDate !== null) {
      return Promise.resolve(installProps(installDate, toLocalDateStr(new Date(clock()))).install_week);
    }
    return new Promise(resolve => { installWeekWaiters.push(resolve); });
  },

  /** Epoch ms of the last app error this session, or null (P1-17: no review prompt right after one). */
  lastErrorAt(): number | null {
    return lastErrorAt;
  },

  /** Privacy-safe crash signal: the error's name only, once per kind per session. */
  trackError(kind: 'boundary' | 'unhandled_rejection' | 'window_error', error: unknown) {
    lastErrorAt = clock();
    const name = error instanceof Error ? error.name : typeof error;
    const key = `${kind}:${name}`;
    if (reportedErrors.has(key)) return;
    reportedErrors.add(key);
    this.track('app_error', { kind, name });
  },
};

/**
 * e2e only: with PostHog running against a test's mock host in a browser
 * (never on a device, see `postHogGate`), lets the test drive the identity
 * and person-property paths that need RevenueCat on a device.
 */
function exposeE2eHooks() {
  if (Capacitor.isNativePlatform() || typeof window === 'undefined' || !active.includes(postHogProvider)) return;
  (window as { __tlTelemetryTest?: unknown }).__tlTelemetryTest = {
    identify: (id: string) => telemetry.identify(id),
    setPersonProperties: (props: PersonProperties, once: boolean) => telemetry.setPersonProperties(props, { once }),
  };
}

/** Test-only: reset module state between tests (context ready, nothing merged in). */
export function __resetTelemetryForTests(withProviders: TelemetryProvider[] = []) {
  active = withProviders;
  initialized = withProviders.length > 0;
  contextProps = {};
  installDate = null;
  installWeekWaiters = [];
  plan = null;
  lastErrorAt = null;
  clock = Date.now;
  contextReady = true;
  queued = [];
  oncePromise = null;
  reportedErrors.clear();
}

/** Test-only: a fresh launch with these providers and stand-in platform hooks. */
export function __launchTelemetryForTests(withProviders: TelemetryProvider[], deps: LifecycleDeps): Promise<void> {
  __resetTelemetryForTests(withProviders);
  initialized = true;
  contextReady = false;
  return startLifecycle(deps);
}
