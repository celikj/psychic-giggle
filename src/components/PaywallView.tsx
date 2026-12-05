import { useEffect, useRef, useState } from 'react';
import { Sparkles, Check, X, Shield, Clock, ShieldAlert, Loader2, Flame, CalendarDays } from 'lucide-react';
import { Capacitor } from '@capacitor/core';
import type { PurchasesPackage } from '@revenuecat/purchases-capacitor';
import type { MonetizationState } from '../hooks/useMonetization';
import { LIMITS } from '../lib/monetization';
import { telemetry } from '../lib/telemetry';
import { openExternal, PRIVACY_POLICY_URL, TERMS_OF_USE_URL } from '../lib/links';
import { offerCopy } from '../lib/subscriptionCopy';
import { PREMIUM_DISPLAY_NAME } from '../lib/appName';
import type { OpenPaywall, PaywallOutcome } from '../hooks/usePaywall';
import type { DismissInfo } from '../hooks/useDismissReason';

/** What opened the paywall: see src/lib/paywallTiming.ts. */
export type { PaywallSource, PaywallTrigger } from '../lib/paywallTiming';

interface Props {
  monetization: MonetizationState;
  /** What opened it, and what the throttle knew then (src/hooks/usePaywall.ts). */
  request: OpenPaywall;
  /**
   * For a dismiss, how it closed (P1-17 asks why only after the close
   * button, and never while a purchase or restore is running or after one
   * ended pending).
   */
  onClose: (outcome: PaywallOutcome, info?: DismissInfo) => void;
}

type Notice = { tone: 'error' | 'info' | 'success'; text: string };

