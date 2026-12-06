import { describe, it, expect, vi, beforeEach, beforeAll, afterAll } from 'vitest';
import pkg from '../../package.json';
import { createNativeTelemetryProvider, type NativeTelemetryProviderDeps } from './telemetryNative';
import type { NativeTelemetryApi, NativeTelemetryProps } from '../native/telemetry';

/**
 * On a device the web layer forwards to the native telemetry (P2-08b): the
 * provider hands over the keys and the build context once, and passes on what
 * it is given; `telemetry` itself then sends no launch event, touches no
 * stored key and adds no property, because native does all of that
 * (`ios/App/TaskLockKit`, `TelemetryTests`).
 */

type Calls = Record<string, unknown[]>;

function fakePlugin(): NativeTelemetryApi & { calls: Calls } {
  const calls: Calls = {};
  const record = (name: string) => (...args: unknown[]) => {
    calls[name] = [...(calls[name] ?? []), ...args];
  };
  return {
    calls,
    configure: vi.fn((options: unknown) => { record('configure')(options); return Promise.resolve({ enabled: true }); }),
    track: vi.fn((options: unknown) => { record('track')(options); return Promise.resolve(); }),
    trackOnce: vi.fn((options: unknown) => { record('trackOnce')(options); return Promise.resolve({ sent: true }); }),
    setPlan: vi.fn((options: unknown) => { record('setPlan')(options); return Promise.resolve(); }),
    identify: vi.fn((options: unknown) => { record('identify')(options); return Promise.resolve(); }),
    setPersonProperties: vi.fn((options: unknown) => { record('setPersonProperties')(options); return Promise.resolve(); }),
    getInstallWeek: vi.fn(() => { record('getInstallWeek')(); return Promise.resolve({ week: '2026-W49' }); }),
    rememberFirstLocking: vi.fn((options: unknown) => { record('rememberFirstLocking')(options); return Promise.resolve(); }),
    firstShieldProps: vi.fn((options: unknown) => {
      record('firstShieldProps')(options);
      return Promise.resolve({ props: { context: 'tasks', try_now: true } });
    }),
  };
}

const config = { aptabaseKey: 'A-0000000000', isDebug: false, appVersion: '1.1.0', postHogKey: 'phc_test', postHogHost: 'https://eu.i.posthog.com' };
const context = { build: '42', ios_major: '26', distribution: 'appstore' };
const settle = () => new Promise<void>(resolve => setTimeout(resolve, 0));

function providerWith(plugin: NativeTelemetryApi, loadContext: NativeTelemetryProviderDeps['loadContext'] = async () => context) {
  return createNativeTelemetryProvider({ plugin, config: () => config, loadContext });
}

