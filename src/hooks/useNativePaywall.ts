import { useEffect, useRef, useState } from 'react';
import { Capacitor } from '@capacitor/core';
import { Shell, type ShellPaywallEvent } from '../native/shell';
import { NATIVE_PAYWALL_START, nativePaywallAfter, type NativePaywallMirror } from '../lib/shellMirror';
import type { OpenPaywall } from './usePaywall';
import type { DismissInfo } from './useDismissReason';

/** How the hook reaches the shell. A test hands in a stand-in. */
export interface NativePaywallDeps {
  isNative: () => boolean;
  /** Listens for the paywalls the native Tasks tab opens; the handle stops it. */
  listen: (listener: (event: ShellPaywallEvent) => void) => Promise<{ remove: () => void }>;
}

const defaultDeps: NativePaywallDeps = {
  isNative: () => Capacitor.getPlatform() === 'ios',
  listen: listener => Shell.addListener('paywall', listener),
};

/**
 * The paywalls the native Tasks tab opens itself (roadmap P3-01b): the web
 * layer's mirror of them. Its rules that depend on a paywall having been open
 * or just closed (the review prompt, the dismiss-reason question, P1-17) hold
 * for them as for the web's own: `open` joins `useReviewPrompt`'s
 * `paywallOpen`, and a close without buying decides the question through
 * `onDismissed`, as `usePaywall`'s `settle` does.
 */
export function useNativePaywall(onDismissed: (request: OpenPaywall, info: DismissInfo) => void, deps: NativePaywallDeps = defaultDeps) {
  const [mirror, setMirror] = useState<NativePaywallMirror>(NATIVE_PAYWALL_START);
  // Read synchronously and decided outside a state updater (React may run one twice).
  const current = useRef(mirror);
  const onDismissedRef = useRef(onDismissed);
  onDismissedRef.current = onDismissed;

  useEffect(() => {
    if (!deps.isNative()) return;
    let live = true;
    const listening = deps.listen(event => {
      if (!live) return;
      const step = nativePaywallAfter(current.current, event);
      current.current = step.mirror;
      setMirror(step.mirror);
      if (step.dismissed) onDismissedRef.current(step.dismissed.request, step.dismissed.info);
    });
    return () => {
      live = false;
      void listening.then(h => h.remove()).catch(() => undefined);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  return mirror;
}
