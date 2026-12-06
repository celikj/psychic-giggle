import { useCallback, useRef, useState } from 'react';
import { Capacitor } from '@capacitor/core';
import { settlePaywall, type PaywallResolution } from '../lib/paywallActions';
import { createPaywallThrottle, type PaywallSource, type PaywallTrigger } from '../lib/paywallTiming';
import { Shell, type PaywallPayload } from '../native/shell';
import type { DismissInfo } from './useDismissReason';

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

/** How the hook reaches the native cover (`src/native/shell.ts`). A test hands in a stand-in. */
export interface PaywallBridge {
  isNative: () => boolean;
  present: (payload: PaywallPayload) => Promise<PaywallResolution>;
}

export interface PaywallOptions {
  /**
   * On a device: the native cover closed without a purchase, and its
   * resolution was a real close. The dismiss-reason question (P1-17) stays
   * in the web layer and is decided here, from `via`, `purchaseInFlight` and
   * `purchasePending`.
   */
  onDismissed?: (request: OpenPaywall, info: DismissInfo) => void;
  bridge?: PaywallBridge;
}

const defaultBridge: PaywallBridge = {
  isNative: () => Capacitor.isNativePlatform(),
  present: payload => Shell.present({ screen: 'paywall', payload }),
};

/** The request without its function: what the native cover is given (plan section 4.7). */
export function paywallPayload(opened: OpenPaywall): PaywallPayload {
  const payload: PaywallPayload = {
    source: opened.source,
    trigger: opened.trigger,
    throttled: opened.throttled,
    sessionViews: opened.sessionViews,
  };
  if (opened.itemType) payload.itemType = opened.itemType;
  if (opened.withoutLocking) payload.withoutLocking = { label: opened.withoutLocking.label };
  return payload;
}

/**
 * The open paywall, if any, and the session's per-source throttle
 * (src/lib/paywallTiming.ts). One per app session: App.tsx owns it.
 *
 * In a browser the paywall is `PaywallView`, which App.tsx renders for
 * `current`. On a device (P2-05b) the same `show` asks the native cover:
 * `current` still says a paywall is open, `show` still answers at once, and
 * the cover's resolution is settled here as the React view's close was. The
 * throttle stays in the web layer for as long as the web layer opens the
 * paywall (ADR 0001, section 4).
 */
export function usePaywall(options: PaywallOptions = {}) {
  const [throttle] = useState(createPaywallThrottle);
  const [current, setCurrent] = useState<OpenPaywall | null>(null);
  // Read synchronously, so two requests in one event can't both open.
  const currentRef = useRef<OpenPaywall | null>(null);
  const bridge = options.bridge ?? defaultBridge;
  // What to tell each open paywall's caller if its cover never appears.
  const notShown = useRef(new WeakMap<OpenPaywall, () => void>());
  // A ref, so `show` keeps one identity for the hooks that hold it.
  const onDismissedRef = useRef(options.onDismissed);
  onDismissedRef.current = options.onDismissed;

  // When a paywall last closed, for the review prompt (P1-17: never right after one).
  const lastClosedAt = useRef<number | null>(null);

  /** How a shown cover ended: exactly what the React view's `onClose` did. */
  const settle = useCallback((opened: OpenPaywall, resolution: PaywallResolution) => {
    if (currentRef.current !== opened) return;
    const settled = settlePaywall(resolution);
    if (!settled.shown) {
      // The cover never appeared: not a close. Nothing is recorded in the throttle (a user is not
      // held back for five minutes by a cover that failed to present), no dismiss reason is asked,
      // and the caller's inline explanation is not shown; it can only occur while another cover is up.
      currentRef.current = null;
      setCurrent(null);
      notShown.current.get(opened)?.();
      notShown.current.delete(opened);
      return;
    }
    lastClosedAt.current = Date.now();
    // The limit's way out keeps what was typed, as a plain item (PaywallView's continueWithoutLocking).
    if (settled.outcome === 'dismissed' && settled.via === 'without_locking') opened.withoutLocking?.onSelect();
    if (settled.outcome === 'dismissed') throttle.dismissed(opened.source, Date.now());
    currentRef.current = null;
    setCurrent(null);
    if (settled.outcome === 'dismissed') {
      onDismissedRef.current?.(opened, {
        via: settled.via ?? 'close',
        purchaseInFlight: settled.purchaseInFlight,
        purchasePending: settled.purchasePending,
      });
    }
  }, [throttle]);

  /**
   * Opens the paywall; false when another one is open or the throttle holds
   * this source back. On a device `true` means the cover was asked for, not
   * that it appeared: `onNotShown` runs when it turns out not to have (the
   * router refused it because another cover was up), so a caller that spent
   * something on `true` can take it back. The first-unlock offer's flag is
   * the case (P2-06b: the day-7 weekly report can be the other cover).
   */
  const show = useCallback((req: PaywallRequest, onNotShown?: () => void): boolean => {
    if (currentRef.current) return false;
    const decision = throttle.request(req.source, req.trigger, Date.now());
    if (!decision.open) return false;
    const opened: OpenPaywall = { ...req, throttled: decision.throttled, sessionViews: decision.sessionViews };
    if (onNotShown) notShown.current.set(opened, onNotShown);
    currentRef.current = opened;
    setCurrent(opened);
    if (bridge.isNative()) {
      // The cover tracks `paywall_viewed` when it appears; here only how it ended is settled.
      // A bridge that throws is a cover that never appeared.
      void bridge.present(paywallPayload(opened)).then(
        resolution => settle(opened, resolution),
        () => settle(opened, { outcome: 'failed' }),
      );
    }
    return true;
  }, [throttle, bridge, settle]);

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

  return { current, show, close, isOpen, closedAt, isNative: bridge.isNative() };
}

export type PaywallController = ReturnType<typeof usePaywall>;
