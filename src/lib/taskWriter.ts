import { Capacitor } from '@capacitor/core';
import { NativeTasks } from '../native/tasks';
import { Store } from './store';
import type { TaskAction } from './taskActions';

/**
 * Where a task action goes (roadmap P3-01b; plan section 2, one writer for
 * `tl_tasks`).
 *
 * - **iOS:** native code writes the to-do list. The web store's task actions
 *   hand their action to the `Tasks` plugin (`src/native/tasks.ts`), which
 *   applies it to the stored list and sends the events it causes. The web
 *   layer writes nothing and sends nothing for it; it shows the result
 *   through the `Store` change event.
 * - **Browser build (dev, e2e):** there is no native side. The web store
 *   writes as it always did, and sends the events itself.
 *
 * The handover, as the plan of P2-04a2 asks for a key that moves to a native
 * writer: the web setter is unreachable (`usePersisted` is read-only for the
 * key), a web write of the key still on its way is waited for, and only then
 * does native write. A web write could only be a backup restore's, which
 * reloads the page right after.
 */
export const tasksWrittenNatively = Capacitor.getPlatform() === 'ios';

export interface TaskWriterDeps {
  /** Carries the action out natively: `Tasks.apply`. */
  apply(action: TaskAction): Promise<unknown>;
  /** Resolves once every web write of `tl_tasks` asked for so far has landed. */
  settled(): Promise<void>;
}

export interface TaskWriter {
  /**
   * Hands one action to the native writer, after the web writes of the key
   * still on their way have landed. Actions reach native in the order they
   * were made. Never rejects and never throws into the caller: an action
   * native refuses or cannot carry out is dropped, and nothing is written
   * here instead.
   */
  forward(action: TaskAction): void;
}

export function createTaskWriter(deps: TaskWriterDeps): TaskWriter {
  // One chain: each action waits for the web writes in front of it and for
  // the action before it, so the order made is the order applied.
  let chain: Promise<unknown> = Promise.resolve();
  return {
    forward(action) {
      chain = chain
        .then(() => deps.settled())
        .then(() => deps.apply(action))
        .catch(() => { /* not carried out; this layer does not write the key */ });
    },
  };
}

export const taskWriter = createTaskWriter({
  apply: action => NativeTasks.apply({ action }),
  settled: () => Store.settled('tl_tasks'),
});

/**
 * Hands a task action to the native writer when native writes `tl_tasks`
 * (iOS), and answers whether it did. True: the caller goes no further, it
 * neither writes the list nor sends the action's events. False: the browser
 * build, and the caller writes and sends as before.
 */
export function forwardTaskAction(action: TaskAction): boolean {
  if (!tasksWrittenNatively) return false;
  taskWriter.forward(action);
  return true;
}
