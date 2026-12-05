import { describe, it, expect, vi, beforeEach } from 'vitest';

// In-memory stand-in for Capacitor Preferences (UserDefaults on device).
const store = new Map<string, string>();
vi.mock('@capacitor/preferences', () => ({
  Preferences: {
    get: async ({ key }: { key: string }) => ({ value: store.get(key) ?? null }),
    set: async ({ key, value }: { key: string; value: string }) => { store.set(key, value); },
    keys: async () => ({ keys: [...store.keys()] }),
  },
}));

import {
  telemetry,
  postHogGate,
  POSTHOG_API_HOST,
  POSTHOG_PROJECT_KEY,
  __resetTelemetryForTests,
  __launchTelemetryForTests,
  type LifecycleDeps,
  type PostHogGateEnv,
  type TelemetryProvider,
  type TelemetryValue,
} from './telemetry';
import {
  createPostHogProvider,
  postHogConfig,
  sanitizePersonProperties,
  MAX_PENDING,
  DENIED_PROPERTIES,
  type PostHogClient,
} from './telemetryPostHog';
import { identityAction, isRevenueCatAnonymousId, syncAnalyticsIdentity } from './analyticsIdentity';
import { createRevenueAttributes, personPropertiesFromAttributes } from './revenueAttributes';

const RC_A = '$RCAnonymousID:' + 'a'.repeat(32);
const RC_B = '$RCAnonymousID:' + '0123456789abcdef0123456789abcdef';

type Call =
  | { op: 'init'; token: string; config: Record<string, unknown> }
  | { op: 'capture'; event: string; props: Record<string, unknown> | null | undefined; options?: Record<string, unknown> }
  | { op: 'identify'; id: string; set?: Record<string, unknown>; setOnce?: Record<string, unknown> }
  | { op: 'reset' };

/** Behaves like posthog-js for what the provider uses: anonymous id until identify, reset starts over. */
function fakePostHog() {
  const calls: Call[] = [];
  let n = 0;
  let distinctId = 'anon-0';
  let identified = false;
  const client: PostHogClient = {
    init(token, config) { calls.push({ op: 'init', token, config }); },
    capture(event, props, options) { calls.push({ op: 'capture', event, props, options }); },
    identify(id, set, setOnce) {
      calls.push({ op: 'identify', id, set, setOnce });
      distinctId = id;
      identified = true;
    },
    reset() {
      calls.push({ op: 'reset' });
      distinctId = `anon-${++n}`;
      identified = false;
    },
    get_distinct_id: () => distinctId,
    _isIdentified: () => identified,
  };
  return { client, calls };
}

const ENABLED = { apiHost: 'https://ph-mock.test' };

/** A provider whose SDK load is under the test's control. */
function provider(opts: { enabled?: typeof ENABLED | null; load?: () => Promise<PostHogClient> } = {}) {
  const sdk = fakePostHog();
  let release: () => void = () => {};
  const loaded = new Promise<void>(r => { release = r; });
  const load = vi.fn(opts.load ?? (() => loaded.then(() => sdk.client)));
  const p = createPostHogProvider({
    token: 'phc_test',
    enabled: () => (opts.enabled === undefined ? ENABLED : opts.enabled),
    load,
    schedule: run => run(),
  });
  return { p, sdk, load, release, flush: async () => { release(); await loaded; await Promise.resolve(); await Promise.resolve(); } };
}

function last<T>(list: T[]): T | undefined {
  return list[list.length - 1];
}

const captures = (calls: Call[]) => calls.filter((c): c is Extract<Call, { op: 'capture' }> => c.op === 'capture');

function recorder() {
  const events: { event: string; props?: Record<string, TelemetryValue> }[] = [];
  const provider: TelemetryProvider = {
    name: 'test',
    init: () => true,
    track: (event, props) => { events.push({ event, props }); },
  };
  return { events, provider };
}

