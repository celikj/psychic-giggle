/**
 * useMonetization on a device (P2-05b): a thin hook over the native store
 * (`src/native/monetization.ts`). The web layer hands the key over, reads the
 * state, follows its changes and forwards the subscriber attributes; it never
 * calls RevenueCat itself. The public shape is the browser path's. React is a
 * stand-in that keeps state per hook slot across renders.
 */
import { describe, it, expect, vi, beforeEach, beforeAll, afterAll } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';
import type { PurchasesPackage } from '@revenuecat/purchases-capacitor';
import type { MonetizationApi, NativeMonetizationState } from '../native/monetization';
import type { MonetizationState } from './useMonetization';

const ROOT = fileURLToPath(new URL('../..', import.meta.url));
const KEY = 'VITE_REVENUECAT_APPLE_KEY';

const h = vi.hoisted(() => ({
  cursor: 0,
  states: [] as unknown[],
  refs: [] as unknown[],
  effects: [] as unknown[],
  cleanups: [] as Array<(() => void) | undefined>,
}));

vi.mock('react', () => ({
  useState: (init: unknown) => {
    const i = h.cursor++;
    if (!(i in h.states)) h.states[i] = typeof init === 'function' ? (init as () => unknown)() : init;
    const set = (value: unknown) => {
      h.states[i] = typeof value === 'function' ? (value as (prev: unknown) => unknown)(h.states[i]) : value;
    };
    return [h.states[i], set];
  },
  useRef: (init: unknown) => {
    const i = h.cursor++;
    if (!(i in h.refs)) h.refs[i] = { current: init };
    return h.refs[i];
  },
  useCallback: (fn: unknown) => fn,
  useEffect: (fn: () => void | (() => void), deps: unknown[]) => {
    const i = h.cursor++;
    const before = h.effects[i] as unknown[] | undefined;
    const changed = !before || deps.length !== before.length || deps.some((dep, k) => dep !== before[k]);
    if (changed) {
      h.cleanups[i]?.();
      h.cleanups[i] = undefined;
      const cleanup = fn();
      if (cleanup) h.cleanups[i] = cleanup;
    }
    h.effects[i] = deps;
  },
}));

const plugins = vi.hoisted(() => ({ Monetization: null as unknown }));
vi.mock('@capacitor/core', () => ({
  Capacitor: { isNativePlatform: () => true, getPlatform: () => 'ios' },
  registerPlugin: (name: string) => (name === 'Monetization' ? plugins.Monetization : {}),
}));

const revenueAttributes = vi.hoisted(() => ({ set: vi.fn(), setOnce: vi.fn(), connect: vi.fn() }));
vi.mock('../lib/revenueAttributes', () => ({ revenueAttributes }));
vi.mock('../lib/telemetry', () => ({
  telemetry: {
    setPlan: vi.fn(), track: vi.fn(), trackOnce: vi.fn(), identify: vi.fn(), setPersonProperties: vi.fn(), init: vi.fn(),
    installWeek: vi.fn(async () => '2026-W49'),
  },
}));

type Answer = { outcome: string; code?: string; message?: string };
type FakePlugin = {
  addListener: ReturnType<typeof vi.fn>;
  configure: ReturnType<typeof vi.fn>;
  getState: ReturnType<typeof vi.fn>;
  fetchOfferings: ReturnType<typeof vi.fn>;
  refreshIntroEligibility: ReturnType<typeof vi.fn>;
  purchase: ReturnType<typeof vi.fn>;
  restore: ReturnType<typeof vi.fn>;
  setAttributes: ReturnType<typeof vi.fn>;
  remove: ReturnType<typeof vi.fn>;
  emit: (state: NativeMonetizationState) => void;
};

function fakePlugin(first: NativeMonetizationState): FakePlugin {
  let listener: ((state: NativeMonetizationState) => void) | null = null;
  const remove = vi.fn(async () => { listener = null; });
  const answer = (value: unknown) => vi.fn(async () => value);
  return {
    addListener: vi.fn(async (_event: string, fn: (state: NativeMonetizationState) => void) => { listener = fn; return { remove }; }),
    configure: vi.fn(async (_options: { apiKey: string }) => ({ configured: true })),
    getState: answer(first),
    fetchOfferings: answer(first),
    refreshIntroEligibility: answer(first),
    purchase: answer({ outcome: 'purchased' }),
    restore: answer({ outcome: 'restored', message: 'Premium restored.' }),
    setAttributes: vi.fn(async (_options: unknown) => {}),
    remove,
    emit: state => listener?.(state),
  };
}

// The package shape the bridge hands over, which is the plugin's `PurchasesPackage`.
const pkg = {
  identifier: '$rc_annual', packageType: 'ANNUAL',
  product: { identifier: 'tasklock_premium_annual', title: 'Plan', priceString: '$29.99', price: 29.99, subscriptionPeriod: 'P1Y', introPrice: null },
} as unknown as PurchasesPackage;
const aState = (over: Partial<NativeMonetizationState> = {}): NativeMonetizationState => ({
  configured: true, answered: true, isPremium: false, tier: 'free', plan: 'free', packages: [],
  offeringsFailed: false, offeringsLoading: false, introEligibility: {}, ...over,
});

