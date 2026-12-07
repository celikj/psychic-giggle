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
    present: vi.fn(async () => ({ presented: true })),
    isPresented: vi.fn(async () => ({ presented: false })),
    complete: vi.fn(async () => undefined),
  };
  return { plugin, calls, replies, remove, emit: (m: unknown) => listener?.(m) };
}

function deps(): OnboardingBridgeDeps {
  return {
    setVisible: vi.fn(), recordSkip: vi.fn(), itemExists: () => false, createItem: vi.fn(), focusActive: () => false,
    startFocus: vi.fn(async () => true), endFocus: vi.fn(async () => undefined), tryNowState: vi.fn(async () => 'none' as const), appsChosen: vi.fn(async () => undefined), focusEndsAt: () => undefined,
    recordMilestones: vi.fn(),
  };
}

beforeEach(() => { h.cleanups = []; });

describe('useOnboardingBridge', () => {
  it('does nothing off iOS', () => {
    useOnboardingBridge(deps(), true);
    expect(h.cleanups).toEqual([]);
  });

  it('listens first, then answers what was pending and what arrives', async () => {
    const app = deps();
    const f = fakePlugin([{ seq: 1, type: 'visibility', visible: true }, { seq: 2, type: 'start_focus', minutes: 30 }]);
    useOnboardingBridge(app, true, f.plugin);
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

  it('waits for the saved data before it listens or handles anything', async () => {
    const f = fakePlugin([{ seq: 1, type: 'visibility', visible: true }]);
    useOnboardingBridge(deps(), false, f.plugin);
    await flush();
    expect(f.calls).toEqual([]);
    expect(f.replies).toEqual([]);
    // The app re-renders once its data is loaded, and the effect runs again.
    useOnboardingBridge(deps(), true, f.plugin);
    await flush();
    expect(f.replies).toEqual([{ seq: 1, ok: true }]);
  });

  it('handles an event sent before ready() answered after the older pending ones', async () => {
    const app = deps();
    const order: string[] = [];
    app.createItem = vi.fn(() => { order.push('create'); });
    app.recordMilestones = vi.fn(() => { order.push('finish'); });
    const f = fakePlugin();
    let answer: (v: { messages: unknown[] }) => void = () => undefined;
    f.plugin.ready = vi.fn(() => new Promise<{ messages: unknown[] }>(resolve => { answer = resolve; }));
    useOnboardingBridge(app, true, f.plugin);
    await flush();
    f.emit({ seq: 2, type: 'finish', replay: false, firstItem: 'typed', firstItemKind: 'task', tryNow: 'declined' });
    await flush();
    expect(order).toEqual([]);
    answer({ messages: [{ seq: 1, type: 'create_first_item', id: 'a', title: 'Read', when: 'today', time: '09:00', origin: 'typed' }] });
    await flush();
    expect(order).toEqual(['create', 'finish']);
    expect(f.replies.map(r => r.seq)).toEqual([1, 2]);
  });

  it('stops listening and replying on unmount', async () => {
    const f = fakePlugin();
    useOnboardingBridge(deps(), true, f.plugin);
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
    expect(() => useOnboardingBridge(deps(), true, f.plugin)).not.toThrow();
    await flush();
    expect(f.replies).toEqual([]);
  });
});
