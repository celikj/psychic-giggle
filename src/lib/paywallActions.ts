/**
 * What the paywall does next, decided without UI or StoreKit (roadmap task
 * P2-05). Until the screen is native, `PaywallView.tsx` and `useMonetization.ts`
 * are the behaviour; the rules below are the part of it that is pure, written
 * down once and unit tested, so P2-05b's Swift port is held to the same cases.
 *
 * Not here, because it already is pure: the throttle (`paywallTiming.ts`), the
 * eligibility mapping (`introEligibility.ts`), the offer copy
 * (`subscriptionCopy.ts`) and the mapping of store results and errors
 * (`purchases.ts`), which the first function below consumes.
 */

import type { PurchaseResult, RestoreResult } from './purchases';

export type PaywallStep =
  /** Premium is active: show the confirmation, then close as converted. */
  | { kind: 'converted'; started: 'trial' | 'purchased' | 'restored'; message: string | null }
  /** Stay open and show the text: Ask to Buy (info), nothing to restore (info) or a failure (error). */
  | { kind: 'notice'; tone: 'info' | 'error'; text: string; pending: boolean }
  /** Stay open and say nothing: the user cancelled the App Store sheet. */
  | { kind: 'silent'; pending: boolean };

export type PaywallAction = 'purchase' | 'restore';

/** Whether a result carries the text the paywall shows for it. */
function withMessage(result: PurchaseResult | RestoreResult, tone: 'info' | 'error'): PaywallStep {
  const pending = result.outcome === 'pending';
  return result.message ? { kind: 'notice', tone, text: result.message, pending } : { kind: 'silent', pending };
}

/**
 * What the paywall does once a purchase or a restore call has returned.
 *
 * - Cancelled is silent: no alert, no notice, no event but `purchase_cancelled`.
 *   (An earlier build showed "Purchase failed" on every plain cancel.)
 * - Ask to Buy is pending, not failed: an info notice says Premium unlocks by
 *   itself once approved, and `pending` is remembered, so the paywall is never
 *   closed into the dismiss-reason question (P1-17). The flag is sticky for the
 *   life of the paywall: the view keeps it once any purchase ended pending.
 * - A failure keeps its own message; a restore that finds nothing to restore
 *   is information, not an error.
 * - Premium, by purchase or by restore, closes the paywall as converted.
 */
export function stepAfterResult(result: PurchaseResult | RestoreResult): PaywallStep {
  switch (result.outcome) {
    case 'trial':
    case 'purchased':
    case 'restored':
      return { kind: 'converted', started: result.outcome, message: result.message ?? null };
    case 'pending':
    case 'nothing_to_restore':
      return withMessage(result, 'info');
    default:
      return withMessage(result, 'error');
  }
}

/**
 * The double-tap guard. One store action at a time: while a purchase or a
 * restore is running, every other store action on the paywall is ignored.
 * Close stays available. The flag is read synchronously, because two taps in
 * the same frame both see stale state and each would open its own App Store
 * sheet.
 */
export interface PaywallActionGate {
  /** The action running, or null. */
  readonly current: PaywallAction | null;
  readonly busy: boolean;
  /** Admits `action` when none is running. */
  tryBegin(action: PaywallAction): boolean;
  /** Releases the gate. Called for every outcome: success, cancel, error. */
  end(): void;
}

export function createPaywallActionGate(): PaywallActionGate {
  let current: PaywallAction | null = null;
  return {
    get current() {
      return current;
    },
    get busy() {
      return current !== null;
    },
    tryBegin(action) {
      if (current !== null) return false;
      current = action;
      return true;
    },
    end() {
      current = null;
    },
  };
}

/** The slice of a RevenueCat package the order rules need. */
export interface PackageLike {
  identifier: string;
  /** RevenueCat's `packageType`: `ANNUAL`, `MONTHLY`, `CUSTOM`, `LIFETIME`, ... */
  packageType?: string | null;
}

/** Annual first, monthly second (decision D5, the category norm); anything else keeps the store's order after them. */
const PACKAGE_RANK: Readonly<Record<string, number>> = { ANNUAL: 0, MONTHLY: 1 };

