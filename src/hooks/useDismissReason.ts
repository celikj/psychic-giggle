import { useCallback, useEffect, useRef, useState } from 'react';
import { Store } from '../lib/store';
import { telemetry } from '../lib/telemetry';
import { revenueAttributes } from '../lib/revenueAttributes';
import {
  ASKED_VALUE,
  DISMISS_REASON_KEY,
  loadAsked,
  shouldAskDismissReason,
  answerToSend,
  type DismissAnswer,
} from '../lib/dismissReason';
import type { OpenPaywall } from './usePaywall';

/** How the paywall closed, from PaywallView. */
export interface DismissInfo {
  via: 'close' | 'without_locking';
  purchaseInFlight: boolean;
  purchasePending: boolean;
}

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
    void loadAsked(Store).then(s => { if (live) asked.current = s.asked; });
    return () => { live = false; };
  }, []);

  const [asking, setAsking] = useState<OpenPaywall | null>(null);
  // Read synchronously, so a double tap reports one answer, and telemetry
  // stays out of state updaters (they can run twice).
  const askingRef = useRef<OpenPaywall | null>(null);

  const premium = useRef(isPremium);
  premium.current = isPremium;

  // Premium arrived while the question was open (an Ask to Buy approval, a
  // purchase that finished late): it just goes away, with nothing sent.
  useEffect(() => {
    if (isPremium && askingRef.current) {
      askingRef.current = null;
      setAsking(null);
    }
  }, [isPremium]);

  /** Call right after the paywall closed without a purchase. */
  const afterDismiss = useCallback((request: OpenPaywall, info: DismissInfo) => {
    if (!shouldAskDismissReason({
      via: info.via,
      source: request.source,
      trigger: request.trigger,
      converted: false,
      asked: asked.current,
      isPremium: premium.current,
      purchaseInFlight: info.purchaseInFlight,
      purchasePending: info.purchasePending,
    })) return;
    asked.current = true;
    Store.set({ key: DISMISS_REASON_KEY, value: ASKED_VALUE }).catch(() => { /* best effort */ });
    askingRef.current = request;
    setAsking(request);
  }, []);

  const answer = useCallback((reason: DismissAnswer) => {
    const current = askingRef.current;
    askingRef.current = null;
    setAsking(null);
    const props = answerToSend(current, reason, premium.current);
    if (!props) return;
    telemetry.track('paywall_dismiss_reason', props);
    // RevenueCat milestone: the same enum, first answer only.
    void revenueAttributes.setOnce({ tl_paywall_dismiss: reason });
  }, []);

  return { asking, afterDismiss, answer };
}
