/**
 * useShellTab and useNativePaywall over a stand-in bridge (P3-01b). The unit
 * suite has no DOM renderer, so React is a stand-in that keeps state per hook
 * slot across renders and hands the effects to the test to run.
 */
import { describe, it, expect, vi, beforeEach } from 'vitest';
import type { ShellInfo, ShellNavigateEvent, ShellPaywallEvent, ShellTab } from '../native/shell';
import type { ShellTabDeps } from './useShellTab';
import type { NativePaywallDeps } from './useNativePaywall';

const h = vi.hoisted(() => ({ cursor: 0, states: [] as unknown[], refs: [] as unknown[], effects: [] as Array<() => unknown> }));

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
  useEffect: (effect: () => unknown) => { h.effects.push(effect); },
}));

vi.mock('@capacitor/core', () => ({
  Capacitor: { getPlatform: () => 'web' },
  registerPlugin: () => ({}),
}));

const { useShellTab } = await import('./useShellTab');
const { useNativePaywall } = await import('./useNativePaywall');

beforeEach(() => {
  h.cursor = 0;
  h.states = [];
  h.refs = [];
  h.effects = [];
});

/** One render of a hook, from the top of its slot list. */
function render<T>(hook: () => T): T {
  h.cursor = 0;
  return hook();
}

/** Runs the effects the render registered; returns what unmounts them. */
function mount(): () => void {
  const cleanups = h.effects.map(effect => effect());
  h.effects = [];
  return () => { for (const cleanup of cleanups) if (typeof cleanup === 'function') cleanup(); };
}

/** Lets the bridge's promises and their handlers run. */
async function settle() {
  for (let i = 0; i < 10; i++) await Promise.resolve();
}

function deferred<T>() {
  let resolve!: (value: T) => void;
  let reject!: (reason: unknown) => void;
  const promise = new Promise<T>((res, rej) => { resolve = res; reject = rej; });
  return { promise, resolve, reject };
}

/** The shell as the hooks reach it; the test answers and emits. */
function bridge(native: boolean) {
  const info = deferred<ShellInfo>();
  const tabs: Array<(event: ShellNavigateEvent) => void> = [];
  const paywalls: Array<(event: ShellPaywallEvent) => void> = [];
  const remove = vi.fn();
  const tabDeps: ShellTabDeps = {
    isNative: () => native,
    getInfo: vi.fn(() => info.promise),
    navigate: vi.fn(async (_tab: ShellTab) => {}),
    listen: vi.fn((listener: (event: ShellNavigateEvent) => void) => {
      tabs.push(listener);
      return Promise.resolve({ remove });
    }),
  };
  const paywallDeps: NativePaywallDeps = {
    isNative: () => native,
    listen: vi.fn((listener: (event: ShellPaywallEvent) => void) => {
      paywalls.push(listener);
      return Promise.resolve({ remove });
    }),
  };
  return {
    tabDeps, paywallDeps, info, remove,
    switched: (tab: ShellTab) => { for (const listener of tabs) listener({ tab }); },
    paywall: (event: ShellPaywallEvent) => { for (const listener of paywalls) listener(event); },
  };
}