/** The row order of the plan list. The input is left as it is. */
export function orderPackages<T extends PackageLike>(packages: readonly T[]): T[] {
  return packages
    .map((pkg, index) => ({ pkg, index, rank: PACKAGE_RANK[String(pkg.packageType ?? '').toUpperCase()] ?? 2 }))
    .sort((a, b) => a.rank - b.rank || a.index - b.index)
    .map(entry => entry.pkg);
}

/** The plan selected when the paywall opens: the first row, the annual one when the offering has it. */
export function defaultPackage<T extends PackageLike>(packages: readonly T[]): T | null {
  return orderPackages(packages)[0] ?? null;
}

/** How many times the offerings are read before the paywall gives up (StoreKit is racy right after a launch). */
export const OFFERINGS_ATTEMPTS = 3;
export const OFFERINGS_RETRY_STEP_MS = 1500;

/** The wait after attempt `attempt` (1-based): 1.5 s, 3 s, then nothing, because the last attempt has no next. */
export function offeringsRetryDelayMs(attempt: number): number {
  if (!Number.isInteger(attempt) || attempt < 1 || attempt >= OFFERINGS_ATTEMPTS) return 0;
  return attempt * OFFERINGS_RETRY_STEP_MS;
}

/**
 * Stable codes for `offerings_unavailable.reason`. The web layer sent the
 * store's sentence, truncated; a sentence can't be grouped, and it changes
 * with the SDK's wording. Data from earlier builds has the sentences.
 */
export type OfferingsUnavailableReason = 'no_offering' | 'empty_offering' | 'error';

/**
 * Why the last attempt returned no package: the SDK threw (`error`), there is
 * no current offering (`no_offering`: fix the dashboard), or the current
 * offering has no purchasable product (`empty_offering`: fix App Store Connect).
 */
export function offeringsUnavailableReason(last: { error?: unknown; hasCurrentOffering: boolean }): OfferingsUnavailableReason {
  if (last.error !== undefined && last.error !== null) return 'error';
  return last.hasCurrentOffering ? 'empty_offering' : 'no_offering';
}

/** How the paywall closed without a purchase. */
export type PaywallVia = 'close' | 'without_locking';

/**
 * What the native paywall resolves `Shell.present('paywall', …)` with (ADR
 * 0001, section 4). `failed` means the cover never appeared: something else
 * was already presented.
 */
export interface PaywallResolution {
  outcome: 'dismissed' | 'converted' | 'failed';
  /** For a dismiss: the close button, or the limit's way out. */
  via?: PaywallVia;
  /** A purchase or restore was still running when the paywall closed. */
  purchaseInFlight?: boolean;
  /** A purchase on this paywall ended pending (Ask to Buy). */
  purchasePending?: boolean;
}

/**
 * Whether a request opens the paywall cover. One at a time. A subscriber is
 * never shown an offer: the request resolves converted at once, as the React
 * paywall closing itself the moment Premium is known.
 */
export function presentPaywall(i: { open: boolean; isPremium: boolean }):
  | { presented: true; resolution: null }
  | { presented: false; resolution: PaywallResolution | null } {
  if (i.open) return { presented: false, resolution: null };
  if (i.isPremium) return { presented: false, resolution: { outcome: 'converted' } };
  return { presented: true, resolution: null };
}

/**
 * What the caller makes of a resolution. A paywall that never appeared is not
 * a close: nothing is recorded in the throttle (a user is not held back for
 * five minutes by a cover that failed to present), no dismiss reason is
 * asked, and the limit explains itself inline as when the throttle said no.
 */
export function settlePaywall(resolution: PaywallResolution):
  | { shown: false }
  | {
      shown: true;
      outcome: 'dismissed' | 'converted';
      via: PaywallVia | null;
      purchaseInFlight: boolean;
      purchasePending: boolean;
    } {
  if (resolution.outcome === 'failed') return { shown: false };
  return {
    shown: true,
    outcome: resolution.outcome,
    via: resolution.via ?? null,
    purchaseInFlight: resolution.purchaseInFlight === true,
    purchasePending: resolution.purchasePending === true,
  };
}