export default function PaywallView({ monetization, request, onClose }: Props) {
  const { packages, purchase, restore, offeringsFailed, offeringsError, offeringsLoading, fetchOfferings, purchasing, restoring, introEligibility, refreshIntroEligibility } = monetization;
  const { source, trigger, withoutLocking } = request;
  const busy = purchasing || restoring;
  // Only a limit sends someone here "blocked" (also when they tapped "See
  // Premium" next to it); settings, stats and the first unlock are browsing.
  const hitLimit = source === 'locking' || source === 'daily';
  const [notice, setNotice] = useState<Notice | null>(null);
  const converted = useRef(false);
  // A purchase here ended pending (Ask to Buy), P1-17.
  const pending = useRef(false);

  // Paired with trial_started / purchase_completed, this is what turns into
  // a conversion rate — the metric that actually matters for a paywall.
  // `trigger`, `throttled` and `session_views` (P1-12) tell a limit from a
  // deliberate tap or the first-unlock offer, and show repeats in a session.
  useEffect(() => {
    telemetry.track('paywall_viewed', {
      source,
      trigger,
      throttled: request.throttled,
      session_views: request.sessionViews,
      item_type: request.itemType,
    });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // Premium can also arrive without a tap here (an Ask to Buy approval, a
  // restore elsewhere) — there's nothing left to sell at that point.
  useEffect(() => {
    if (monetization.isPremium) {
      converted.current = true;
      onClose('converted');
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [monetization.isPremium]);

  // Eligibility was checked at launch, but that check may have failed
  // (offline) or the trial may have been used since. Until the fresh answer
  // lands, the last one stands; with none yet, plans show the plain price.
  useEffect(() => {
    void refreshIntroEligibility();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // The trial is only described for an Apple ID RevenueCat confirms can
  // still get it — see offerCopy.
  const copyFor = (pkg: PurchasesPackage) => offerCopy(pkg.product, introEligibility[pkg.product?.identifier]);

  const close = () => {
    if (!converted.current) telemetry.track('paywall_dismissed', { source, trigger, via: 'close' });
    onClose(converted.current ? 'converted' : 'dismissed', { via: 'close', purchaseInFlight: busy, purchasePending: pending.current });
  };

  // The limit's way out that isn't a purchase: keep what was typed, as a
  // plain item, and carry on.
  const continueWithoutLocking = () => {
    if (busy || !withoutLocking || converted.current) return;
    telemetry.track('paywall_dismissed', { source, trigger, via: 'without_locking' });
    withoutLocking.onSelect();
    onClose('dismissed', { via: 'without_locking', purchaseInFlight: busy, purchasePending: pending.current });
  };

  const handlePurchase = async (pkg: PurchasesPackage) => {
    if (busy) return;
    setNotice(null);
    const result = await purchase(pkg);
    if (result.outcome === 'trial' || result.outcome === 'purchased') {
      converted.current = true;
      onClose('converted');
      return;
    }
    if (result.outcome === 'pending') pending.current = true;
    if (result.message) setNotice({ tone: result.outcome === 'pending' ? 'info' : 'error', text: result.message });
  };

  const handleRestore = async () => {
    if (busy) return;
    setNotice(null);
    const result = await restore();
    if (result.outcome === 'restored') {
      converted.current = true;
      onClose('converted');
      return;
    }
    if (result.message) setNotice({ tone: result.outcome === 'nothing_to_restore' ? 'info' : 'error', text: result.message });
  };

  return (
    <div
      className="fixed inset-0 z-[55] bg-[#0a0a0f] flex flex-col animate-slide-up"
      role="dialog"
      aria-modal="true"
      aria-labelledby="paywall-title"
      // What opened it (also sent with paywall_viewed): lets e2e check the
      // trigger, and makes a wrong one easy to diagnose.
      data-source={source}
      data-trigger={trigger}
    >
      {/* z-[55]: above sheets that can open it (the item stats modal is
          z-50, and it used to cover the paywall it opened), below the intro
          and routine builder (z-[60]). */}
      {/* Close button — below the status bar / Dynamic Island, 44pt hit area */}
      <button
        onClick={close}
        aria-label="Close"
        className="absolute right-2 z-10 w-11 h-11 flex items-center justify-center active:scale-95 transition-transform"
        style={{ top: 'max(env(safe-area-inset-top), 12px)' }}
      >
        <span className="w-8 h-8 bg-white/10 rounded-full flex items-center justify-center text-white/60">
          <X className="w-4 h-4" />
        </span>
      </button>

      <div className="flex-1 overflow-y-auto pb-8">
        <div className="px-6 pb-8 text-center relative" style={{ paddingTop: 'calc(max(env(safe-area-inset-top), 12px) + 56px)' }}>
          <div className="absolute top-0 inset-x-0 h-64 bg-gradient-to-b from-[#FF6B35]/20 to-transparent pointer-events-none" />
          
          <div className="w-16 h-16 bg-gradient-to-br from-[#FF6B35] to-orange-400 rounded-2xl flex items-center justify-center mx-auto mb-6 shadow-[0_0_40px_rgba(255,107,53,0.4)]">
            <Sparkles className="w-8 h-8 text-white" />
          </div>
          
          <h1 id="paywall-title" className="text-3xl font-bold text-white mb-3">{PREMIUM_DISPLAY_NAME}</h1>
          
          {hitLimit && (
            <div className="bg-red-500/10 border border-red-500/20 p-4 rounded-2xl mb-4 text-left">
              <div className="flex items-center gap-2 mb-2">
                <ShieldAlert className="w-4 h-4 text-red-400" />
                <h3 className="text-white font-bold">Free tier is limited to:</h3>
              </div>
              <ul className="text-white/60 text-xs space-y-1.5 list-disc list-inside">
                <li>{LIMITS.FREE_LOCKING_TASKS_PER_DAY} open locking to-do per day (finished ones don't count)</li>
                <li>{LIMITS.FREE_LOCKING_DAILIES} locking daily in total</li>
              </ul>
            </div>
          )}
          
          <p className="text-white/60 text-sm leading-relaxed max-w-xs mx-auto">
            Keep your apps locked behind every task that matters — not just one a day.
          </p>
        </div>

        <div className="px-6 space-y-4 max-w-sm mx-auto">
          {/* Only what Premium actually changes. Habits and plain dailies are
              already unlimited on the free tier, so they aren't listed. */}
          <div className="bg-[#141417] border border-white/10 rounded-3xl p-6 space-y-4">
            <Feature icon={<Shield className="w-5 h-5" />} text="Unlimited locking to-dos" detail={`Free: ${LIMITS.FREE_LOCKING_TASKS_PER_DAY} open per day`} />
            <Feature icon={<Clock className="w-5 h-5" />} text="Unlimited locking routines" detail={`Free: ${LIMITS.FREE_LOCKING_DAILIES}`} />
            <Feature icon={<CalendarDays className="w-5 h-5" />} text="Full stats history" detail="Browse every past month" />
            <Feature icon={<Flame className="w-5 h-5" />} text="3 streak freezes a month" detail="Free: 1" />
            <Feature icon={<Check className="w-5 h-5" />} text="Support indie development" />
          </div>

          <div className="pt-6 space-y-3">
            {packages.length > 0 ? (
              packages.map(pkg => {
                const copy = copyFor(pkg);
                const isAnnual = pkg.packageType === 'ANNUAL';
                return (
                  <button
                    key={pkg.identifier}
                    onClick={() => handlePurchase(pkg)}
                    disabled={busy}
                    aria-label={`Subscribe ${copy.planName}: ${copy.terms}`}
                    // Which eligibility the copy was built from ('checking'
                    // until RevenueCat answers): lets e2e wait for the
                    // answer, and makes a wrong offer easy to diagnose.
                    data-intro-eligibility={introEligibility[pkg.product?.identifier] ?? 'checking'}
                    className={`w-full relative overflow-hidden rounded-2xl p-4 text-left active:scale-[0.98] transition-all border disabled:opacity-60 ${
                      isAnnual
                        ? 'bg-gradient-to-br from-[#FF6B35] to-orange-500 border-transparent shadow-[0_8px_24px_rgba(255,107,53,0.3)]'
                        : 'bg-[#141417] border-white/10 hover:border-white/20'
                    }`}
                  >
                    <div className="flex justify-between items-center gap-3">
                      <div className="min-w-0">
                        <div className="flex items-center gap-2">
                          <p className="font-semibold text-white">{copy.planName}</p>
                          {/* Inline rather than a corner ribbon: as an overlay it
                              sat on top of the price, and the billed amount has
                              to stay the clearest thing on the row. */}
                          {isAnnual && (
                            <span className="text-[9px] font-bold text-white uppercase tracking-wider bg-white/20 px-1.5 py-0.5 rounded-md">
                              Best Value
                            </span>
                          )}
                        </div>
                        {/* Guideline 3.1.2(c): an offer is never stated without
                            the amount billed after it, and always in smaller,
                            dimmer type than the price on the right. */}
                        {copy.offerNote && (
                          <p className={`text-[11px] mt-0.5 ${isAnnual ? 'text-white/75' : 'text-white/35'}`}>
                            {copy.offerNote}
                          </p>
                        )}
                      </div>
                      <div className="text-right flex-shrink-0">
                        <p className="font-bold text-xl text-white leading-none">{copy.priceString}</p>
                        {copy.cadence && (
                          <p className={`text-[11px] mt-1 ${isAnnual ? 'text-white/80' : 'text-white/45'}`}>
                            {copy.cadence}
                          </p>
                        )}
                      </div>
                    </div>
                  </button>
                );
              })
            ) : !monetization.isReady || offeringsLoading ? (
              // Offerings load in the background now, so "ready" no longer
              // implies they've arrived — show progress, not "unavailable".
              <div className="flex items-center justify-center gap-2 p-4 text-white/50 text-sm" role="status">
                <Loader2 className="w-4 h-4 animate-spin" /> Loading plans…
              </div>
            ) : (
              <div className="text-center p-4">
                <p className="text-white/50 text-sm">Packages are not available at this moment. Please check your App Store connection.</p>
                {/* The store's own words. Without this an empty paywall looks
                    identical whatever the cause, on a device with no console. */}
                {offeringsError && (
                  <p className="text-white/25 text-[10px] leading-relaxed mt-2 px-2">{offeringsError}</p>
                )}
                {Capacitor.isNativePlatform() && offeringsFailed && (
                  <button
                    onClick={() => fetchOfferings()}
                    disabled={offeringsLoading}
                    className="mt-4 flex items-center justify-center gap-1.5 mx-auto text-[#FF6B35] text-xs font-semibold disabled:opacity-50"
                  >
                    {offeringsLoading && <Loader2 className="w-3.5 h-3.5 animate-spin" />}
                    Try again
                  </button>
                )}
                {/* Fallback for web testing */}
                {!Capacitor.isNativePlatform() && (
                  <button onClick={() => handlePurchase({} as PurchasesPackage)} className="mt-4 text-[#FF6B35] underline text-xs">Unlock (Web Mock)</button>
                )}
              </div>
            )}

            {/* Next to the purchase buttons and plainly secondary to them;
                the plans, prices and terms above and below are unchanged
                (guideline 3.1.2(c)). */}
            {hitLimit && withoutLocking && (
              <button
                onClick={continueWithoutLocking}
                disabled={busy}
                className="w-full rounded-2xl py-3.5 px-4 text-sm font-semibold text-white/70 bg-white/5 border border-white/10 active:scale-[0.98] transition-transform disabled:opacity-50"
              >
                {withoutLocking.label}
              </button>
            )}

            {purchasing && (
              <p className="flex items-center justify-center gap-2 text-xs text-white/40" role="status">
                <Loader2 className="w-3.5 h-3.5 animate-spin" /> Waiting for the App Store…
              </p>
            )}
            {/* Outcome of the last purchase/restore, in place of the old
                window.alert() — which also fired "Purchase failed" on every
                plain cancel. */}
            <div aria-live="polite">
              {notice && (
                <p className={`text-center text-xs leading-relaxed rounded-xl px-3 py-2.5 border ${
                  notice.tone === 'error'
                    ? 'text-red-300 bg-red-500/10 border-red-500/20'
                    : notice.tone === 'success'
                      ? 'text-green-300 bg-green-500/10 border-green-500/20'
                      : 'text-white/70 bg-white/5 border-white/10'
                }`}>
                  {notice.text}
                </p>
              )}
            </div>
          </div>
          
          <div className="pt-6 pb-4">
            <button
              onClick={handleRestore}
              disabled={busy}
              className="w-full flex items-center justify-center gap-1.5 text-xs font-semibold text-white/40 hover:text-white/60 py-3 disabled:opacity-50"
            >
              {restoring && <Loader2 className="w-3.5 h-3.5 animate-spin" />}
              {restoring ? 'Restoring…' : 'Restore Purchases'}
            </button>
            {/* Required on subscription screens (App Review Guideline 3.1.2):
                auto-renewal disclosure + working Privacy Policy and Terms links.
                Spelled out per plan, so the billed amount is stated in full
                prose as well as on the buttons — 3.1.2(c). */}
            <div className="mt-2 px-4 space-y-1.5">
              {packages.length > 0 ? (
                packages.map(pkg => {
                  const copy = copyFor(pkg);
                  return (
                    <p key={pkg.identifier} className="text-center text-[10px] text-white/30 leading-relaxed">
                      <span className="font-semibold text-white/40">{copy.planName}:</span> {copy.terms}
                    </p>
                  );
                })
              ) : (
                <p className="text-center text-[10px] text-white/25 leading-relaxed">
                  Subscriptions renew automatically until cancelled. Manage or cancel
                  anytime in your App Store account settings.
                </p>
              )}
            </div>
            <div className="flex items-center justify-center gap-4 mt-2">
              <button
                onClick={() => openExternal(PRIVACY_POLICY_URL)}
                className="text-[10px] font-semibold text-white/30 hover:text-white/50 underline py-2 px-1"
              >
                Privacy Policy
              </button>
              <button
                onClick={() => openExternal(TERMS_OF_USE_URL)}
                className="text-[10px] font-semibold text-white/30 hover:text-white/50 underline py-2 px-1"
              >
                Terms of Use
              </button>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}

function Feature({ icon, text, detail }: { icon: React.ReactNode; text: string; detail?: string }) {
  return (
    <div className="flex items-center gap-3">
      <div className="w-8 h-8 rounded-full bg-white/5 flex items-center justify-center text-[#FF6B35] flex-shrink-0" aria-hidden="true">
        {icon}
      </div>
      <div className="min-w-0">
        <span className="block text-sm font-medium text-white/90">{text}</span>
        {detail && <span className="block text-[11px] text-white/35 mt-0.5">{detail}</span>}
      </div>
    </div>
  );
}
