import { useState, useEffect, useCallback, useRef } from 'react';
import { Capacitor } from '@capacitor/core';
import { Purchases, LOG_LEVEL, type CustomerInfo, type PurchasesPackage } from '@revenuecat/purchases-capacitor';
import { telemetry } from '../lib/telemetry';
import {
  hasPremium,
  outcomeFromCustomerInfo,
  classifyPurchaseError,
  restoreResultFromCustomerInfo,
  classifyRestoreError,
  settleWithin,
  type PurchaseResult,
  type RestoreResult,
} from '../lib/purchases';

// Injected at build time from the VITE_REVENUECAT_APPLE_KEY env var (set from
// a GitHub Actions secret in the release build). RevenueCat's Apple key is a
// PUBLIC SDK key — safe to ship in the app; only the RevenueCat *secret* key
// must never be embedded. Empty when unset: purchases are disabled and the
// app runs as free tier (dev/web/CI).
const RC_APPLE_API_KEY = import.meta.env.VITE_REVENUECAT_APPLE_KEY ?? '';

/**
 * How long app start may wait on RevenueCat for the subscriber's status. The
 * whole UI is held on a blank splash until `isReady`, and on a cold first
 * launch with a slow network the SDK can take many seconds — long enough
 * for a brand-new user to give up. Past this, the app renders as free tier
 * and flips to Premium as soon as the status lands.
 */
const CUSTOMER_INFO_WAIT_MS = 2500;

export interface MonetizationState {
  isPremium: boolean;
  /** Convenience mirror of isPremium for gate checks: 'free' | 'premium'. */
  tier: 'free' | 'premium';
  isReady: boolean;
  packages: PurchasesPackage[];
  /** True once a getOfferings() call has come back with zero packages — lets the paywall offer a retry instead of a dead end. */
  offeringsFailed: boolean;
  offeringsLoading: boolean;
  fetchOfferings: () => Promise<void>;
  /** A purchase sheet is open — the paywall disables its buttons meanwhile. */
  purchasing: boolean;
  restoring: boolean;
  purchase: (pkg: PurchasesPackage) => Promise<PurchaseResult>;
  restore: () => Promise<RestoreResult>;
}

