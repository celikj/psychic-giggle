/**
 * useFirstUnlockOffer on iOS (P3-02b): the watch is native there
 * (`FirstUnlockWatch` in the kit, the only driver and the only writer of
 * `tl_first_unlock_paywall_shown`), and the web hook is the browser build's
 * until P3-08. Reviews 6215581983 (note 1a) and 6215913513 (finding 3) found
 * that nothing failed when the web hook got its guard, or App.tsx its
 * read-only flags, back: on a device the web watch would step next to the
 * native one and ask for a second paywall. So the guard is mounted here, and
 * the handover's lines are pinned in the sources that hold them.
 *
 * The unit suite has no DOM renderer, so this runs the real hook on a small
 * stand-in for React (state in slots, effects after each render when their
 * dependencies change, cleanups on change and unmount); `usePersisted` is
 * stood in for, recording what the hook asks of it. The browser build
 * (`native: false`) is mounted the same way as a control: the same inputs do
 * step and offer there, so the iOS case's "nothing" is not the harness's.
 */
import { describe, it, expect, vi, beforeEach, afterEach, type Mock } from 'vitest';
import { readFileSync } from 'node:fs';

const h = vi.hoisted(() => ({
  slots: [] as unknown[],
  i: 0,
  dirty: false,
  effects: [] as { deps?: unknown[]; cleanup?: void | (() => void) }[],
  pending: [] as (() => void)[],
  /** Every `usePersisted` the hook made, in order: the key and whether it was read-only. */
  persisted: [] as { key: string; readOnly: boolean }[],
  /** The stored flag as the stand-in's `usePersisted` shows it, and its setter when not read-only. */
  shown: { value: false, setter: vi.fn() },
}));

vi.mock('react', () => ({
  useState: (init: unknown) => {
    const i = h.i++;
    if (!(i in h.slots)) h.slots[i] = init;
    const set = (u: unknown) => {
      const next = typeof u === 'function' ? (u as (p: unknown) => unknown)(h.slots[i]) : u;
      if (!Object.is(next, h.slots[i])) { h.slots[i] = next; h.dirty = true; }
    };
    return [h.slots[i], set];
  },
  useRef: (init: unknown) => {
    const i = h.i++;
    if (!(i in h.slots)) h.slots[i] = { current: init };
    return h.slots[i];
  },
  useEffect: (fn: () => void | (() => void), deps?: unknown[]) => {
    const i = h.i++;
    const prev = h.effects[i];
    const changed = !prev || !deps || !prev.deps || deps.some((d, k) => !Object.is(d, prev.deps![k]));
    if (!prev) h.effects[i] = { deps };
    if (changed) {
      h.pending.push(() => {
        const slot = h.effects[i];
        if (typeof slot.cleanup === 'function') slot.cleanup();
        slot.cleanup = fn();
        slot.deps = deps;
      });
    }
  },
}));

// The real hook's read-only mode returns no setter; the stand-in answers the same, and records the question.
vi.mock('./usePersisted', () => ({
  usePersisted: (key: string, _initial: unknown, options?: { readOnly?: boolean }) => {
    const readOnly = options?.readOnly === true;
    h.persisted.push({ key, readOnly });
    return [key === 'tl_first_unlock_paywall_shown' ? h.shown.value : false, readOnly ? undefined : h.shown.setter, true];
  },
}));

vi.mock('../lib/firstRunWriter', () => ({ firstRunWrittenNatively: false }));

// The real rules, with the one the hook steps by wrapped, so a step can be counted.
vi.mock('../lib/paywallTiming', async importOriginal => {
  const actual = await importOriginal<typeof import('../lib/paywallTiming')>();
  return { ...actual, stepUnlockWatch: vi.fn(actual.stepUnlockWatch) };
});

import { useFirstUnlockOffer } from './useFirstUnlockOffer';
import { stepUnlockWatch, FIRST_UNLOCK_OFFER_DELAY_MS } from '../lib/paywallTiming';
import type { ScreenTimeStatus } from '../native/screenTime';

type HookInputs = Parameters<typeof useFirstUnlockOffer>[0];

const today = '2026-12-08';
/** The status of a device that blocks apps: the task lock's shield is on. */
const locked: ScreenTimeStatus = { supported: true, authorization: 'approved', selectionCount: 2, blocking: true, tasksBlocking: true, scheduleBlocking: false, focusBlocking: false };
const unlocked: ScreenTimeStatus = { ...locked, blocking: false, tasksBlocking: false };
/** A locking to-do done today: completing it lifted the shield. */
const doneLockingTask = { id: 't1', title: 'Call', completed: true, date: today, priority: 'medium' as const, isLocking: true };

let offer: Mock<() => boolean>;

function inputs(over: Partial<HookInputs> = {}): HookInputs {
  return {
    ready: true,
    tasks: [],
    dailies: [],
    today,
    allLockingDone: false,
    isNativeIOS: true,
    status: locked,
    isPremium: false,
    onboardingVisible: false,
    offer,
    ...over,
  };
}

/** Mounts the hook; renders again with `next`, running the effects whose dependencies changed and the re-render an effect's state change asks for. */
function mount(native: boolean, input: HookInputs) {
  let current = input;
  const renderOnce = () => {
    h.i = 0;
    h.dirty = false;
    useFirstUnlockOffer(current, native);
    h.pending.splice(0).forEach(run => run());
  };
  renderOnce();
  for (let n = 0; h.dirty && n < 5; n++) renderOnce();
  return {
    render(next: HookInputs) {
      current = next;
      renderOnce();
      for (let n = 0; h.dirty && n < 5; n++) renderOnce();
    },
    unmount() {
      h.effects.forEach(e => { if (typeof e?.cleanup === 'function') e.cleanup(); });
    },
  };
}

