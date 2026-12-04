/**
 * Whether this Apple ID can still get a product's free trial or introductory
 * price, as RevenueCat reports it. Kept free of the SDK so it's unit-testable;
 * useMonetization makes the call and hands the raw result (or the error) here.
 *
 * Apple gives the intro offer once per subscription group. Someone who already
 * used it is charged the full price on the spot, so telling them "7 days free"
 * would be a false promise. The paywall therefore only states an offer when
 * the answer is a definite `eligible`; anything else shows the plain price.
 */

export type IntroEligibility = 'eligible' | 'ineligible' | 'unknown';

/**
 * Eligibility per store product identifier. A product that isn't in the map
 * hasn't been checked yet (or the check is still running): treat it like
 * `unknown`.
 */
export type IntroEligibilityMap = Readonly<Record<string, IntroEligibility>>;

/**
 * RevenueCat's INTRO_ELIGIBILITY_STATUS enum values, mirrored so this module
 * doesn't import the SDK. A unit test checks they still match.
 */
export const RC_INTRO_ELIGIBILITY_STATUS = {
  UNKNOWN: 0,
  INELIGIBLE: 1,
  ELIGIBLE: 2,
  NO_INTRO_OFFER_EXISTS: 3,
} as const;

/** One RevenueCat status value -> what the paywall may say. */
export function eligibilityFromStatus(status: unknown): IntroEligibility {
  // The iOS plugin hands back a number; a numeric string is accepted too.
  const n = typeof status === 'string' && status.trim() !== '' ? Number(status) : status;
  switch (n) {
    case RC_INTRO_ELIGIBILITY_STATUS.ELIGIBLE:
      return 'eligible';
    case RC_INTRO_ELIGIBILITY_STATUS.INELIGIBLE:
    // No offer on the product means there's nothing to promise either.
    case RC_INTRO_ELIGIBILITY_STATUS.NO_INTRO_OFFER_EXISTS:
      return 'ineligible';
    default:
      // RevenueCat's own guidance for UNKNOWN: show the non-intro price.
      return 'unknown';
  }
}

/**
 * The result of `Purchases.checkTrialOrIntroductoryPriceEligibility`
 * (`{ [productId]: { status, description } }`) -> one entry per requested
 * product. Products missing from the result, or a result of the wrong shape,
 * come out `unknown`.
 */
export function eligibilityFromResult(productIds: readonly string[], result: unknown): IntroEligibilityMap {
  const byId = result && typeof result === 'object' ? (result as Record<string, unknown>) : {};
  const map: Record<string, IntroEligibility> = {};
  for (const id of productIds) {
    const entry = Object.prototype.hasOwnProperty.call(byId, id) ? byId[id] : undefined;
    const status = entry && typeof entry === 'object' ? (entry as { status?: unknown }).status : undefined;
    map[id] = eligibilityFromStatus(status);
  }
  return map;
}

/** The check failed (offline, SDK not configured, StoreKit error): nothing is confirmed. */
export function eligibilityAfterError(productIds: readonly string[]): IntroEligibilityMap {
  const map: Record<string, IntroEligibility> = {};
  for (const id of productIds) map[id] = 'unknown';
  return map;
}

/** Store product identifiers to check, without blanks or repeats. */
export function productIdsToCheck(products: readonly ({ identifier?: string | null } | null | undefined)[]): string[] {
  const ids = new Set<string>();
  for (const p of products) {
    if (p?.identifier) ids.add(p.identifier);
  }
  return [...ids];
}
