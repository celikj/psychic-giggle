/**
 * The web side of the native data layer (P2-02b): `Store` routes every
 * persisted read and write to the native `Store` plugin on iOS and to
 * Capacitor Preferences elsewhere, with Preferences' own contract; and no
 * other module in `src/` reaches Preferences any more.
 */
import { describe, it, expect, vi } from 'vitest';
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join, relative } from 'node:path';
import { createStore, type KeyValueStore, type StoreChange, type StoreNativePlugin } from './store';

/** Preferences' web implementation in miniature: one map, every key under the same prefix. */
function fakePreferences(initial: Record<string, string> = {}) {
  const data = new Map(Object.entries(initial));
  const calls: string[] = [];
  const prefs: KeyValueStore = {
    get: vi.fn(async ({ key }) => { calls.push(`get ${key}`); return { value: data.get(key) ?? null }; }),
    set: vi.fn(async ({ key, value }) => { calls.push(`set ${key}`); data.set(key, value); }),
    remove: vi.fn(async ({ key }) => { calls.push(`remove ${key}`); data.delete(key); }),
    keys: vi.fn(async () => ({ keys: [...data.keys()] })),
  };
  return { prefs, data, calls };
}

function fakeNative(initial: Record<string, string> = {}) {
  const data = new Map(Object.entries(initial));
  let listener: ((change: StoreChange) => void) | null = null;
  const native: StoreNativePlugin = {
    get: vi.fn(async ({ key }) => ({ value: data.get(key) ?? null })),
    set: vi.fn(async ({ key, value }) => { data.set(key, value); }),
    remove: vi.fn(async ({ key }) => { data.delete(key); }),
    keys: vi.fn(async () => ({ keys: [...data.keys()].filter(k => k.startsWith('tl_')).sort() })),
    clear: vi.fn(async () => {
      const removed = [...data.keys()].filter(k => k.startsWith('tl_'));
      removed.forEach(k => data.delete(k));
      return { removed };
    }),
    addListener: vi.fn(async (_event, handler) => {
      listener = handler;
      return { remove: async () => { listener = null; } };
    }),
  };
  return { native, data, emit: (change: StoreChange) => listener?.(change) };
}

const unimplemented = () => Object.assign(new Error('"Store.get()" is not implemented on ios'), { code: 'UNIMPLEMENTED' });

describe('Store on the web (no native plugin): Preferences, as before', () => {
  it('reads, writes and removes through Preferences with the same text', async () => {
    const { prefs, data } = fakePreferences({ tl_tasks: '[{"id":"a"}]' });
    const store = createStore(null, prefs);
    expect(await store.get({ key: 'tl_tasks' })).toEqual({ value: '[{"id":"a"}]' });
    expect(await store.get({ key: 'tl_missing' })).toEqual({ value: null });
    await store.set({ key: 'tl_strict', value: 'true' });
    expect(data.get('tl_strict')).toBe('true');
    await store.remove({ key: 'tl_tasks' });
    expect(data.has('tl_tasks')).toBe(false);
  });

  it('lists only tl_ keys, and clear removes exactly those', async () => {
    const { prefs, data } = fakePreferences({ tl_tasks: '[]', tl_onboarded: 'true', other_plugin: 'x', rc: 'y' });
    const store = createStore(null, prefs);
    expect((await store.keys()).keys.sort()).toEqual(['tl_onboarded', 'tl_tasks']);
    await store.clear();
    expect([...data.keys()].sort()).toEqual(['other_plugin', 'rc']);
  });

  it('passes Preferences errors through unchanged, as callers expect', async () => {
    const { prefs } = fakePreferences();
    prefs.get = vi.fn(async () => { throw new Error('disk'); });
    prefs.set = vi.fn(async () => { throw new Error('full'); });
    const store = createStore(null, prefs);
    await expect(store.get({ key: 'tl_tasks' })).rejects.toThrow('disk');
    await expect(store.set({ key: 'tl_tasks', value: '[]' })).rejects.toThrow('full');
  });

  it('never subscribes to native changes', () => {
    const { prefs } = fakePreferences();
    const store = createStore(null, prefs);
    const off = store.onChange('tl_tasks', () => { throw new Error('never called'); });
    off();
  });
});

