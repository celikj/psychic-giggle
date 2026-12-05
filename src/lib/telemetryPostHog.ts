/**
 * The PostHog provider (P1-18): the same events as Aptabase, through the
 * same `telemetry.track()`, but on a stable per-install identity so funnels
 * and retention can be read per person. Only src/lib/telemetry.ts uses this
 * file; no other module talks to PostHog.
 *
 * What it sends: the event name and the exact props Aptabase gets, plus
 * PostHog's own device/OS/library properties from an allowlist
 * (`beforeSend`: no URL, referrer or campaign keys anywhere, including
 * `$set_once`; GeoIP disabled per event). The distinct_id is PostHog's random anonymous id until
 * RevenueCat is configured, then RevenueCat's anonymous app user ID
 * (`$RCAnonymousID:<32 hex>`, see src/lib/analyticsIdentity.ts). Person
 * properties are the coarse enums in `PERSON_PROPERTY_VALUES` only.
 *
 * What it never does: autocapture (clicks, inputs, DOM text), pageviews,
 * page leaves, session recording, surveys, heatmaps, dead clicks, exception
 * capture, web vitals, feature flags or remote config. The slim
 * `no-external` build is used, so most of those features aren't even in the
 * bundle, and it never loads scripts from PostHog's servers. The options
 * below switch the rest off explicitly, so nothing can be turned on from the
 * PostHog project settings either.
 *
 * Failure isolation: the SDK is loaded with a dynamic `import()` after the
 * first paint; until it's ready, calls wait in a bounded queue
 * (`MAX_PENDING`, oldest kept). A load or init failure switches the provider
 * off for the page; every SDK call is wrapped, so nothing here can throw
 * into the app or delay another provider. Offline, posthog-js keeps failed
 * batches in memory only and retries them at most 3 times (10 for server
 * errors) with backoff; anything not sent when the app is killed is lost,
 * by design (no unbounded on-disk queue).
 */

import type { TelemetryValue } from './telemetry';
import { identityAction } from './analyticsIdentity';

/** The person properties PostHog may receive, and their allowed values. */
export const PERSON_PROPERTY_VALUES = {
  plan: ['free', 'trial', 'premium'],
  onboarding: ['completed', 'skipped'],
  first_item: ['typed', 'suggestion', 'none'],
  try_now: ['started', 'declined', 'locked_by_item', 'unavailable'],
  first_shield: ['tasks', 'schedule', 'focus'],
  paywall_dismiss: ['too_expensive', 'maybe_later', 'not_needed', 'other', 'skipped'],
} as const;

export type PersonPropertyKey = keyof typeof PERSON_PROPERTY_VALUES | 'install_week';
export type PersonProperties = Partial<Record<PersonPropertyKey, string>>;

const ISO_WEEK = /^\d{4}-W\d{2}$/;

/** Keeps only allowed keys and values. `install_week`: an ISO week or `pre` (never `unknown`). */
export function sanitizePersonProperties(input: Record<string, unknown>): PersonProperties {
  const out: PersonProperties = {};
  for (const [key, value] of Object.entries(input)) {
    if (typeof value !== 'string') continue;
    if (key === 'install_week') {
      if (value === 'pre' || ISO_WEEK.test(value)) out.install_week = value;
      continue;
    }
    const allowed = (PERSON_PROPERTY_VALUES as Record<string, readonly string[]>)[key];
    if (allowed?.includes(value)) out[key as PersonPropertyKey] = value;
  }
  return out;
}

/**
 * Default PostHog properties that describe the page rather than the app (in
 * the app the URL is always `capacitor://localhost/…`). The SDK's
 * `property_denylist` drops them from event properties, but the SDK also
 * puts URL, referrer and campaign keys into `$set_once` (on `$identify` and
 * the first identified event of a page load), which the denylist doesn't
 * reach. `beforeSend` below is what guarantees none of them leaves the
 * device: it keeps only allowlisted keys everywhere. This list is the
 * first line and what the tests check is absent.
 */
export const DENIED_PROPERTIES = [
  '$current_url',
  '$host',
  '$pathname',
  '$referrer',
  '$referring_domain',
  '$initial_current_url',
  '$initial_host',
  '$initial_pathname',
  '$initial_referrer',
  '$initial_referring_domain',
  '$session_entry_url',
  '$session_entry_host',
  '$session_entry_pathname',
  '$session_entry_referrer',
  '$session_entry_referring_domain',
  '$raw_user_agent',
];

/**
 * The PostHog properties an event may keep, besides the app's own props of
 * that event: library, OS, device type and screen, language and time zone,
 * PostHog's random ids (`$device_id`, `$session_id`, `$window_id`, and on
 * `$identify` the anonymous id being merged), and its own bookkeeping.
 * Everything else the SDK adds (URLs, referrers, campaign parameters,
 * anything a future version starts adding) is removed by `beforeSend`.
 */
