import { msg } from '../lib/i18n';
import { useState, useEffect, useCallback, useRef } from 'react';
import { Capacitor, type PluginListenerHandle } from '@capacitor/core';
import type { PurchasesPackage } from '@revenuecat/purchases-capacitor';
import { telemetry } from '../lib/telemetry';
import { revenueAttributes } from '../lib/revenueAttributes';
import { PREMIUM_DISPLAY_NAME } from '../lib/appName';
import {
  classifyPurchaseError,
  classifyRestoreError,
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
import { Monetization, type MonetizationApi, type NativeMonetizationState } from '../native/monetization';

// Two paths, chosen once per page load (P2-05b, docs/research/native-paywall-plan.md section 7):
//
// - In a browser (and in e2e) the web layer is the store, as before: stand-in
//   products, the web purchase mock, and nothing that talks to RevenueCat.
// - On a device the native store owns RevenueCat (`PurchaseService`,
//   `MonetizationPlugin`): this hook hands the key over, reads the state and
//   follows its changes. The web layer never calls the SDK there any more,
//   `Telemetry.setPlan` and the identity are native's, and the paywall is a
//   native cover (src/hooks/usePaywall.ts). The public shape is the same on
//   both paths, so `App.tsx` and the screens do not change.
const isNative = Capacitor.isNativePlatform();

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
export const CUSTOMER_INFO_WAIT_MS = 2500;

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
  if (isNative || typeof window === 'undefined') return undefined;
  return (window as { __tlMockPurchase?: WebPurchaseMock }).__tlMockPurchase;
}
/** RevenueCat's PAYMENT_PENDING code, for the web mock's pending outcome. */
const WEB_MOCK_PENDING_CODE = '20';

export function useMonetization(): MonetizationState {
  return isNative ? useNativeMonetization(Monetization) : useWebMonetization();
}

// ---- The browser path: the web layer is the store, with stand-ins ----

