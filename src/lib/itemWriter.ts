import { Capacitor } from '@capacitor/core';
import { NativeItems, type ItemRequest } from '../native/items';
import { Store } from './store';

/**
 * Where a daily, habit or emergency pass action goes (roadmap P3-02; plan
 * section 1, one writer for each key). The same handover as `taskWriter.ts`
 * gives `tl_tasks` (P3-01b):
 *
 * - **iOS:** native code writes `tl_dailies`, `tl_habits`,
 *   `tl_emergency_pass`, `tl_freezes_used` and `tl_freeze_month`. The web
 *   store's actions hand their request to the `Items` plugin
 *   (`src/native/items.ts`), which applies it to the stored value and sends
 *   the events it causes. The web layer writes nothing and sends nothing for
 *   it; it shows the result through the `Store` change event. The two freeze
 *   keys have no web writer at all there: the native freeze driver is their
 *   only one.
 * - **Browser build (dev, e2e):** there is no native side. The web store
 *   writes as it always did, and sends the events itself.
 *
 * The web setters of those keys are unreachable (`usePersisted` is read-only
 * for them on iOS), a web write of the key still on its way is waited for,
 * and only then does native write.
 */
export const itemsWrittenNatively = Capacitor.getPlatform() === 'ios';

/** The key each request writes, whose web writes are waited for first. */
export const KEY_OF_REQUEST: Record<ItemRequest['kind'], string> = {
  daily: 'tl_dailies',
  habit: 'tl_habits',
  emergency_pass: 'tl_emergency_pass',
};

export interface ItemWriterDeps {
  /** Carries the request out natively: `Items.apply`. */
  apply(request: ItemRequest): Promise<unknown>;
  /** Resolves once every web write of `key` asked for so far has landed. */
  settled(key: string): Promise<void>;
}

export interface ItemWriter {
  /**
   * Hands one request to the native writer, after the web writes of its key
   * still on their way have landed. Requests reach native in the order they
   * were made. Never rejects and never throws into the caller: a request
   * native refuses or cannot carry out is dropped, and nothing is written
   * here instead.
   */
  forward(request: ItemRequest): void;
}

export function createItemWriter(deps: ItemWriterDeps): ItemWriter {
  // One chain for the three keys: the order made is the order applied, also
  // across keys (a delete and its undo, a freeze and the next check-off).
  let chain: Promise<unknown> = Promise.resolve();
  return {
    forward(request) {
      chain = chain
        .then(() => deps.settled(KEY_OF_REQUEST[request.kind]))
        .then(() => deps.apply(request))
        .catch(() => { /* not carried out; this layer does not write the key */ });
    },
  };
}

export const itemWriter = createItemWriter({
  apply: request => NativeItems.apply(request),
  settled: key => Store.settled(key),
});

/**
 * Hands a request to the native writer when native writes the item keys
 * (iOS), and answers whether it did. True: the caller goes no further, it
 * neither writes nor sends the action's events. False: the browser build,
 * and the caller writes and sends as before.
 */
export function forwardItemAction(request: ItemRequest): boolean {
  if (!itemsWrittenNatively) return false;
  itemWriter.forward(request);
  return true;
}