export const ALLOWED_POSTHOG_PROPERTIES: readonly string[] = [
  'token',
  'distinct_id',
  '$os',
  '$os_version',
  '$browser',
  '$browser_version',
  '$browser_type',
  '$device',
  '$device_type',
  '$screen_height',
  '$screen_width',
  '$viewport_height',
  '$viewport_width',
  '$browser_language',
  '$browser_language_prefix',
  '$timezone',
  '$timezone_offset',
  '$lib',
  '$lib_version',
  '$lib_custom_api_host',
  '$lib_rate_limit_remaining_tokens',
  '$sdk_dist_channel',
  '$config_defaults',
  '$configured_session_timeout_ms',
  '$initialization_time',
  '$insert_id',
  '$time',
  '$device_id',
  '$had_persisted_distinct_id',
  '$session_id',
  '$window_id',
  '$anon_distinct_id',
  '$user_id',
  '$is_identified',
  '$process_person_profile',
  '$geoip_disable',
];

/** What posthog-js hands `before_send` (its CaptureResult, the parts used here). */
export interface OutgoingEvent {
  event: string;
  properties: Record<string, unknown>;
  $set?: Record<string, unknown>;
  $set_once?: Record<string, unknown>;
  [key: string]: unknown;
}

/**
 * The last word on what leaves the device (posthog-js `before_send`):
 * - event properties: only `ALLOWED_POSTHOG_PROPERTIES` and the keys the
 *   app itself passed for this event (`appKeys`);
 * - `$set` / `$set_once` (top level or inside properties): only the person
 *   properties in `PERSON_PROPERTY_VALUES` with allowed values;
 * - `$geoip_disable: true` on every event, so PostHog's GeoIP
 *   transformation derives no location from the request IP;
 * - `$unset` dropped.
 * Pure apart from reading `appKeys`; never mutates its input.
 */
export function beforeSend(event: OutgoingEvent, appKeys: ReadonlySet<string>): OutgoingEvent {
  const properties: Record<string, unknown> = {};
  for (const [k, v] of Object.entries(event.properties ?? {})) {
    if (k === '$set' || k === '$set_once') {
      if (v && typeof v === 'object') properties[k] = sanitizePersonProperties(v as Record<string, unknown>);
      continue;
    }
    if (ALLOWED_POSTHOG_PROPERTIES.includes(k) || (appKeys.has(k) && !k.startsWith('$'))) properties[k] = v;
  }
  properties.$geoip_disable = true;
  const out: OutgoingEvent = { ...event, properties };
  delete out.$unset;
  if (event.$set) out.$set = sanitizePersonProperties(event.$set);
  if (event.$set_once) out.$set_once = sanitizePersonProperties(event.$set_once);
  return out;
}

/** The posthog-js calls this provider makes (the real SDK satisfies it). */
export interface PostHogClient {
  init(token: string, config: Record<string, unknown>): unknown;
  capture(event: string, properties?: Record<string, unknown> | null, options?: Record<string, unknown>): unknown;
  identify(id: string, set?: Record<string, unknown>, setOnce?: Record<string, unknown>): void;
  reset(): void;
  get_distinct_id(): string;
  _isIdentified(): boolean;
}

/** The SDK options. Exported so a test can check every privacy switch. */
/**
 * `e2e`: a browser test against a mock host (never on a device): send
 * uncompressed so the test can read the batches, and don't drop events from
 * headless Chromium's user agent as a bot.
 */
export function postHogConfig(
  apiHost: string,
  opts: { e2e?: boolean; appKeys?: () => ReadonlySet<string> } = {},
): Record<string, unknown> {
  const appKeys = opts.appKeys ?? (() => new Set<string>());
  return {
    api_host: apiHost,
    // Identity and storage: one install = one id, kept in localStorage so it
    // survives web view reloads (P1-13) and app restarts. No cookies.
    persistence: 'localStorage',
    person_profiles: 'identified_only',
    // Nothing captured automatically.
    autocapture: false,
    capture_pageview: false,
    capture_pageleave: false,
    rageclick: false,
    capture_dead_clicks: false,
    capture_heatmaps: false,
    enable_heatmaps: false,
    capture_exceptions: false,
    capture_performance: false,
    disable_session_recording: true,
    disable_surveys: true,
    disable_surveys_automatic_display: true,
    disable_product_tours: true,
    disable_conversations: true,
    disable_web_experiments: true,
    disable_scroll_properties: true,
    // Never DOM text or attributes, should anything ever read the page.
    mask_all_text: true,
    mask_all_element_attributes: true,
    mask_personal_data_properties: true,
    // No URLs, referrers or campaign parameters.
    save_referrer: false,
    save_campaign_params: false,
    property_denylist: DENIED_PROPERTIES,
    // The allowlist that actually guarantees it (see `beforeSend`), incl.
    // `$set_once` and `$geoip_disable`. If it throws, the SDK drops the event.
    before_send: (event: OutgoingEvent | null) => (event ? beforeSend(event, appKeys()) : null),
    // No feature flags and no remote config: nothing is fetched, and the
    // project settings can't switch any capture on remotely.
    advanced_disable_flags: true,
    advanced_disable_feature_flags: true,
    advanced_disable_feature_flags_on_first_load: true,
    advanced_disable_toolbar_metrics: true,
    disable_external_dependency_loading: true,
    opt_in_site_apps: false,
    // Errors are ours to swallow, not to log to the console.
    on_request_error: () => { /* best effort */ },
    ...(opts.e2e ? { disable_compression: true, opt_out_useragent_filter: true } : {}),
  };
}

