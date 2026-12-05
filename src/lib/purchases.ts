import { msg } from './i18n';
/**
 * Pure helpers around RevenueCat purchase results, kept free of the SDK so
 * they're unit-testable. useMonetization does the SDK calls and hands the
 * raw results/errors here to decide what happened and what to tell the user.
 */

import { APP_DISPLAY_NAME, PREMIUM_DISPLAY_NAME } from './appName';

/** RevenueCat entitlement that unlocks Premium. Must match the dashboard. */
export const ENTITLEMENT_ID = 'premium';

interface EntitlementLike {
  /** NORMAL | INTRO | TRIAL | PREPAID */
  periodType?: string;
}

export interface CustomerInfoLike {
  entitlements: { active: Record<string, EntitlementLike | undefined> };
}

export function hasPremium(info: CustomerInfoLike | null | undefined): boolean {
  return !!info?.entitlements?.active?.[ENTITLEMENT_ID];
}

/**
 * `plan` on every telemetry event (P1-17): `trial` while the Premium
 * entitlement is in its free trial, `premium` for any other active Premium
 * (paid, intro price, prepaid, a restore), `free` otherwise.
 */
export function planFromCustomerInfo(info: CustomerInfoLike | null | undefined): 'free' | 'trial' | 'premium' {
  const ent = info?.entitlements?.active?.[ENTITLEMENT_ID];
  if (!ent) return 'free';
  return String(ent.periodType ?? '').toUpperCase() === 'TRIAL' ? 'trial' : 'premium';
}

export type PurchaseOutcome = 'trial' | 'purchased' | 'cancelled' | 'pending' | 'failed';

export interface PurchaseResult {
  outcome: PurchaseOutcome;
  /** RevenueCat error code (string), or a local code like 'not_entitled'. */
  code?: string;
  /** User-facing explanation; absent when there's nothing to say (success, cancel). */
  message?: string;
}

/** After a purchase call resolves: did it actually unlock Premium, and was it a free trial? */
export function outcomeFromCustomerInfo(info: CustomerInfoLike | null | undefined): PurchaseResult {
  const ent = info?.entitlements?.active?.[ENTITLEMENT_ID];
  if (!ent) {
    return {
      outcome: 'failed',
      code: 'not_entitled',
      message: msg('the.app.store.finished.but.premium.didn'),
    };
  }
  return { outcome: String(ent.periodType ?? '').toUpperCase() === 'TRIAL' ? 'trial' : 'purchased' };
}

// RevenueCat PURCHASES_ERROR_CODE values (strings in the SDK enum). The
// Capacitor iOS plugin rejects with `code` set to these and does NOT set a
// top-level `userCancelled`, so cancellation has to be read from the code.
const CODE = {
  CANCELLED: '1',
  STORE_PROBLEM: '2',
  NOT_ALLOWED: '3',
  PRODUCT_UNAVAILABLE: '5',
  ALREADY_PURCHASED: '6',
  NETWORK: '10',
  IN_PROGRESS: '15',
  PAYMENT_PENDING: '20',
  OFFLINE: '35',
} as const;

function errorCode(e: unknown): string {
  const raw = (e as { code?: unknown } | null)?.code;
  return raw === undefined || raw === null ? 'unknown' : String(raw);
}

function isCancel(e: unknown, code: string): boolean {
  const err = e as { userCancelled?: unknown; data?: { userCancelled?: unknown } } | null;
  return code === CODE.CANCELLED || err?.userCancelled === true || err?.data?.userCancelled === true;
}

function messageFor(code: string): string {
  switch (code) {
    case CODE.NETWORK:
    case CODE.OFFLINE:
      return msg('you.appear.to.be.offline.check.your');
    case CODE.NOT_ALLOWED:
      return msg('purchases.are.turned.off.on.this.device');
    case CODE.PRODUCT_UNAVAILABLE:
      return msg('this.plan.isn.t.available.right.now');
    case CODE.ALREADY_PURCHASED:
      return msg('this.apple.account.already.has.tap.restore', { premiumName: PREMIUM_DISPLAY_NAME });
    case CODE.IN_PROGRESS:
      return msg('a.purchase.is.already.in.progress.please');
    case CODE.STORE_PROBLEM:
      return msg('the.app.store.ran.into.a.problem');
    default:
      return msg('the.purchase.couldn.t.be.completed.please', { code });
  }
}

/** A rejected purchasePackage() call: cancelled, waiting for approval, or a real failure. */
export function classifyPurchaseError(e: unknown): PurchaseResult {
  const code = errorCode(e);
  if (isCancel(e, code)) return { outcome: 'cancelled', code: CODE.CANCELLED };
  if (code === CODE.PAYMENT_PENDING) {
    return {
      outcome: 'pending',
      code,
      message: msg('your.purchase.is.waiting.for.approval.for'),
    };
  }
  return { outcome: 'failed', code, message: messageFor(code) };
}

export type RestoreOutcome = 'restored' | 'nothing_to_restore' | 'failed';

export interface RestoreResult {
  outcome: RestoreOutcome;
  code?: string;
  message?: string;
}

export function restoreResultFromCustomerInfo(info: CustomerInfoLike | null | undefined): RestoreResult {
  return hasPremium(info)
    ? { outcome: 'restored', message: msg('premium.restored') }
    : { outcome: 'nothing_to_restore', message: msg('no.active.subscription.was.found.for.this', { appName: APP_DISPLAY_NAME }) };
}

export function classifyRestoreError(e: unknown): RestoreResult {
  const code = errorCode(e);
  const message = code === CODE.NETWORK || code === CODE.OFFLINE
    ? messageFor(code)
    : msg('purchases.couldn.t.be.restored.please.try', { code });
  return { outcome: 'failed', code, message };
}

/**
 * Resolves with the promise's value, or `undefined` after `ms` — without
 * cancelling it, so a slow result can still be applied when it lands.
 */
export function settleWithin<T>(promise: Promise<T>, ms: number): Promise<T | undefined> {
  return new Promise(resolve => {
    const timer = setTimeout(() => resolve(undefined), ms);
    promise.then(
      v => { clearTimeout(timer); resolve(v); },
      () => { clearTimeout(timer); resolve(undefined); },
    );
  });
}