describe('the native telemetry provider', () => {
  it('hands over the keys, the flags and the build context, once', async () => {
    const plugin = fakePlugin();
    const provider = providerWith(plugin);
    expect(provider.init()).toBe(true);
    expect(plugin.calls.configure).toBeUndefined(); // the context is read first
    await settle();
    expect(plugin.calls.configure).toEqual([{ ...config, context }]);
    expect(provider.init()).toBe(true);
    await settle();
    expect(plugin.calls.configure).toHaveLength(1);
  });

  it('does not hold the hand-over for a build context that does not come', async () => {
    vi.useFakeTimers();
    try {
      const plugin = fakePlugin();
      providerWith(plugin, () => new Promise(() => { /* never answers */ })).init();
      await vi.advanceTimersByTimeAsync(2999);
      expect(plugin.calls.configure).toBeUndefined();
      await vi.advanceTimersByTimeAsync(1);
      expect(plugin.calls.configure).toEqual([config]);
    } finally {
      vi.useRealTimers();
    }
  });

  it('is off for the page load when the hand-over fails', async () => {
    const plugin = fakePlugin();
    plugin.configure = vi.fn(() => Promise.reject(new Error('no bridge')));
    const provider = providerWith(plugin);
    expect(provider.init()).toBe(true);
    await settle();
    expect(provider.init()).toBe(false);

    provider.track('addTask', { type: 'task' });
    provider.setPlan('trial');
    provider.identify('$RCAnonymousID:0123456789abcdef0123456789abcdef');
    provider.setPersonProperties({ plan: 'trial' }, false);
    expect(await provider.trackOnce('first_block_created')).toBe(false);
    // The install date is native's bookkeeping, not the providers': it answers all the same.
    expect(await provider.installWeek()).toBe('2026-W49');
    await settle();
    expect(plugin.track).not.toHaveBeenCalled();
    expect(plugin.trackOnce).not.toHaveBeenCalled();
    expect(plugin.setPlan).not.toHaveBeenCalled();
    expect(plugin.identify).not.toHaveBeenCalled();
    expect(plugin.setPersonProperties).not.toHaveBeenCalled();
  });

  it('passes an event on as it was given, sanitized already', () => {
    const plugin = fakePlugin();
    const provider = providerWith(plugin);
    provider.init();
    const props: NativeTelemetryProps = { type: 'task', is_locking: true, count: 2 };
    provider.track('addTask', props);
    provider.track('blocking_enabled');
    expect(plugin.calls.track).toEqual([{ event: 'addTask', props }, { event: 'blocking_enabled' }]);
  });

  it('answers a once milestone with what native says', async () => {
    const plugin = fakePlugin();
    const provider = providerWith(plugin);
    provider.init();
    expect(await provider.trackOnce('first_block_created', { user_set: true })).toBe(true);
    expect(plugin.calls.trackOnce).toEqual([{ event: 'first_block_created', props: { user_set: true } }]);
    plugin.trackOnce = vi.fn(() => Promise.resolve({ sent: false }));
    expect(await provider.trackOnce('first_block_created')).toBe(false);
    plugin.trackOnce = vi.fn(() => Promise.reject(new Error('bridge gone')));
    expect(await provider.trackOnce('first_block_created')).toBe(false);
  });

  it('never identifies with anything but a RevenueCat anonymous app user ID', () => {
    const plugin = fakePlugin();
    const provider = providerWith(plugin);
    provider.init();
    provider.identify('someone@example.com');
    provider.identify('$RCAnonymousID:short');
    provider.identify('$RCAnonymousID:0123456789ABCDEF0123456789ABCDEF');
    provider.identify('$RCAnonymousID:0123456789abcdef0123456789abcdef');
    expect(plugin.calls.identify).toEqual([{ id: '$RCAnonymousID:0123456789abcdef0123456789abcdef' }]);
  });

  it('lets only the allowed person properties through, as the web provider did', () => {
    const plugin = fakePlugin();
    const provider = providerWith(plugin);
    provider.init();
    provider.setPersonProperties({ plan: 'trial' }, false);
    provider.setPersonProperties({ install_week: '2026-W49' }, true);
    provider.setPersonProperties({ plan: 'unknown', install_week: 'unknown', onboarding: 'nope' }, false);
    expect(plugin.calls.setPersonProperties).toEqual([
      { props: { plan: 'trial' }, once: false },
      { props: { install_week: '2026-W49' }, once: true },
    ]);
  });

  it('takes the install week from native, and says unknown when it cannot', async () => {
    const plugin = fakePlugin();
    const provider = providerWith(plugin);
    expect(await provider.installWeek()).toBe('2026-W49');
    plugin.getInstallWeek = vi.fn(() => Promise.reject(new Error('bridge gone')));
    expect(await provider.installWeek()).toBe('unknown');
    plugin.getInstallWeek = vi.fn(async () => ({ week: 7 }) as unknown as { week: string });
    expect(await provider.installWeek()).toBe('unknown');
  });

  it('never throws when the bridge throws in its face', async () => {
    const plugin = fakePlugin();
    for (const name of Object.keys(plugin) as (keyof NativeTelemetryApi)[]) {
      Object.assign(plugin, { [name]: () => { throw new Error('bridge gone'); } });
    }
    const provider = providerWith(plugin);
    expect(() => provider.init()).not.toThrow();
    expect(() => provider.track('addTask')).not.toThrow();
    expect(() => provider.setPlan('free')).not.toThrow();
    expect(() => provider.identify('$RCAnonymousID:0123456789abcdef0123456789abcdef')).not.toThrow();
    expect(() => provider.setPersonProperties({ plan: 'free' }, false)).not.toThrow();
    expect(await provider.trackOnce('first_block_created')).toBe(false);
    expect(await provider.installWeek()).toBe('unknown');
  });
});