export interface PostHogProviderDeps {
  /** Whether PostHog may run in this build and page (see `postHogGate` in telemetry.ts). */
  enabled: () => { apiHost: string; e2e?: boolean } | null;
  token: string;
  /** Loads the SDK (a dynamic import in the app, a fake in unit tests). */
  load: () => Promise<PostHogClient>;
  /** Runs the load after the first paint (immediately in unit tests). */
  schedule: (run: () => void) => void;
}

/** Calls waiting for the SDK. Bounded: past this, new calls are dropped. */
export const MAX_PENDING = 100;

type Op = (client: PostHogClient) => void;

export function createPostHogProvider(deps: PostHogProviderDeps) {
  let client: PostHogClient | null = null;
  let failed = false;
  let pending: Op[] = [];
  /** Person properties waiting for the next event or identify (never sent while anonymous). */
  let personSet: PersonProperties = {};
  let personSetOnce: PersonProperties = {};
  /** The keys of the props being captured right now, for `beforeSend` (capture runs it synchronously). */
  let appKeys: ReadonlySet<string> = new Set();
  /** Everything set this page load, so a new person after an ID switch gets it too. */
  let knownSet: PersonProperties = {};
  let knownSetOnce: PersonProperties = {};

  const run = (op: Op) => {
    if (failed) return;
    if (!client) {
      if (pending.length < MAX_PENDING) pending.push(op);
      return;
    }
    try {
      op(client);
    } catch {
      /* one failed call must not reach the app */
    }
  };

  const takePerson = (c: PostHogClient): Record<string, unknown> | undefined => {
    // Person properties only go to an identified person: an anonymous
    // install would otherwise get a profile of its own before the merge.
    if (!c._isIdentified()) return undefined;
    const hasSet = Object.keys(personSet).length > 0;
    const hasOnce = Object.keys(personSetOnce).length > 0;
    if (!hasSet && !hasOnce) return undefined;
    const options = { ...(hasSet ? { $set: personSet } : {}), ...(hasOnce ? { $set_once: personSetOnce } : {}) };
    personSet = {};
    personSetOnce = {};
    return options;
  };

  return {
    name: 'posthog',

    init(): boolean {
      const gate = deps.enabled();
      if (!gate) return false;
      deps.schedule(() => {
        let loading: Promise<PostHogClient>;
        try {
          loading = deps.load();
        } catch {
          failed = true;
          pending = [];
          return;
        }
        loading.then(sdk => {
          sdk.init(deps.token, postHogConfig(gate.apiHost, { e2e: gate.e2e, appKeys: () => appKeys }));
          client = sdk;
          const queued = pending;
          pending = [];
          for (const op of queued) run(op);
        }).catch(() => {
          failed = true;
          pending = [];
        });
      });
      return true;
    },

    track(event: string, props?: Record<string, TelemetryValue>) {
      run(c => {
        const person = takePerson(c);
        appKeys = new Set(Object.keys(props ?? {}));
        try {
          c.capture(event, props ?? {}, person);
        } finally {
          appKeys = new Set();
        }
      });
    },

    /**
     * RevenueCat's app user ID is known (or changed). First time: identify,
     * which merges this install's anonymous events into the person. A
     * different ID later: start a fresh person, never merge two.
     */
    identify(id: string) {
      run(c => {
        const action = identityAction({ distinctId: c.get_distinct_id(), identified: c._isIdentified() }, id);
        if (action.kind === 'none') return;
        // Person properties describe this install, so after a switch the new
        // person gets the ones already sent to the old one as well.
        const set = action.kind === 'switch' ? { ...knownSet, ...personSet } : { ...personSet };
        const setOnce = action.kind === 'switch' ? { ...knownSetOnce, ...personSetOnce } : { ...personSetOnce };
        // reset() gives a new anonymous id but keeps PostHog's `$device_id`
        // property (the install's first random id). It does not merge the
        // persons; it's not a join key either.
        if (action.kind === 'switch') c.reset();
        personSet = {};
        personSetOnce = {};
        c.identify(action.id, set, setOnce);
      });
    },

    /** Person properties for the next event (`once`: PostHog's `$set_once`, first value wins). */
    setPersonProperties(props: PersonProperties, once: boolean) {
      const clean = sanitizePersonProperties(props);
      if (Object.keys(clean).length === 0) return;
      if (once) {
        personSetOnce = { ...clean, ...personSetOnce };
        knownSetOnce = { ...clean, ...knownSetOnce };
      } else {
        personSet = { ...personSet, ...clean };
        knownSet = { ...knownSet, ...clean };
      }
    },
  };
}