describe('postHogGate (where PostHog may run)', () => {
  const base: PostHogGateEnv = { native: true, screenshotMode: false, dev: false, aptabaseConfigured: true, testHost: undefined };

  it('runs on a device build that has the Aptabase key, against the EU host', () => {
    expect(postHogGate(base)).toEqual({ apiHost: POSTHOG_API_HOST });
    expect(POSTHOG_API_HOST).toBe('https://eu.i.posthog.com');
    expect(POSTHOG_PROJECT_KEY).toMatch(/^phc_/);
  });

  it('is off in exactly the builds Aptabase is off in, and in screenshot mode and dev', () => {
    expect(postHogGate({ ...base, aptabaseConfigured: false })).toBeNull();
    expect(postHogGate({ ...base, screenshotMode: true })).toBeNull();
    expect(postHogGate({ ...base, dev: true })).toBeNull();
  });

  it('in a browser runs only for an e2e mock host, never for PostHog itself', () => {
    const web = { ...base, native: false };
    expect(postHogGate(web)).toBeNull();
    expect(postHogGate({ ...web, testHost: 'https://ph-mock.test' })).toEqual({ apiHost: 'https://ph-mock.test', e2e: true });
    expect(postHogGate({ ...web, testHost: 'https://eu.i.posthog.com' })).toBeNull();
    expect(postHogGate({ ...web, testHost: 'https://us.i.PostHog.com' })).toBeNull();
    expect(postHogGate({ ...web, testHost: true })).toBeNull();
    expect(postHogGate({ ...web, testHost: 'ph-mock.test' })).toBeNull();
    // The screenshot build never sends, even when a test asks.
    expect(postHogGate({ ...web, testHost: 'https://ph-mock.test', screenshotMode: true })).toBeNull();
  });
});

describe('postHogConfig (privacy switches)', () => {
  const c = postHogConfig('https://eu.i.posthog.com');

  it('captures nothing automatically and never reads the page', () => {
    expect(c).toMatchObject({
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
      disable_web_experiments: true,
      mask_all_text: true,
      mask_all_element_attributes: true,
    });
  });

  it('fetches no flags, remote config or scripts, and keeps identity in localStorage', () => {
    expect(c).toMatchObject({
      advanced_disable_flags: true,
      advanced_disable_feature_flags: true,
      disable_external_dependency_loading: true,
      persistence: 'localStorage',
      person_profiles: 'identified_only',
      save_referrer: false,
      save_campaign_params: false,
      api_host: 'https://eu.i.posthog.com',
    });
    expect(c.property_denylist).toEqual(DENIED_PROPERTIES);
    expect(DENIED_PROPERTIES).toContain('$current_url');
    expect(c.disable_compression).toBeUndefined();
    expect(c.opt_out_useragent_filter).toBeUndefined();
    expect(postHogConfig('https://ph-mock.test', { e2e: true })).toMatchObject({ disable_compression: true, opt_out_useragent_filter: true });
  });
});

describe('PostHog provider', () => {
  it('does not load the SDK when the gate is closed', () => {
    const { p, load } = provider({ enabled: null });
    expect(p.init()).toBe(false);
    expect(load).not.toHaveBeenCalled();
  });

  it('queues events until the SDK has loaded, then sends them in order with the same props', async () => {
    const { p, sdk, flush } = provider();
    expect(p.init()).toBe(true);
    p.track('appLaunched', { install_week: '2026-W29', plan: 'unknown' });
    p.track('app_open', { trigger: 'cold_start' });
    expect(sdk.calls).toEqual([]);
    await flush();
    expect(sdk.calls[0]).toMatchObject({ op: 'init', token: 'phc_test', config: { api_host: 'https://ph-mock.test' } });
    expect(captures(sdk.calls).map(c => [c.event, c.props])).toEqual([
      ['appLaunched', { install_week: '2026-W29', plan: 'unknown' }],
      ['app_open', { trigger: 'cold_start' }],
    ]);
    p.track('paywall_viewed', { source: 'settings' });
    expect(last(captures(sdk.calls))).toMatchObject({ event: 'paywall_viewed', props: { source: 'settings' } });
  });

  it('bounds the queue while the SDK loads', async () => {
    const { p, sdk, flush } = provider();
    p.init();
    for (let i = 0; i < MAX_PENDING + 25; i++) p.track('addTask', { i });
    await flush();
    const sent = captures(sdk.calls);
    expect(sent).toHaveLength(MAX_PENDING);
    expect(sent[0].props).toEqual({ i: 0 });
  });

  it('switches itself off when the SDK fails to load, without throwing', async () => {
    const { p, load } = provider({ load: () => Promise.reject(new Error('chunk failed')) });
    p.init();
    p.track('appLaunched');
    await Promise.resolve();
    await Promise.resolve();
    expect(load).toHaveBeenCalledTimes(1);
    expect(() => p.track('app_open')).not.toThrow();
    expect(() => p.identify(RC_A)).not.toThrow();
  });

  it('switches itself off when the SDK init throws', async () => {
    const sdk = fakePostHog();
    sdk.client.init = () => { throw new Error('bad config'); };
    const capture = vi.spyOn(sdk.client, 'capture');
    const p = createPostHogProvider({ token: 't', enabled: () => ENABLED, load: async () => sdk.client, schedule: run => run() });
    p.init();
    p.track('appLaunched');
    await new Promise(r => setTimeout(r, 0));
    p.track('app_open');
    expect(capture).not.toHaveBeenCalled();
  });

  it('a synchronous load error or a throwing capture never reaches the caller', async () => {
    const p1 = createPostHogProvider({ token: 't', enabled: () => ENABLED, load: () => { throw new Error('x'); }, schedule: run => run() });
    expect(() => p1.init()).not.toThrow();
    const { p, sdk, flush } = provider();
    p.init();
    await flush();
    sdk.client.capture = () => { throw new Error('quota'); };
    expect(() => p.track('appLaunched')).not.toThrow();
  });
});

