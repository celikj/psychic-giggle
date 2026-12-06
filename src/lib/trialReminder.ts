/**
 * The day-5 reminder of a free trial (roadmap task P2-05): when one local
 * notification is scheduled, when it is cancelled, and what is remembered
 * about it on the device. Pure, so the rules are unit tested here and P2-05b's
 * Swift port is held to the same cases.
 *
 * One reminder at most, with one fixed identifier. Adding a request with an
 * identifier that is already pending replaces it, so scheduling is idempotent
 * and the rule can simply be "make the device match the decision".
 *
 * The reminder depends on the system's notification permission only. The in-app
 * reminders switch (task reminders) does not govern it: it is a note about a
 * charge, and it is only ever promised after iOS granted the permission.
 */

import { trialTimeline, type TrialTimeline } from './trialTimeline';

/**
 * Identifier of the reminder, the lowest id of the native range (ADR 0001,
 * section 2). The web layer's reminders use `hashId(id) * 10 + weekday` and
 * the fixed ids 2,000,000,000 and 2,000,000,001, all below
 * WEB_REMINDER_ID_LIMIT.
 */
export const TRIAL_REMINDER_ID = 3_000_000_000;

/** Web reminders are below this; native ones (the day-5 note) are 3,000,000,000 and up. */
export const WEB_REMINDER_ID_LIMIT = 2_100_000_000;

/**
 * Whether a pending notification is the web layer's to cancel. The web
 * resync cancels everything pending and reschedules; from P2-05b it cancels
 * only these, or it would remove the trial reminder on every sync.
 */
export function isWebReminderId(id: number): boolean {
  return Number.isInteger(id) && id >= 0 && id < WEB_REMINDER_ID_LIMIT;
}

/**
 * The pending notifications the web layer's resync may cancel: those with a
 * web id. Native's reminders, the day-5 note among them, are left pending.
 */
export function webOwnedNotifications<T extends { id: number }>(pending: readonly T[]): T[] {
  return pending.filter(notification => isWebReminderId(notification.id));
}

/** `UNAuthorizationStatus` as the paywall needs it: `prompt` is "not determined". */
export type ReminderPermission = 'granted' | 'denied' | 'prompt';

/**
 * iOS shows its permission dialog once per app. Asking is worthwhile only
 * when the status is `prompt`; afterwards the call returns the earlier
 * answer without asking, which `notification_permission_result.prior` tells
 * apart.
 */
export function mayAskReminderPermission(status: ReminderPermission): boolean {
  return status === 'prompt';
}

/** What RevenueCat says about the Premium subscription. */
export interface TrialSubscription {
  /** The `premium` entitlement is active. */
  active: boolean;
  /** Its period type is a free trial. */
  trial: boolean;
  /** It will renew at the end of the period; false once the user cancelled. */
  willRenew: boolean;
  /** When the trial started (the purchase date), if the store reported it. */
  startedAt: number | null;
  /** When it ends (RevenueCat's expiration date), if the store reported it. */
  endsAt: number | null;
  /**
   * RevenueCat's ownership type. A family member's entitlement can report the
   * owner's trial and renewal while they are never charged, so only a
   * `PURCHASED` subscription gets a charge reminder. Unknown counts as not
   * purchased: no reminder is better than a false one.
   */
  ownership: 'PURCHASED' | 'FAMILY_SHARED' | 'UNKNOWN';
}

/** A reminder is due for exactly these subscriptions: a trial this Apple ID bought that will be billed. */
export function wantsTrialReminder(s: TrialSubscription): boolean {
  return s.active && s.trial && s.willRenew && s.ownership === 'PURCHASED';
}

/**
 * What the device remembers about the reminder, in the persisted key the
 * ADR adds for it in P2-05 (native is its only writer and reader; the web
 * layer never names it). Compact JSON, versioned so a later field is
 * additive:
 *
 *     {"v":1,"trialEndsAt":1765706400000,"remindAt":1765447200000}
 *
 * `trialEndsAt` says which trial the reminder is for and `remindAt` when it
 * fires, both epoch milliseconds. With both, the next reconciliation can tell
 * the pending request it wants from one left over from another trial. An
 * absent or unreadable value means "nothing is scheduled".
 */
