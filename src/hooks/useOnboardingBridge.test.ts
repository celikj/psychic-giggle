/**
 * useOnboardingBridge (P2-04b2): listens before it asks for what is pending,
 * answers every message once, and stops on unmount. The unit suite has no
 * DOM renderer, so React is a stand-in that runs the effect at once.
 */
import { describe, it, expect, vi, beforeEach } from 'vitest';
import type { OnboardingBridgeDeps } from '../lib/onboardingBridge';
import type { NativeOnboardingApi, NativeOnboardingReply } from '../native/onboarding';

const h = vi.hoisted(() => ({ cleanups: [] as (() => void)[] }));

vi.mock('react', () => ({
  useRef: (init: unknown) => ({ current: init }),
  useEffect: (fn: () => void | (() => void)) => {
    const cleanup = fn();
    if (cleanup) h.cleanups.push(cleanup);
  },
}));
vi.mock('@capacitor/core', () => ({
  Capacitor: { getPlatform: () => 'web', isNativePlatform: () => false },
  registerPlugin: () => ({}),
}));

const { useOnboardingBridge } = await import('./useOnboardingBridge');

const flush = () => new Promise(resolve => setTimeout(resolve, 0));

function fakePlugin(pending: unknown[] = [], readyFails = false) {
  const calls: string[] = [];
  const replies: NativeOnboardingReply[] = [];
  let listener: ((m: unknown) => void) | null = null;
  const remove = vi.fn(async () => { listener = null; });
  const plugin: NativeOnboardingApi = {
    addListener: vi.fn(async (_event, fn) => { calls.push('listen'); listener = fn; return { remove }; }),
    ready: vi.fn(async () => {
      calls.push('ready');
      if (readyFails) throw new Error('not implemented');
      return { messages: pending };
    }),
    reply: vi.fn(async r => { replies.push(r); }),
  };
  return { plugin, calls, replies, remove, emit: (m: unknown) => listener?.(m) };
}

function deps(): OnboardingBridgeDeps {
  return {
    setVisible: vi.fn(), recordSkip: vi.fn(), itemExists: () => false, createItem: vi.fn(), focusActive: () => false,
    startFocus: vi.fn(async () => true), endFocus: vi.fn(async () => undefined), tryNowState: vi.fn(async () => 'none' as const),
    isOnboarded: () => false, finish: vi.fn(),
  };
}

beforeEach(() => { h.cleanups = []; });

describe('useOnboardingBridge', () => {
  it('does nothing off iOS', () => {
    useOnboardingBridge(deps());
    expect(h.cleanups).toEqual([]);
  });

  it('listens first, then answers what was pending and what arrives', async () => {
    const app = deps();
    const f = fakePlugin([{ seq: 1, type: 'visibility', visible: true }, { seq: 2, type: 'start_focus', minutes: 30 }]);
    useOnboardingBridge(app, f.plugin);
    await flush();
    expect(f.calls).toEqual(['listen', 'ready']);
    expect(f.replies).toEqual([{ seq: 1, ok: true }, { seq: 2, ok: true, started: true }]);

    f.emit({ seq: 3, type: 'end_focus' });
    // Already answered on this page: an event repeating it is ignored.
    f.emit({ seq: 2, type: 'start_focus', minutes: 30 });
    await flush();
    expect(f.replies.map(r => r.seq)).toEqual([1, 2, 3]);
    expect(app.startFocus).toHaveBeenCalledTimes(1);
    expect(app.setVisible).toHaveBeenCalledWith(true);
  });

  it('stops listening and replying on unmount', async () => {
    const f = fakePlugin();
    useOnboardingBridge(deps(), f.plugin);
    await flush();
    h.cleanups.forEach(c => c());
    await flush();
    expect(f.remove).toHaveBeenCalled();
    f.emit({ seq: 1, type: 'end_focus' });
    await flush();
    expect(f.replies).toEqual([]);
  });

  it('survives a build without the plugin', async () => {
    const f = fakePlugin([], true);
    expect(() => useOnboardingBridge(deps(), f.plugin)).not.toThrow();
    await flush();
    expect(f.replies).toEqual([]);
  });
});
