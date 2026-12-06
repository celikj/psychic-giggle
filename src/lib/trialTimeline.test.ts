import { describe, it, expect } from 'vitest';
import {
  DAY_MS,
  TRIAL_REMINDER_DAYS_BEFORE_BILLING,
  TRIAL_REMINDER_HOUR,
  prospectiveTrialTimeline,
  trialDaysFromIntro,
  trialEndsAt,
  trialOffer,
  trialTimeline,
  type TrialStage,
} from './trialTimeline';
import { offerCopy, type IntroOffer, type ProductLike } from './subscriptionCopy';

/** Local wall-clock helpers, so the cases read the same in every time zone. */
const at = (day: number, hour: number, minute = 0, second = 0) =>
  new Date(2026, 11, day, hour, minute, second).getTime();
/** Monday 2026-12-07, 10:00 local: the trial starts. */
const START = at(7, 10);
const SEVEN_DAYS_LATER = START + 7 * DAY_MS;

const intro = (periodUnit: string, periodNumberOfUnits: number, cycles = 1, price = 0): IntroOffer => ({
  price,
  priceString: price === 0 ? '$0.00' : `$${price}`,
  cycles,
  periodUnit,
  periodNumberOfUnits,
});

describe('trialDaysFromIntro', () => {
  it('reads days and weeks, the units with a fixed length', () => {
    expect(trialDaysFromIntro(intro('DAY', 7))).toBe(7);
    expect(trialDaysFromIntro(intro('DAY', 3))).toBe(3);
    expect(trialDaysFromIntro(intro('WEEK', 1))).toBe(7);
    expect(trialDaysFromIntro(intro('WEEK', 2))).toBe(14);
    expect(trialDaysFromIntro(intro('day', 7))).toBe(7);
  });

  it('multiplies by the cycles an introductory price covers', () => {
    expect(trialDaysFromIntro(intro('DAY', 3, 2))).toBe(6);
    expect(trialDaysFromIntro(intro('DAY', 7, 0))).toBe(7);
  });

  it('answers null for a month or a year, which have no fixed number of days, and for nothing usable', () => {
    expect(trialDaysFromIntro(intro('MONTH', 1))).toBeNull();
    expect(trialDaysFromIntro(intro('YEAR', 1))).toBeNull();
    expect(trialDaysFromIntro(intro('DAY', 0))).toBeNull();
    expect(trialDaysFromIntro(intro('FORTNIGHT', 1))).toBeNull();
    expect(trialDaysFromIntro(null)).toBeNull();
    expect(trialDaysFromIntro(undefined)).toBeNull();
  });
});

describe('trialOffer: who sees the trial copy and who sees the plain price', () => {
  const annualWithTrial: ProductLike = {
    priceString: '$29.99',
    subscriptionPeriod: 'P1Y',
    introPrice: intro('DAY', 7),
  };
  const monthOfAFreeTrial: ProductLike = { priceString: '$9.99', subscriptionPeriod: 'P1Y', introPrice: intro('MONTH', 1) };
  const paidIntro: ProductLike = { priceString: '$4.99', subscriptionPeriod: 'P1M', introPrice: intro('MONTH', 1, 3, 0.99) };
  const plain: ProductLike = { priceString: '$4.99', subscriptionPeriod: 'P1M', introPrice: null };

  it('describes the free trial only to an Apple ID RevenueCat says is eligible', () => {
    expect(trialOffer(annualWithTrial, 'eligible')).toEqual({ kind: 'free_trial', trialDays: 7 });
  });

  // Apple charges these users at once; promising a trial would be false (P1-02).
  it('shows an ineligible user the plain price', () => {
    expect(trialOffer(annualWithTrial, 'ineligible')).toEqual({ kind: 'none' });
  });

  it('shows unknown eligibility, and a check still running, the plain price', () => {
    expect(trialOffer(annualWithTrial, 'unknown')).toEqual({ kind: 'none' });
    expect(trialOffer(annualWithTrial, undefined)).toEqual({ kind: 'none' });
  });

  it('is a free trial only when the introductory price is zero', () => {
    expect(trialOffer(paidIntro, 'eligible')).toEqual({ kind: 'none' });
    expect(trialOffer(plain, 'eligible')).toEqual({ kind: 'none' });
  });

  it('keeps a month-long free trial a trial, without a day count', () => {
    expect(trialOffer(monthOfAFreeTrial, 'eligible')).toEqual({ kind: 'free_trial', trialDays: null });
  });

  it('agrees with offerCopy on every product and eligibility: a timeline exactly when the copy says "free"', () => {
    const products = [annualWithTrial, monthOfAFreeTrial, paidIntro, plain];
    for (const product of products) {
      for (const eligibility of ['eligible', 'ineligible', 'unknown', undefined] as const) {
        const copySaysFree = offerCopy(product, eligibility).offerNote?.includes(' free, then ') ?? false;
        expect(trialOffer(product, eligibility).kind === 'free_trial', `${product.subscriptionPeriod} ${eligibility}`).toBe(copySaysFree);
      }
    }
  });
});

