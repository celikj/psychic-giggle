import { useState, useEffect, useRef } from 'react';
import { Store } from '../lib/store';

/**
 * Like useState, but persisted through `Store` (src/lib/store.ts): on iOS the
 * native AppStore, which keeps the same UserDefaults keys Capacitor
 * Preferences used — unlike WKWebView's localStorage they are not subject to
 * system storage-pressure eviction, so tasks/streaks survive long-term the
 * way they would in any other native app. On the web, Preferences itself.
 *
 * The initial read is async; writes are held back until it resolves so a
 * slow load can never clobber previously saved data with the default value.
 * Returns [value, setValue, hydrated] — callers that gate rendering on real
 * data (vs. the empty default) should wait for `hydrated`.
 */
export function usePersisted<T>(key: string, initialValue: T): [T, (v: T | ((p: T) => T)) => void, boolean] {
  const [value, setValue] = useState<T>(initialValue);
  const [hydrated, setHydrated] = useState(false);
  const hydratedRef = useRef(false);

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
    if (!hydratedRef.current) return;
    Store.set({ key, value: JSON.stringify(value) }).catch(() => { /* best effort */ });
  }, [key, value]);

  return [value, setValue, hydrated];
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
