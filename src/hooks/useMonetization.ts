import { msg } from '../lib/i18n';
import { useState, useEffect, useCallback, useRef } from 'react';
import { Capacitor } from '@capacitor/core';
import { Purchases, LOG_LEVEL, type CustomerInfo, type PurchasesPackage } from '@revenuecat/purchases-capacitor';
import { telemetry } from '../lib/telemetry';
import { revenueAttributes } from '../lib/revenueAttributes';
import { syncAnalyticsIdentity } from '../lib/analyticsIdentity';
import { PREMIUM_DISPLAY_NAME } from '../lib/appName';
import {
  hasPremium,
  planFromCustomerInfo,
  outcomeFromCustomerInfo,
  classifyPurchaseError,
  restoreResultFromCustomerInfo,
  classifyRestoreError,
  settleWithin,
  type PurchaseResult,
  type RestoreResult,
} from '../lib/purchases';
import {
  eligibilityFromResult,
  eligibilityAfterError,
  productIdsToCheck,
  RC_INTRO_ELIGIBILITY_STATUS,
  type IntroEligibilityMap,
} from '../lib/introEligibility';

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

/**
 * Shaped like RevenueCat's packages, with the fields the paywall reads: an
 * annual plan carrying a free trial and a monthly one without, so both
 * branches of the offer copy are exercised off-device. Web/CI only — never
 * reachable on a real device, where the SDK supplies the real thing.
 */
const WEB_MOCK_PACKAGES = [
  {
    identifier: '$rc_annual',
    packageType: 'ANNUAL',
    product: {
      identifier: 'tasklock_premium_annual',
      title: PREMIUM_DISPLAY_NAME,
      description: msg('unlimited.locking.tasks.and.routines'),
      priceString: '$29.99',
      price: 29.99,
      subscriptionPeriod: 'P1Y',
      introPrice: {
        price: 0,
        priceString: '$0.00',
        cycles: 1,
        periodUnit: 'DAY',
        periodNumberOfUnits: 7,
      },
    },
  },
  {
    identifier: '$rc_monthly',
    packageType: 'MONTHLY',
    product: {
      identifier: 'tasklock_premium_monthly',
      title: PREMIUM_DISPLAY_NAME,
      description: msg('unlimited.locking.tasks.and.routines'),
      priceString: '$4.99',
      price: 4.99,
      subscriptionPeriod: 'P1M',
      introPrice: null,
    },
  },
] as unknown as PurchasesPackage[];

/**
 * Web/CI stand-in for `checkTrialOrIntroductoryPriceEligibility`, shaped like
 * the SDK's result so the real mapping runs. Defaults to `eligible`; e2e
 * tests pick another branch by setting `window.__tlMockIntroEligibility`
 * (from `page.addInitScript`, or later from `page.evaluate`) to `ineligible`,
 * `unknown`, `error` or `loading` (never answers). Like WEB_MOCK_PACKAGES,
 * never reachable on a device.
 */
function webMockIntroEligibility(productIds: string[]): Promise<unknown> {
  const mode = String((window as { __tlMockIntroEligibility?: unknown }).__tlMockIntroEligibility ?? 'eligible');
  if (mode === 'error') return Promise.reject(new Error('Mock eligibility check failed'));
  if (mode === 'loading') return new Promise(() => {});
  const status = mode === 'ineligible'
    ? RC_INTRO_ELIGIBILITY_STATUS.INELIGIBLE
    : mode === 'unknown'
      ? RC_INTRO_ELIGIBILITY_STATUS.UNKNOWN
      : RC_INTRO_ELIGIBILITY_STATUS.ELIGIBLE;
  return Promise.resolve(Object.fromEntries(productIds.map(id => [id, { status, description: `mock ${mode}` }])));
}

