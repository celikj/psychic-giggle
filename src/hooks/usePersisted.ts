import { useState, useEffect, useRef, useCallback } from 'react';
import { Store } from '../lib/store';

/**
 * Like useState, but persisted through `Store` (src/lib/store.ts): on iOS the
 * native PersistedStore, which keeps the same UserDefaults keys Capacitor
 * Preferences used — unlike WKWebView's localStorage they are not subject to
 * system storage-pressure eviction, so tasks/streaks survive long-term the
 * way they would in any other native app. On the web, Preferences itself.
 *
 * The initial read is async; writes are held back until it resolves so a
 * slow load can never clobber previously saved data with the default value.
 * Returns [value, setValue, hydrated] — callers that gate rendering on real
 * data (vs. the empty default) should wait for `hydrated`.
 *
 * Native changes (Store events) normally display without being written back
 * because they are already on disk. An effect that calls this hook's setter
 * before the write effect runs in the same flush can cause one native echo.
 * The hook otherwise writes web edits and the value read at startup. Tracking
 * where the latest queued change came from, rather than
 * comparing text with the last native value, also covers two native writes
 * whose renders interleave: the effect of the first then runs with a value
 * that is no longer the last one received.
 *
 * Read-only (`{ readOnly: true }`) is for a key native code writes (P3-01b,
 * `tl_tasks`): the web layer is a reader of it. The hook then returns no
 * setter, and never writes, not even the value it read at startup. That is
 * the handover of a key in one place: the web setter is unreachable, so none
 * of the three write orderings of two writers can occur for that key.
 */
export type PersistedSetter<T> = (v: T | ((p: T) => T)) => void;

export interface PersistedOptions {
  /** The key is written by native code: no setter is returned and nothing is written, not even the value read at startup. */
  readOnly: boolean;
}

export function usePersisted<T>(key: string, initialValue: T): [T, PersistedSetter<T>, boolean];
export function usePersisted<T>(key: string, initialValue: T, options: { readOnly: boolean }): [T, PersistedSetter<T> | undefined, boolean];
export function usePersisted<T>(key: string, initialValue: T, options: { readOnly?: boolean } = {}): [T, PersistedSetter<T> | undefined, boolean] {
  const readOnly = options.readOnly === true;
  const [value, setValue] = useState<T>(initialValue);
  const [hydrated, setHydrated] = useState(false);
  const hydratedRef = useRef(false);
  // Whether the latest change to `value` came from the web (the setter, or
  // the initial read) and so must be written. Only a native change sets it
  // to false; a write leaves it as it is (the effect runs only when `value`
  // changes, and every way `value` changes sets this flag first).
  const writePending = useRef(false);
  const setFromWeb = useCallback((v: T | ((p: T) => T)) => {
    writePending.current = true;
    setValue(v);
  }, []);

  useEffect(() => {
    let cancelled = false;
    // A change native code made to this key (P2-02b). It is newer than
    // anything the initial read below could still return, so it wins.
    let changedByNative = false;
    const unsubscribe = Store.onChange(key, raw => {
      if (cancelled || raw === null) return;
      try {
        const parsed = JSON.parse(raw) as T;
        if (!Array.isArray(initialValue) || Array.isArray(parsed)) {
          changedByNative = true;
          // Supersedes any web change not yet rendered, as the value does.
          writePending.current = false;
          setValue(parsed);
        }
      } catch { /* unreadable: keep what we have */ }
    });
    (async () => {
      try {
        const { value: raw } = await Store.get({ key });
        if (!cancelled && !changedByNative && raw !== null) {
          const parsed = JSON.parse(raw) as T;
          // Guard against corrupted storage: an array slot must hold an array.
          if (!Array.isArray(initialValue) || Array.isArray(parsed)) {
            // Written back once hydrated, as it always was. Not when native
            // code writes this key: the value was already stored.
            if (!readOnly) writePending.current = true;
            setValue(parsed);
          }
        }
      } catch {
        /* corrupted or unavailable — keep default */
      } finally {
        if (!cancelled) {
          hydratedRef.current = true;
          setHydrated(true);
        }
      }
    })();
    return () => { cancelled = true; unsubscribe(); };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key, readOnly]);

  useEffect(() => {
    // The flag is never cleared here: a second web edit can arrive before
    // this effect runs (a child's effect calling the setter), and its own
    // effect must still write. Only a native change clears it (P2-02c, #69).
    if (readOnly || !hydratedRef.current || !writePending.current) return;
    Store.set({ key, value: JSON.stringify(value) }).catch(() => { /* best effort */ });
  }, [key, value, readOnly]);

  return readOnly ? [value, undefined, hydrated] : [value, setFromWeb, hydrated];
}

/**
 * A key native code writes (P3-01b): its value, and whether it has loaded.
 * Never writes, not even the value read at startup, and has no setter. For
 * a component that only shows such a key; `useStore` uses `usePersisted`'s
 * read-only mode, which keeps the rest of the hook's contract.
 */
export function useStoreValue<T>(key: string, initialValue: T): [T, boolean] {
  const [value, , hydrated] = usePersisted<T>(key, initialValue, { readOnly: true });
  return [value, hydrated];
}

/**
 * Writes a value in usePersisted's format right away, for the rare write
 * that can't wait for the hook's effect (e.g. just before a reload). Never
 * rejects.
 */
export async function savePersisted<T>(key: string, value: T): Promise<void> {
  try {
    await Store.set({ key, value: JSON.stringify(value) });
  } catch {
    /* best effort */
  }
}
