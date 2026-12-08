import { useEffect, useRef } from 'react';
import { Capacitor } from '@capacitor/core';
import { Shell } from '../native/shell';
import { parseRelayRequest } from '../lib/shellMirror';

/** How the hook reaches the shell. A test hands in a stand-in. */
export interface ShellRelayDeps {
  isNative: () => boolean;
  /** Listens for the shell's `relay` requests; the handle stops it. */
  listen: (listener: (event: unknown) => void) => Promise<{ remove: () => void }>;
  /** Answers a request this build cannot read, as closed. */
  done: (answer: { id: number }) => Promise<void>;
  /** Says the page listens, so what was asked for while it loaded is sent. */
  ready: () => Promise<void>;
}

const defaultDeps: ShellRelayDeps = {
  isNative: () => Capacitor.getPlatform() === 'ios',
  listen: listener => Shell.addListener('relay', listener),
  done: answer => Shell.relayDone(answer),
  ready: () => Shell.relayReady(),
};

/**
 * What the native Dailies and Habits tabs (roadmap P3-02) ask the web layer
 * for while it still owns it: turning the reminders on (until P3-06), which
 * is not a sheet: `onReminders` runs at once.
 *
 * The barcode scanner is native from P3-05 on and an item's stats from
 * P3-03 on, so a request of either kind, from an older native build, is
 * answered as closed at once, as any request this build cannot read. Nothing
 * here is a sheet any more. In the browser build there is no shell to listen
 * to.
 */
export function useShellRelay(onReminders: () => void, deps: ShellRelayDeps = defaultDeps) {
  const depsRef = useRef(deps);
  depsRef.current = deps;
  const onRemindersRef = useRef(onReminders);
  onRemindersRef.current = onReminders;

  useEffect(() => {
    if (!deps.isNative()) return;
    let live = true;
    const listening = deps.listen(event => {
      if (!live) return;
      const parsed = parseRelayRequest(event);
      if (!parsed) {
        // Nothing was shown for it: closed.
        const id = (event as { id?: unknown } | null)?.id;
        if (typeof id === 'number') void depsRef.current.done({ id }).catch(() => undefined);
        return;
      }
      onRemindersRef.current();
    });
    // Listening: a request made while the page loaded comes now.
    void listening.then(() => (live ? deps.ready() : undefined)).catch(() => undefined);
    return () => {
      live = false;
      void listening.then(h => h.remove()).catch(() => undefined);
    };
    // The shell is listened to once per page; `deps` are functions of the bridge.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);
}
