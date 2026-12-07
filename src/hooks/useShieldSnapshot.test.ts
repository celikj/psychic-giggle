/**
 * useShieldSnapshotSync's handover (P3-04b, step 3): in the browser build the
 * hook writes the block screen's snapshot once everything is ready and again
 * when its content changed; on iOS it calls nothing, because the native
 * `ShieldCoordinator` writes it there (one driver per effect, ADR 0001
 * decision 6).
 *
 * The unit suite has no DOM renderer, so this runs the real hook on a minimal
 * stand-in for React's hooks, as useStore.test.ts does, with one addition the
 * hook needs: `useEffect` follows React's rule (an effect runs when its deps
 * are new) and queues the run, which the test flushes.
 */
import { describe, it, expect, vi, beforeEach } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const h = vi.hoisted(() => ({
  slots: [] as unknown[],
  i: 0,
  e: 0,
  /** This render's effects so far, and the previous render's, to compare deps. */
  current: [] as EffectSeen[],
  last: [] as EffectSeen[],
  pending: [] as (() => void)[],
  // Whether this build is iOS, where the coordinator writes the snapshot.
  native: { on: false },
  writes: [] as string[],
  rejectNext: false,
}));

type EffectSeen = { fn: () => void; deps: unknown[] | undefined };

const sameDeps = (a: unknown[] | undefined, b: unknown[] | undefined) =>
  !!a && !!b && a.length === b.length && a.every((value, n) => Object.is(value, b[n]));

vi.mock('react', () => ({
  useRef: (init: unknown) => {
    const i = h.i++;
    if (!(i in h.slots)) h.slots[i] = { current: init };
    return h.slots[i];
  },
  useMemo: (fn: () => unknown) => fn(),
  useEffect: (fn: () => void, deps?: unknown[]) => {
    const n = h.e++;
    if (!sameDeps(h.last[n]?.deps, deps)) h.pending.push(fn);
    h.current.push({ fn, deps });
  },
}));

vi.mock('../native/screenTime', () => ({
  default: {
    updateShieldState: vi.fn(async ({ json }: { json: string }) => {
      if (h.rejectNext) {
        h.rejectNext = false;
        throw new Error('unreadable');
      }
      h.writes.push(json);
    }),
  },
  isNativeIOS: true,
}));

vi.mock('../lib/blockerWriter', () => ({
  get blockerDrivenNatively() { return h.native.on; },
}));

import { useShieldSnapshotSync } from './useShieldSnapshot';
import { toLocalDateStr } from '../lib/date';
import type { Store } from './useStore';
import type { Task, Daily } from '../types';

/** The real local day: the snapshot's agenda starts at the clock's today, whatever day the test runs on. */
const TODAY = toLocalDateStr(new Date());
const task = (o: Partial<Task>): Task => ({
  id: 't', title: 'Task', completed: false, date: TODAY, priority: 'medium', isLocking: true, ...o,
});
const daily: Daily = { id: 'd', title: 'Daily', emoji: '', targetDays: [0, 1, 2, 3, 4, 5, 6], isLocking: true, completedDates: [] };

function store(over: Partial<Store> = {}): Store {
  return {
    tasks: [], dailies: [], habits: [], focusSession: null, scheduledBlocks: [], strictEnabled: false, today: TODAY,
    ...over,
  } as unknown as Store;
}

/** Renders the hook with these props, then runs the effects React would. */
function render(s: Store, isPremium = false, prefs = { theme: 'ember', message: '' }, ready = true) {
  h.i = 0;
  h.e = 0;
  h.current = [];
  useShieldSnapshotSync(s, isPremium, prefs, ready);
  h.last = h.current;
  while (h.pending.length) h.pending.shift()!();
}

const parsed = () => h.writes.map(json => JSON.parse(json) as { v: number; strict: boolean; style: unknown });

/** Lets the mock's promise settle, as the hook's own `.catch` waits for. */
const settle = async () => { for (let n = 0; n < 3; n++) await new Promise(resolve => setTimeout(resolve, 0)); };

beforeEach(() => {
  h.slots = [];
  h.last = [];
  h.pending = [];
  h.current = [];
  h.native.on = false;
  h.writes = [];
  h.rejectNext = false;
});

describe('useShieldSnapshotSync in the browser build', () => {
  it('writes nothing before the store is ready, then once, and again only when the content changed', () => {
    render(store(), false, { theme: 'ember', message: '' }, false);
    expect(h.writes).toHaveLength(0);

    render(store());
    expect(h.writes).toHaveLength(1);
    expect(parsed()[0]).toMatchObject({ v: 1, strict: false, style: null });

    // The same content again (another render, a new object with the same items): nothing written.
    render(store({ tasks: [task({ id: 'a' })] }));
    expect(h.writes).toHaveLength(2);
    render(store({ tasks: [task({ id: 'a' })] }));
    expect(h.writes).toHaveLength(2);

    // Strict Mode turns on, Premium arrives, a routine is added: each changes the content.
    render(store({ tasks: [task({ id: 'a' })], strictEnabled: true }));
    expect(parsed()[2]).toMatchObject({ strict: true });
    render(store({ tasks: [task({ id: 'a' })], strictEnabled: true, dailies: [daily] }), true, { theme: 'ocean', message: 'Back to work.' });
    expect(parsed()[3]).toMatchObject({ style: { theme: 'ocean', message: 'Back to work.' } });
    expect(h.writes).toHaveLength(4);
  });

  it('tries again on the next change after a write was refused', async () => {
    h.rejectNext = true;
    render(store());
    await settle();
    expect(h.writes).toHaveLength(0);
    // The same content is not a change: the effect does not even run.
    render(store());
    await settle();
    expect(h.writes).toHaveLength(0);
    render(store({ strictEnabled: true }));
    await settle();
    expect(h.writes).toHaveLength(1);
    expect(parsed()[0]).toMatchObject({ strict: true });
  });
});

describe('useShieldSnapshotSync on iOS', () => {
  beforeEach(() => {
    h.native.on = true;
  });

  it('calls nothing: the coordinator writes the snapshot there', () => {
    render(store(), false, { theme: 'ember', message: '' }, false);
    render(store());
    render(store({ tasks: [task({ id: 'a' })], strictEnabled: true }));
    render(store({ dailies: [daily] }), true, { theme: 'ocean', message: 'Back to work.' });
    expect(h.writes).toHaveLength(0);
  });
});

describe('the guards, as the sources spell them', () => {
  const ROOT = fileURLToPath(new URL('../..', import.meta.url));
  const read = (path: string) => readFileSync(ROOT + path, 'utf8');

  it('both of App.tsx\'s and the hook\'s effects return early on the one flag, before any call', () => {
    const hook = read('src/hooks/useShieldSnapshot.ts');
    expect(hook).toContain('if (!ready || !isNativeIOS || blockerDrivenNatively) return;');
    const app = read('src/App.tsx');
    // The widget-state effect: the flag first, then the call it guards.
    const effect = app.slice(app.indexOf("st.updateWidgetState({") - 400, app.indexOf("st.updateWidgetState({") + 30);
    expect(effect).toMatch(/useEffect\(\(\) => \{\s*if \(blockerDrivenNatively\) return;\s*st\.updateWidgetState\(\{/);
  });

  it('the flag is the browser build\'s answer to "is this iOS", as the item and task flags are', () => {
    expect(read('src/lib/blockerWriter.ts')).toContain("export const blockerDrivenNatively = Capacitor.getPlatform() === 'ios';");
  });
});