describe('useShellTab', () => {
  it('is the whole app from the first render in the browser build, and never asks the shell', () => {
    const b = bridge(false);
    const first = render(() => useShellTab(b.tabDeps));
    expect(first.mirror).toEqual({ known: true, embedded: false, tab: 'tasks', touched: false });
    mount();
    expect(b.tabDeps.getInfo).not.toHaveBeenCalled();
    expect(b.tabDeps.listen).not.toHaveBeenCalled();

    first.setActiveTab('dailies');
    expect(render(() => useShellTab(b.tabDeps)).mirror.tab).toBe('dailies');
    expect(b.tabDeps.navigate).not.toHaveBeenCalled();
  });

  it('knows nothing on a device until the shell answered, then shows the tab the shell kept', async () => {
    const b = bridge(true);
    expect(render(() => useShellTab(b.tabDeps)).mirror.known).toBe(false);
    mount();
    expect(b.tabDeps.getInfo).toHaveBeenCalledTimes(1);

    b.info.resolve({ embedded: true, tab: 'dailies' });
    await settle();
    expect(render(() => useShellTab(b.tabDeps)).mirror).toEqual({ known: true, embedded: true, tab: 'dailies', touched: false });
    expect(b.tabDeps.navigate).not.toHaveBeenCalled();
  });

  it('mirrors a switch made on the native bar, and sends a switch made here to the shell', async () => {
    const b = bridge(true);
    const hooks = render(() => useShellTab(b.tabDeps));
    mount();
    b.info.resolve({ embedded: true, tab: 'tasks' });
    await settle();

    b.switched('settings');
    expect(render(() => useShellTab(b.tabDeps)).mirror.tab).toBe('settings');

    hooks.setActiveTab('habits');
    expect(b.tabDeps.navigate).toHaveBeenCalledWith('habits');
    expect(render(() => useShellTab(b.tabDeps)).mirror.tab).toBe('habits');
  });

  it('keeps a tab chosen before the answer, and has the shell switched to it', async () => {
    const b = bridge(true);
    const hooks = render(() => useShellTab(b.tabDeps));
    mount();
    hooks.setActiveTab('blocker');
    // Not known to be a tab of the shell yet: nothing is asked.
    expect(b.tabDeps.navigate).not.toHaveBeenCalled();

    b.info.resolve({ embedded: true, tab: 'tasks' });
    await settle();
    expect(b.tabDeps.navigate).toHaveBeenCalledWith('blocker');
    expect(render(() => useShellTab(b.tabDeps)).mirror.tab).toBe('blocker');
  });

  it('is the whole app when the shell cannot answer, and stops listening when unmounted', async () => {
    const b = bridge(true);
    render(() => useShellTab(b.tabDeps));
    const unmount = mount();
    b.info.reject(new Error('not implemented on web'));
    await settle();
    expect(render(() => useShellTab(b.tabDeps)).mirror).toEqual({ known: true, embedded: false, tab: 'tasks', touched: false });

    unmount();
    await settle();
    expect(b.remove).toHaveBeenCalled();
  });
});

describe('useNativePaywall', () => {
  it('is open while the native Tasks tab has a paywall up, and a close without buying decides the question', async () => {
    const b = bridge(true);
    const onDismissed = vi.fn();
    expect(render(() => useNativePaywall(onDismissed, b.paywallDeps)).open).toBe(false);
    const unmount = mount();

    b.paywall({ phase: 'open', source: 'locking', trigger: 'limit' });
    expect(render(() => useNativePaywall(onDismissed, b.paywallDeps)).open).toBe(true);

    b.paywall({ phase: 'close', outcome: 'dismissed', via: 'close' });
    expect(render(() => useNativePaywall(onDismissed, b.paywallDeps)).open).toBe(false);
    expect(onDismissed).toHaveBeenCalledTimes(1);
    expect(onDismissed).toHaveBeenCalledWith(
      { source: 'locking', trigger: 'limit', throttled: 0, sessionViews: 0 },
      { via: 'close', purchaseInFlight: false, purchasePending: false },
    );

    // A purchase, a cover that never appeared: no question.
    b.paywall({ phase: 'open', source: 'locking', trigger: 'user' });
    b.paywall({ phase: 'close', outcome: 'failed' });
    b.paywall({ phase: 'close', outcome: 'converted' });
    expect(onDismissed).toHaveBeenCalledTimes(1);
    unmount();
  });

  it('listens nowhere in the browser build', () => {
    const b = bridge(false);
    render(() => useNativePaywall(vi.fn(), b.paywallDeps));
    mount();
    expect(b.paywallDeps.listen).not.toHaveBeenCalled();
  });
});
