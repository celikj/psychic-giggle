/**
 * Which id PostHog's events go out under (P1-18). Pure, so the rules are
 * unit tested without the SDK.
 *
 * The only identifier the app ever gives PostHog is RevenueCat's anonymous
 * app user ID, `$RCAnonymousID:` followed by 32 lowercase letters or
 * digits (a UUID without dashes). The app never logs in to RevenueCat with
 * an id of its own, so that is the only shape RevenueCat can report;
 * anything else (a custom id, an empty string) is
 * ignored rather than sent, so no other identifier can reach PostHog by
 * accident.
 *
 * - Before RevenueCat is configured, events go out under PostHog's own
 *   random anonymous id (kept in localStorage).
 * - The first RevenueCat id: `identify`, which merges the anonymous events
 *   of this install (the first moments of the first launch) into the person.
 * - The same id again (every later launch): nothing to do.
 * - A different RevenueCat id after one was already used (RevenueCat reset
 *   its anonymous id, e.g. after its cache was cleared, or a restore moved
 *   the app to another app user ID): `switch` = start a new person under
 *   the new id. The two are deliberately never merged: merging two
 *   identified persons can't be undone in PostHog, and a wrong merge would
 *   mix two people's funnels. The cost is that such an install shows up as
 *   two persons; RevenueCat's own records still tie the ids together.
 */

// The same pattern RevenueCat uses to recognize its own anonymous ids.
export const RC_ANONYMOUS_ID = /^\$RCAnonymousID:[a-z0-9]{32}$/;

export function isRevenueCatAnonymousId(id: unknown): id is string {
  return typeof id === 'string' && RC_ANONYMOUS_ID.test(id);
}

export type IdentityAction =
  | { kind: 'none' }
  | { kind: 'identify'; id: string }
  | { kind: 'switch'; id: string };

export function identityAction(
  current: { distinctId: string; identified: boolean },
  revenueCatId: string | null | undefined,
): IdentityAction {
  if (!isRevenueCatAnonymousId(revenueCatId)) return { kind: 'none' };
  if (current.distinctId === revenueCatId) return { kind: 'none' };
  if (!current.identified) return { kind: 'identify', id: revenueCatId };
  return { kind: 'switch', id: revenueCatId };
}

/**
 * Reads RevenueCat's current app user ID and hands it to telemetry. Called
 * after `Purchases.configure`, after a restore, and on each customer info
 * update (when an ID change would surface). Never throws, never waits on
 * the UI.
 */
export function syncAnalyticsIdentity(
  getAppUserID: () => Promise<{ appUserID: string } | null | undefined>,
  identify: (id: unknown) => void,
): Promise<void> {
  try {
    return getAppUserID()
      .then(result => { identify(result?.appUserID); })
      .catch(() => { /* best effort */ });
  } catch {
    return Promise.resolve();
  }
}