export interface MonetizationState {
  isPremium: boolean;
  /** Convenience mirror of isPremium for gate checks: 'free' | 'premium'. */
  tier: 'free' | 'premium';
  isReady: boolean;
  packages: PurchasesPackage[];
  /** True once a getOfferings() call has come back with zero packages — lets the paywall offer a retry instead of a dead end. */
  offeringsFailed: boolean;
  /**
   * Why the products couldn't be loaded, in the store's own words. An empty
   * paywall is unshippable — App Review sees "no products" as a broken
   * purchase flow — and the causes (no current offering, products not
   * fetchable from App Store Connect, a bad SDK key) are indistinguishable
   * from the device without this.
   */
  offeringsError: string | null;
  offeringsLoading: boolean;
  fetchOfferings: () => Promise<void>;
  /**
   * Free trial / intro price eligibility per store product identifier, from
   * RevenueCat. Pass `introEligibility[pkg.product.identifier]` to offerCopy:
   * a product missing here hasn't been checked yet, and like `unknown` it
   * gets the plain price.
   */
  introEligibility: IntroEligibilityMap;
  /**
   * Re-checks eligibility for the loaded products (the paywall calls it when
   * it opens). Recovers from a failed check at launch, and catches a trial
   * used up since then. Earlier answers stay in place until the new one lands.
   */
  refreshIntroEligibility: () => Promise<void>;
  /** A purchase sheet is open — the paywall disables its buttons meanwhile. */
  purchasing: boolean;
  restoring: boolean;
  purchase: (pkg: PurchasesPackage) => Promise<PurchaseResult>;
  restore: () => Promise<RestoreResult>;
}

/**
 * Web/CI only (P1-17 e2e): `window.__tlMockPurchase = { delayMs, outcome }`
 * set before the app loads makes the web mock purchase and restore take
 * `delayMs`, and the purchase end `pending` (Ask to Buy) when asked. With
 * it set, `window.__tlMockSetPremium(true)` stands in for a customer-info
 * update (e.g. an Ask to Buy approval) arriving while the app is open.
 * Ignored on a device, like the other web mocks.
 */
interface WebPurchaseMock { delayMs?: number; outcome?: 'pending' }
function webPurchaseMock(): WebPurchaseMock | undefined {
  if (Capacitor.isNativePlatform() || typeof window === 'undefined') return undefined;
  return (window as { __tlMockPurchase?: WebPurchaseMock }).__tlMockPurchase;
}
/** RevenueCat's PAYMENT_PENDING code, for the web mock's pending outcome. */
const WEB_MOCK_PENDING_CODE = '20';

