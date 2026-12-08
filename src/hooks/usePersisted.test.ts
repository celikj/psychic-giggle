/**
 * usePersisted over `Store` (P2-02b) keeps its contract: the default until the
 * first read resolves, never a write before it, the stored value afterwards
 * (an array slot only takes an array), every change written back, and now a
 * change made by native code shown as it happens.
 *
 * The unit suite has no DOM renderer, so this runs the real hook on a small
 * stand-in for React: state in slots, effects run after each render when
 * their dependencies change, cleanups on change and unmount.
 */
import { describe, it, expect, vi, beforeEach } from 'vitest';

const h = vi.hoisted(() => ({
  slots: [] as unknown[],
  i: 0,
  dirty: false,
  effects: [] as { deps?: unknown[]; cleanup?: void | (() => void) }[],
  pending: [] as (() => void)[],
  store: null as null | {
    get: (o: { key: string }) => Promise<{ value: string | null }>;
    set: (o: { key: string; value: string }) => Promise<void>;
    onChange: (key: string, handler: (value: string | null) => void) => () => void;
  },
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
  useCallback: (fn: unknown, deps: unknown[]) => {
    const i = h.i++;
    const prev = h.slots[i] as { fn: unknown; deps: unknown[] } | undefined;
    if (!prev || deps.some((d, k) => !Object.is(d, prev.deps[k]))) h.slots[i] = { fn, deps };
    return (h.slots[i] as { fn: unknown }).fn;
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

vi.mock('../lib/store', () => ({
  Store: {
    get: (o: { key: string }) => h.store!.get(o),
    set: (o: { key: string; value: string }) => h.store!.set(o),
    onChange: (key: string, handler: (value: string | null) => void) => h.store!.onChange(key, handler),
  },
}));

import { usePersisted, savePersisted, type PersistedSetter } from './usePersisted';

type Result<T> = [T, PersistedSetter<T> | undefined, boolean];

function mount<T>(key: string, initial: T, options?: { readOnly: boolean }) {
  let result!: Result<T>;
  /** Renders; effects run at once unless `deferEffects`, as React may run passive effects later. */
  const render = (deferEffects = false) => {
    h.i = 0;
    h.dirty = false;
    result = options ? usePersisted(key, initial, options) : usePersisted(key, initial);
    if (!deferEffects) runEffects();
  };
  const runEffects = () => {
    const effects = h.pending.splice(0);
    effects.forEach(run => run());
  };
  render();
  return {
    get value() { return result[0]; },
    get hydrated() { return result[2]; },
    get setter() { return result[1]; },
    render,
    runEffects,
    set(v: T | ((p: T) => T)) { result[1]!(v); },
    /** Lets pending promises settle, then re-renders while state changed. */
    async flush() {
      for (let n = 0; n < 10; n++) {
        await new Promise(r => setTimeout(r, 0));
        if (!h.dirty) break;
        render();
      }
    },
    unmount() {
      h.effects.forEach(e => { if (typeof e?.cleanup === 'function') e.cleanup(); });
    },
  };
}

function fakeStore(initial: Record<string, string> = {}) {
  const data = new Map(Object.entries(initial));
  const writes: [string, string][] = [];
  const handlers = new Map<string, Set<(v: string | null) => void>>();
  let release: (() => void) | null = null;
  let hold = false;
  const store = {
    data,
    writes,
    holdReads() { hold = true; },
    releaseReads() { hold = false; release?.(); },
    emit(key: string, value: string | null) {
      data.set(key, value ?? '');
      handlers.get(key)?.forEach(fn => fn(value));
    },
    subscribers: (key: string) => handlers.get(key)?.size ?? 0,
    get: async ({ key }: { key: string }) => {
      if (hold) await new Promise<void>(r => { release = r; });
      return { value: data.get(key) ?? null };
    },
    set: async ({ key, value }: { key: string; value: string }) => { writes.push([key, value]); data.set(key, value); },
    onChange: (key: string, fn: (v: string | null) => void) => {
      if (!handlers.has(key)) handlers.set(key, new Set());
      handlers.get(key)!.add(fn);
      return () => { handlers.get(key)!.delete(fn); };
    },
  };
  h.store = store;
  return store;
}

beforeEach(() => {
  h.slots = [];
  h.effects = [];
  h.pending = [];
});

describe('usePersisted over Store', () => {
  it('shows the default until the read resolves, and writes nothing before it', async () => {
    const store = fakeStore({ tl_tasks: '[{"id":"a"}]' });
    const hook = mount('tl_tasks', [] as unknown[]);
    expect(hook.value).toEqual([]);
    expect(hook.hydrated).toBe(false);
    expect(store.writes).toEqual([]);
    await hook.flush();
    expect(hook.value).toEqual([{ id: 'a' }]);
    expect(hook.hydrated).toBe(true);
    expect(store.writes).toEqual([['tl_tasks', '[{"id":"a"}]']]);
  });

  it('keeps the default when an array slot holds something else, and when the text is not JSON', async () => {
    fakeStore({ tl_tasks: '{"oops":1}', tl_dailies: '{not json' });
    const tasks = mount('tl_tasks', [] as unknown[]);
    await tasks.flush();
    expect(tasks.value).toEqual([]);
    expect(tasks.hydrated).toBe(true);
    h.slots = []; h.effects = [];
    const dailies = mount('tl_dailies', [] as unknown[]);
    await dailies.flush();
    expect(dailies.value).toEqual([]);
    expect(dailies.hydrated).toBe(true);
  });

  it('writes every change as JSON text once hydrated', async () => {
    const store = fakeStore({ tl_strict: 'false' });
    const hook = mount('tl_strict', false);
    await hook.flush();
    hook.set(true);
    await hook.flush();
    expect(store.writes[store.writes.length - 1]).toEqual(['tl_strict', 'true']);
    expect(store.data.get('tl_strict')).toBe('true');
  });

  it('shows a change native code made', async () => {
    const store = fakeStore({ tl_tasks: '[]' });
    const hook = mount('tl_tasks', [] as unknown[]);
    await hook.flush();
    store.emit('tl_tasks', '[{"id":"n"}]');
    await hook.flush();
    expect(hook.value).toEqual([{ id: 'n' }]);
    // A change that is not an array for an array slot, or not JSON, is ignored.
    store.emit('tl_tasks', '{"x":1}');
    store.emit('tl_tasks', '{bad');
    store.emit('tl_tasks', null);
    await hook.flush();
    expect(hook.value).toEqual([{ id: 'n' }]);
  });

  it('never writes a native change back', async () => {
    const store = fakeStore({ tl_tasks: '[]' });
    const hook = mount('tl_tasks', [] as unknown[]);
    await hook.flush();
    const before = store.writes.length;
    store.emit('tl_tasks', '[{"id":"n"}]');
    await hook.flush();
    expect(hook.value).toEqual([{ id: 'n' }]);
    expect(store.writes.length).toBe(before);
  });

  it('never restores the older of two quick native writes, even when their renders interleave', async () => {
    const store = fakeStore({ tl_tasks: '[]' });
    const hook = mount('tl_tasks', [] as unknown[]);
    await hook.flush();
    const before = store.writes.length;
    // A is rendered but its effect is still pending when B arrives; the
    // pending effect then runs with A, which is no longer the latest value.
    store.emit('tl_tasks', '["A"]');
    hook.render(true);
    store.emit('tl_tasks', '["B"]');
    hook.runEffects();
    hook.render();
    await hook.flush();
    expect(hook.value).toEqual(['B']);
    expect(store.writes.length).toBe(before);
    expect(store.data.get('tl_tasks')).toBe('["B"]');
  });

  it('still writes a web edit made after a native change, including one back to an earlier value', async () => {
    const store = fakeStore({ tl_strict: 'false' });
    const hook = mount('tl_strict', false);
    await hook.flush();
    store.emit('tl_strict', 'true');
    await hook.flush();
    hook.set(false);
    await hook.flush();
    expect(store.writes[store.writes.length - 1]).toEqual(['tl_strict', 'false']);
    store.emit('tl_strict', 'true');
    await hook.flush();
    hook.set(false);
    await hook.flush();
    hook.set(true); // the value native wrote last: still the user's edit, still written
    await hook.flush();
    expect(store.writes.slice(-2)).toEqual([['tl_strict', 'false'], ['tl_strict', 'true']]);
  });

  it('writes a functional web update built on a native change', async () => {
    const store = fakeStore({ tl_freezes_used: '0' });
    const hook = mount('tl_freezes_used', 0);
    await hook.flush();
    store.emit('tl_freezes_used', '2');
    await hook.flush();
    hook.set(n => n + 1);
    await hook.flush();
    expect(hook.value).toBe(3);
    expect(store.writes[store.writes.length - 1]).toEqual(['tl_freezes_used', '3']);
  });

  it('lets a native change that lands after a web edit, before it renders, win without an echo', async () => {
    const store = fakeStore({ tl_tasks: '[{"id":"initial"}]' });
    const hook = mount('tl_tasks', [] as { id: string }[]);
    await hook.flush();
    const before = store.writes.length;
    hook.set([{ id: 'web' }]);
    store.emit('tl_tasks', '[{"id":"native"}]');
    await hook.flush();
    expect(hook.value).toEqual([{ id: 'native' }]);
    expect(store.writes.length).toBe(before);
  });

  it('writes a second web edit made while the write of the first is still pending', async () => {
    // A child component's effect runs before this hook's write effect in the
    // same flush, so a setter call there lands between the first edit's
    // render and its write (#69 review, B1).
    const store = fakeStore({ tl_probe: '"v0"' });
    const hook = mount('tl_probe', 'v0');
    await hook.flush();
    hook.set('v1');
    hook.render(true);
    hook.set('v2');
    hook.runEffects();
    hook.render();
    await hook.flush();
    expect(hook.value).toBe('v2');
    expect(store.writes.slice(-2)).toEqual([['tl_probe', '"v1"'], ['tl_probe', '"v2"']]);
    expect(store.data.get('tl_probe')).toBe('"v2"');
  });

  it('keeps one setter across renders', async () => {
    fakeStore();
    const hook = mount('tl_strict', false);
    const first = hook.setter;
    await hook.flush();
    hook.set(true);
    await hook.flush();
    expect(hook.setter).toBe(first);
  });

  it('lets a native change made during the first read win over that read', async () => {
    const store = fakeStore({ tl_strict: 'false' });
    store.holdReads();
    const hook = mount('tl_strict', false);
    store.emit('tl_strict', 'true');
    store.data.set('tl_strict', 'false'); // what the slow read will return
    store.releaseReads();
    await hook.flush();
    expect(hook.value).toBe(true);
    expect(hook.hydrated).toBe(true);
  });

  it('stops listening when unmounted', async () => {
    const store = fakeStore();
    const hook = mount('tl_strict', false);
    expect(store.subscribers('tl_strict')).toBe(1);
    hook.unmount();
    expect(store.subscribers('tl_strict')).toBe(0);
  });

  it('savePersisted writes right away through Store and never rejects', async () => {
    const store = fakeStore();
    await savePersisted('tl_page_session', { a: 1 });
    expect(store.writes).toEqual([['tl_page_session', '{"a":1}']]);
    store.set = async () => { throw new Error('fail'); };
    await expect(savePersisted('tl_page_session', 1)).resolves.toBeUndefined();
  });
});

/**
 * `tl_tasks` handed over to a native writer (P3-01b). On iOS the web layer
 * is only a reader of the key: the hook is mounted read-only there, so it
 * has no setter and never writes. The three orderings of two writers on one
 * key (plan section 2, from the #69 reviews) are gone by construction; these
 * pin that, one test each, so a change that gives the hook back a write for
 * this key fails.
 */
describe('usePersisted read-only: tl_tasks, which native code writes on iOS (P3-01b)', () => {
  const tasksWrites = (store: ReturnType<typeof fakeStore>) => store.writes.filter(([key]) => key === 'tl_tasks');

  /** The read-only to-do list next to a writable sibling, rendered together as one component would. */
  function mountWithSibling() {
    let tasks!: Result<unknown[]>;
    let strict!: Result<boolean>;
    const runEffects = () => {
      h.pending.splice(0).forEach(run => run());
    };
    const render = (deferEffects = false) => {
      h.i = 0;
      h.dirty = false;
      tasks = usePersisted('tl_tasks', [] as unknown[], { readOnly: true });
      strict = usePersisted('tl_strict', false);
      if (!deferEffects) runEffects();
    };
    render();
    return {
      get tasks() { return tasks[0]; },
      setStrict: (v: boolean) => strict[1]!(v),
      render,
      runEffects,
      async flush() {
        for (let n = 0; n < 10; n++) {
          await new Promise(r => setTimeout(r, 0));
          if (!h.dirty) break;
          render();
        }
      },
    };
  }

  it('has no setter, and writes nothing: not the value it read at startup, not a change native made', async () => {
    const store = fakeStore({ tl_tasks: '[{"id":"a"}]' });
    const hook = mount('tl_tasks', [] as unknown[], { readOnly: true });
    expect(hook.setter).toBeUndefined();
    expect(tasksWrites(store)).toEqual([]);
    await hook.flush();
    expect(hook.value).toEqual([{ id: 'a' }]);
    expect(hook.hydrated).toBe(true);
    // The writable hook writes its read back once (above, in this file); this one does not.
    expect(tasksWrites(store)).toEqual([]);
    store.emit('tl_tasks', '[{"id":"n"}]');
    await hook.flush();
    expect(hook.value).toEqual([{ id: 'n' }]);
    expect(tasksWrites(store)).toEqual([]);
  });

  it('keeps the default for a slot that is not an array, as the writable hook does', async () => {
    fakeStore({ tl_tasks: '{"oops":1}' });
    const hook = mount('tl_tasks', [] as unknown[], { readOnly: true });
    await hook.flush();
    expect(hook.value).toEqual([]);
    expect(hook.hydrated).toBe(true);
  });

  it('lets a native change made during the first read win over that read', async () => {
    const store = fakeStore({ tl_tasks: '[]' });
    store.holdReads();
    const hook = mount('tl_tasks', [] as unknown[], { readOnly: true });
    store.emit('tl_tasks', '[{"id":"native"}]');
    store.data.set('tl_tasks', '[{"id":"stale"}]');
    store.releaseReads();
    await hook.flush();
    expect(hook.value).toEqual([{ id: 'native' }]);
    expect(tasksWrites(store)).toEqual([]);
  });

  // The three orderings, named as the plan names them.
  it('ordering 1: an echo from an earlier setter in the same passive flush. A sibling web edit made in the flush of a native change causes no write of tl_tasks', async () => {
    const store = fakeStore({ tl_tasks: '[]', tl_strict: 'false' });
    const hooks = mountWithSibling();
    await hooks.flush();
    const before = store.writes.length;
    store.emit('tl_tasks', '[{"id":"n"}]');
    hooks.setStrict(true);
    hooks.render();
    await hooks.flush();
    expect(hooks.tasks).toEqual([{ id: 'n' }]);
    expect(store.writes.slice(before)).toEqual([['tl_strict', 'true']]);
    expect(tasksWrites(store)).toEqual([]);
  });

  it('ordering 2: a Store.set already in the bridge that lands after a native write. Another writer\'s web write in flight is neither restored nor added to: the hook shows the native value', async () => {
    const store = fakeStore({ tl_tasks: '[{"id":"before"}]' });
    const hook = mount('tl_tasks', [] as { id: string }[], { readOnly: true });
    await hook.flush();
    // Another writer's Store.set of tl_tasks (a backup restore), still on its way.
    let land: () => void = () => {};
    const set = store.set;
    store.set = async options => { await new Promise<void>(resolve => { land = resolve; }); await set(options); };
    const inFlight = store.set({ key: 'tl_tasks', value: '[{"id":"restored"}]' });
    // Native writes after that: its change arrives now, and wins.
    store.emit('tl_tasks', '[{"id":"native"}]');
    await hook.flush();
    land();
    await inFlight;
    await hook.flush();
    expect(hook.value).toEqual([{ id: 'native' }]);
    // Only the other writer's write exists; this hook added none.
    expect(tasksWrites(store)).toEqual([['tl_tasks', '[{"id":"restored"}]']]);
  });

  it('ordering 3: a native change event between a web render and its write effect. No web edit of tl_tasks exists to drop, and the latest native value is shown', async () => {
    const store = fakeStore({ tl_tasks: '[]' });
    const hook = mount('tl_tasks', [] as unknown[], { readOnly: true });
    await hook.flush();
    store.emit('tl_tasks', '["A"]');
    hook.render(true);
    store.emit('tl_tasks', '["B"]');
    hook.runEffects();
    hook.render();
    await hook.flush();
    expect(hook.value).toEqual(['B']);
    expect(tasksWrites(store)).toEqual([]);
  });
});

/**
 * The keys handed to native writers in P3-02 (`tl_dailies`, `tl_habits`,
 * `tl_emergency_pass`, `tl_freezes_used`, `tl_freeze_month`) and P3-02b
 * (`tl_onboarded`, `tl_starter_done`, `tl_first_unlock_paywall_shown`): the hook is
 * mounted read-only for each on iOS, so the three orderings of two writers
 * cannot occur for them either. One test per ordering and key, so a change
 * that gives the hook back a write for one of them fails.
 */
describe.each([
  { key: 'tl_dailies', initial: [] as unknown, stored: '[{"id":"d"}]', native: ['[{"id":"n"}]', '[{"id":"m"}]'] },
  { key: 'tl_habits', initial: [] as unknown, stored: '[{"id":"h"}]', native: ['[{"id":"n"}]', '[{"id":"m"}]'] },
  { key: 'tl_emergency_pass', initial: null as unknown, stored: '{"date":"2026-12-06","expiresAt":1}', native: ['{"date":"2026-12-07","expiresAt":2}', '{"date":"2026-12-07","expiresAt":3}'] },
  { key: 'tl_freezes_used', initial: 0 as unknown, stored: '1', native: ['2', '3'] },
  { key: 'tl_freeze_month', initial: '2026-12' as unknown, stored: '"2026-11"', native: ['"2026-12"', '"2027-01"'] },
  // P3-02b: the first run's flags (`FirstRunFlags`), from the old format a 1.x install stored. The stored
  // value is the one a returning user has (`true`), unlike the hook's initial `false`: with `'false'` the
  // startup read changed no state and only "the setter is undefined" was live for these three (review 6215581983, note 1b).
  { key: 'tl_onboarded', initial: false as unknown, stored: 'true', native: ['true', 'true'] },
  { key: 'tl_starter_done', initial: false as unknown, stored: 'true', native: ['true', 'true'] },
  { key: 'tl_first_unlock_paywall_shown', initial: false as unknown, stored: 'true', native: ['true', 'true'] },
])('usePersisted read-only: $key, which native code writes on iOS (P3-02, P3-02b)', ({ key, initial, stored, native }) => {
  const keyWrites = (store: ReturnType<typeof fakeStore>) => store.writes.filter(([k]) => k === key);

  it('has no setter, and writes nothing: not the value it read at startup, not a change native made', async () => {
    const store = fakeStore({ [key]: stored });
    const hook = mount(key, initial, { readOnly: true });
    expect(hook.setter).toBeUndefined();
    await hook.flush();
    expect(hook.value).toEqual(JSON.parse(stored));
    store.emit(key, native[0]);
    await hook.flush();
    expect(hook.value).toEqual(JSON.parse(native[0]));
    expect(keyWrites(store)).toEqual([]);
  });

  it('ordering 1: a sibling web edit made in the flush of a native change causes no write of the key', async () => {
    const store = fakeStore({ [key]: stored, tl_strict: 'false' });
    let value!: Result<unknown>;
    let strict!: Result<boolean>;
    const render = () => {
      h.i = 0;
      h.dirty = false;
      value = usePersisted(key, initial, { readOnly: true });
      strict = usePersisted('tl_strict', false);
      h.pending.splice(0).forEach(run => run());
    };
    const flush = async () => {
      for (let n = 0; n < 10; n++) {
        await new Promise(r => setTimeout(r, 0));
        if (!h.dirty) break;
        render();
      }
    };
    render();
    await flush();
    const before = store.writes.length;
    store.emit(key, native[0]);
    strict[1]!(true);
    render();
    await flush();
    expect(value[0]).toEqual(JSON.parse(native[0]));
    expect(store.writes.slice(before)).toEqual([['tl_strict', 'true']]);
    expect(keyWrites(store)).toEqual([]);
  });

  it('ordering 2: another writer\'s Store.set in flight is neither restored nor added to: the hook shows the native value', async () => {
    const store = fakeStore({ [key]: stored });
    const hook = mount(key, initial, { readOnly: true });
    await hook.flush();
    let land: () => void = () => {};
    const set = store.set;
    store.set = async options => { await new Promise<void>(resolve => { land = resolve; }); await set(options); };
    const inFlight = store.set({ key, value: stored });
    store.emit(key, native[0]);
    await hook.flush();
    land();
    await inFlight;
    await hook.flush();
    expect(hook.value).toEqual(JSON.parse(native[0]));
    expect(keyWrites(store)).toEqual([[key, stored]]);
  });

  it('ordering 3: a native change event between a web render and its write effect: the latest native value is shown, nothing written', async () => {
    const store = fakeStore({ [key]: stored });
    const hook = mount(key, initial, { readOnly: true });
    await hook.flush();
    store.emit(key, native[0]);
    hook.render(true);
    store.emit(key, native[1]);
    hook.runEffects();
    hook.render();
    await hook.flush();
    expect(hook.value).toEqual(JSON.parse(native[1]));
    expect(keyWrites(store)).toEqual([]);
  });
});

/**
 * The keys handed to the native Blocker side in P3-04b (`tl_schedules`,
 * `tl_focus`, `tl_focus_telemetry`, `tl_strict`, `tl_screentime_enabled`),
 * read-only on iOS for the same three orderings. The sibling web edit of
 * ordering 1 is the notifications switch, still the web layer's: `tl_strict`
 * is one of the keys here.
 */
describe.each([
  { key: 'tl_schedules', initial: [] as unknown, stored: '[{"id":"a","label":null,"startTime":"09:00","endTime":"17:00","days":[1],"enabled":true}]', native: ['[]', '[{"id":"b","label":null,"startTime":"22:00","endTime":"06:00","days":[6],"enabled":false}]'] },
  { key: 'tl_focus', initial: null as unknown, stored: 'null', native: ['{"id":"f","duration":25,"startedAt":"2026-12-07T10:00:00.000Z","endsAt":"2026-12-07T10:25:00.000Z","completed":false}', '{"id":"f","duration":25,"startedAt":"2026-12-07T10:00:00.000Z","endsAt":"2026-12-07T10:25:00.000Z","completed":true}'] },
  { key: 'tl_focus_telemetry', initial: null as unknown, stored: 'null', native: ['{"id":"f","ended":false}', '{"id":"f","ended":true}'] },
  { key: 'tl_strict', initial: false as unknown, stored: 'true', native: ['false', 'true'] },
  { key: 'tl_screentime_enabled', initial: false as unknown, stored: 'true', native: ['false', 'true'] },
])('usePersisted read-only: $key, which native code writes on iOS (P3-04b)', ({ key, initial, stored, native }) => {
  const keyWrites = (store: ReturnType<typeof fakeStore>) => store.writes.filter(([k]) => k === key);

  it('has no setter, and writes nothing: not the value it read at startup, not a change native made', async () => {
    const store = fakeStore({ [key]: stored });
    const hook = mount(key, initial, { readOnly: true });
    expect(hook.setter).toBeUndefined();
    await hook.flush();
    expect(hook.value).toEqual(JSON.parse(stored));
    store.emit(key, native[0]);
    await hook.flush();
    expect(hook.value).toEqual(JSON.parse(native[0]));
    expect(keyWrites(store)).toEqual([]);
  });

  it('ordering 1: a sibling web edit made in the flush of a native change causes no write of the key', async () => {
    const store = fakeStore({ [key]: stored, tl_notifications_enabled: 'false' });
    let value!: Result<unknown>;
    let notif!: Result<boolean>;
    const render = () => {
      h.i = 0;
      h.dirty = false;
      value = usePersisted(key, initial, { readOnly: true });
      notif = usePersisted('tl_notifications_enabled', false);
      h.pending.splice(0).forEach(run => run());
    };
    const flush = async () => {
      for (let n = 0; n < 10; n++) {
        await new Promise(r => setTimeout(r, 0));
        if (!h.dirty) break;
        render();
      }
    };
    render();
    await flush();
    const before = store.writes.length;
    store.emit(key, native[0]);
    notif[1]!(true);
    render();
    await flush();
    expect(value[0]).toEqual(JSON.parse(native[0]));
    expect(store.writes.slice(before)).toEqual([['tl_notifications_enabled', 'true']]);
    expect(keyWrites(store)).toEqual([]);
  });

  it('ordering 2: another writer\'s Store.set in flight is neither restored nor added to: the hook shows the native value', async () => {
    const store = fakeStore({ [key]: stored });
    const hook = mount(key, initial, { readOnly: true });
    await hook.flush();
    let land: () => void = () => {};
    const set = store.set;
    store.set = async options => { await new Promise<void>(resolve => { land = resolve; }); await set(options); };
    const inFlight = store.set({ key, value: stored });
    store.emit(key, native[0]);
    await hook.flush();
    land();
    await inFlight;
    await hook.flush();
    expect(hook.value).toEqual(JSON.parse(native[0]));
    expect(keyWrites(store)).toEqual([[key, stored]]);
  });

  it('ordering 3: a native change event between a web render and its write effect: the latest native value is shown, nothing written', async () => {
    const store = fakeStore({ [key]: stored });
    const hook = mount(key, initial, { readOnly: true });
    await hook.flush();
    store.emit(key, native[0]);
    hook.render(true);
    store.emit(key, native[1]);
    hook.runEffects();
    hook.render();
    await hook.flush();
    expect(hook.value).toEqual(JSON.parse(native[1]));
    expect(keyWrites(store)).toEqual([]);
  });
});