function useWebMonetization(): MonetizationState {
  const [isPremium, setIsPremium] = useState(false);
  const [isReady, setIsReady] = useState(false);
  const [packages, setPackages] = useState<PurchasesPackage[]>([]);
  // Never set on this path: there is no store to fail. They are part of the public shape.
  const [offeringsFailed] = useState(false);
  const [offeringsError] = useState<string | null>(null);
  const [offeringsLoading] = useState(false);
  const [introEligibility, setIntroEligibility] = useState<IntroEligibilityMap>({});
  const [purchasing, setPurchasing] = useState(false);
  const [restoring, setRestoring] = useState(false);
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

  // There is no store here, so the plan is whatever the free tier or the web
  // mock purchase says.
  useEffect(() => {
    telemetry.setPlan(isPremium ? 'premium' : 'free');
  }, [isPremium]);

  const checkIntroEligibility = useCallback(async (pkgs: PurchasesPackage[]) => {
    const productIds = productIdsToCheck(pkgs.map(pkg => pkg?.product));
    if (productIds.length === 0) return;

    const request = ++eligibilityRequestRef.current;
    let next: IntroEligibilityMap;
    try {
      next = eligibilityFromResult(productIds, await webMockIntroEligibility(productIds));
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

  // Nothing to fetch from: the stand-in products below are the offering. A no-op, as it always was here.
  const fetchOfferings = useCallback(async () => {}, []);

  useEffect(() => {
    // RevenueCat's `tl_install_week` (P1-17), the same label as Aptabase's
    // install_week. Recorded now, written once RevenueCat is configured;
    // never on the web, where nothing connects.
    void telemetry.installWeek().then(week => revenueAttributes.set({ tl_install_week: week }));

    // Web defaults to free for testing/showcase. Stand-in products so the
    // paywall renders its real layout off-device. The purchase-flow
    // disclosures are what App Review looks at under guideline 3.1.2(c), and
    // without these the web build only ever shows the "no products" fallback
    // — leaving that screen untestable.
    if (webPurchaseMock()) {
      (window as { __tlMockSetPremium?: (v: boolean) => void }).__tlMockSetPremium = v => setIsPremium(v);
    }
    packagesRef.current = WEB_MOCK_PACKAGES;
    setPackages(WEB_MOCK_PACKAGES);
    void checkIntroEligibility(WEB_MOCK_PACKAGES);
    setIsReady(true);
  }, [checkIntroEligibility]);

  const purchase = useCallback(async (): Promise<PurchaseResult> => {
    // There is no store, so the paywall's mock button unlocks directly.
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
  }, []);

  const restore = useCallback(async (): Promise<RestoreResult> => {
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
  }, []);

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

// ---- The device path: a thin hook over the native store ----

const NO_ANSWER: NativeMonetizationState = {
  configured: false,
  answered: false,
  isPremium: false,
  tier: 'free',
  plan: 'free',
  packages: [],
  offeringsFailed: false,
  offeringsLoading: false,
  introEligibility: {},
};

export function useNativeMonetization(plugin: MonetizationApi = Monetization): MonetizationState {
  const [state, setState] = useState<NativeMonetizationState>(NO_ANSWER);
  // Its own: it waits for the store's `answered`, at most CUSTOMER_INFO_WAIT_MS.
  const [isReady, setIsReady] = useState(false);
  const [purchasing, setPurchasing] = useState(false);
  const [restoring, setRestoring] = useState(false);
  const purchasingRef = useRef(false);
  const restoringRef = useRef(false);

  useEffect(() => {
    let live = true;
    let listener: PluginListenerHandle | null = null;
    const apply = (next: NativeMonetizationState) => {
      if (!live) return;
      setState(next);
      if (next.answered) setIsReady(true);
    };
    const giveUp = setTimeout(() => { if (live) setIsReady(true); }, CUSTOMER_INFO_WAIT_MS);
    // The hand-over of the key and the first read. Never awaited by the app and never thrown into it:
    // a build without the plugin runs as free tier, as a build without a key does.
    (async () => {
      try {
        // Listen before the first read, so no update in between is lost.
        listener = await plugin.addListener('monetizationChanged', apply);
        const { configured } = await plugin.configure({ apiKey: RC_APPLE_API_KEY });
        if (!live) return;
        // P1-17: funnel milestones as subscriber attributes, on RevenueCat's
        // own anonymous app user ID. `revenueAttributes` stays the single
        // writer of the record; from P2-05b its SDK call goes through the
        // bridge, once the configure said purchases are on.
        if (configured) void revenueAttributes.connect(attributes => plugin.setAttributes({ attributes }));
        apply(await plugin.getState());
      } catch (e) {
        console.error('Error handing the store to native:', e);
        if (live) setIsReady(true);
      }
    })();
    return () => {
      live = false;
      clearTimeout(giveUp);
      void listener?.remove();
    };
  }, [plugin]);

  useEffect(() => {
    // RevenueCat's `tl_install_week` (P1-17), the same label as Aptabase's install_week.
    void telemetry.installWeek().then(week => revenueAttributes.set({ tl_install_week: week }));
  }, []);

  const fetchOfferings = useCallback(async () => {
    try {
      setState(await plugin.fetchOfferings());
    } catch {
      /* best effort: the listener carries the next change all the same */
    }
  }, [plugin]);

  const refreshIntroEligibility = useCallback(async () => {
    try {
      setState(await plugin.refreshIntroEligibility());
    } catch {
      /* best effort: an earlier answer stands, and the next open tries again */
    }
  }, [plugin]);

  const purchase = useCallback(async (pkg: PurchasesPackage): Promise<PurchaseResult> => {
    if (purchasingRef.current) return { outcome: 'cancelled', code: 'in_progress' };
    if (!pkg?.identifier) {
      telemetry.track('purchase_failed', { package: 'unknown', code: 'not_configured' });
      return { outcome: 'failed', code: 'not_configured', message: msg('the.app.store.isn.t.reachable.right') };
    }
    purchasingRef.current = true;
    setPurchasing(true);
    try {
      // The store sends the outcome events; the cover sends `purchase_started`.
      return await plugin.purchase({ identifier: pkg.identifier });
    } catch (e) {
      return classifyPurchaseError(e);
    } finally {
      purchasingRef.current = false;
      setPurchasing(false);
    }
  }, [plugin]);

  const restore = useCallback(async (): Promise<RestoreResult> => {
    if (restoringRef.current) return { outcome: 'failed', code: 'in_progress' };
    restoringRef.current = true;
    setRestoring(true);
    try {
      return await plugin.restore();
    } catch (e) {
      return classifyRestoreError(e);
    } finally {
      restoringRef.current = false;
      setRestoring(false);
    }
  }, [plugin]);

  return {
    isPremium: state.isPremium,
    tier: state.isPremium ? 'premium' : 'free',
    isReady,
    packages: state.packages,
    offeringsFailed: state.offeringsFailed,
    offeringsError: state.offeringsError ?? null,
    offeringsLoading: state.offeringsLoading,
    fetchOfferings,
    introEligibility: state.introEligibility,
    refreshIntroEligibility,
    purchasing,
    restoring,
    purchase,
    restore,
  };
}
