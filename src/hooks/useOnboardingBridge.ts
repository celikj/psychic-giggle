import { useEffect, useRef } from 'react';
import { Capacitor } from '@capacitor/core';
import { NativeOnboarding, type NativeOnboardingApi } from '../native/onboarding';
import { createOnboardingBridge, messageSeq, type OnboardingBridgeDeps } from '../lib/onboardingBridge';

/**
 * Listens for the native onboarding's messages for as long as the app is
 * mounted (roadmap P2-04b2), and carries each out with `deps`, read fresh for
 * every message.
 *
 * Nothing is handled before `loaded`: the checks that make a redelivered
 * message harmless after a reload (is the item there, is a focus lock
 * running, is the intro finished) read the saved data, so they must not see
 * the defaults it replaces.
 *
 * Listening starts before `ready()`, so nothing sent in between is missed.
 * Until `ready()` answers, events are held, then handled with the pending
 * messages in sequence order; a message that arrives both ways is handled once.
 */
export function useOnboardingBridge(
  deps: OnboardingBridgeDeps,
  loaded: boolean,
  plugin: NativeOnboardingApi | null = Capacitor.getPlatform() === 'ios' ? NativeOnboarding : null,
): void {
  const latest = useRef(deps);
  latest.current = deps;

  useEffect(() => {
    if (!plugin || !loaded) return;
    const bridge = createOnboardingBridge(() => latest.current);
    let cancelled = false;
    // Events that arrived before `ready()` answered; null once it has.
    let held: unknown[] | null = [];
    const handle = (raw: unknown) => {
      void bridge.handle(raw).then(result => {
        if (!result || cancelled) return;
        return plugin.reply({ seq: result.seq, ...result.reply });
      }).catch(() => {
        // Native keeps an unanswered message and offers it again on the next page load.
      });
    };
    const listening = plugin.addListener('message', raw => {
      if (held) held.push(raw);
      else handle(raw);
    });
    const order = (raw: unknown) => messageSeq(raw) ?? Number.MAX_SAFE_INTEGER;
    listening
      .then(() => plugin.ready())
      .then(({ messages }) => {
        if (cancelled) return;
        const all = [...(Array.isArray(messages) ? messages : []), ...(held ?? [])];
        held = null;
        // Stable: same-number duplicates keep their order and the second is dropped by the bridge.
        all.sort((a, b) => order(a) - order(b));
        for (const message of all) handle(message);
      })
      .catch(() => {
        // A build without the plugin: there is no native onboarding to listen to.
        held = null;
      });
    return () => {
      cancelled = true;
      void listening.then(h => h.remove()).catch(() => undefined);
    };
  }, [plugin, loaded]);
}
