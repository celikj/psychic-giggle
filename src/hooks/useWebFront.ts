import { useEffect, useRef } from 'react';
import { Capacitor } from '@capacitor/core';
import { Shell } from '../native/shell';

/** How the hook reaches the shell. A test hands in a stand-in. */
export interface WebFrontDeps {
  isNative: () => boolean;
  setWebFront: (front: boolean) => Promise<void>;
}

const defaultDeps: WebFrontDeps = {
  isNative: () => Capacitor.getPlatform() === 'ios',
  setWebFront: front => Shell.setWebFront({ front }),
};

/**
 * Tells the native shell when the web layer has a sheet up that is not a
 * tab's content (roadmap P3-01b; `webHasSheet` in src/lib/shellMirror.ts
 * says which). The native Tasks screen covers the web view, and it is the
 * tab the app launches on: while one is up the shell shows the web view
 * instead, and the Tasks screen once the last is gone.
 *
 * Sent whenever `front` changes, and once when the page starts with its
 * first value: a reloaded page begins with no sheet up, and the shell must
 * not keep the one the last page had. In the browser build there is no
 * shell to tell.
 */
export function useWebFront(front: boolean, deps: WebFrontDeps = defaultDeps) {
  // A ref, so the effect depends on the value alone and runs once per change.
  const depsRef = useRef(deps);
  depsRef.current = deps;

  useEffect(() => {
    if (!depsRef.current.isNative()) return;
    // A shell that cannot take it is left alone; the next change asks again.
    void depsRef.current.setWebFront(front).catch(() => undefined);
  }, [front]);
}