export interface TrialReminderRecord {
  v: 1;
  trialEndsAt: number;
  remindAt: number;
}

export const TRIAL_REMINDER_VERSION = 1;

const isEpochMs = (value: unknown): value is number =>
  typeof value === 'number' && Number.isFinite(value) && Number.isInteger(value);

/** Reads the stored record; anything missing, unreadable or of another version is "nothing scheduled". */
export function parseTrialReminder(raw: string | null): TrialReminderRecord | null {
  if (!raw) return null;
  try {
    const p: unknown = JSON.parse(raw);
    if (!p || typeof p !== 'object') return null;
    const r = p as Record<string, unknown>;
    if (r.v !== TRIAL_REMINDER_VERSION || !isEpochMs(r.trialEndsAt) || !isEpochMs(r.remindAt)) return null;
    return { v: TRIAL_REMINDER_VERSION, trialEndsAt: r.trialEndsAt, remindAt: r.remindAt };
  } catch {
    return null;
  }
}

/** The text to store: the same compact JSON the web layer's `JSON.stringify` writes. */
export function encodeTrialReminder(record: TrialReminderRecord): string {
  return JSON.stringify({ v: TRIAL_REMINDER_VERSION, trialEndsAt: record.trialEndsAt, remindAt: record.remindAt });
}

function sameRecord(a: TrialReminderRecord | null, b: TrialReminderRecord | null): boolean {
  if (!a || !b) return false;
  return a.trialEndsAt === b.trialEndsAt && a.remindAt === b.remindAt;
}

export type ReminderDecision =
  /** A reminder must not fire: remove the pending request and the record. (Harmless when neither exists.) */
  | { action: 'cancel' }
  /** The wanted reminder is already the one on record: leave it. */
  | { action: 'keep'; record: TrialReminderRecord }
  /** Add the request (replacing any other with the same identifier) and write the record. */
  | { action: 'schedule'; record: TrialReminderRecord }
  /** The reminder is wanted but the permission isn't granted: remove anything stale, add nothing, promise nothing. */
  | { action: 'blocked'; record: TrialReminderRecord };

/**
 * What to do about the reminder, given RevenueCat's latest answer, the record
 * on the device and the notification permission. Run on every customer info
 * update (launch, foreground, a purchase, a restore, an Ask to Buy approval)
 * and whenever the permission changes.
 *
 * A reminder is wanted while the trial is active and will be billed, and
 * only until its time has passed: one that is late is not scheduled at all
 * (a restore on day 6, a reminder that could not be set earlier). It is
 * cancelled when the subscription will not renew (the user cancelled, so
 * nothing will be charged), when the trial is over (converted, expired,
 * refunded), when the store's dates changed (then scheduled anew for the new
 * ones), and when its time has passed.
 */
export function reconcileTrialReminder(i: {
  subscription: TrialSubscription;
  record: TrialReminderRecord | null;
  permission: ReminderPermission;
  now: number;
  reminderHour?: number;
}): ReminderDecision {
  const { subscription, record } = i;
  // Cancel even with no record: a request can outlive it (Clear data, a
  // record write that failed after scheduling), and cancelling nothing is harmless.
  const clear: ReminderDecision = { action: 'cancel' };

  if (!wantsTrialReminder(subscription) || subscription.startedAt === null || subscription.endsAt === null) return clear;

  const timeline: TrialTimeline = trialTimeline({
    startedAt: subscription.startedAt,
    endsAt: subscription.endsAt,
    now: i.now,
    reminderHour: i.reminderHour,
  });
  if (timeline.reminder !== 'upcoming' || timeline.reminderAt === null) return clear;

  const wanted: TrialReminderRecord = { v: TRIAL_REMINDER_VERSION, trialEndsAt: subscription.endsAt, remindAt: timeline.reminderAt };
  if (sameRecord(record, wanted)) return { action: 'keep', record: wanted };
  if (i.permission !== 'granted') return { action: 'blocked', record: wanted };
  return { action: 'schedule', record: wanted };
}