// ---- The entry point on a device ----

const stored = new Map<string, string>();
vi.mock('@capacitor/preferences', () => ({
  Preferences: {
    get: async ({ key }: { key: string }) => ({ value: stored.get(key) ?? null }),
    set: async ({ key, value }: { key: string; value: string }) => { stored.set(key, value); },
    keys: async () => ({ keys: [...stored.keys()] }),
  },
}));

/** The App plugin's listener registration: on a device the web layer must not listen for pause and resume any more. */
const appListeners = vi.hoisted(() => vi.fn(() => Promise.resolve({ remove: async () => { /* unused */ } })));
vi.mock('@capacitor/core', () => ({
  Capacitor: { isNativePlatform: () => true },
  registerPlugin: () => ({ addListener: appListeners }),
}));

const bridge = vi.hoisted(() => ({
  configure: vi.fn<(options: unknown) => Promise<{ enabled: boolean }>>(),
  track: vi.fn<(options: { event: string; props?: NativeTelemetryProps }) => Promise<void>>(),
  trackOnce: vi.fn<(options: { event: string; props?: NativeTelemetryProps }) => Promise<{ sent: boolean }>>(),
  setPlan: vi.fn<(options: unknown) => Promise<void>>(),
  identify: vi.fn<(options: { id: string }) => Promise<void>>(),
  setPersonProperties: vi.fn<(options: unknown) => Promise<void>>(),
  getInstallWeek: vi.fn<() => Promise<{ week: string }>>(),
  rememberFirstLocking: vi.fn<(options: unknown) => Promise<void>>(),
  firstShieldProps: vi.fn<(options: unknown) => Promise<{ props: NativeTelemetryProps }>>(),
}));
vi.mock('../native/telemetry', () => ({ NativeTelemetry: bridge }));
vi.mock('../native/buildInfo', () => ({
  loadBuildContext: async () => ({ build: '42', ios_major: '26', distribution: 'appstore' }),
}));

const RC_ID = '$RCAnonymousID:0123456789abcdef0123456789abcdef';
type TelemetryModule = typeof import('./telemetry');
let telemetryModule: TelemetryModule;

beforeAll(async () => {
  vi.stubEnv('VITE_APTABASE_APP_KEY', 'A-0000000000');
  telemetryModule = await import('./telemetry');
  bridge.configure.mockResolvedValue({ enabled: true });
  bridge.track.mockResolvedValue(undefined);
  bridge.trackOnce.mockResolvedValue({ sent: true });
  bridge.setPlan.mockResolvedValue(undefined);
  bridge.identify.mockResolvedValue(undefined);
  bridge.setPersonProperties.mockResolvedValue(undefined);
  bridge.getInstallWeek.mockResolvedValue({ week: '2026-W49' });
});

afterAll(() => {
  vi.unstubAllEnvs();
});

