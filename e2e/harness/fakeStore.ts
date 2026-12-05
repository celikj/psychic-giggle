/**
 * Stands in for src/lib/store.ts in the real-React harness of
 * e2e/persisted-react.spec.ts: an in-memory store whose data, writes and
 * native change events the test reads and drives through `window.__store`.
 */
type Handler = (value: string | null) => void;

const data = new Map<string, string>(Object.entries((window as unknown as { __initial?: Record<string, string> }).__initial ?? {}));
const writes: [string, string][] = [];
const handlers = new Map<string, Set<Handler>>();

const control = {
  data,
  writes,
  /** A write made by native code: on disk at once, then reported as a change event. */
  emit(key: string, value: string) {
    data.set(key, value);
    handlers.get(key)?.forEach(fn => fn(value));
  },
};
(window as unknown as { __store: typeof control }).__store = control;

export const Store = {
  get: async ({ key }: { key: string }) => ({ value: data.get(key) ?? null }),
  set: async ({ key, value }: { key: string; value: string }) => { writes.push([key, value]); data.set(key, value); },
  onChange(key: string, fn: Handler) {
    if (!handlers.has(key)) handlers.set(key, new Set());
    handlers.get(key)!.add(fn);
    return () => { handlers.get(key)!.delete(fn); };
  },
};