describe('identity (RevenueCat app user ID)', () => {
  it('accepts only RevenueCat anonymous ids', () => {
    expect(isRevenueCatAnonymousId(RC_A)).toBe(true);
    expect(isRevenueCatAnonymousId(RC_B)).toBe(true);
    expect(isRevenueCatAnonymousId('user@example.com')).toBe(false);
    expect(isRevenueCatAnonymousId('$RCAnonymousID:short')).toBe(false);
    expect(isRevenueCatAnonymousId('$RCAnonymousID:' + 'A'.repeat(32))).toBe(false);
    expect(isRevenueCatAnonymousId('')).toBe(false);
    expect(isRevenueCatAnonymousId(undefined)).toBe(false);
  });

  it('identifies once, ignores the same id, and switches (never merges) on a different id', () => {
    expect(identityAction({ distinctId: 'anon', identified: false }, RC_A)).toEqual({ kind: 'identify', id: RC_A });
    expect(identityAction({ distinctId: RC_A, identified: true }, RC_A)).toEqual({ kind: 'none' });
    expect(identityAction({ distinctId: RC_A, identified: true }, RC_B)).toEqual({ kind: 'switch', id: RC_B });
    expect(identityAction({ distinctId: 'anon', identified: false }, 'custom-id')).toEqual({ kind: 'none' });
    expect(identityAction({ distinctId: 'anon', identified: false }, null)).toEqual({ kind: 'none' });
  });

  it('merges the anonymous pre-configure events by identifying the same install', async () => {
    const { p, sdk, flush } = provider();
    p.init();
    p.track('appLaunched');
    p.identify(RC_A);
    p.track('paywall_viewed');
    await flush();
    expect(sdk.calls.map(c => c.op)).toEqual(['init', 'capture', 'identify', 'capture']);
    expect(sdk.calls[2]).toMatchObject({ op: 'identify', id: RC_A });
    expect(sdk.client.get_distinct_id()).toBe(RC_A);
  });

  it('follows a mocked RevenueCat ID change: identify, nothing for the same id, reset + identify for a new one', async () => {
    const { p, sdk, flush } = provider();
    __resetTelemetryForTests([p]);
    p.init();
    await flush();

    let rcId = RC_A;
    const getAppUserID = vi.fn(async () => ({ appUserID: rcId }));
    await syncAnalyticsIdentity(getAppUserID, id => telemetry.identify(id));
    await syncAnalyticsIdentity(getAppUserID, id => telemetry.identify(id)); // e.g. a customer info update
    rcId = RC_B; // e.g. after a restore moved the app to another app user ID
    await syncAnalyticsIdentity(getAppUserID, id => telemetry.identify(id));

    expect(sdk.calls.filter(c => c.op !== 'init').map(c => (c.op === 'identify' ? `identify ${c.id}` : c.op))).toEqual([
      `identify ${RC_A}`,
      'reset',
      `identify ${RC_B}`,
    ]);
    expect(sdk.client.get_distinct_id()).toBe(RC_B);
  });

  it('ignores anything that is not a RevenueCat anonymous id, and RevenueCat errors', async () => {
    const { p, sdk, flush } = provider();
    __resetTelemetryForTests([p]);
    p.init();
    await flush();
    telemetry.identify('someone@example.com');
    telemetry.identify(42);
    await syncAnalyticsIdentity(() => Promise.reject(new Error('not configured')), id => telemetry.identify(id));
    await syncAnalyticsIdentity(() => { throw new Error('sync'); }, id => telemetry.identify(id));
    await syncAnalyticsIdentity(async () => null, id => telemetry.identify(id));
    expect(sdk.calls.filter(c => c.op === 'identify')).toEqual([]);
  });
});

