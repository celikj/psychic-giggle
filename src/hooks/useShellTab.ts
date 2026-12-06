import { useCallback, useEffect, useRef, useState } from 'react';
import { Capacitor } from '@capacitor/core';
import { Shell, type ShellInfo, type ShellNavigateEvent, type ShellTab } from '../native/shell';
import {
  SHELL_TAB_START,
  shellTabAfterInfo,
  shellTabAfterSwitch,
  shellTabUnanswered,
  switchGoesToShell,
  type ShellTabMirror,
} from '../lib/shellMirror';

/** How the hook reaches the shell. A test hands in a stand-in. */
export interface ShellTabDeps {
  isNative: () => boolean;
  getInfo: () => Promise<ShellInfo>;
  navigate: (tab: ShellTab) => Promise<void>;
  /** Listens for the tab changed on the native bar; the handle stops it. */
  listen: (listener: (event: ShellNavigateEvent) => void) => Promise<{ remove: () => void }>;
}

const defaultDeps: ShellTabDeps = {
  isNative: () => Capacitor.getPlatform() === 'ios',
  getInfo: () => Shell.getInfo(),
  navigate: tab => Shell.navigate({ tab }),
  listen: listener => Shell.addListener('navigate', listener),
};

/**
 * Which tab is on screen (roadmap P3-01b; plan section 1 of
 * docs/research/native-tasks-plan.md). From P3-01 on the tab is the native
 * shell's; the web layer keeps a mirror of it for the content it renders,
 * fed by the shell's `navigate` event, and a tab asked for from here
 * (`setActiveTab`, kept for every caller) goes to the shell once it said it
 * is around. In the browser build the tab is the web's own, as before.
 *
 * `known` says whether the shell answered `getInfo`. App.tsx waits for it on
 * a device before it shows content, so the web's own bar never shows for a
 * frame where the shell's is.
 */
export function useShellTab(deps: ShellTabDeps = defaultDeps) {
  // The browser build has no shell to ask: it is the whole app from the first render.
  const [mirror, setMirror] = useState<ShellTabMirror>(() => (deps.isNative() ? SHELL_TAB_START : shellTabUnanswered(SHELL_TAB_START)));
  // The mirror itself, read synchronously: two switches in one event agree,
  // and an answer that lands between a switch and its render sees it.
  const latest = useRef<ShellTabMirror>(mirror);
  const depsRef = useRef(deps);
  depsRef.current = deps;
  const update = useCallback((change: (m: ShellTabMirror) => ShellTabMirror) => {
    latest.current = change(latest.current);
    setMirror(latest.current);
  }, []);

  useEffect(() => {
    if (!deps.isNative()) return;
    let live = true;
    // The shell's tab when the page loads (after a web view reload it kept it).
    // A tab chosen here before the answer comes is the one to show, so the
    // shell is switched to it.
    void deps.getInfo()
      .then(info => {
        if (!live) return;
        const step = shellTabAfterInfo(latest.current, info);
        latest.current = step.mirror;
        setMirror(step.mirror);
        if (step.needsNavigate) void deps.navigate(step.mirror.tab).catch(() => undefined);
      })
      .catch(() => {
        if (live) update(shellTabUnanswered);
      });
    const listening = deps.listen(event => {
      if (live) update(m => shellTabAfterSwitch(m, event.tab));
    });
    const stop = () => void listening.then(h => h.remove()).catch(() => undefined);
    return () => {
      live = false;
      stop();
    };
    // The shell is asked once per page; `deps` are functions of the bridge.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const setActiveTab = useCallback((tab: ShellTab) => {
    update(m => shellTabAfterSwitch(m, tab));
    if (switchGoesToShell(latest.current)) void depsRef.current.navigate(tab).catch(() => undefined);
  }, [update]);

  return { mirror, setActiveTab };
}