describe('Store on iOS: the native plugin', () => {
  it('sends every call to the plugin and none to Preferences', async () => {
    const { prefs, calls } = fakePreferences();
    const { native, data } = fakeNative({ tl_tasks: '[]' });
    const store = createStore(native, prefs);
    expect(await store.get({ key: 'tl_tasks' })).toEqual({ value: '[]' });
    await store.set({ key: 'tl_tasks', value: '[1]' });
    await store.remove({ key: 'tl_strict' });
    await store.keys();
    await store.clear();
    expect(native.get).toHaveBeenCalledTimes(1);
    expect(native.set).toHaveBeenCalledWith({ key: 'tl_tasks', value: '[1]' });
    expect(native.clear).toHaveBeenCalledTimes(1);
    expect(data.size).toBe(0);
    expect(calls).toEqual([]);
  });

  it('passes a native failure through, and does not try Preferences behind the single writer', async () => {
    const { prefs, calls } = fakePreferences();
    const { native } = fakeNative();
    native.set = vi.fn(async () => { throw Object.assign(new Error('Store failed'), { code: 'STORE_FAILED' }); });
    const store = createStore(native, prefs);
    await expect(store.set({ key: 'tl_tasks', value: '[]' })).rejects.toMatchObject({ code: 'STORE_FAILED' });
    expect(calls).toEqual([]);
    // And the next call still goes native.
    await store.get({ key: 'tl_tasks' });
    expect(native.get).toHaveBeenCalledTimes(1);
  });

  it('falls back to Preferences for good when the plugin is missing, keeping call order', async () => {
    const { prefs, calls, data } = fakePreferences({ tl_tasks: '[]' });
    const { native } = fakeNative();
    for (const m of ['get', 'set', 'remove', 'keys', 'clear'] as const) {
      (native as unknown as Record<string, unknown>)[m] = vi.fn(async () => { throw unimplemented(); });
    }
    const store = createStore(native, prefs);
    // Issued together, before the first rejection is seen.
    await Promise.all([
      store.set({ key: 'tl_a', value: '1' }),
      store.set({ key: 'tl_b', value: '2' }),
      store.get({ key: 'tl_tasks' }),
    ]);
    expect(calls).toEqual(['set tl_a', 'set tl_b', 'get tl_tasks']);
    expect(data.get('tl_a')).toBe('1');
    // From then on the plugin is not asked again.
    await store.get({ key: 'tl_a' });
    expect(native.get).toHaveBeenCalledTimes(1);
  });

  it('hands native changes to the subscribers of that key only, until they unsubscribe', async () => {
    const { prefs } = fakePreferences();
    const { native, emit } = fakeNative();
    const store = createStore(native, prefs);
    const tasks: (string | null)[] = [];
    const strict: (string | null)[] = [];
    const offTasks = store.onChange('tl_tasks', v => tasks.push(v));
    store.onChange('tl_strict', v => strict.push(v));
    store.onChange('tl_tasks', () => { throw new Error('one bad subscriber'); });
    await Promise.resolve();
    expect(native.addListener).toHaveBeenCalledTimes(1);

    emit({ key: 'tl_tasks', value: '[1]' });
    emit({ key: 'tl_strict', value: null });
    emit({ key: 'tl_tasks', value: 7 as unknown as string }); // not text: reported as removed
    emit(null as unknown as StoreChange);
    offTasks();
    emit({ key: 'tl_tasks', value: '[2]' });

    expect(tasks).toEqual(['[1]', null]);
    expect(strict).toEqual([null]);
  });

  it('survives a plugin that cannot listen', async () => {
    const { prefs } = fakePreferences();
    const { native } = fakeNative();
    native.addListener = vi.fn(async () => { throw unimplemented(); });
    const store = createStore(native, prefs);
    expect(() => store.onChange('tl_tasks', () => {})).not.toThrow();
    await Promise.resolve();
  });
});