describe('trialEndsAt', () => {
  it('is the same local time, whole calendar days later', () => {
    expect(trialEndsAt(START, 7)).toBe(SEVEN_DAYS_LATER);
    expect(trialEndsAt(START, 1)).toBe(START + DAY_MS);
  });
});

describe('trialTimeline of a 7-day trial', () => {
  const timeline = (now: number) => trialTimeline({ startedAt: START, endsAt: SEVEN_DAYS_LATER, now });

  it('counts calendar days: seven from the first day to the day of the charge', () => {
    const t = timeline(START + 5 * 60 * 1000);
    expect(t.totalDays).toBe(7);
    expect(t.startDay).toBe('2026-12-07');
    expect(t.billedDay).toBe('2026-12-14');
    expect(t.lastTrialDay).toBe('2026-12-13');
    expect(t.phase).toBe('trial');
  });

  // Day 0: the purchase. Nothing is due and the whole trial lies ahead.
  it('day 0 (day 1): full access from the first moment', () => {
    const t = timeline(at(7, 10, 0, 1));
    expect(t.dayIndex).toBe(0);
    expect(t.dayNumber).toBe(1);
    expect(t.stage).toBe('first_day');
    expect(t.reminder).toBe('upcoming');
  });

  it('puts the reminder on day 5, three days before the charge, at the morning hour', () => {
    const t = timeline(START);
    expect(TRIAL_REMINDER_DAYS_BEFORE_BILLING).toBe(3);
    expect(t.reminderDayIndex).toBe(4);
    expect(t.reminderDay).toBe('2026-12-11');
    expect(t.reminderAt).toBe(at(11, TRIAL_REMINDER_HOUR));
    expect(TRIAL_REMINDER_HOUR).toBeGreaterThanOrEqual(1);
  });

  // Day 5: the reminder is still ahead of the user until its hour, then has passed.
  it('day 5: the reminder is upcoming until its hour and passed from then on', () => {
    const before = timeline(at(11, 9, 59, 59));
    expect(before.dayIndex).toBe(4);
    expect(before.dayNumber).toBe(5);
    expect(before.stage).toBe('reminder_day');
    expect(before.reminder).toBe('upcoming');

    const atTheHour = timeline(at(11, TRIAL_REMINDER_HOUR));
    expect(atTheHour.stage).toBe('reminder_day');
    expect(atTheHour.reminder).toBe('passed');
  });

  // Day 7: the trial's last full day, but Apple renews unless auto-renew was
  // off 24 hours before the end, so a cancellation today can be too late.
  it('day 7: the last trial day, with the safe deadline a day before the end', () => {
    const t = timeline(at(13, 12));
    expect(t.dayIndex).toBe(6);
    expect(t.dayNumber).toBe(7);
    expect(t.stage).toBe('last_trial_day');
    expect(t.phase).toBe('trial');
    expect(t.lastTrialDay).toBe('2026-12-13');
    // Sunday 20:00 (13 hours before Monday 10:00) is past it.
    expect(t.cancelBefore).toBe(SEVEN_DAYS_LATER - DAY_MS);
    expect(at(13, 20)).toBeGreaterThan(t.cancelBefore);
    expect(t.cancelBefore).toBe(at(13, 10));
  });

  it('is ended at the trial end, to the millisecond', () => {
    expect(timeline(SEVEN_DAYS_LATER - 1).phase).toBe('trial');
    const ended = timeline(SEVEN_DAYS_LATER);
    expect(ended.phase).toBe('ended');
    expect(ended.stage).toBe('ended');
    expect(ended.dayIndex).toBe(7);
  });

  it('names one stage for each day', () => {
    const stages: TrialStage[] = [];
    for (let day = 0; day <= 6; day++) stages.push(timeline(at(7 + day, 12)).stage);
    expect(stages).toEqual(['first_day', 'trial', 'trial', 'trial', 'reminder_day', 'trial', 'last_trial_day']);
  });

  it('takes a custom reminder hour', () => {
    expect(timeline(START)).toMatchObject({ reminderAt: at(11, 10) });
    expect(trialTimeline({ startedAt: START, endsAt: SEVEN_DAYS_LATER, now: START, reminderHour: 9 })).toMatchObject({ reminderAt: at(11, 9) });
  });
});

