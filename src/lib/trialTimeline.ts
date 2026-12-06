/**
 * The trial timeline of roadmap task P2-05: what happens on which day of a
 * free trial, and when the day-5 reminder fires. Pure, so the rules are unit
 * tested here and P2-05b's Swift port is held to the same cases; nothing in
 * this file talks to StoreKit, RevenueCat or the notification center.
 *
 * The days are calendar days in the device's time zone, because that is how
 * a trial is read: "7 days free" starting Monday ends the next Monday. Day 1
 * is the day the trial started. For a 7-day trial:
 *
 * - Day 1: full access, nothing to pay.
 * - Day 5 (TRIAL_REMINDER_DAYS_BEFORE_BILLING days before the charge): the
 *   reminder, at TRIAL_REMINDER_HOUR local.
 * - Day 7: the trial's last full day. It is not a safe day to cancel: Apple
 *   renews unless auto-renew is off at least 24 hours before the trial ends,
 *   so the deadline is `cancelBefore` (the end minus 24 hours), a date and a
 *   time, never a day name alone.
 * - The day after: the first charge, at the time of day the trial started.
 *
 * Before a purchase there are no store dates, so the paywall computes the
 * timeline as if the purchase happened now (`prospectiveTrialTimeline`). After
 * it, every date comes from RevenueCat (`startedAt`, `endsAt`), never from
 * this arithmetic.
 */

import { daysBetween } from './telemetryBuckets';
import { toLocalDateStr } from './date';
import type { IntroEligibility } from './introEligibility';
import type { IntroOffer, ProductLike } from './subscriptionCopy';

export const DAY_MS = 24 * 60 * 60 * 1000;

/** The reminder fires this many days before the day the first charge lands: day 5 of a 7-day trial. */
export const TRIAL_REMINDER_DAYS_BEFORE_BILLING = 3;

/** Local hour of the reminder: morning, well clear of the quiet hours (decision D17). */
export const TRIAL_REMINDER_HOUR = 10;

/**
 * Whole days of a free trial, read from the store's introductory price.
 * `DAY` and `WEEK` units have a fixed length; a month or a year has none, so
 * those answer null and get no day-by-day timeline.
 */
export function trialDaysFromIntro(intro: IntroOffer | null | undefined): number | null {
  if (!intro || !(intro.periodNumberOfUnits > 0)) return null;
  // An introductory price can cover several periods (`cycles`); a free trial covers one.
  const units = intro.periodNumberOfUnits * (intro.cycles > 0 ? intro.cycles : 1);
  if (!Number.isInteger(units)) return null;
  switch (String(intro.periodUnit).toUpperCase()) {
    case 'DAY':
      return units;
    case 'WEEK':
      return units * 7;
    default:
      return null;
  }
}

export type TrialOffer =
  /** A free trial this Apple ID can still get. `trialDays` is null when its length is a month or a year. */
  | { kind: 'free_trial'; trialDays: number | null }
  /** The plain price: no trial, one already used, or one that can't be confirmed. */
  | { kind: 'none' };

/**
 * Whether the paywall may describe a free trial for `product` to this Apple
 * ID (the P1-02 rule, the same decision `offerCopy` makes): only for a
 * definite `eligible`, and only for an introductory price of zero. A paid
 * introductory price is not a free trial, so it gets no timeline; its copy is
 * `offerCopy`'s. `ineligible`, `unknown` and not-checked-yet all answer
 * `none`, because a trial that can't be confirmed must never be promised.
 */
export function trialOffer(product: ProductLike, eligibility: IntroEligibility | undefined): TrialOffer {
  if (eligibility !== 'eligible') return { kind: 'none' };
  const intro = product.introPrice;
  if (!intro || intro.price !== 0) return { kind: 'none' };
  return { kind: 'free_trial', trialDays: trialDaysFromIntro(intro) };
}

/**
 * When a trial of `trialDays` whole days that starts at `startedAt` ends: the
 * same local time of day, `trialDays` calendar days later, so a daylight
 * saving change in between moves neither the end day nor the hour.
 */
export function trialEndsAt(startedAt: number, trialDays: number): number {
  const end = new Date(startedAt);
  end.setDate(end.getDate() + trialDays);
  return end.getTime();
}

/** Apple renews unless auto-renew is turned off at least this long before the period ends. */
export const CANCEL_NOTICE_MS = DAY_MS;

export type TrialStage =
  /** Day 1: the trial started today. */
  | 'first_day'
  /** An ordinary day of the trial. */
  | 'trial'
  /** The day the reminder fires. */
  | 'reminder_day'
  /** The trial's last full day (day 7). Cancelling today may already be too late: see `cancelBefore`. */
  | 'last_trial_day'
  /** The charge lands today, at the time of day the trial started. */
  | 'billing_day'
  /** The trial is over: converted, cancelled or refunded. */
  | 'ended';

