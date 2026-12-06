import { useEffect, useRef } from 'react';
import { Capacitor } from '@capacitor/core';
import { NativeOnboarding, type NativeOnboardingApi } from '../native/onboarding';
import { createOnboardingBridge, type OnboardingBridgeDeps } from '../lib/onboardingBridge';

/**
 * Listens for the native onboarding's messages for as long as the app is
 * mounted (roadmap P2-04b2), and carries each out with `deps`, read fresh for
 * every message. Listening starts before `ready()`, so nothing sent in
 * between is missed; a message that arrives both ways is handled once.
 */
export function useOnboardingBridge(deps: OnboardingBridgeDeps, plugin: NativeOnboardingApi | null = Capacitor.getPlatform() === 'ios' ? NativeOnboarding : null): void {
  const latest = useRef(deps);
  latest.current = deps;

  useEffect(() => {
    if (!plugin) return;
    const bridge = createOnboardingBridge(() => latest.current);
    let cancelled = false;
    const handle = (raw: unknown) => {
      void bridge.handle(raw).then(result => {
        if (!result || cancelled) return;
        return plugin.reply({ seq: result.seq, ...result.reply });
      }).catch(() => {
        // Native keeps an unanswered message and offers it again on the next page load.
      });
    };
    const listening = plugin.addListener('message', handle);
    listening
      .then(() => plugin.ready())
      .then(({ messages }) => {
        if (cancelled) return;
        for (const message of Array.isArray(messages) ? messages : []) handle(message);
      })
      .catch(() => {
        // A build without the plugin: there is no native onboarding to listen to.
      });
    return () => {
      cancelled = true;
      void listening.then(h => h.remove()).catch(() => undefined);
    };
  }, [plugin]);
}