describe('person properties', () => {
  it('keeps only the coarse enums and the install week', () => {
    expect(sanitizePersonProperties({
      plan: 'trial',
      install_week: '2026-W49',
      onboarding: 'skipped',
      first_item: 'typed',
      try_now: 'declined',
      first_shield: 'focus',
      paywall_dismiss: 'too_expensive',
      email: 'a@b.c',
      first_item_title: 'Read a book',
    })).toEqual({
      plan: 'trial', install_week: '2026-W49', onboarding: 'skipped', first_item: 'typed',
      try_now: 'declined', first_shield: 'focus', paywall_dismiss: 'too_expensive',
    });
    expect(sanitizePersonProperties({ plan: 'unknown', install_week: 'unknown', onboarding: 'maybe' })).toEqual({});
    expect(sanitizePersonProperties({ install_week: 'pre' })).toEqual({ install_week: 'pre' });
  });

  it('are never sent while anonymous; they ride on identify, then on the next event', async () => {
    const { p, sdk, flush } = provider();
    p.init();
    await flush();
    p.setPersonProperties({ plan: 'free', install_week: '2026-W49' }, false);
    p.setPersonProperties({ onboarding: 'completed' }, true);
    p.track('appLaunched');
    expect(captures(sdk.calls)[0].options).toBeUndefined();
    p.identify(RC_A);
    expect(last(sdk.calls)).toEqual({
      op: 'identify', id: RC_A, set: { plan: 'free', install_week: '2026-W49' }, setOnce: { onboarding: 'completed' },
    });
    p.setPersonProperties({ plan: 'trial' }, false);
    p.setPersonProperties({ onboarding: 'skipped' }, true);
    p.track('trial_started', { package: 'ANNUAL' });
    expect(last(captures(sdk.calls))).toEqual({
      op: 'capture', event: 'trial_started', props: { package: 'ANNUAL' },
      options: { $set: { plan: 'trial' }, $set_once: { onboarding: 'skipped' } },
    });
    p.track('purchase_completed');
    expect(last(captures(sdk.calls))?.options).toBeUndefined();
  });

  it('carry over to the new person after an ID switch', async () => {
    const { p, sdk, flush } = provider();
    p.init();
    await flush();
    p.identify(RC_A);
    p.setPersonProperties({ plan: 'premium' }, false);
    p.setPersonProperties({ first_shield: 'tasks' }, true);
    p.track('app_open');
    p.identify(RC_B);
    expect(last(sdk.calls)).toEqual({ op: 'identify', id: RC_B, set: { plan: 'premium' }, setOnce: { first_shield: 'tasks' } });
  });

  it('telemetry forwards plan (not unknown) and the install week, only to providers that keep persons', async () => {
    const { p, sdk, flush } = provider();
    const plain = recorder();
    p.init();
    const deps: LifecycleDeps = {
      storage: { get: async () => ({ value: null }), set: async () => {}, keys: async () => ({ keys: [] }) },
      loadContext: async () => ({ build: '42', ios_major: '18', distribution: 'appstore' }),
      onAppState: () => {},
      isVisible: () => true,
      isReload: () => false,
      now: () => new Date(2026, 11, 4, 12).getTime(),
    };
    await __launchTelemetryForTests([plain.provider, p], deps);
    telemetry.setPlan('unknown');
    telemetry.setPlan('trial');
    await flush();
    p.identify(RC_A);
    const identify = sdk.calls.find(c => c.op === 'identify');
    expect(identify).toEqual({ op: 'identify', id: RC_A, set: { install_week: '2026-W49', plan: 'trial' }, setOnce: {} });
    expect(plain.events.every(e => !('$set' in (e.props ?? {})))).toBe(true);
  });

  it('RevenueCat attributes are mirrored without the tl_ prefix, once-ness kept, on every platform', async () => {
    const mirrored: [Record<string, string>, boolean][] = [];
    const attrs = createRevenueAttributes(
      { get: async () => ({ value: null }), set: async () => {} },
      (props, once) => { mirrored.push([props, once]); },
    );
    await attrs.setOnce({ tl_onboarding: 'completed', tl_first_item: 'suggestion', tl_try_now: 'started' });
    await attrs.set({ tl_install_week: '2026-W49' });
    await attrs.setOnce({ tl_paywall_dismiss: 'nope' as never });
    expect(mirrored).toEqual([
      [{ onboarding: 'completed', first_item: 'suggestion', try_now: 'started' }, true],
      [{ install_week: '2026-W49' }, false],
      [{}, true],
    ]);
    expect(personPropertiesFromAttributes({ tl_first_shield: 'focus', other: 'x' })).toEqual({ first_shield: 'focus' });
  });

  it('a throwing mirror never breaks the RevenueCat attribute write', async () => {
    const writes: Record<string, string>[] = [];
    const attrs = createRevenueAttributes(
      { get: async () => ({ value: null }), set: async () => {} },
      () => { throw new Error('boom'); },
    );
    await attrs.connect(async a => { writes.push(a); });
    await attrs.setOnce({ tl_first_shield: 'tasks' });
    expect(writes).toEqual([{ tl_first_shield: 'tasks' }]);
  });
});

