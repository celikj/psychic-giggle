/**
 * usePaywall on a device (P2-05b): `show` presents the native cover and
 * settles its resolution as the React view's close was settled. The unit
 * suite has no DOM renderer, so React is a stand-in that keeps state per hook
 * slot across renders.
 */
import { describe, it, expect, vi, beforeEach } from 'vitest';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import type { PaywallBridge, PaywallOptions } from './usePaywall';
import type { PaywallPayload } from '../native/shell';
import type { PaywallResolution } from '../lib/paywallActions';

const h = vi.hoisted(() => ({ cursor: 0, states: [] as unknown[], refs: [] as unknown[] }));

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
}));

const native = vi.hoisted(() => ({ present: vi.fn() }));
vi.mock('@capacitor/core', () => ({
  Capacitor: { isNativePlatform: () => false, getPlatform: () => 'web' },
  registerPlugin: () => native,
}));

const { usePaywall, paywallPayload } = await import('./usePaywall');

const flush = () => new Promise(resolve => setTimeout(resolve, 0));

function render(options: PaywallOptions = {}) {
  h.cursor = 0;
  return usePaywall(options);
}

function bridge(isNative: boolean, answer: PaywallResolution = { outcome: 'dismissed', via: 'close' }) {
  return {
    isNative: () => isNative,
    present: vi.fn((_payload: PaywallPayload) => Promise.resolve(answer)),
  } satisfies PaywallBridge;
}

beforeEach(() => {
  h.states = [];
  h.refs = [];
});