export function useMonetization(): MonetizationState {
  const [isPremium, setIsPremium] = useState(false);
  const [isReady, setIsReady] = useState(false);
  const [packages, setPackages] = useState<PurchasesPackage[]>([]);
  const [offeringsFailed, setOfferingsFailed] = useState(false);
  const [offeringsLoading, setOfferingsLoading] = useState(false);
  const [purchasing, setPurchasing] = useState(false);
  const [restoring, setRestoring] = useState(false);
  const configuredRef = useRef(false);
  // Refs, not state, for the in-flight guards: two taps in the same frame
  // both see stale state, and each would open its own App Store sheet.
  const purchasingRef = useRef(false);
  const restoringRef = useRef(false);

  const applyCustomerInfo = useCallback((info: CustomerInfo | null | undefined) => {
    if (info) setIsPremium(hasPremium(info));
  }, []);

  const fetchOfferings = useCallback(async () => {
    if (!configuredRef.current) return;
    setOfferingsLoading(true);
    try {
      const offerings = await Purchases.getOfferings();
      if (offerings.current && offerings.current.availablePackages.length !== 0) {
        setPackages(offerings.current.availablePackages);
        setOfferingsFailed(false);
      } else {
        setOfferingsFailed(true);
      }
    } catch (e) {
      console.error('Error fetching RevenueCat offerings:', e);
      setOfferingsFailed(true);
    } finally {
      setOfferingsLoading(false);
    }
  }, []);

  useEffect(() => {
    // RevenueCat is only available on native platforms
    if (!Capacitor.isNativePlatform()) {
      setIsPremium(false); // Web defaults to free for testing/showcase
      setIsReady(true);
      return;
    }

    // No RevenueCat key configured (dev/web/CI, or key not yet set) — run as
    // free tier without touching the SDK.
    if (!RC_APPLE_API_KEY || RC_APPLE_API_KEY.includes('YOUR')) {
      setIsPremium(false);
      setIsReady(true);
      return;
    }

    let cancelled = false;
    let listenerId: string | null = null;

    const init = async () => {
      try {
        // Not awaited: a log-level call must never be what holds up launch.
        Purchases.setLogLevel({ level: import.meta.env.DEV ? LOG_LEVEL.DEBUG : LOG_LEVEL.WARN }).catch(() => {});

        await Purchases.configure({ apiKey: RC_APPLE_API_KEY });
        configuredRef.current = true;

        // Keeps Premium in step with renewals, expirations, refunds, billing
        // retry recoveries and Ask to Buy approvals while the app is open —
        // previously status was only read once at launch.
        Purchases.addCustomerInfoUpdateListener(info => {
          if (!cancelled) applyCustomerInfo(info);
        }).then(id => {
          if (cancelled) Purchases.removeCustomerInfoUpdateListener({ listenerToRemove: id }).catch(() => {});
          else listenerId = id;
        }).catch(() => {});

        // Offerings only matter once the paywall opens; never block launch on them.
        void fetchOfferings();

        const infoPromise = Purchases.getCustomerInfo();
        // Applied whenever it lands, even after the wait below gives up.
        infoPromise.then(r => { if (!cancelled) applyCustomerInfo(r.customerInfo); }).catch(e => {
          console.error('Error reading RevenueCat customer info:', e);
        });
        await settleWithin(infoPromise, CUSTOMER_INFO_WAIT_MS);
      } catch (e) {
        console.error('Error initializing RevenueCat:', e);
      } finally {
        if (!cancelled) setIsReady(true);
      }
    };

    init();
    return () => {
      cancelled = true;
      if (listenerId) Purchases.removeCustomerInfoUpdateListener({ listenerToRemove: listenerId }).catch(() => {});
    };
  }, [fetchOfferings, applyCustomerInfo]);

  const purchase = useCallback(async (pkg: PurchasesPackage): Promise<PurchaseResult> => {
    const pkgType = pkg?.packageType ? String(pkg.packageType) : 'unknown';

    if (!Capacitor.isNativePlatform()) {
      // Web/CI only: there is no store, so the paywall's mock button unlocks
      // directly. Never reachable on a device — a malformed package there
      // used to fall into this branch and grant Premium for free.
      setIsPremium(true);
      telemetry.track('purchase_completed', { package: 'web_mock' });
      return { outcome: 'purchased' };
    }

    if (purchasingRef.current) return { outcome: 'cancelled', code: 'in_progress' };
    if (!configuredRef.current || !pkg?.identifier) {
      telemetry.track('purchase_failed', { package: pkgType, code: 'not_configured' });
      return {
        outcome: 'failed',
        code: 'not_configured',
        message: "The App Store isn't reachable right now. Please try again in a moment.",
      };
    }

    purchasingRef.current = true;
    setPurchasing(true);
    telemetry.track('purchase_started', { package: pkgType });
    try {
      const { customerInfo } = await Purchases.purchasePackage({ aPackage: pkg });
      applyCustomerInfo(customerInfo);
      const result = outcomeFromCustomerInfo(customerInfo);
      if (result.outcome === 'trial') telemetry.track('trial_started', { package: pkgType });
      else if (result.outcome === 'purchased') telemetry.track('purchase_completed', { package: pkgType });
      else telemetry.track('purchase_failed', { package: pkgType, code: result.code });
      return result;
    } catch (e) {
      const result = classifyPurchaseError(e);
      if (result.outcome === 'cancelled') telemetry.track('purchase_cancelled', { package: pkgType });
      else if (result.outcome === 'pending') telemetry.track('purchase_pending', { package: pkgType });
      else telemetry.track('purchase_failed', { package: pkgType, code: result.code });
      return result;
    } finally {
      purchasingRef.current = false;
      setPurchasing(false);
    }
  }, [applyCustomerInfo]);

  const restore = useCallback(async (): Promise<RestoreResult> => {
    if (!Capacitor.isNativePlatform()) {
      setIsPremium(true);
      return { outcome: 'restored', message: 'Premium restored.' };
    }
    if (restoringRef.current) return { outcome: 'failed', code: 'in_progress' };
    if (!configuredRef.current) {
      telemetry.track('restore_failed', { code: 'not_configured' });
      return { outcome: 'failed', code: 'not_configured', message: "The App Store isn't reachable right now. Please try again in a moment." };
    }

    restoringRef.current = true;
    setRestoring(true);
    telemetry.track('restore_started');
    try {
      const { customerInfo } = await Purchases.restorePurchases();
      applyCustomerInfo(customerInfo);
      const result = restoreResultFromCustomerInfo(customerInfo);
      telemetry.track('restore_completed', { premium: result.outcome === 'restored' });
      return result;
    } catch (e) {
      const result = classifyRestoreError(e);
      telemetry.track('restore_failed', { code: result.code });
      return result;
    } finally {
      restoringRef.current = false;
      setRestoring(false);
    }
  }, [applyCustomerInfo]);

  return {
    isPremium,
    tier: isPremium ? 'premium' : 'free',
    isReady,
    packages,
    offeringsFailed,
    offeringsLoading,
    fetchOfferings,
    purchasing,
    restoring,
    purchase,
    restore,
  };
}
