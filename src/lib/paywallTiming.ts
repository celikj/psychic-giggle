import type { Daily, Task } from '../types';

/**
 * When the paywall may open (roadmap P1-12). Pure, so the rules are unit
 * tested; src/hooks/usePaywall.ts and src/hooks/useFirstUnlockOffer.ts wire
 * them to React and the clock.
 */

/**
 * What opened the paywall: the `source` of paywall_viewed and
 * paywall_dismissed.
 *
 * - `locking`, `daily`: a free limit (adding or editing a locking to-do or
 *   daily).
 * - `settings`: Settings, the "Upgrade" row or a Premium block screen extra.
 * - `stats`: "See Premium" in the item stats soft upsell (P1-12).
 * - `first_unlock`: offered once, after the first time completing a locking
 *   item lifts the shield (D11).
 * - `weekly_report`: the native weekly report's offer button or its locked
 *   chart's "See Premium" (P2-06b). `proactive` from the day-7 report the
 *   app showed, `user` from a report the user opened from Settings.
 *
 * Data from earlier builds also has `onboarding` (the end of first-run setup,
 * dropped by D11) and `habit` (the stats modal on the Habits tab, now
 * `stats` with `item_type: habit`). Neither is sent any more.
 */
export type PaywallSource = 'locking' | 'daily' | 'settings' | 'stats' | 'first_unlock' | 'weekly_report';

/**
 * How it opened, sent as `trigger`:
 * - `limit`: the user was stopped at a free limit.
 * - `user`: a deliberate tap on an upgrade control. Never throttled.
 * - `proactive`: the app offered it on its own (the first unlock, the day-7
 *   weekly report).
 */
export type PaywallTrigger = 'limit' | 'user' | 'proactive';

/**
 * After a dismiss, the same source can't open the paywall by itself again
 * for this long in the session.
 *
 * Five minutes: the repeats to stop are back-to-back, a dismiss followed by
 * the same limit seconds later while the user retries, and a typical visit
 * to a to-do list is over well within that. It is short enough that a user
 * who comes back to the same limit later in a long session sees the offer
 * again. While throttled the user is never stuck: the limit shows an inline
 * note with "Add without locking" and "See Premium", and every deliberate
 * upgrade tap (trigger `user`) opens the paywall at once.
 */
export const PAYWALL_REPEAT_WINDOW_MS = 5 * 60 * 1000;

export type ThrottleDecision =
  | { open: true; /** Requests of this source held back since its last view. */ throttled: number; /** Paywall views earlier in this session, any source. */ sessionViews: number }
  | { open: false };

export interface PaywallThrottle {
  /** Asks to open the paywall for `source`; records the view when allowed. */
  request(source: PaywallSource, trigger: PaywallTrigger, now: number): ThrottleDecision;
  /** The paywall opened for `source` was closed without buying. */
  dismissed(source: PaywallSource, now: number): void;
}

/**
 * Per-source throttle for one app session. Lives in memory only, so a cold
 * start begins a new session (and a web view reload does too).
 */
export function createPaywallThrottle(windowMs: number = PAYWALL_REPEAT_WINDOW_MS): PaywallThrottle {
  const dismissedAt = new Map<PaywallSource, number>();
  const heldBack = new Map<PaywallSource, number>();
  let views = 0;

  return {
    request(source, trigger, now) {
      const last = dismissedAt.get(source);
      if (trigger !== 'user' && last !== undefined && now - last < windowMs) {
        heldBack.set(source, (heldBack.get(source) ?? 0) + 1);
        return { open: false };
      }
      const decision: ThrottleDecision = { open: true, throttled: heldBack.get(source) ?? 0, sessionViews: views };
      heldBack.delete(source);
      views += 1;
      return decision;
    },
    dismissed(source, now) {
      dismissedAt.set(source, now);
    },
  };
}

// ---- First unlock (D11) ----

/** Locking to-dos and locking dailies completed on `today`. */
export function countCompletedLocking(tasks: Task[], dailies: Daily[], today: string): number {
  const weekday = new Date(today + 'T00:00:00').getDay();
  return (
    tasks.filter(t => t.date === today && t.isLocking && t.completed).length +
    dailies.filter(d => d.isLocking && d.targetDays.includes(weekday) && d.completedDates.includes(today)).length
  );
}

/** One reading of the lock and shield state. */
export interface UnlockObservation {
  /** Some locking item is still gating apps (`!allLockingDone`). */
  lockingPending: boolean;
  /** countCompletedLocking for today. */
  completedLocking: number;
  /** The task lock's shield is on (native `tasksBlocking`). */
  taskShield: boolean;
  /** A scheduled block or focus session is shielding apps too. */
  otherShield: boolean;
}

/** Armed while the task shield has been seen on with locking items pending. */
export type UnlockWatch = { armed: false } | { armed: true; completedAtArm: number };

export const UNLOCK_WATCH_START: UnlockWatch = { armed: false };

/**
 * Steps the first-unlock detector by one observation. `unlocked` is true
 * exactly when completing a locking item lifted the task shield and left
 * nothing else shielded, i.e. the apps actually opened because of it:
 *
 * 1. Armed: the task shield is on while locking items are pending.
 * 2. Then all locking items are done with more of them completed than when
 *    armed (so deleting or un-marking the last one doesn't count), and the
 *    shield reads off. On device the shield lifts a moment after the
 *    completion (the next status read), so "done, shield still on" waits.
 *
 * Anything else disarms: the shield lifted while items were still pending
 * (blocking switched off, an emergency pass, access lost), a scheduled block
 * or focus session still shielding apps, or "done" without a completion.
 */
export function stepUnlockWatch(prev: UnlockWatch, obs: UnlockObservation): { next: UnlockWatch; unlocked: boolean } {
  if (obs.lockingPending) {
    return {
      next: obs.taskShield ? { armed: true, completedAtArm: obs.completedLocking } : UNLOCK_WATCH_START,
      unlocked: false,
    };
  }
  if (!prev.armed) return { next: UNLOCK_WATCH_START, unlocked: false };
  if (obs.taskShield) return { next: prev, unlocked: false };
  return {
    next: UNLOCK_WATCH_START,
    unlocked: obs.completedLocking > prev.completedAtArm && !obs.otherShield,
  };
}

/**
 * Whether to offer Premium after an unlock. Once per install: `shown` is
 * persisted when it opens. Installs that already had the old end-of-setup
 * offer (`tl_onboarding_paywall_shown`) have had their one proactive offer,
 * so they don't get a second one. Never to subscribers, and never while the
 * intro or the routine builder is on screen.
 */
export function shouldOfferAfterUnlock(i: {
  shown: boolean;
  legacyOnboardingOfferShown: boolean;
  isPremium: boolean;
  onboardingVisible: boolean;
}): boolean {
  return !i.shown && !i.legacyOnboardingOfferShown && !i.isPremium && !i.onboardingVisible;
}

/** How long the "Apps Unlocked!" celebration stays up (App.tsx). */
export const UNLOCK_CELEBRATION_MS = 3000;

/** The first-unlock offer waits for the celebration to finish first. */
export const FIRST_UNLOCK_OFFER_DELAY_MS = UNLOCK_CELEBRATION_MS + 400;
