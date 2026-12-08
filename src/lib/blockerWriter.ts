import { Capacitor } from '@capacitor/core';
import { NativeBlocker, type BlockerOutcome, type BlockerRequest } from '../native/blocker';
import { Store } from './store';

/**
 * Where the Blocker tab's Screen Time effects run (roadmap P3-04b;
 * docs/research/native-blocker-plan.md, section 3), the same handover as
 * `taskWriter.ts` gives `tl_tasks` (P3-01b) and `itemWriter.ts` the item
 * keys (P3-02):
 *
 * - **iOS:** native code drives. `ShieldCoordinator`
 *   (ios/App/App/ShieldCoordinator.swift) keeps the widgets' snapshot and
 *   the block screen's current (step 3), registers the re-lock and block
 *   schedules (step 4) and, from step 5, every shield store, with the native
 *   Blocker tab, which writes the Blocker keys.
 * - **Browser build (dev, e2e):** there is no native side. The web layer's
 *   effects drive as they always did.
 *
 * An effect taken out returns early on `blockerDrivenNatively`, in the very
 * commit its native driver starts (ADR 0001 decision 6: one driving layer
 * per effect), and the keys native writes are read-only in `usePersisted`
 * there.
 *
 * Two web callers remain on a device (plan section 7): the onboarding
 * channel's handlers of `start_focus`, `end_focus` and `apps_chosen`, and
 * the React intro's fallback for the same three. They hand their request to
 * the `Blocker` plugin (`src/native/blocker.ts`) through `forwardBlocker`,
 * as the task and item actions do. The handover of each key is the plan's:
 * the web setter is unreachable, a web write of the key still on its way is
 * waited for, and only then does native write, from the store under its
 * lock, in the order made.
 */
export const blockerDrivenNatively = Capacitor.getPlatform() === 'ios';

/** The key each request writes, whose web writes are waited for first. */
export const KEY_OF_REQUEST: Record<BlockerRequest['kind'], string> = {
  start_focus: 'tl_focus',
  cancel_focus: 'tl_focus',
  apps_chosen: 'tl_screentime_enabled',
};

export interface BlockerWriterDeps {
  /** Carries the request out natively: `Blocker.apply`. */
  apply(request: BlockerRequest): Promise<BlockerOutcome>;
  /** Resolves once every web write of `key` asked for so far has landed. */
  settled(key: string): Promise<void>;
}

export interface BlockerWriter {
  /**
   * Hands one request to the native writer, after the web writes of its key
   * still on their way have landed, and answers what native did: `{ started }`
   * for a start, `{}` for the rest. Requests reach native in the order they
   * were made. Never rejects and never throws into the caller: a request
   * native refuses or cannot carry out is dropped, answering `undefined`, and
   * nothing is written here instead.
   */
  forward(request: BlockerRequest): Promise<BlockerOutcome>;
}

export function createBlockerWriter(deps: BlockerWriterDeps): BlockerWriter {
  // One chain for the keys: the order made is the order applied (a start
  // and its end, a first selection and the switch).
  let chain: Promise<unknown> = Promise.resolve();
  return {
    forward(request) {
      const outcome: Promise<BlockerOutcome> = chain
        .then(() => deps.settled(KEY_OF_REQUEST[request.kind]))
        .then(() => deps.apply(request))
        .then((result): BlockerOutcome => result ?? {}, () => undefined);
      chain = outcome;
      return outcome;
    },
  };
}

export const blockerWriter = createBlockerWriter({
  apply: request => NativeBlocker.apply(request),
  settled: key => Store.settled(key),
});

/**
 * Hands a request to the native writer when native drives (iOS), and answers
 * its promise (what native did, or `undefined` when the request was dropped).
 * Null in the browser build: the caller writes and sends as before, and goes
 * no further on iOS, where it neither writes the key nor sends the request's
 * events.
 */
export function forwardBlocker(request: BlockerRequest): Promise<BlockerOutcome> | null {
  if (!blockerDrivenNatively) return null;
  return blockerWriter.forward(request);
}
