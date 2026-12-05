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
  sanitizeProps,
  FUNNEL_EVENTS,
  __resetTelemetryForTests,
  __launchTelemetryForTests,
  type LifecycleDeps,
  type TelemetryProvider,
  type TelemetryValue,
} from './telemetry';
import { Preferences } from '@capacitor/preferences';

function last<T>(list: T[]): T {
  return list[list.length - 1];
}

function recorder() {
  const events: { event: string; props?: Record<string, TelemetryValue> }[] = [];
  const provider: TelemetryProvider = {
    name: 'test',
    init: () => true,
    track: (event, props) => { events.push({ event, props }); },
  };
  return { events, provider };
}

describe('telemetry', () => {
  beforeEach(() => store.clear());

  it('sends nothing when no provider is active', () => {
    __resetTelemetryForTests([]);
    expect(() => telemetry.track('paywall_viewed', { source: 'settings' })).not.toThrow();
  });

  it('fans an event out to every active provider with sanitized props', () => {
    const a = recorder();
    const b = recorder();
    __resetTelemetryForTests([a.provider, b.provider]);
    telemetry.track('paywall_viewed', { source: 'onboarding', skipped: undefined });
    expect(a.events).toEqual([{ event: 'paywall_viewed', props: { source: 'onboarding' } }]);
    expect(b.events).toEqual(a.events);
  });

  it('keeps going when one provider throws', () => {
    const good = recorder();
    const bad: TelemetryProvider = { name: 'bad', init: () => true, track: () => { throw new Error('boom'); } };
    __resetTelemetryForTests([bad, good.provider]);
    telemetry.track('restore_started');
    expect(good.events).toHaveLength(1);
  });

  it('trackOnce fires a milestone once per install, even across concurrent calls', async () => {
    const r = recorder();
    __resetTelemetryForTests([r.provider]);
    const fired = await Promise.all([
      telemetry.trackOnce('first_block_created', { type: 'task' }),
      telemetry.trackOnce('first_block_created', { type: 'daily' }),
    ]);
    // It says whether it fired (P1-14 keys tl_first_locking on it).
    expect(fired).toEqual([true, false]);
    expect(await telemetry.trackOnce('first_block_created', { type: 'task' })).toBe(false);
    expect(r.events).toEqual([{ event: 'first_block_created', props: { type: 'task' } }]);

    // A fresh session (module state reset) still remembers it via storage.
    __resetTelemetryForTests([r.provider]);
    expect(await telemetry.trackOnce('first_block_created', { type: 'task' })).toBe(false);
    expect(r.events).toHaveLength(1);
  });

  it('reports only the error name, once per kind per session', () => {
    const r = recorder();
    __resetTelemetryForTests([r.provider]);
    const err = new SyntaxError('JSON Parse error: Unexpected identifier "my secret task"');
    telemetry.trackError('unhandled_rejection', err);
    telemetry.trackError('unhandled_rejection', err);
    telemetry.trackError('boundary', new TypeError('x'));
    expect(r.events).toEqual([
      { event: 'app_error', props: { kind: 'unhandled_rejection', name: 'SyntaxError' } },
      { event: 'app_error', props: { kind: 'boundary', name: 'TypeError' } },
    ]);
    expect(JSON.stringify(r.events)).not.toContain('secret');
  });
});

describe('sanitizeProps', () => {
  it('drops empty values and non-finite numbers, clamps long strings', () => {
    expect(sanitizeProps({ a: null, b: undefined, c: NaN, d: 3, e: true })).toEqual({ d: 3, e: true });
    expect((sanitizeProps({ s: 'x'.repeat(500) })!.s as string).length).toBe(100);
    expect(sanitizeProps({})).toBeUndefined();
  });
});

describe('FUNNEL_EVENTS', () => {
  it('has no duplicates and uses snake_case', () => {
    expect(new Set(FUNNEL_EVENTS).size).toBe(FUNNEL_EVENTS.length);
    for (const e of FUNNEL_EVENTS) expect(e).toMatch(/^[a-z]+(_[a-z]+)*$/);
  });
});

