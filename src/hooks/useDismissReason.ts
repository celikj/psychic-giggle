import { useCallback, useEffect, useRef, useState } from 'react';
import { Preferences } from '@capacitor/preferences';
import { telemetry } from '../lib/telemetry';
import { revenueAttributes } from '../lib/revenueAttributes';
import {
  ASKED_VALUE,
  DISMISS_REASON_KEY,
  loadAsked,
  shouldAskDismissReason,
  type DismissAnswer,
} from '../lib/dismissReason';
import type { OpenPaywall } from './usePaywall';

/**
 * The paywall dismiss reason (P1-17): decides after each paywall close
 * whether to ask (src/lib/dismissReason.ts), stores that it was asked the
 * moment it opens (so a reload or a skip still counts as the one time), and
 * reports the answer.
 */
export function useDismissReason(isPremium: boolean) {
  // Until the stored flag is read, behave as if already asked.
  const asked = useRef(true);
  useEffect(() => {
    let live = true;
    void loadAsked(Preferences).then(s => { if (live) asked.current = s.asked; });
    return () => { live = false; };
  }, []);

  const [asking, setAsking] = useState<OpenPaywall | null>(null);
  // Read synchronously, so a double tap reports one answer, and telemetry
  // stays out of state updaters (they can run twice).
  const askingRef = useRef<OpenPaywall | null>(null);

  /** Call right after the paywall closed without a purchase. */
  const afterDismiss = useCallback((request: OpenPaywall, via: 'close' | 'without_locking') => {
    if (!shouldAskDismissReason({ via, source: request.source, converted: false, asked: asked.current, isPremium })) return;
    asked.current = true;
    Preferences.set({ key: DISMISS_REASON_KEY, value: ASKED_VALUE }).catch(() => { /* best effort */ });
    askingRef.current = request;
    setAsking(request);
  }, [isPremium]);

  const answer = useCallback((reason: DismissAnswer) => {
    const current = askingRef.current;
    if (!current) return;
    askingRef.current = null;
    setAsking(null);
    telemetry.track('paywall_dismiss_reason', {
      reason,
      source: current.source,
      trigger: current.trigger,
      item_type: current.itemType,
    });
    // RevenueCat milestone: the same enum, first answer only.
    void revenueAttributes.setOnce({ tl_paywall_dismiss: reason });
  }, []);

  return { asking, afterDismiss, answer };
}