export interface TrialTimeline {
  /** 0 on the day the trial started ("day 1"), then one more per calendar day. */
  dayIndex: number;
  /** The same, counted from 1: 1 on the first day, 7 on the last. */
  dayNumber: number;
  /** Calendar days from the start day to the day the first charge lands: 7 for a 7-day trial. */
  totalDays: number;
  /** `trial` until the trial's end, `ended` from then on. */
  phase: 'trial' | 'ended';
  startedAt: number;
  endsAt: number;
  /** 0-based day the reminder falls on; null when the trial is too short for one. */
  reminderDayIndex: number | null;
  /** When the reminder fires: `reminderHour` local on the reminder day. Null when there is none. */
  reminderAt: number | null;
  /** `none` when this trial has no reminder; otherwise whether its time is still ahead of `now`. */
  reminder: 'none' | 'upcoming' | 'passed';
  /** Local `YYYY-MM-DD` days: the first, the reminder's, the trial's last full day, the first charge's. */
  startDay: string;
  reminderDay: string | null;
  /** The trial's last full day. Not a cancellation deadline: copy about avoiding the charge uses `cancelBefore`. */
  lastTrialDay: string;
  billedDay: string;
  /**
   * The latest moment a cancellation is sure to avoid the charge: the end
   * minus CANCEL_NOTICE_MS. Shown with its date and time ("Cancel before
   * {date}, {time}").
   */
  cancelBefore: number;
  /** What is special about today, for copy that changes with the day. */
  stage: TrialStage;
}

/** `YYYY-MM-DD` plus whole days. Noon keeps a one-day step clear of daylight-saving shifts. */
function plusDays(day: string, count: number): string {
  const [y, m, d] = day.split('-').map(Number);
  return toLocalDateStr(new Date(y, m - 1, d + count, 12));
}

function localTimeOn(day: string, hour: number): number {
  const [y, m, d] = day.split('-').map(Number);
  return new Date(y, m - 1, d, hour, 0, 0, 0).getTime();
}

/**
 * The timeline of one trial, seen at `now`.
 *
 * A trial that is under a day long (the sandbox renews fast) has no days to
 * show: it is on its billing day from the start, and it gets no reminder.
 * `now` before `startedAt` (a clock that moved) reads as day 1.
 */
export function trialTimeline(i: {
  startedAt: number;
  endsAt: number;
  now: number;
  /** Defaults to TRIAL_REMINDER_HOUR. */
  reminderHour?: number;
}): TrialTimeline {
  const hour = i.reminderHour ?? TRIAL_REMINDER_HOUR;
  const startDay = toLocalDateStr(new Date(i.startedAt));
  const today = toLocalDateStr(new Date(i.now));
  const billedDay = toLocalDateStr(new Date(i.endsAt));
  const dayIndex = Math.max(0, daysBetween(startDay, today) ?? 0);
  const totalDays = Math.max(0, daysBetween(startDay, billedDay) ?? 0);
  const phase = i.now >= i.endsAt ? 'ended' : 'trial';

  // Never on the day the trial started: the user has only just seen the offer.
  const reminderDayIndex = totalDays >= TRIAL_REMINDER_DAYS_BEFORE_BILLING + 1
    ? totalDays - TRIAL_REMINDER_DAYS_BEFORE_BILLING
    : null;
  const reminderDay = reminderDayIndex === null ? null : plusDays(startDay, reminderDayIndex);
  const reminderAt = reminderDay === null ? null : localTimeOn(reminderDay, hour);
  const reminder = reminderAt === null ? 'none' : i.now < reminderAt ? 'upcoming' : 'passed';

  // Day 7 is the day before the charge. The trial's last hours can fall on the
  // billing day itself (a trial started at 23:50 is still free until then).
  const lastTrialDay = totalDays > 0 ? plusDays(startDay, totalDays - 1) : startDay;

  const stage: TrialStage =
    phase === 'ended' ? 'ended'
    : dayIndex >= totalDays ? 'billing_day'
    : dayIndex === 0 ? 'first_day'
    : dayIndex === reminderDayIndex ? 'reminder_day'
    : dayIndex === totalDays - 1 ? 'last_trial_day'
    : 'trial';

  return {
    dayIndex,
    dayNumber: dayIndex + 1,
    totalDays,
    phase,
    startedAt: i.startedAt,
    endsAt: i.endsAt,
    reminderDayIndex,
    reminderAt,
    reminder,
    startDay,
    reminderDay,
    lastTrialDay,
    billedDay,
    cancelBefore: i.endsAt - CANCEL_NOTICE_MS,
    stage,
  };
}

/**
 * The timeline the paywall shows before a purchase, for a trial of
 * `trialDays` that starts now. The dates are an honest preview: the store
 * decides the real ones, and the confirmation after the purchase shows those.
 */
export function prospectiveTrialTimeline(now: number, trialDays: number, reminderHour?: number): TrialTimeline {
  return trialTimeline({ startedAt: now, endsAt: trialEndsAt(now, trialDays), now, reminderHour });
}
