import { useEffect, useRef, useState } from 'react';
import { Capacitor } from '@capacitor/core';
import { Shell, type ShellWeeklyReportEvent } from '../native/shell';
import { NATIVE_REPORT_START, nativeReportAfter, type NativeReportMirror } from '../lib/shellMirror';

/** How the hook reaches the shell. A test hands in a stand-in. */
export interface NativeReportDeps {
  isNative: () => boolean;
  /** Listens for the weekly report cover opening or closing; the handle stops it. */
  listen: (listener: (event: ShellWeeklyReportEvent) => void) => Promise<{ remove: () => void }>;
}

const defaultDeps: NativeReportDeps = {
  isNative: () => Capacitor.getPlatform() === 'ios',
  listen: listener => Shell.addListener('weeklyReport', listener),
};

/**
 * The native weekly report cover (roadmap P2-06b), as the web layer sees it:
 * a mirror of whether it is on screen. The app shows it itself on day 7 after
 * install and the Settings "This Week" card opens it, both without the web
 * layer rendering anything; but the web layer's review prompt (P1-17) must
 * keep away from it as from a paywall, so App.tsx feeds `open` into
 * `useReviewPrompt`'s `paywallOpen`.
 *
 * After a web view reload the mirror starts closed: a cover that was up when
 * the page reloaded is not kept (nothing can be, the events that told of it
 * are gone), and the next close arrives as a close nothing opened.
 */
export function useNativeWeeklyReport(deps: NativeReportDeps = defaultDeps) {
  const [mirror, setMirror] = useState<NativeReportMirror>(NATIVE_REPORT_START);
  // Read synchronously and stepped outside a state updater (React may run one twice).
  const current = useRef(mirror);

  useEffect(() => {
    if (!deps.isNative()) return;
    let live = true;
    const listening = deps.listen(event => {
      if (!live) return;
      current.current = nativeReportAfter(current.current, event);
      setMirror(current.current);
    });
    return () => {
      live = false;
      void listening.then(h => h.remove()).catch(() => undefined);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  return mirror;
}
