import { Capacitor, registerPlugin } from '@capacitor/core';
import { Preferences } from '@capacitor/preferences';

/**
 * The web layer's one way to the persisted `tl_*` keys (roadmap P2-02b, ADR
 * 0001 section 2). Nothing else in `src/` imports `@capacitor/preferences`;
 * `src/lib/store.test.ts` checks that.
 *
 * - **iOS:** the native `Store` plugin (`ios/App/App/StorePlugin.swift`),
 *   backed by `PersistedStore`, the single writer of the keys. It stores the same
 *   text under the same `CapacitorStorage.tl_*` UserDefaults keys that
 *   Preferences used, so nothing on disk changes.
 * - **Web and e2e:** Capacitor Preferences, as before (`localStorage`,
 *   `CapacitorStorage.` prefix).
 * - **Safety net:** should the native plugin ever be missing from a native
 *   build (`UNIMPLEMENTED`), every call goes to Preferences instead, which on
 *   iOS reads and writes the very same UserDefaults keys.
 *
 * The contract is Preferences' own: async `get` / `set` / `remove` / `keys`,
 * resolving or rejecting as it did, in the order they were called (both
 * plugins run on Capacitor's one serial bridge queue). `keys` lists only `tl_`
 * keys. `clear` removes every `tl_` key and nothing else. `onChange` reports
 * changes made by native code (never the web layer's own writes). `settled`
 * waits for the web layer's own writes of a key that have not landed yet.
 */
export interface KeyValueStore {
  get(options: { key: string }): Promise<{ value: string | null }>;
  set(options: { key: string; value: string }): Promise<void>;
  remove(options: { key: string }): Promise<void>;
  keys(): Promise<{ keys: string[] }>;
}

export interface AppStorage extends KeyValueStore {
  /** Removes every `tl_` key, and nothing else (the error screen's "Clear data"). */
  clear(): Promise<void>;
  /** Calls `handler` with the new text (null: removed) whenever native code changes `key`. Returns the unsubscribe. */
  onChange(key: string, handler: (value: string | null) => void): () => void;
  /**
   * Resolves once every `set` or `remove` of `key` that was asked for before
   * this call has landed, either way. A key handed over to a native writer
   * waits for this first (P3-01b): a web write still on its way then lands
   * before native reads the key, instead of after native wrote it.
   */
  settled(key: string): Promise<void>;
}

export interface StoreChange {
  key: string;
  value: string | null;
}

/** The native plugin, as `StorePlugin.swift` defines it. */
export interface StoreNativePlugin extends KeyValueStore {
  clear(): Promise<{ removed: string[] }>;
  addListener(event: 'change', handler: (change: StoreChange) => void): Promise<{ remove: () => Promise<void> }>;
}

/** What the fallback needs from Preferences. */
export type PreferencesLike = KeyValueStore;

export const STORE_KEY_PREFIX = 'tl_';

const isOwnKey = (key: string) => key.startsWith(STORE_KEY_PREFIX);

function isUnimplemented(error: unknown): boolean {
  return typeof error === 'object' && error !== null && (error as { code?: unknown }).code === 'UNIMPLEMENTED';
}

/**
 * Builds the store over a native plugin (or null on the web) and the
 * Preferences fallback. Exported for tests; the app uses `Store`.
 */
export function createStore(native: StoreNativePlugin | null, fallback: PreferencesLike): AppStorage {
  let useNative = native !== null;

  async function route<T>(viaNative: (n: StoreNativePlugin) => Promise<T>, viaFallback: () => Promise<T>): Promise<T> {
    if (useNative && native) {
      try {
        return await viaNative(native);
      } catch (error) {
        if (!isUnimplemented(error)) throw error;
        // The plugin is not in this build: Preferences reaches the same data.
        useNative = false;
      }
    }
    return viaFallback();
  }

  const subscribers = new Map<string, Set<(value: string | null) => void>>();
  let listening = false;

  function listen() {
    if (listening || !native) return;
    listening = true;
    try {
      native.addListener('change', change => {
        if (!change || typeof change.key !== 'string') return;
        const value = typeof change.value === 'string' ? change.value : null;
        for (const handler of [...(subscribers.get(change.key) ?? [])]) {
          try { handler(value); } catch { /* one subscriber must not stop the others */ }
        }
      }).catch(() => { /* no plugin: no native writer, so no changes to hear */ });
    } catch { /* as above */ }
  }

  const fallbackKeys = async () => ({ keys: (await fallback.keys()).keys.filter(isOwnKey) });

  /** The writes and removals of each key that were asked for and have not landed yet. */
  const inflight = new Map<string, Set<Promise<void>>>();

  /** Runs a write and keeps it among the key's in-flight ones until it has landed, either way. */
  function tracked<T>(key: string, write: () => Promise<T>): Promise<T> {
    let landed: () => void = () => {};
    const done = new Promise<void>(resolve => { landed = resolve; });
    let waiting = inflight.get(key);
    if (!waiting) {
      waiting = new Set();
      inflight.set(key, waiting);
    }
    const stillWaiting = waiting;
    stillWaiting.add(done);
    void done.then(() => { stillWaiting.delete(done); });
    return write().finally(landed);
  }

  return {
    get: options => route(n => n.get(options), () => fallback.get(options)),
    set: options => tracked(options.key, () => route(n => n.set(options), () => fallback.set(options))),
    remove: options => tracked(options.key, () => route(n => n.remove(options), () => fallback.remove(options))),
    keys: () => route(n => n.keys(), fallbackKeys),
    clear: () => route(
      async n => { await n.clear(); },
      async () => {
        const { keys } = await fallbackKeys();
        await Promise.all(keys.map(key => fallback.remove({ key })));
      },
    ),
    onChange(key, handler) {
      let set = subscribers.get(key);
      if (!set) subscribers.set(key, (set = new Set()));
      set.add(handler);
      listen();
      return () => { set.delete(handler); };
    },
    async settled(key) {
      // Only what was asked for before this call; anything asked later waits on its own.
      await Promise.all([...(inflight.get(key) ?? [])]);
    },
  };
}

/** The app's store. */
export const Store: AppStorage = createStore(
  Capacitor.isNativePlatform() ? registerPlugin<StoreNativePlugin>('Store') : null,
  Preferences,
);
