/**
 * useShellRelay over a stand-in bridge (P3-02). The unit suite has no DOM
 * renderer, so React is a stand-in, as in useWebFront.test.ts: it keeps state
 * and refs per hook slot across renders and hands the effects to the test.
 */
import { describe, it, expect, vi, beforeEach } from 'vitest';
import type { ShellRelayDeps } from './useShellRelay';

const h = vi.hoisted(() => ({
  cursor: 0,
  slots: [] as unknown[],
  effects: [] as Array<() => unknown>,
}));

vi.mock('react', () => ({
  useRef: (init: unknown) => {
    const i = h.cursor++;
    if (!(i in h.slots)) h.slots[i] = { current: init };
    return h.slots[i];
  },
  useState: (init: unknown) => {
    const i = h.cursor++;
    if (!(i in h.slots)) h.slots[i] = { value: init };
    const slot = h.slots[i] as { value: unknown };
    return [slot.value, (next: unknown) => { slot.value = next; }];
  },
  useCallback: (fn: unknown) => {
    const i = h.cursor++;
    if (!(i in h.slots)) h.slots[i] = fn;
    return h.slots[i];
  },
  useEffect: (effect: () => unknown, deps: unknown[]) => {
    const i = h.cursor++;
    if (!(i in h.slots)) {
      h.slots[i] = deps;
      h.effects.push(effect);
    }
  },
}));

vi.mock('@capacitor/core', () => ({
  Capacitor: { getPlatform: () => 'web' },
  registerPlugin: () => ({}),
}));

const { useShellRelay } = await import('./useShellRelay');

beforeEach(() => {
  h.cursor = 0;
  h.slots = [];
  h.effects = [];
});

/** The shell as the hook reaches it: it records the answers, and hands the test its listener. */
function bridge(isNative = true) {
  let listener: ((event: unknown) => void) | null = null;
  const done = vi.fn(async (_answer: { id: number; code?: string }) => {});
  const ready = vi.fn(async () => {});
  const deps: ShellRelayDeps = {
    isNative: () => isNative,
    listen: async l => { listener = l; return { remove: () => { listener = null; } }; },
    done,
    ready,
  };
  return { deps, done, ready, send: (event: unknown) => listener?.(event), listening: () => listener !== null };
}

function render(deps: ShellRelayDeps, onReminders = () => {}) {
  h.cursor = 0;
  return useShellRelay(onReminders, deps);
}

function mount() {
  for (const effect of h.effects) effect();
  h.effects = [];
}

describe('useShellRelay', () => {
  it('listens only on a device', () => {
    const b = bridge(false);
    render(b.deps);
    mount();
    expect(b.listening()).toBe(false);
    expect(b.ready).not.toHaveBeenCalled();
  });

  it('says it listens once the listener is in place, so what was held comes now', async () => {
    const b = bridge();
    render(b.deps);
    mount();
    await Promise.resolve();
    await Promise.resolve();
    expect(b.listening()).toBe(true);
    expect(b.ready).toHaveBeenCalledTimes(1);
  });

  it('shows a scanner and answers the shell once with the code read', () => {
    const b = bridge();
    render(b.deps);
    mount();
    b.send({ id: 3, kind: 'scan', mode: 'verify', title: 'Brush', expectedCode: '42' });
    const shown = render(b.deps);
    expect(shown.request).toEqual({ id: 3, kind: 'scan', mode: 'verify', title: 'Brush', expectedCode: '42' });
    shown.finish('42');
    shown.finish('42');
    expect(b.done.mock.calls).toEqual([[{ id: 3, code: '42' }]]);
    expect(render(b.deps).request).toBeNull();
  });

  it('answers a closed sheet without a code', () => {
    const b = bridge();
    render(b.deps);
    mount();
    b.send({ id: 1, kind: 'stats', itemId: 'd1', itemType: 'daily' });
    render(b.deps).finish();
    expect(b.done.mock.calls).toEqual([[{ id: 1 }]]);
  });

  it('closes the one still up when a new one comes, and answers an unreadable one at once', () => {
    const b = bridge();
    render(b.deps);
    mount();
    b.send({ id: 1, kind: 'scan', mode: 'register' });
    b.send({ id: 2, kind: 'scan', mode: 'register' });
    b.send({ id: 3, kind: 'camera' });
    expect(b.done.mock.calls).toEqual([[{ id: 1 }], [{ id: 3 }]]);
    expect(render(b.deps).request).toEqual({ id: 2, kind: 'scan', mode: 'register' });
  });

  it('turns the reminders on without a sheet', () => {
    const b = bridge();
    const onReminders = vi.fn();
    render(b.deps, onReminders);
    mount();
    b.send({ id: 9, kind: 'reminders' });
    expect(onReminders).toHaveBeenCalledTimes(1);
    expect(render(b.deps, onReminders).request).toBeNull();
    expect(b.done).not.toHaveBeenCalled();
  });
});