describe('launch and app lifecycle', () => {
  const CONTEXT = { build: '42', ios_major: '26', distribution: 'testflight' as const };
  /** P1-17: the install cohort and `plan` go on every event (`unknown` until set). */
  const COHORT = { install_week: '2026-W49', days_since_install: '0', plan: 'unknown' };

  function platform(start = '2026-12-04T09:00:00') {
    let t = new Date(start).getTime();
    const handlers: Record<string, () => void> = {};
    const deps: LifecycleDeps = {
      storage: Preferences as unknown as LifecycleDeps['storage'],
      loadContext: async () => CONTEXT,
      onAppState: (event, handler) => { handlers[event] = handler; },
      isVisible: () => true,
      isReload: () => false,
      now: () => t,
    };
    return {
      deps,
      advance: (ms: number) => { t += ms; },
      fire: (event: 'pause' | 'resume') => handlers[event](),
    };
  }

  const flush = () => new Promise(resolve => setTimeout(resolve, 0));

  beforeEach(() => store.clear());

  it('sends appLaunched first, with cohort props, then the cold-start open, then what was queued', async () => {
    const r = recorder();
    const p = platform();
    const launched = __launchTelemetryForTests([r.provider], p.deps);
    telemetry.track('onboarding_started'); // tracked while the context is still loading
    await launched;
    expect(r.events).toEqual([
      {
        event: 'appLaunched',
        props: { ...COHORT, session_index: '1', active_days_total: '1', ...CONTEXT },
      },
      { event: 'app_open', props: { trigger: 'cold_start', since_last_open: 'first', session_index: '1', ...COHORT, ...CONTEXT } },
      { event: 'onboarding_started', props: { ...COHORT, ...CONTEXT } },
    ]);
    // A fresh launch carries no reload tag at all.
    expect(r.events[0].props).not.toHaveProperty('reload');
    expect(r.events[1].props).not.toHaveProperty('reload');
  });

  it('tags the launch and the cold-start open of a page loaded by a reload (P1-13)', async () => {
    const r = recorder();
    const p = platform();
    await __launchTelemetryForTests([r.provider], { ...p.deps, isReload: () => true });
    expect(r.events).toEqual([
      {
        event: 'appLaunched',
        props: { ...COHORT, session_index: '1', active_days_total: '1', reload: true, ...CONTEXT },
      },
      { event: 'app_open', props: { trigger: 'cold_start', since_last_open: 'first', session_index: '1', reload: true, ...COHORT, ...CONTEXT } },
    ]);

    // Only that first open: coming back from the background afterwards is a real open.
    r.events.length = 0;
    p.advance(60_000);
    p.fire('pause');
    p.advance(60_000);
    p.fire('resume');
    await flush();
    expect(r.events.map(e => [e.event, e.props?.reload])).toEqual([
      ['app_background', undefined],
      ['app_open', undefined],
    ]);
  });

  it('a reload while the app is away tags the launch, and still sends no open', async () => {
    const p = platform();
    await __launchTelemetryForTests([recorder().provider], p.deps); // the day's first open
    p.advance(5 * 60_000);

    // The web view reloads while the app is in the background (P1-13's case).
    const r = recorder();
    await __launchTelemetryForTests([r.provider], { ...p.deps, isVisible: () => false, isReload: () => true });
    expect(r.events).toEqual([
      { event: 'appLaunched', props: { ...COHORT, active_days_total: '1', reload: true, ...CONTEXT } },
    ]);
  });

  it('sends webview_reloaded like any other event, with only its enums, booleans and buckets', () => {
    const r = recorder();
    __resetTelemetryForTests([r.provider]);
    telemetry.track('webview_reloaded', { kind: 'process_terminated', nav_type: 'navigate', load_visible: true, restored: false, chain: '1' });
    expect(r.events).toEqual([
      { event: 'webview_reloaded', props: { kind: 'process_terminated', nav_type: 'navigate', load_visible: true, restored: false, chain: '1' } },
    ]);
  });

  it('marks an install that already has 1.0 data as pre', async () => {
    store.set('tl_onboarded', 'true');
    const r = recorder();
    await __launchTelemetryForTests([r.provider], platform().deps);
    expect(r.events[0].props).toMatchObject({ install_week: 'pre', days_since_install: 'pre' });
    expect(store.get('tl_onboarded')).toBe('true');
  });

  it('reports backgrounding with the foreground time, and resumes as opens', async () => {
    const r = recorder();
    const p = platform();
    await __launchTelemetryForTests([r.provider], p.deps);
    r.events.length = 0;

    p.advance(3 * 60_000);
    p.fire('pause');
    p.fire('pause'); // a duplicate signal is not a second close
    p.advance(20 * 60_000);
    p.fire('resume');
    await flush();
    p.advance(5_000);
    p.fire('pause');

    expect(r.events.map(e => [e.event, e.props])).toEqual([
      ['app_background', { foreground: '2-5m', ...COHORT, ...CONTEXT }],
      ['app_open', { trigger: 'resume', since_last_open: '5-30m', session_index: '2', ...COHORT, ...CONTEXT }],
      ['app_background', { foreground: '<10s', ...COHORT, ...CONTEXT }],
    ]);
  });

  it('a page loaded in the background is a launch but not an open; the next resume is', async () => {
    const p = platform();
    await __launchTelemetryForTests([recorder().provider], p.deps); // the day's first open
    p.advance(5 * 60_000);

    // The web view reloads while the app is in the background (P1-13's case).
    const r = recorder();
    await __launchTelemetryForTests([r.provider], { ...p.deps, isVisible: () => false });
    expect(r.events).toEqual([
      { event: 'appLaunched', props: { ...COHORT, active_days_total: '1', ...CONTEXT } },
    ]);

    p.fire('pause'); // already away: not a second close
    p.advance(10 * 60_000);
    p.fire('resume');
    await flush();
    expect(r.events.slice(1)).toEqual([
      { event: 'app_open', props: { trigger: 'resume', since_last_open: '5-30m', session_index: '2', ...COHORT, ...CONTEXT } },
    ]);
  });

  it('puts the install cohort on every event, recomputed when the day changes (P1-17)', async () => {
    const r = recorder();
    // Sunday evening of ISO week 49; the install day.
    const p = platform('2026-12-06T23:59:00');
    await __launchTelemetryForTests([r.provider], p.deps);
    telemetry.track('paywall_viewed', { source: 'settings', trigger: 'user' });
    expect(last(r.events).props).toMatchObject({ install_week: '2026-W49', days_since_install: '0' });

    // Past midnight in the same session: the next day's bucket, same install week.
    p.advance(2 * 60_000);
    telemetry.track('restore_started');
    expect(last(r.events).props).toMatchObject({ install_week: '2026-W49', days_since_install: '1' });
    p.advance(8 * 24 * 3600_000);
    telemetry.track('restore_started');
    expect(last(r.events).props).toMatchObject({ install_week: '2026-W49', days_since_install: '7-13' });
  });

  it('never lets an event overwrite the cohort', async () => {
    const r = recorder();
    await __launchTelemetryForTests([r.provider], platform().deps);
    telemetry.track('restore_started', { install_week: '1999-W01', days_since_install: '90+' });
    expect(last(r.events).props).toMatchObject(COHORT);
  });

  it('sends pre on every event of an install that predates the install date', async () => {
    store.set('tl_tasks', '[]');
    const r = recorder();
    await __launchTelemetryForTests([r.provider], platform().deps);
    telemetry.track('purchase_started', { package: 'annual' });
    expect(last(r.events).props).toMatchObject({ install_week: 'pre', days_since_install: 'pre' });
  });

  it('sends unknown, never an invented date, when the install date cannot be read', async () => {
    const r = recorder();
    const p = platform();
    const broken = {
      ...p.deps.storage,
      get: async () => { throw new Error('unavailable'); },
      keys: async () => { throw new Error('unavailable'); },
      set: async () => { /* nothing */ },
    };
    await __launchTelemetryForTests([r.provider], { ...p.deps, storage: broken });
    telemetry.track('restore_started');
    for (const e of r.events) {
      expect(e.props).toMatchObject({ install_week: 'unknown', days_since_install: 'unknown' });
    }
  });

  it('keeps the cohort labels coarse: no raw dates or day counts', async () => {
    const r = recorder();
    const p = platform('2026-12-04T09:00:00');
    await __launchTelemetryForTests([r.provider], p.deps);
    p.advance(45 * 24 * 3600_000);
    telemetry.track('restore_started');
    const props = last(r.events).props!;
    expect(props.install_week).toMatch(/^\d{4}-W\d{2}$/);
    expect(props.days_since_install).toBe('30-59');
    expect(JSON.stringify(r.events)).not.toMatch(/\d{4}-\d{2}-\d{2}/);
  });

  it('still launches when the build context cannot be read', async () => {
    const r = recorder();
    const p = platform();
    await __launchTelemetryForTests([r.provider], { ...p.deps, loadContext: async () => { throw new Error('no plugin'); } });
    expect(r.events.map(e => e.event)).toEqual(['appLaunched', 'app_open']);
    expect(r.events[0].props).not.toHaveProperty('build');
  });

  it('records the install date even with no provider active', async () => {
    await __launchTelemetryForTests([], platform().deps);
    expect(store.get('tl_install_date')).toBe('"2026-12-04"');
  });

  it('never lets an event overwrite the build context', async () => {
    const r = recorder();
    await __launchTelemetryForTests([r.provider], platform().deps);
    telemetry.track('restore_started', { build: 'spoofed' });
    expect(r.events[r.events.length - 1].props).toMatchObject({ build: '42' });
  });
});