describe('telemetry on a device (P2-08b)', () => {
  beforeEach(async () => {
    stored.clear();
    vi.clearAllMocks();
    bridge.trackOnce.mockResolvedValue({ sent: true });
    telemetryModule.__resetTelemetryForTests([]);
    telemetryModule.telemetry.init({ isReload: () => false });
    await settle();
  });

  it('hands the build its keys, its flags and the build context to native', () => {
    expect(bridge.configure).toHaveBeenCalledTimes(1);
    expect(bridge.configure).toHaveBeenCalledWith({
      aptabaseKey: 'A-0000000000',
      isDebug: import.meta.env.DEV,
      appVersion: pkg.version,
      postHogKey: telemetryModule.POSTHOG_PROJECT_KEY,
      postHogHost: telemetryModule.POSTHOG_API_HOST,
      context: { build: '42', ios_major: '26', distribution: 'appstore' },
    });
  });

  it('sends no launch event, listens for no app state and writes no stored key: native owns the launch', async () => {
    telemetryModule.telemetry.track('addTask');
    await telemetryModule.telemetry.trackOnce('first_block_created', { user_set: true });
    telemetryModule.telemetry.setPlan('free');
    await settle();
    expect(bridge.track.mock.calls.map(call => call[0].event)).toEqual(['addTask']);
    expect(appListeners).not.toHaveBeenCalled();
    // Nothing was written in front of native: not the once-set, not the install date, not the counters.
    expect([...stored.keys()]).toEqual([]);
  });

  it('forwards an event with its own properties, sanitized, and adds nothing', async () => {
    telemetryModule.telemetry.track('paywall_viewed', { source: 'onboarding', skipped: undefined, plan: 'premium', build: '1', long: 'x'.repeat(150) });
    await settle();
    expect(bridge.track).toHaveBeenCalledWith({
      event: 'paywall_viewed',
      props: { source: 'onboarding', plan: 'premium', build: '1', long: 'x'.repeat(100) },
    });
  });

  it('does not wait for anything before the first event', () => {
    telemetryModule.telemetry.track('onboarding_started');
    expect(bridge.track).toHaveBeenCalledTimes(1);
  });

  it('reports an error by its kind and name only', async () => {
    telemetryModule.telemetry.trackError('boundary', new TypeError('secret message'));
    await settle();
    expect(bridge.track).toHaveBeenCalledWith({ event: 'app_error', props: { kind: 'boundary', name: 'TypeError' } });
  });

  it('asks native whether a once milestone is due', async () => {
    expect(await telemetryModule.telemetry.trackOnce('first_block_created', { user_set: true })).toBe(true);
    bridge.trackOnce.mockResolvedValue({ sent: false });
    expect(await telemetryModule.telemetry.trackOnce('first_block_created')).toBe(false);
    await settle();
    expect(bridge.trackOnce.mock.calls.map(call => call[0])).toEqual([
      { event: 'first_block_created', props: { user_set: true } },
      { event: 'first_block_created' },
    ]);
    // The milestone itself is not sent a second time by the web layer.
    expect(bridge.track).not.toHaveBeenCalled();
  });

  it('hands the plan to native', async () => {
    telemetryModule.telemetry.setPlan('trial');
    telemetryModule.telemetry.track('addTask');
    await settle();
    expect(bridge.setPlan).toHaveBeenCalledWith({ plan: 'trial' });
    expect(bridge.track).toHaveBeenCalledWith({ event: 'addTask' });
  });

  it('hands the identity and the person properties to native', async () => {
    telemetryModule.telemetry.identify('someone@example.com');
    telemetryModule.telemetry.identify(RC_ID);
    telemetryModule.telemetry.setPersonProperties({ onboarding: 'completed', plan: 'unknown' }, { once: true });
    await settle();
    expect(bridge.identify).toHaveBeenCalledTimes(1);
    expect(bridge.identify).toHaveBeenCalledWith({ id: RC_ID });
    expect(bridge.setPersonProperties).toHaveBeenCalledWith({ props: { onboarding: 'completed' }, once: true });
  });

  it('takes the install week from native', async () => {
    expect(await telemetryModule.telemetry.installWeek()).toBe('2026-W49');
  });
});
