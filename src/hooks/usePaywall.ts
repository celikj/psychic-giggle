import { useCallback, useRef, useState } from 'react';
import { createPaywallThrottle, type PaywallSource, type PaywallTrigger } from '../lib/paywallTiming';

/** "Add without locking" (or "Save without locking") at a limit. */
export interface WithoutLocking {
  label: string;
  /** Adds or saves the same item, as typed, without locking. */
  onSelect: () => void;
}

export interface PaywallRequest {
  source: PaywallSource;
  trigger: PaywallTrigger;
  /** For `stats`: which kind of item's stats the upsell was on. */
  itemType?: 'daily' | 'habit';
  /** At a limit: offered next to the purchase buttons. */
  withoutLocking?: WithoutLocking;
}

/** A request that opened, with what the throttle knew at that moment. */
export interface OpenPaywall extends PaywallRequest {
  /** Requests of this source held back by the throttle since its last view. */
  throttled: number;
  /** Paywall views earlier in this session, any source. */
  sessionViews: number;
}

/** `dismissed` covers the close button and "Add without locking". */
export type PaywallOutcome = 'dismissed' | 'converted';

/**
 * Options a limit passes when it asks for the paywall; App.tsx adds the
 * source. Resolves false when it didn't open (the throttle held it back),
 * so the caller explains the limit inline instead.
 */
export type ShowLimitPaywall = (o: { trigger: 'limit' | 'user'; withoutLocking: WithoutLocking }) => boolean;

/**
 * The open paywall, if any, and the session's per-source throttle
 * (src/lib/paywallTiming.ts). One per app session: App.tsx owns it.
 */
export function usePaywall() {
  const [throttle] = useState(createPaywallThrottle);
  const [current, setCurrent] = useState<OpenPaywall | null>(null);
  // Read synchronously, so two requests in one event can't both open.
  const currentRef = useRef<OpenPaywall | null>(null);

  /** Opens the paywall; false when another one is open or the throttle holds this source back. */
  const show = useCallback((req: PaywallRequest): boolean => {
    if (currentRef.current) return false;
    const decision = throttle.request(req.source, req.trigger, Date.now());
    if (!decision.open) return false;
    const opened: OpenPaywall = { ...req, throttled: decision.throttled, sessionViews: decision.sessionViews };
    currentRef.current = opened;
    setCurrent(opened);
    return true;
  }, [throttle]);

  // When a paywall last closed, for the review prompt (P1-17: never right after one).
  const lastClosedAt = useRef<number | null>(null);

  const close = useCallback((outcome: PaywallOutcome) => {
    const closing = currentRef.current;
    if (closing) lastClosedAt.current = Date.now();
    if (closing && outcome === 'dismissed') throttle.dismissed(closing.source, Date.now());
    currentRef.current = null;
    setCurrent(null);
  }, [throttle]);

  /** Whether a paywall is open now (read synchronously). */
  const isOpen = useCallback(() => currentRef.current !== null, []);
  const closedAt = useCallback(() => lastClosedAt.current, []);

  return { current, show, close, isOpen, closedAt };
}

export type PaywallController = ReturnType<typeof usePaywall>;