describe('plan and install week (P1-17)', () => {
  beforeEach(() => store.clear());

  const deps = (start = '2026-12-04T09:00:00'): LifecycleDeps => ({
    storage: Preferences as unknown as LifecycleDeps['storage'],
    loadContext: async () => ({ build: '42', ios_major: '26', distribution: 'appstore' }),
    onAppState: () => { /* none */ },
    isVisible: () => true,
    isReload: () => false,
    now: () => new Date(start).getTime(),
  });

  it('puts the plan on every event, unknown until set, and lets no event overwrite it', async () => {
    const r = recorder();
    await __launchTelemetryForTests([r.provider], deps());
    // On every event from the launch on: unknown until the monetization state sets it.
    telemetry.track('restore_started');
    for (const e of r.events) expect(e.props).toMatchObject({ plan: 'unknown' });

    telemetry.setPlan('free');
    telemetry.track('restore_started');
    expect(last(r.events).props).toMatchObject({ plan: 'free' });

    telemetry.setPlan('trial');
    telemetry.track('addTask', { isLocking: 'true', source: 'form', plan: 'premium' });
    expect(last(r.events).props).toMatchObject({ plan: 'trial' });
  });

  it('hands out the install week once the launch has read it', async () => {
    const launched = __launchTelemetryForTests([], deps('2027-01-02T12:00:00'));
    const early = telemetry.installWeek(); // asked while the launch is still reading
    await launched;
    expect(await early).toBe('2026-W53');
    expect(await telemetry.installWeek()).toBe('2026-W53');
  });

  it('remembers when the last app error happened, even with no provider', () => {
    __resetTelemetryForTests([]);
    expect(telemetry.lastErrorAt()).toBeNull();
    telemetry.trackError('boundary', new TypeError('x'));
    expect(typeof telemetry.lastErrorAt()).toBe('number');
  });
});