describe('usePaywall', () => {
  it('is the React paywall in a browser: nothing is presented, and the view closes it', () => {
    const b = bridge(false);
    const paywall = render({ bridge: b });
    expect(paywall.isNative).toBe(false);
    expect(paywall.show({ source: 'settings', trigger: 'user' })).toBe(true);
    expect(b.present).not.toHaveBeenCalled();
    let after = render({ bridge: b });
    expect(after.current).toEqual({ source: 'settings', trigger: 'user', throttled: 0, sessionViews: 0 });
    after.close('dismissed');
    after = render({ bridge: b });
    expect(after.current).toBeNull();
    expect(after.isOpen()).toBe(false);
  });

  it('uses the platform and the Shell plugin by default', () => {
    native.present.mockClear();
    const paywall = render();
    expect(paywall.isNative).toBe(false);
    expect(paywall.show({ source: 'settings', trigger: 'user' })).toBe(true);
    expect(native.present).not.toHaveBeenCalled();
  });

  it('presents the native cover with the request without its function, and settles a close', async () => {
    const onDismissed = vi.fn();
    const b = bridge(true, { outcome: 'dismissed', via: 'close', purchaseInFlight: true });
    const options = { bridge: b, onDismissed };
    const paywall = render(options);
    expect(paywall.isNative).toBe(true);
    const withoutLocking = { label: 'Add “Read” without locking', onSelect: vi.fn() };
    expect(paywall.show({ source: 'locking', trigger: 'limit', itemType: 'daily', withoutLocking })).toBe(true);
    expect(b.present).toHaveBeenCalledTimes(1);
    expect(b.present.mock.calls[0][0]).toEqual({
      source: 'locking', trigger: 'limit', itemType: 'daily', throttled: 0, sessionViews: 0,
      withoutLocking: { label: 'Add “Read” without locking' },
    });
    // The limit's own action stays on the web layer: it is not in what travels.
    expect(JSON.stringify(b.present.mock.calls[0][0])).not.toContain('onSelect');

    let after = render(options);
    expect(after.current?.source).toBe('locking');
    expect(after.isOpen()).toBe(true);
    // One paywall at a time.
    expect(after.show({ source: 'settings', trigger: 'user' })).toBe(false);
    expect(b.present).toHaveBeenCalledTimes(1);

    await flush();
    after = render(options);
    expect(after.current).toBeNull();
    expect(after.closedAt()).toEqual(expect.any(Number));
    // The dismiss-reason question stays in the web layer: it is told, with the resolution's details.
    expect(onDismissed).toHaveBeenCalledTimes(1);
    expect(onDismissed).toHaveBeenCalledWith(
      expect.objectContaining({ source: 'locking', trigger: 'limit', itemType: 'daily' }),
      { via: 'close', purchaseInFlight: true, purchasePending: false },
    );
    // A close is recorded in the throttle: the same limit is held back, a deliberate tap is not.
    expect(after.show({ source: 'locking', trigger: 'limit' })).toBe(false);
    expect(after.show({ source: 'locking', trigger: 'user' })).toBe(true);
    // What the throttle knew travelled with the second request.
    expect(b.present.mock.calls[1][0]).toMatchObject({ throttled: 1, sessionViews: 1 });
  });

  it('a cover that never appeared is not a close', async () => {
    const onDismissed = vi.fn();
    const b = bridge(true, { outcome: 'failed' });
    const options = { bridge: b, onDismissed };
    expect(render(options).show({ source: 'locking', trigger: 'limit' })).toBe(true);
    await flush();
    const after = render(options);
    expect(after.current).toBeNull();
    expect(after.closedAt()).toBeNull();
    expect(onDismissed).not.toHaveBeenCalled();
    // Nothing is recorded in the throttle: the limit can open again at once.
    expect(after.show({ source: 'locking', trigger: 'limit' })).toBe(true);
  });

  it('tells the caller when the cover it asked for never appeared, and only then (the first-unlock flag, P2-06b)', async () => {
    // The day-7 weekly report was the cover the router kept, so the first-unlock paywall was refused.
    const refused = bridge(true, { outcome: 'failed' });
    const onNotShown = vi.fn();
    expect(render({ bridge: refused }).show({ source: 'first_unlock', trigger: 'proactive' }, onNotShown)).toBe(true);
    expect(onNotShown).not.toHaveBeenCalled();
    await flush();
    expect(onNotShown).toHaveBeenCalledTimes(1);
    // A bridge that throws is a cover that never appeared too.
    const throwing = bridge(true);
    throwing.present.mockRejectedValueOnce(new Error('no bridge'));
    const onThrow = vi.fn();
    render({ bridge: throwing }).show({ source: 'first_unlock', trigger: 'proactive' }, onThrow);
    await flush();
    expect(onThrow).toHaveBeenCalledTimes(1);
    // A cover that appeared and closed, any way, is no "not shown".
    for (const answer of [{ outcome: 'dismissed', via: 'close' }, { outcome: 'converted' }] as PaywallResolution[]) {
      const shown = bridge(true, answer);
      const never = vi.fn();
      render({ bridge: shown }).show({ source: 'first_unlock', trigger: 'proactive' }, never);
      await flush();
      expect(never).not.toHaveBeenCalled();
    }
  });

  it('a bridge that throws is a cover that never appeared', async () => {
    const b = bridge(true);
    b.present.mockRejectedValueOnce(new Error('no bridge'));
    const options = { bridge: b };
    expect(render(options).show({ source: 'daily', trigger: 'limit' })).toBe(true);
    await flush();
    expect(render(options).current).toBeNull();
    expect(render(options).show({ source: 'daily', trigger: 'limit' })).toBe(true);
  });

  it('a conversion closes the paywall without a question and without a throttle entry', async () => {
    const onDismissed = vi.fn();
    const b = bridge(true, { outcome: 'converted' });
    const options = { bridge: b, onDismissed };
    expect(render(options).show({ source: 'stats', trigger: 'user', itemType: 'habit' })).toBe(true);
    await flush();
    const after = render(options);
    expect(after.current).toBeNull();
    expect(onDismissed).not.toHaveBeenCalled();
    expect(after.closedAt()).toEqual(expect.any(Number));
    expect(after.show({ source: 'stats', trigger: 'limit' })).toBe(true);
  });

  it("the limit's way out is a dismiss with its via and the pending flag", async () => {
    const onDismissed = vi.fn();
    const b = bridge(true, { outcome: 'dismissed', via: 'without_locking', purchasePending: true });
    const withoutLocking = { label: 'Add without locking', onSelect: vi.fn() };
    render({ bridge: b, onDismissed }).show({ source: 'daily', trigger: 'limit', withoutLocking });
    await flush();
    // The item the user typed is kept, as a plain one.
    expect(withoutLocking.onSelect).toHaveBeenCalledTimes(1);
    expect(onDismissed).toHaveBeenCalledWith(expect.objectContaining({ source: 'daily' }), {
      via: 'without_locking', purchaseInFlight: false, purchasePending: true,
    });
  });

  it('the payload leaves out what is not there', () => {
    expect(paywallPayload({ source: 'settings', trigger: 'user', throttled: 0, sessionViews: 2 })).toEqual({
      source: 'settings', trigger: 'user', throttled: 0, sessionViews: 2,
    });
  });

  it('App renders the React paywall in a browser only: on a device the native cover is up', () => {
    const app = readFileSync(join(fileURLToPath(new URL('../..', import.meta.url)), 'src', 'App.tsx'), 'utf8');
    expect(app).toContain('{paywall.current && !paywall.isNative && (');
    // And the native cover's close reaches the dismiss-reason question through the hook.
    expect(app).toContain('usePaywall({ onDismissed: (closing, info) => dismissReason.afterDismiss(closing, info) })');
  });
});
