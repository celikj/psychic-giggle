import { useCallback, useEffect, useRef, useState } from 'react';
import { Capacitor } from '@capacitor/core';
import { Shell, type ShellRelayRequest } from '../native/shell';
import { parseRelayRequest } from '../lib/shellMirror';

/** How the hook reaches the shell. A test hands in a stand-in. */
export interface ShellRelayDeps {
  isNative: () => boolean;
  /** Listens for the shell's `relay` requests; the handle stops it. */
  listen: (listener: (event: unknown) => void) => Promise<{ remove: () => void }>;
  done: (answer: { id: number; code?: string }) => Promise<void>;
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
 * for while it still owns it: the barcode scanner and turning the reminders
 * on (until P3-06); an item's stats are native from P3-03 on. `request` is
 * the sheet to show in front of the native tab (`scan`); `finish` closes it
 * and answers the shell once. `reminders` is not a sheet: `onReminders` runs
 * at once.
 *
 * One request at a time, as the shell sends them: a new one closes the one
 * still up, answered as closed. A request this build cannot read is answered
 * as closed at once. In the browser build there is no shell to listen to.
 */
export function useShellRelay(onReminders: () => void, deps: ShellRelayDeps = defaultDeps) {
  const [request, setRequest] = useState<ShellRelayRequest | null>(null);
  const current = useRef<ShellRelayRequest | null>(null);
  const depsRef = useRef(deps);
  depsRef.current = deps;
  const onRemindersRef = useRef(onReminders);
  onRemindersRef.current = onReminders;

  const answer = (id: number, code?: string) => {
    void depsRef.current.done(code === undefined ? { id } : { id, code }).catch(() => undefined);
  };

  useEffect(() => {
    if (!deps.isNative()) return;
    let live = true;
    const listening = deps.listen(event => {
      if (!live) return;
      const parsed = parseRelayRequest(event);
      if (!parsed) {
        const id = (event as { id?: unknown } | null)?.id;
        if (typeof id === 'number') answer(id);
        return;
      }
      if (parsed.kind === 'reminders') {
        onRemindersRef.current();
        return;
      }
      if (current.current) answer(current.current.id);
      current.current = parsed;
      setRequest(parsed);
    });
    // Listening: a request made while the page loaded (a widget tap's scanner at a cold start) comes now.
    void listening.then(() => (live ? deps.ready() : undefined)).catch(() => undefined);
    return () => {
      live = false;
      void listening.then(h => h.remove()).catch(() => undefined);
    };
    // The shell is listened to once per page; `deps` are functions of the bridge.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  /** Closes the sheet up: `code` is the barcode read, none when it was closed. Once per request. */
  const finish = useCallback((code?: string) => {
    const closing = current.current;
    if (!closing) return;
    current.current = null;
    setRequest(null);
    answer(closing.id, code);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  return { request, finish };
}