describe('Store.settled: the wait of a key handed over to a native writer (P3-01b, tl_tasks)', () => {
  /**
   * A store whose plugin `set` and `remove` wait at a gate while `holding`
   * is on. Each held write has its own gate: `landOne()` lets the oldest
   * land, `landAll()` lets every one land and stops holding.
   */
  function heldNative() {
    const { prefs } = fakePreferences();
    const { native, data } = fakeNative();
    const gates: Array<() => void> = [];
    let holding = false;
    const gate = async () => {
      if (!holding) return;
      await new Promise<void>(resolve => { gates.push(resolve); });
    };
    native.set = vi.fn(async ({ key, value }: { key: string; value: string }) => { await gate(); data.set(key, value); });
    native.remove = vi.fn(async ({ key }: { key: string }) => { await gate(); data.delete(key); });
    return {
      store: createStore(native, prefs), native,
      hold: () => { holding = true; },
      landOne: () => { gates.shift()?.(); },
      landAll: () => { holding = false; while (gates.length) gates.shift()!(); },
    };
  }

  it('resolves at once when nothing of the key was asked for', async () => {
    const { store, hold, landAll } = heldNative();
    await store.settled('tl_tasks');
    // A write of another key still on its way does not hold it.
    hold();
    const elsewhere = store.set({ key: 'tl_strict', value: 'true' });
    await store.settled('tl_tasks');
    landAll();
    await elsewhere;
  });

  it('waits for the writes of the key still on their way, and only for those asked before', async () => {
    const { store, hold, landOne, landAll } = heldNative();
    hold();
    const first = store.set({ key: 'tl_tasks', value: '[1]' });
    const second = store.set({ key: 'tl_tasks', value: '[2]' });
    let settled = false;
    const waiting = store.settled('tl_tasks').then(() => { settled = true; });
    await Promise.resolve();
    await Promise.resolve();
    expect(settled).toBe(false);

    // Asked after the wait began: the wait does not depend on it.
    const later = store.set({ key: 'tl_tasks', value: '[3]' });
    landOne();
    await first;
    await Promise.resolve();
    expect(settled).toBe(false);
    landOne();
    await Promise.all([second, waiting]);
    expect(settled).toBe(true);

    landAll();
    await later;
    await store.settled('tl_tasks'); // nothing left
    expect(await store.get({ key: 'tl_tasks' })).toEqual({ value: '[3]' });
  });

  it('counts a failed write as landed, and waits for a removal too', async () => {
    const { store, native, hold, landAll } = heldNative();
    native.set = vi.fn(async () => { throw new Error('disk'); });
    await expect(store.set({ key: 'tl_tasks', value: '[1]' })).rejects.toThrow('disk');
    await store.settled('tl_tasks');

    hold();
    const removed = store.remove({ key: 'tl_tasks' });
    let settled = false;
    const waiting = store.settled('tl_tasks').then(() => { settled = true; });
    await Promise.resolve();
    expect(settled).toBe(false);
    landAll();
    await Promise.all([removed, waiting]);
    expect(settled).toBe(true);
  });

  it('tracks the Preferences writes of the browser build the same way', async () => {
    const { prefs } = fakePreferences();
    let release: (() => void) | null = null;
    prefs.set = vi.fn(() => new Promise<void>(resolve => { release = resolve; }));
    const store = createStore(null, prefs);
    const write = store.set({ key: 'tl_tasks', value: '[1]' });
    let settled = false;
    const waiting = store.settled('tl_tasks').then(() => { settled = true; });
    await Promise.resolve();
    expect(settled).toBe(false);
    release!();
    await Promise.all([write, waiting]);
    expect(settled).toBe(true);
  });
});

describe('the native plugin and the adapter agree', () => {
  const swift = readFileSync(join(__dirname, '../../ios/App/App/StorePlugin.swift'), 'utf8');

  it('is registered as "Store" with exactly the methods the adapter calls', () => {
    expect(swift).toMatch(/public let jsName = "Store"/);
    const methods = [...swift.matchAll(/CAPPluginMethod\(name: "(\w+)"/g)].map(m => m[1]).sort();
    expect(methods).toEqual(['clear', 'get', 'keys', 'remove', 'set']);
    expect(swift).toMatch(/static let changeEvent = "change"/);
  });

  it('is registered by the view controller', () => {
    const vc = readFileSync(join(__dirname, '../../ios/App/App/MainViewController.swift'), 'utf8');
    expect(vc).toMatch(/registerPluginInstance\(StorePlugin\(\)\)/);
  });
});

describe('every persisted read and write goes through Store', () => {
  const srcDir = join(__dirname, '..');
  const files: string[] = [];
  const walk = (dir: string) => {
    for (const name of readdirSync(dir)) {
      const path = join(dir, name);
      if (statSync(path).isDirectory()) walk(path);
      else if (/\.(ts|tsx)$/.test(name) && !/\.test\.tsx?$/.test(name)) files.push(path);
    }
  };
  walk(srcDir);
  const source = (path: string) => readFileSync(path, 'utf8')
    .replace(/\/\*[\s\S]*?\*\//g, '')
    .replace(/(^|[^:])\/\/.*$/gm, '$1');

  it('only src/lib/store.ts imports @capacitor/preferences', () => {
    const importers = files
      .filter(f => /@capacitor\/preferences/.test(source(f)))
      .map(f => relative(srcDir, f));
    expect(importers).toEqual(['lib/store.ts']);
  });

  it('no module outside src/lib/store.ts uses the Preferences API', () => {
    const users = files
      .filter(f => !f.endsWith(join('lib', 'store.ts')))
      .filter(f => /\bPreferences\s*[.,)]/.test(source(f)))
      .map(f => relative(srcDir, f));
    expect(users).toEqual([]);
  });

  it('every former Preferences call site now imports Store', () => {
    const former = [
      'components/ErrorBoundary.tsx',
      'hooks/useDismissReason.ts',
      'hooks/usePersisted.ts',
      'hooks/useReviewPrompt.ts',
      'lib/backup.ts',
      'lib/firstSession.ts',
      'lib/pageSession.ts',
      'lib/revenueAttributes.ts',
      'lib/telemetry.ts',
    ];
    for (const file of former) {
      expect(source(join(srcDir, file)), file).toMatch(/import \{[^}]*\bStore\b[^}]*\} from '(\.\.\/lib|\.)\/store'/);
    }
  });

  it('clearAppData goes through Store.clear, which the native side does in one step', () => {
    const boundary = source(join(srcDir, 'components/ErrorBoundary.tsx'));
    expect(boundary).toMatch(/await Store\.clear\(\)/);
    expect(boundary).not.toMatch(/Store\.(keys|remove)\(/);
  });
});