/** The first unlock: the shield over a pending locking item, then the item done and the shield lifted. */
function unlock(hook: ReturnType<typeof mount>) {
  hook.render(inputs({ tasks: [doneLockingTask], allLockingDone: true, status: unlocked }));
}

beforeEach(() => {
  h.slots = [];
  h.dirty = false;
  h.effects = [];
  h.pending = [];
  h.persisted = [];
  h.shown = { value: false, setter: vi.fn() };
  offer = vi.fn<() => boolean>(() => true);
  vi.mocked(stepUnlockWatch).mockClear();
  vi.useFakeTimers();
});

afterEach(() => {
  vi.useRealTimers();
});

describe('useFirstUnlockOffer on iOS', () => {
  it('with `native: true` neither steps nor offers, and its flags are read-only', () => {
    const hook = mount(true, inputs());
    unlock(hook);
    vi.advanceTimersByTime(FIRST_UNLOCK_OFFER_DELAY_MS * 2);
    expect(stepUnlockWatch).not.toHaveBeenCalled();
    expect(offer).not.toHaveBeenCalled();
    // The flag the native watch writes is the web layer's to read only, as is the legacy one, at every render.
    expect(h.persisted.slice(0, 2)).toEqual([
      { key: 'tl_first_unlock_paywall_shown', readOnly: true },
      { key: 'tl_onboarding_paywall_shown', readOnly: true },
    ]);
    expect(h.persisted.length).toBeGreaterThanOrEqual(2);
    expect(h.persisted.every(p => p.readOnly)).toBe(true);
    expect(h.shown.setter).not.toHaveBeenCalled();
    hook.unmount();
  });

  it('without the flag, the browser build steps at the same inputs, offers after the celebration and records the flag', () => {
    const hook = mount(false, inputs());
    unlock(hook);
    expect(stepUnlockWatch).toHaveBeenCalledTimes(2);
    expect(offer).not.toHaveBeenCalled();
    vi.advanceTimersByTime(FIRST_UNLOCK_OFFER_DELAY_MS - 1);
    expect(offer).not.toHaveBeenCalled();
    vi.advanceTimersByTime(1);
    expect(offer).toHaveBeenCalledTimes(1);
    expect(h.shown.setter).toHaveBeenCalledTimes(1);
    expect(h.shown.setter).toHaveBeenCalledWith(true);
    expect(h.persisted.slice(0, 2).map(p => p.key)).toEqual(['tl_first_unlock_paywall_shown', 'tl_onboarding_paywall_shown']);
    expect(h.persisted.every(p => !p.readOnly)).toBe(true);
    hook.unmount();
  });
});

describe('the handover of the first run, pinned in its sources', () => {
  const app = readFileSync(new URL('../App.tsx', import.meta.url), 'utf8');
  const hook = readFileSync(new URL('./useFirstUnlockOffer.ts', import.meta.url), 'utf8');

  it('App.tsx mounts the first run\'s flags read-only on iOS and gives the builder\'s opening no setter there', () => {
    // Review 6215581983, note 1a: with the option dropped, every test still passed.
    expect(app).toContain("usePersisted('tl_onboarded', false, { readOnly: firstRunWrittenNatively })");
    expect(app).toContain("usePersisted('tl_starter_done', false, { readOnly: firstRunWrittenNatively })");
    expect(app.match(/readOnly: firstRunWrittenNatively/g)).toHaveLength(2);
    expect(app).toContain('setShowStarter: firstRunWrittenNatively ? () => undefined : setShowStarter');
    // App.tsx leaves `native` to the hook's default: the second argument would be a platform check of its own.
    const start = app.indexOf('useFirstUnlockOffer({');
    expect(start).toBeGreaterThan(-1);
    const call = app.slice(start, app.indexOf('\n  });', start));
    expect(call).toContain("offer: () => paywall.show({ source: 'first_unlock', trigger: 'proactive' })");
    expect(call).not.toMatch(/\},\s*(?:false|true)\)/);
  });

  it('the hook reads its two flags read-only under `native`, and steps only without it', () => {
    // `native` defaults to the platform (`firstRunWriter.ts`), which is why App.tsx passes nothing.
    expect(hook).toContain('export function useFirstUnlockOffer(i: Inputs, native: boolean = firstRunWrittenNatively)');
    expect(hook).toContain("usePersisted('tl_first_unlock_paywall_shown', false, { readOnly: native })");
    expect(hook).toContain("usePersisted('tl_onboarding_paywall_shown', false, { readOnly: native })");
    expect(hook).not.toMatch(/usePersisted\('tl_(?:first_unlock_paywall_shown|onboarding_paywall_shown)', false\)/);
    // The guard is the first line of the stepping effect, before `stepUnlockWatch` is reached.
    expect(hook).toMatch(/useEffect\(\(\) => \{\s+if \(native \|\| !i\.ready\) return;\s+const \{ next, unlocked \} = stepUnlockWatch\(/);
    // And the flag is set only through the setter that read-only withholds.
    expect(hook).toMatch(/if \(now\.offer\(\)\) setShown\?\.\(true\);/);
  });
});