describe('trialTimeline around the edges of a day', () => {
  it('a trial started just before midnight is still free on the morning of its eighth day', () => {
    const lateStart = at(7, 23, 50);
    const t = trialTimeline({ startedAt: lateStart, endsAt: lateStart + 7 * DAY_MS, now: at(14, 12) });
    expect(t.dayIndex).toBe(7);
    expect(t.dayNumber).toBe(8);
    expect(t.stage).toBe('billing_day');
    expect(t.phase).toBe('trial');
    expect(t.billedDay).toBe('2026-12-14');
    expect(t.reminderDay).toBe('2026-12-11');
  });

  it('a trial started just after midnight is billed a week later, the same day of the week', () => {
    const earlyStart = at(7, 0, 10);
    const t = trialTimeline({ startedAt: earlyStart, endsAt: earlyStart + 7 * DAY_MS, now: earlyStart + 60 * 1000 });
    expect(t.totalDays).toBe(7);
    expect(t.billedDay).toBe('2026-12-14');
    expect(t.lastTrialDay).toBe('2026-12-13');
  });

  it('reads a clock that went backwards as day 1', () => {
    const t = trialTimeline({ startedAt: START, endsAt: SEVEN_DAYS_LATER, now: START - DAY_MS });
    expect(t.dayIndex).toBe(0);
    expect(t.stage).toBe('first_day');
  });
});

describe('trialTimeline of other trial lengths', () => {
  it('a 4-day trial, the shortest that gets a reminder: on its second day', () => {
    const t = trialTimeline({ startedAt: START, endsAt: START + 4 * DAY_MS, now: START + 60 * 1000 });
    expect(t.totalDays).toBe(4);
    expect(t.reminderDayIndex).toBe(1);
    expect(t.reminderDay).toBe('2026-12-08');
    expect(t.lastTrialDay).toBe('2026-12-10');
  });

  // Never on the day of the purchase: the user has only just seen the offer.
  it('a 3-day trial gets no reminder, because its day would be the first', () => {
    const t = trialTimeline({ startedAt: START, endsAt: START + 3 * DAY_MS, now: START + 60 * 1000 });
    expect(t.totalDays).toBe(3);
    expect(t.reminderDayIndex).toBeNull();
    expect(t.reminderDay).toBeNull();
    expect(t.reminderAt).toBeNull();
    expect(t.reminder).toBe('none');
    expect(t.lastTrialDay).toBe('2026-12-09');
  });

  // The sandbox renews in minutes; nothing may divide by zero or promise a day.
  it('a trial under a day is on its billing day from the start', () => {
    const t = trialTimeline({ startedAt: START, endsAt: START + 20 * 60 * 1000, now: START + 60 * 1000 });
    expect(t.totalDays).toBe(0);
    expect(t.dayNumber).toBe(1);
    expect(t.stage).toBe('billing_day');
    expect(t.reminder).toBe('none');
    expect(t.lastTrialDay).toBe(t.startDay);
  });
});

describe('prospectiveTrialTimeline (the paywall before a purchase)', () => {
  it('shows today as day 1, the reminder two days ahead of the last day, and the charge a week out', () => {
    const now = at(7, 15, 30);
    const t = prospectiveTrialTimeline(now, 7);
    expect(t.dayIndex).toBe(0);
    expect(t.stage).toBe('first_day');
    expect(t.startDay).toBe('2026-12-07');
    expect(t.reminderDay).toBe('2026-12-11');
    expect(t.lastTrialDay).toBe('2026-12-13');
    expect(t.billedDay).toBe('2026-12-14');
    expect(t.reminder).toBe('upcoming');
    expect(t.reminderAt).toBe(at(11, TRIAL_REMINDER_HOUR));
    expect(t.endsAt).toBe(now + 7 * DAY_MS);
  });
});