export function useMonetization(): MonetizationState {
  const [isPremium, setIsPremium] = useState(false);
  const [isReady, setIsReady] = useState(false);
  const [packages, setPackages] = useState<PurchasesPackage[]>([]);
  const [offeringsFailed, setOfferingsFailed] = useState(false);
  const [offeringsError, setOfferingsError] = useState<string | null>(null);
  const [offeringsLoading, setOfferingsLoading] = useState(false);
  const [introEligibility, setIntroEligibility] = useState<IntroEligibilityMap>({});
  const [purchasing, setPurchasing] = useState(false);
  const [restoring, setRestoring] = useState(false);
  const configuredRef = useRef(false);
  // Refs, not state, for the in-flight guards: two taps in the same frame
  // both see stale state, and each would open its own App Store sheet.
  const purchasingRef = useRef(false);
  const restoringRef = useRef(false);
  // The packages the eligibility check runs for, readable from callbacks
  // without re-creating them on every offerings change.
  const packagesRef = useRef<PurchasesPackage[]>([]);
  // Checks can overlap (launch, then the paywall opening) and finish out of
  // order; only the newest one's answer is applied.
  const eligibilityRequestRef = useRef(0);

  const applyCustomerInfo = useCallback((info: CustomerInfo | null | undefined) => {
    if (!info) return;
    setIsPremium(hasPremium(info));
    // `plan` on every later telemetry event (P1-17).
    telemetry.setPlan(planFromCustomerInfo(info));
  }, []);

  // Web/CI and builds without a RevenueCat key: there is no store, so the
  // plan is whatever the free tier or the web mock purchase says.
  const storeless = !Capacitor.isNativePlatform() || !RC_APPLE_API_KEY || RC_APPLE_API_KEY.includes('YOUR');
  useEffect(() => {
    if (storeless) telemetry.setPlan(isPremium ? 'premium' : 'free');
  }, [storeless, isPremium]);

  const checkIntroEligibility = useCallback(async (pkgs: PurchasesPackage[]) => {
    const productIds = productIdsToCheck(pkgs.map(pkg => pkg?.product));
    if (productIds.length === 0) return;
    const native = Capacitor.isNativePlatform();
    if (native && !configuredRef.current) return;

    const request = ++eligibilityRequestRef.current;
    let next: IntroEligibilityMap;
    try {
      const result = native
        ? await Purchases.checkTrialOrIntroductoryPriceEligibility({ productIdentifiers: productIds })
        : await webMockIntroEligibility(productIds);
      next = eligibilityFromResult(productIds, result);
    } catch (e) {
      // Unconfirmed means no trial copy; the next paywall open tries again.
      console.warn('RevenueCat intro eligibility check failed:', e);
      next = eligibilityAfterError(productIds);
    }
    if (request === eligibilityRequestRef.current) setIntroEligibility(next);
  }, []);

  const refreshIntroEligibility = useCallback(
    () => checkIntroEligibility(packagesRef.current),
    [checkIntroEligibility],
  );

  const fetchOfferings = useCallback(async () => {
    if (!configuredRef.current) return;
    setOfferingsLoading(true);

    // StoreKit product loading is racy right after launch — a cold start can
    // hand back an empty offering that a moment later resolves fine. One shot
    // turned that into a permanently empty paywall.
    let message = '';
    let reason: 'empty_offering' | 'no_offering' | 'error' = 'error';
    for (let attempt = 1; attempt <= 3; attempt++) {
      try {
        const { current } = await Purchases.getOfferings();
        const available = current?.availablePackages ?? [];
        if (available.length > 0) {
          packagesRef.current = available;
          setPackages(available);
          setOfferingsFailed(false);
          setOfferingsError(null);
          setOfferingsLoading(false);
          // In the background: until it answers, the paywall shows plain prices.
          void checkIntroEligibility(available);
          return;
        }
        // Distinguishing these two is the difference between "fix the
        // dashboard" and "fix App Store Connect".
        reason = current ? 'empty_offering' : 'no_offering';
        message = current
          ? msg('offering.is.configured.but.returned.no.purchasable', { identifier: current.identifier })
          : msg('revenuecat.has.no.current.offering.configured.for');
      } catch (e: any) {
        reason = 'error';
        message = e?.message ? String(e.message) : String(e);
      }
      if (attempt < 3) {
        await new Promise(resolve => setTimeout(resolve, attempt * 1500));
      }
    }

    console.error('RevenueCat offerings unavailable:', reason, message);
    telemetry.track('offerings_unavailable', { reason });
    setOfferingsFailed(true);
    setOfferingsError(message);
    setOfferingsLoading(false);
  }, [checkIntroEligibility]);

  useEffect(() => {
    // RevenueCat's `tl_install_week` (P1-17), the same label as Aptabase's
    // install_week. Recorded now, written once RevenueCat is configured
    // below; never on the web, where nothing connects.
    void telemetry.installWeek().then(week => revenueAttributes.set({ tl_install_week: week }));

    // RevenueCat is only available on native platforms
    if (!Capacitor.isNativePlatform()) {
      setIsPremium(false); // Web defaults to free for testing/showcase
      // Stand-in products so the paywall renders its real layout off-device.
      // The purchase-flow disclosures are what App Review looks at under
      // guideline 3.1.2(c), and without these the web build only ever shows
      // the "no products" fallback — leaving that screen untestable.
      if (webPurchaseMock()) {
        (window as { __tlMockSetPremium?: (v: boolean) => void }).__tlMockSetPremium = v => setIsPremium(v);
      }
      packagesRef.current = WEB_MOCK_PACKAGES;
      setPackages(WEB_MOCK_PACKAGES);
      void checkIntroEligibility(WEB_MOCK_PACKAGES);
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

        telemetry.setPlan('unknown'); // until the customer info below answers
        await Purchases.configure({ apiKey: RC_APPLE_API_KEY });
        configuredRef.current = true;

        // P1-17: funnel milestones as subscriber attributes, on RevenueCat's
        // own anonymous app user ID. Writes wait until now, never block,
        // and swallow errors (src/lib/revenueAttributes.ts).
        void revenueAttributes.connect(attributes => Purchases.setAttributes(attributes));

        // P1-18: PostHog's distinct_id becomes RevenueCat's anonymous app
        // user ID, merging this install's earlier anonymous events. Rules
        // for an ID change in src/lib/analyticsIdentity.ts.
        void syncAnalyticsIdentity(() => Purchases.getAppUserID(), id => telemetry.identify(id));

        // D15: lets RevenueCat attribute installs to Apple Search Ads
        // campaigns. The SDK sends Apple's AdServices token, which needs no
        // tracking permission (no ATT prompt); Apple resolves it to
        // campaign-level data, not a user or device identifier. Not awaited:
        // it must never hold up launch.
        Purchases.enableAdServicesAttributionTokenCollection().catch(() => { /* best effort */ });

        // Keeps Premium in step with renewals, expirations, refunds, billing
        // retry recoveries and Ask to Buy approvals while the app is open —
        // previously status was only read once at launch.
        Purchases.addCustomerInfoUpdateListener(info => {
          if (!cancelled) applyCustomerInfo(info);
          // An app user ID change would surface here (P1-18).
          void syncAnalyticsIdentity(() => Purchases.getAppUserID(), id => telemetry.identify(id));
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
  }, [fetchOfferings, applyCustomerInfo, checkIntroEligibility]);

  const purchase = useCallback(async (pkg: PurchasesPackage): Promise<PurchaseResult> => {
    const pkgType = pkg?.packageType ? String(pkg.packageType) : 'unknown';

    if (!Capacitor.isNativePlatform()) {
      // Web/CI only: there is no store, so the paywall's mock button unlocks
      // directly. Never reachable on a device — a malformed package there
      // used to fall into this branch and grant Premium for free.
      const mock = webPurchaseMock();
      if (mock) {
        // e2e: a purchase that takes a while, or ends Ask to Buy pending.
        purchasingRef.current = true;
        setPurchasing(true);
        try {
          await new Promise(resolve => setTimeout(resolve, mock.delayMs ?? 0));
          if (mock.outcome === 'pending') {
            telemetry.track('purchase_pending', { package: 'web_mock' });
            return classifyPurchaseError({ code: WEB_MOCK_PENDING_CODE });
          }
        } finally {
          purchasingRef.current = false;
          setPurchasing(false);
        }
      }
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
        message: msg('the.app.store.isn.t.reachable.right'),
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
      const mock = webPurchaseMock();
      if (mock?.delayMs) {
        restoringRef.current = true;
        setRestoring(true);
        await new Promise(resolve => setTimeout(resolve, mock.delayMs));
        restoringRef.current = false;
        setRestoring(false);
      }
      setIsPremium(true);
      return { outcome: 'restored', message: msg('premium.restored') };
    }
    if (restoringRef.current) return { outcome: 'failed', code: 'in_progress' };
    if (!configuredRef.current) {
      telemetry.track('restore_failed', { code: 'not_configured' });
      return { outcome: 'failed', code: 'not_configured', message: msg('the.app.store.isn.t.reachable.right') };
    }

    restoringRef.current = true;
    setRestoring(true);
    telemetry.track('restore_started');
    try {
      const { customerInfo } = await Purchases.restorePurchases();
      applyCustomerInfo(customerInfo);
      // A restore can move the app to another app user ID (P1-18).
      void syncAnalyticsIdentity(() => Purchases.getAppUserID(), id => telemetry.identify(id));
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
    offeringsError,
    offeringsLoading,
    fetchOfferings,
    introEligibility,
    refreshIntroEligibility,
    purchasing,
    restoring,
    purchase,
    restore,
  };
}