/** The public shape, on either path. */
const SHAPE = [
  'fetchOfferings', 'introEligibility', 'isPremium', 'isReady', 'offeringsError', 'offeringsFailed',
  'offeringsLoading', 'packages', 'purchase', 'purchasing', 'refreshIntroEligibility', 'restore', 'restoring', 'tier',
].sort();

const flush = () => new Promise(resolve => setTimeout(resolve, 0));

let useNativeMonetization: (plugin: MonetizationApi) => MonetizationState;
let useMonetization: () => MonetizationState;
const entry = fakePlugin(aState({ isPremium: true }));

beforeAll(async () => {
  vi.stubEnv(KEY, 'appl_test_0000');
  plugins.Monetization = entry;
  ({ useNativeMonetization, useMonetization } = await import('./useMonetization'));
});

afterAll(() => {
  vi.unstubAllEnvs();
});

beforeEach(() => {
  h.cursor = 0;
  h.states = [];
  h.refs = [];
  h.effects = [];
  h.cleanups = [];
  vi.clearAllMocks();
});

function render(hook: () => MonetizationState): MonetizationState {
  h.cursor = 0;
  return hook();
}

describe('useMonetization on a device (P2-05b)', () => {
  it('takes the native path through the Monetization plugin', async () => {
    render(() => useMonetization());
    await flush();
    expect(entry.configure).toHaveBeenCalledTimes(1);
    expect(entry.configure).toHaveBeenCalledWith({ apiKey: 'appl_test_0000' });
  });

  it('hands the key over once, listens first, and reads the state', async () => {
    const plugin = fakePlugin(aState({ isPremium: true, tier: 'premium', plan: 'trial', packages: [pkg] }));
    const first = render(() => useNativeMonetization(plugin as unknown as MonetizationApi));
    // Not before RevenueCat answered.
    expect(first.isReady).toBe(false);
    expect(Object.keys(first).sort()).toEqual(SHAPE);
    await flush();
    expect(plugin.addListener).toHaveBeenCalledWith('monetizationChanged', expect.any(Function));
    expect(plugin.configure).toHaveBeenCalledTimes(1);
    expect(plugin.configure).toHaveBeenCalledWith({ apiKey: 'appl_test_0000' });
    // No update between the hand-over and the first read is lost: the listener comes first.
    const order = [plugin.addListener, plugin.configure, plugin.getState].map(fn => fn.mock.invocationCallOrder[0]);
    expect(order[0]).toBeLessThan(order[1]);
    expect(order[1]).toBeLessThan(order[2]);
    const after = render(() => useNativeMonetization(plugin as unknown as MonetizationApi));
    expect(after).toMatchObject({ isPremium: true, tier: 'premium', isReady: true, packages: [pkg], offeringsError: null, offeringsFailed: false });
  });

  it('isReady waits for the answer, at most 2.5 seconds', async () => {
    vi.useFakeTimers();
    try {
      const plugin = fakePlugin(aState({ answered: false }));
      const hook = () => useNativeMonetization(plugin as unknown as MonetizationApi);
      render(hook);
      await vi.advanceTimersByTimeAsync(0);
      expect(render(hook).isReady).toBe(false);
      await vi.advanceTimersByTimeAsync(2499);
      expect(render(hook).isReady).toBe(false);
      await vi.advanceTimersByTimeAsync(1);
      expect(render(hook).isReady).toBe(true);
      // The app renders as free tier meanwhile, and flips when the answer lands.
      plugin.emit(aState({ answered: true, isPremium: true }));
      expect(render(hook).isPremium).toBe(true);
    } finally {
      vi.useRealTimers();
    }
  });

  it('follows every change, and stops when unmounted', async () => {
    const plugin = fakePlugin(aState());
    const hook = () => useNativeMonetization(plugin as unknown as MonetizationApi);
    render(hook);
    await flush();
    expect(render(hook).isPremium).toBe(false);
    plugin.emit(aState({ isPremium: true, plan: 'premium', introEligibility: { tasklock_premium_annual: 'eligible' }, offeringsLoading: true, offeringsError: 'Nope' }));
    expect(render(hook)).toMatchObject({ isPremium: true, tier: 'premium', offeringsLoading: true, offeringsError: 'Nope', introEligibility: { tasklock_premium_annual: 'eligible' } });
    h.cleanups.forEach(cleanup => cleanup?.());
    plugin.emit(aState({ isPremium: false }));
    expect(render(hook).isPremium).toBe(true);
    expect(plugin.remove).toHaveBeenCalledTimes(1);
  });

  it('a build without a key leaves purchases off and never connects the attributes', async () => {
    vi.resetModules();
    vi.stubEnv(KEY, '');
    const plugin = fakePlugin(aState({ configured: false }));
    plugin.configure.mockResolvedValueOnce({ configured: false });
    const module = await import('./useMonetization');
    render(() => module.useNativeMonetization(plugin as unknown as MonetizationApi));
    await flush();
    expect(plugin.configure).toHaveBeenCalledWith({ apiKey: '' });
    expect(revenueAttributes.connect).not.toHaveBeenCalled();
    expect(plugin.setAttributes).not.toHaveBeenCalled();
  });

  it('connects the subscriber attributes once the configure said purchases are on', async () => {
    const plugin = fakePlugin(aState());
    render(() => useNativeMonetization(plugin as unknown as MonetizationApi));
    await flush();
    expect(revenueAttributes.connect).toHaveBeenCalledTimes(1);
    const writer = revenueAttributes.connect.mock.calls[0][0] as (attributes: Record<string, string>) => Promise<void>;
    await writer({ tl_install_week: '2026-W49' });
    expect(plugin.setAttributes).toHaveBeenCalledWith({ attributes: { tl_install_week: '2026-W49' } });
    // The install week is still asked for and recorded by the web layer's single writer.
    expect(revenueAttributes.set).toHaveBeenCalledWith({ tl_install_week: '2026-W49' });
  });

  it('a bridge that is missing runs the app as free tier', async () => {
    const plugin = fakePlugin(aState({ isPremium: true }));
    plugin.configure.mockRejectedValueOnce(new Error('not implemented'));
    const hook = () => useNativeMonetization(plugin as unknown as MonetizationApi);
    render(hook);
    await flush();
    expect(render(hook)).toMatchObject({ isReady: true, isPremium: false, tier: 'free' });
  });

  it('buys through the bridge with the identifier, and shows that it is busy', async () => {
    const plugin = fakePlugin(aState());
    let finish: (value: Answer) => void = () => undefined;
    plugin.purchase.mockImplementationOnce(() => new Promise<Answer>(resolve => { finish = resolve; }));
    const hook = () => useNativeMonetization(plugin as unknown as MonetizationApi);
    const pending = render(hook).purchase(pkg);
    expect(render(hook).purchasing).toBe(true);
    finish({ outcome: 'trial' });
    expect(await pending).toEqual({ outcome: 'trial' });
    expect(render(hook).purchasing).toBe(false);
    expect(plugin.purchase).toHaveBeenCalledWith({ identifier: '$rc_annual' });
    // The web layer tracks nothing itself: the store sends the outcome events.
    expect(vi.mocked(await import('../lib/telemetry')).telemetry.track).not.toHaveBeenCalled();
  });

  it('a bridge that rejects a purchase or a restore is a failure with its code', async () => {
    const plugin = fakePlugin(aState());
    plugin.purchase.mockRejectedValueOnce(new Error('bridge gone'));
    plugin.restore.mockRejectedValueOnce(new Error('bridge gone'));
    const hook = () => useNativeMonetization(plugin as unknown as MonetizationApi);
    expect(await render(hook).purchase(pkg)).toMatchObject({ outcome: 'failed', code: 'unknown' });
    expect(await render(hook).restore()).toMatchObject({ outcome: 'failed', code: 'unknown' });
    expect(await render(hook).restore()).toEqual({ outcome: 'restored', message: 'Premium restored.' });
    expect(plugin.restore).toHaveBeenCalledTimes(2);
  });

  it('forwards the fetches and applies what they return', async () => {
    const plugin = fakePlugin(aState());
    plugin.fetchOfferings.mockResolvedValueOnce(aState({ packages: [pkg], offeringsLoading: false }));
    const hook = () => useNativeMonetization(plugin as unknown as MonetizationApi);
    render(hook);
    await flush();
    await render(hook).fetchOfferings();
    expect(render(hook).packages).toEqual([pkg]);
    await render(hook).refreshIntroEligibility();
    expect(plugin.refreshIntroEligibility).toHaveBeenCalledTimes(1);
    plugin.fetchOfferings.mockRejectedValueOnce(new Error('bridge gone'));
    await expect(render(hook).fetchOfferings()).resolves.toBeUndefined();
  });

  it('no longer calls the RevenueCat plugin, nor sets the plan or the identity, from the web layer', () => {
    const source = readFileSync(join(ROOT, 'src', 'hooks', 'useMonetization.ts'), 'utf8');
    // Only the package's type crosses: no runtime import, no SDK call.
    expect(source).toContain("import type { PurchasesPackage } from '@revenuecat/purchases-capacitor';");
    expect(source).not.toMatch(/^import \{[^}]*\} from '@revenuecat\/purchases-capacitor';/m);
    expect(source).not.toMatch(/\bPurchases\.[a-zA-Z]+\(/);
    expect(source).not.toContain('syncAnalyticsIdentity');
    // On a device the plan is native's too (PurchaseService): the device path never sets it.
    const devicePath = source.slice(source.indexOf('export function useNativeMonetization'));
    expect(devicePath).not.toContain('telemetry.setPlan');
    expect(source).toContain('return isNative ? useNativeMonetization(Monetization) : useWebMonetization();');
  });
});
