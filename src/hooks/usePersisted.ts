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
 * A change native code made (a `Store` change event) is shown but never
 * written back (P2-02c): the text is already on disk, and an echo could land
 * after a newer native write and briefly restore the older value. So only
 * the web's own changes (this hook's setter) and the value read at startup
 * are written. Tracking where the latest change came from, rather than
 * comparing text with the last native value, also covers two native writes
 * whose renders interleave: the effect of the first then runs with a value
 * that is no longer the last one received.
 */
export function usePersisted<T>(key: string, initialValue: T): [T, (v: T | ((p: T) => T)) => void, boolean] {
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
            // Written back once hydrated, as it always was.
            writePending.current = true;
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
  }, [key]);

  useEffect(() => {
    // The flag is never cleared here: a second web edit can arrive before
    // this effect runs (a child's effect calling the setter), and its own
    // effect must still write. Only a native change clears it (P2-02c, #69).
    if (!hydratedRef.current || !writePending.current) return;
    Store.set({ key, value: JSON.stringify(value) }).catch(() => { /* best effort */ });
  }, [key, value]);

  return [value, setFromWeb, hydrated];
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