describe('dual-send through telemetry.track()', () => {
  beforeEach(() => store.clear());

  it('Aptabase and PostHog get the same event names and props, cohort and plan included', async () => {
    const aptabase = recorder();
    const { p, sdk, flush } = provider();
    p.init();
    const deps: LifecycleDeps = {
      storage: { get: async () => ({ value: null }), set: async () => {}, keys: async () => ({ keys: [] }) },
      loadContext: async () => ({ build: '42', ios_major: '18', distribution: 'appstore' }),
      onAppState: () => {},
      isVisible: () => true,
      isReload: () => false,
      now: () => new Date(2026, 11, 4, 12).getTime(),
    };
    await __launchTelemetryForTests([aptabase.provider, p], deps);
    telemetry.setPlan('free');
    telemetry.track('paywall_viewed', { source: 'settings', trigger: 'user' });
    await flush();
    const posthogEvents = captures(sdk.calls).map(c => ({ event: c.event, props: c.props }));
    expect(posthogEvents).toEqual(aptabase.events);
    expect(posthogEvents.map(e => e.event)).toEqual(['appLaunched', 'app_open', 'paywall_viewed']);
    expect(posthogEvents[2].props).toMatchObject({
      source: 'settings', trigger: 'user', plan: 'free', install_week: '2026-W49', days_since_install: '0',
      build: '42', ios_major: '18', distribution: 'appstore',
    });
  });

  it('a failing PostHog never blocks Aptabase', async () => {
    const aptabase = recorder();
    const broken = createPostHogProvider({
      token: 't', enabled: () => ENABLED, schedule: run => run(),
      load: async () => { throw new Error('offline'); },
    });
    broken.init();
    __resetTelemetryForTests([broken, aptabase.provider]);
    telemetry.track('restore_started');
    telemetry.identify(RC_A);
    telemetry.setPersonProperties({ plan: 'free' }, { once: false });
    expect(aptabase.events.map(e => e.event)).toEqual(['restore_started']);
  });

  it('with the gate closed (no analytics in this build) PostHog sends nothing', () => {
    const aptabase = recorder();
    const { p, load } = provider({ enabled: null });
    // telemetry.init keeps only providers whose init() is true.
    expect(p.init()).toBe(false);
    __resetTelemetryForTests([aptabase.provider]);
    telemetry.track('restore_started');
    expect(load).not.toHaveBeenCalled();
  });
});
