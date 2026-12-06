import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import type { Daily, Habit, Task } from '../types';
import type { BlockedAttemptDay } from '../native/screenTime';
import type { PaywallSource, PaywallTrigger } from './paywallTiming';
import {
  DAY7_REPORT_DAY,
  DAY7_REPORT_LAST_DAY,
  DAY7_REPORT_SHOWN_VALUE,
  WEEKLY_REPORT_COPY as COPY,
  WEEKLY_REPORT_PAYWALL_SOURCE,
  bucketWeeklyAttempts,
  buildWeeklyReport,
  day7ReportBlockedBy,
  day7WeeklyReport,
  parseDay7ReportShown,
  shouldShowDay7Report,
  weeklyReportOffer,
  weeklyReportPaywallRequest,
  weeklyReportPresentation,
  weeklyReportViewedProps,
  weeklyReportWeek,
  type Day7ReportInput,
  type WeeklyReportPlan,
} from './nativeWeeklyReportPlan';
import { APP_DISPLAY_NAME } from './appName';
import { BLOCKED_ATTEMPT_MAX_COUNT, blockedAttemptTotals } from './blockedAttempts';
import { bestCurrentStreak } from './shieldSnapshot';
import { computeLast7Days, computeWeeklyStats } from './storeLogic';
import { isoWeek } from './telemetryBuckets';

/**
 * The weekly report's decisions (roadmap P2-06a). These cases are the spec
 * P2-06b's Swift port is held to: port them one for one.
 */

const PLAN_DOC = fileURLToPath(new URL('../../docs/research/native-weekly-report-plan.md', import.meta.url));

/** A local date, months 1-based, at noon by default so no test touches a day boundary. */
const at = (year: number, month: number, day: number, hour = 12, minute = 0) => new Date(year, month - 1, day, hour, minute);
/** A fixed Wednesday. */
const NOW = at(2026, 12, 2);
/** Local date `offset` days from that Wednesday. */
const day = (offset: number) => computeLast7Days(at(2026, 12, 2 + offset))[6];
const lastWeek = [-6, -5, -4, -3, -2, -1, 0].map(day);

const task = (date: string, completed: boolean): Task => ({ id: `${date}-${completed}`, title: 't', completed, date, priority: 'medium', isLocking: true });
const habit = (completedDates: string[], frozenDates?: string[]): Habit =>
  ({ id: `h${completedDates.length}`, title: 'h', emoji: '', completedDates, frozenDates, color: 'orange', targetDays: [0, 1, 2, 3, 4, 5, 6] });
const daily = (targetDays: number[], completedDates: string[], frozenDates?: string[]): Daily =>
  ({ id: `d${targetDays.join('')}`, title: 'd', emoji: '', targetDays, isLocking: true, completedDates, frozenDates });

/** A week of counts: `offset` days before the fixed Wednesday -> count. */
const record = (counts: Record<number, number>): BlockedAttemptDay[] =>
  Object.entries(counts).map(([offset, count]) => ({ date: day(Number(offset)), count }));

const PLANS = (eligibility: WeeklyReportPlan['eligibility']): WeeklyReportPlan[] => [
  {
    eligibility,
    product: {
      priceString: '$29.99',
      subscriptionPeriod: 'P1Y',
      introPrice: { price: 0, priceString: '$0.00', cycles: 1, periodUnit: 'DAY', periodNumberOfUnits: 7 },
    },
  },
  { eligibility, product: { priceString: '$4.99', subscriptionPeriod: 'P1M', introPrice: null } },
];
const NOTHING: BlockedAttemptDay[] = [];
const NO_ITEMS = { tasks: [] as Task[], dailies: [] as Daily[], habits: [] as Habit[] };

/** The day-7 rule's inputs, on the seventh day after a recorded install, for a free user with nothing on screen. */
const DAY7 = {
  installDate: '2026-12-01',
  today: '2026-12-08',
  isPremium: false,
  shown: false,
  onboardingVisible: false,
  paywallOpen: false,
  webSheetVisible: false,
} satisfies Day7ReportInput;

describe('the week', () => {
  it('is the last seven local days, today last, and N is the sum of its bars', () => {
    const week = weeklyReportWeek(record({ 0: 3, [-1]: 2, [-6]: 1 }), NOW);
    expect(week.days).toEqual(lastWeek);
    expect(week.bars.map(b => b.date)).toEqual(lastWeek);
    expect(week.bars.map(b => b.count)).toEqual([1, 0, 0, 0, 0, 2, 3]);
    expect(week.bars.map(b => b.isToday)).toEqual([false, false, false, false, false, false, true]);
    expect(week.weekCount).toBe(6);
    expect(week.headline).toEqual({ kind: 'count', count: 6 });
  });

  it('names each bar by its weekday, Sunday being 0', () => {
    const week = weeklyReportWeek(NOTHING, NOW);
    expect(week.bars.map(b => b.weekday)).toEqual([4, 5, 6, 0, 1, 2, 3]); // Wed 2026-12-02 minus 6 days is a Thursday
  });

  it('leaves out older days the counter has not pruned and days dated in the future', () => {
    const week = weeklyReportWeek(record({ [-7]: 10, [-13]: 5, [-8]: 2, 1: 40, 0: 1 }), NOW);
    expect(week.weekCount).toBe(1);
    expect(week.bars.filter(b => b.count > 0).map(b => b.date)).toEqual([day(0)]);
  });

  it('is an empty week when nothing was recorded: a zero headline, never "about 0 times"', () => {
    const week = weeklyReportWeek(NOTHING, NOW);
    expect(week.headline).toEqual({ kind: 'zero' });
    expect(week.weekCount).toBe(0);
    expect(week.bars).toHaveLength(7);
    expect(week.bars.every(b => b.count === 0)).toBe(true);
    expect(weeklyReportWeek([], NOW)).toEqual(week);
  });

  it('counts a single attempt as "about 1 time"', () => {
    const week = weeklyReportWeek(record({ [-2]: 1 }), NOW);
    expect(week.headline).toEqual({ kind: 'count', count: 1 });
    expect(week.bars.find(b => b.date === day(-2))?.count).toBe(1);
  });

  it('crosses a month boundary, a year boundary and a leap day without losing a day', () => {
    const march = weeklyReportWeek(record({ 0: 1 }), at(2026, 3, 3));
    expect(march.days).toEqual(['2026-02-25', '2026-02-26', '2026-02-27', '2026-02-28', '2026-03-01', '2026-03-02', '2026-03-03']);

    const newYear = weeklyReportWeek(record({ 0: 4 }), at(2027, 1, 3));
    expect(newYear.days).toEqual(['2026-12-28', '2026-12-29', '2026-12-30', '2026-12-31', '2027-01-01', '2027-01-02', '2027-01-03']);

    const leap = weeklyReportWeek(record({ 0: 2 }), at(2028, 3, 2));
    expect(leap.days).toEqual(['2028-02-25', '2028-02-26', '2028-02-27', '2028-02-28', '2028-02-29', '2028-03-01', '2028-03-02']);

    // Counts on either side of the boundary are both in N.
    const straddling = weeklyReportWeek([{ date: '2026-02-28', count: 2 }, { date: '2026-03-01', count: 5 }], at(2026, 3, 3));
    expect(straddling.weekCount).toBe(7);
  });

  it('uses the local date as the day, not the UTC date', () => {
    const originalTZ = process.env.TZ;
    process.env.TZ = 'Pacific/Kiritimati'; // UTC+14
    try {
      // 23:30 UTC on 15 January is already 13:30 on the 16th here.
      const now = new Date(Date.UTC(2026, 0, 15, 23, 30));
      const week = weeklyReportWeek([{ date: '2026-01-16', count: 2 }, { date: '2026-01-09', count: 9 }], now);
      expect(week.days[6]).toBe('2026-01-16');
      expect(week.days[0]).toBe('2026-01-10');
      expect(week.weekCount).toBe(2);
    } finally {
      process.env.TZ = originalTZ;
    }
  });

  it('has no week start: it is neither the Monday-start nor the Sunday-start calendar week', () => {
    // A Wednesday: its ISO week (Monday start) is 9-15 March, a US week (Sunday start) is 8-14 March.
    const wednesday = at(2026, 3, 11);
    expect(isoWeek('2026-03-11')).toBe('2026-W11');
    expect(weeklyReportWeek(NOTHING, wednesday).days).toEqual([
      '2026-03-05', '2026-03-06', '2026-03-07', '2026-03-08', '2026-03-09', '2026-03-10', '2026-03-11',
    ]);
  });

  it.each([1, 2, 3, 4, 5, 6, 7])('always ends today and holds seven days, whichever weekday today is (March %s, 2026)', date => {
    const week = weeklyReportWeek(NOTHING, at(2026, 3, date));
    expect(week.days).toHaveLength(7);
    expect(new Set(week.days).size).toBe(7);
    expect(week.days[6]).toBe(`2026-03-0${date}`);
    expect(week.bars[6].isToday).toBe(true);
  });

  it('keeps seven distinct days across the night the clocks change', () => {
    const originalTZ = process.env.TZ;
    process.env.TZ = 'America/New_York'; // 8 March 2026, 02:00 -> 03:00
    try {
      const justAfter = new Date(2026, 2, 10, 0, 30);
      const week = weeklyReportWeek(NOTHING, justAfter);
      expect(week.days).toEqual(['2026-03-04', '2026-03-05', '2026-03-06', '2026-03-07', '2026-03-08', '2026-03-09', '2026-03-10']);
    } finally {
      process.env.TZ = originalTZ;
    }
  });

  it('drops malformed entries and sanitizes counts exactly as the counter reader does', () => {
    const week = weeklyReportWeek([
      { date: day(0), count: 2 },
      { date: day(0), count: 1.9 },
      { date: day(0), count: -5 },
      { date: day(0), count: Number.NaN },
      { date: 'yesterday', count: 7 },
      { date: day(-1), count: 1e12 },
      null as unknown as BlockedAttemptDay,
    ], NOW);
    expect(week.bars.find(b => b.isToday)?.count).toBe(3);
    expect(week.bars.find(b => b.date === day(-1))?.count).toBe(BLOCKED_ATTEMPT_MAX_COUNT);
    expect(week.weekCount).toBe(3 + BLOCKED_ATTEMPT_MAX_COUNT);
  });

  it('agrees with blockedAttemptTotals: N is its week, and the last bar its today', () => {
    const acrossNewYear: BlockedAttemptDay[] = [
      { date: '2026-01-01', count: 4 }, { date: '2025-12-31', count: 1 }, { date: '2025-12-26', count: 2 },
      { date: '2025-12-25', count: 30 }, { date: '2026-01-02', count: 8 },
    ];
    const cases: [BlockedAttemptDay[], Date, number][] = [
      [record({ 0: 4, [-1]: 1, [-6]: 2, [-7]: 30, [-9]: 8 }), NOW, 7],
      [acrossNewYear, at(2026, 1, 1, 0, 5), 7],
      [acrossNewYear, at(2025, 12, 31, 23, 55), 33],
    ];
    for (const [days, now, week] of cases) {
      expect(weeklyReportWeek(days, now).weekCount, now.toString()).toBe(week);
      expect(weeklyReportWeek(days, now).weekCount).toBe(blockedAttemptTotals(days, now).week);
      expect(weeklyReportWeek(days, now).bars[6]?.count).toBe(blockedAttemptTotals(days, now).today);
    }
  });
});

describe('the report', () => {
  const items = {
    tasks: [task('2026-12-01', true), task('2026-12-02', false), task('2026-11-24', true)],
    dailies: [
      // Due Sun, Tue, Thu. Tue, Sun and the Thursday before are done: a streak of 3.
      daily([0, 2, 4], ['2026-12-01', '2026-11-29', '2026-11-26']),
      // Due Mon, Tue, Wed. Tuesday done, Monday frozen, today open: a streak of 2 that today cannot break.
      daily([1, 2, 3], ['2026-12-01'], ['2026-11-30']),
    ],
    habits: [habit(['2026-12-01', '2026-11-30'])],
  };

  it('counts completions and active days on the same seven days as the bars', () => {
    const report = buildWeeklyReport({ ...NO_ITEMS, ...items, blockedAttempts: record({ 0: 1 }), isPremium: false, now: NOW });
    expect(report.days).toEqual(lastWeek);
    expect(report.completions).toEqual({ total: 7, activeDays: 4 });
    const stats = computeWeeklyStats(items.tasks, items.dailies, items.habits, NOW);
    expect(stats.days.map(d => d.date)).toEqual(report.days);
    expect(report.completions).toEqual({ total: stats.totalCompletions, activeDays: stats.activeDays });
  });

  it('shows the best current streak, as the shield and the stats card count it', () => {
    const report = buildWeeklyReport({ ...NO_ITEMS, ...items, blockedAttempts: NOTHING, isPremium: false, now: NOW });
    expect(report.bestStreak).toBe(3);
    expect(report.bestStreak).toBe(bestCurrentStreak(items.dailies, items.habits, NOW));
  });

  it('reads no streak as zero, which the screen shows as no streak at all', () => {
    const empty = buildWeeklyReport({ ...NO_ITEMS, blockedAttempts: NOTHING, isPremium: false, now: NOW });
    expect(empty.bestStreak).toBe(0);
    const notStarted = buildWeeklyReport({
      ...NO_ITEMS, habits: [habit(['2026-11-28'])], blockedAttempts: NOTHING, isPremium: false, now: NOW,
    });
    expect(notStarted.bestStreak).toBe(0);
  });

  it('reads the same week for a free user and for Premium; Premium adds the per-day numbers (D4)', () => {
    const input = { ...NO_ITEMS, ...items, blockedAttempts: record({ 0: 3, [-4]: 2 }), now: NOW };
    const free = buildWeeklyReport({ ...input, isPremium: false });
    const premium = buildWeeklyReport({ ...input, isPremium: true });
    expect(free.breakdownUnlocked).toBe(false);
    expect(premium.breakdownUnlocked).toBe(true);
    // The flag is the only difference: the gate decides in one place (premiumExtras.ts).
    const { breakdownUnlocked: freeFlag, ...freeRest } = free;
    const { breakdownUnlocked: premiumFlag, ...premiumRest } = premium;
    expect(freeRest).toEqual(premiumRest);
    expect(freeFlag).not.toBe(premiumFlag);
  });
});

describe('the offer', () => {
  const offer = (o: Partial<Parameters<typeof weeklyReportOffer>[0]>) =>
    weeklyReportOffer({ entry: 'day7', isPremium: false, plans: PLANS('eligible'), ...o });

  it('offers a subscriber nothing', () => {
    expect(offer({ isPremium: true })).toEqual({ kind: 'none' });
  });

  it('offers a report the user opened only the locked chart\'s "See Premium", whatever the eligibility', () => {
    expect(offer({ entry: 'user' })).toEqual({ kind: 'teaser' });
    expect(offer({ entry: 'user', plans: PLANS('ineligible') })).toEqual({ kind: 'teaser' });
    expect(offer({ entry: 'user', plans: [] })).toEqual({ kind: 'teaser' });
  });

  it('offers the day-7 report with the paywall\'s own trial line when RevenueCat says eligible', () => {
    expect(offer({ plans: PLANS('eligible') })).toEqual({ kind: 'free_trial', note: '7 days free, then $29.99 per year' });
  });

  it.each(['ineligible', 'unknown', undefined] as const)('promises no trial when eligibility is %s: the plans button', eligibility => {
    expect(offer({ plans: PLANS(eligibility) })).toEqual({ kind: 'plans' });
  });

  it('promises no trial before the offerings load, or when no plan carries a free trial', () => {
    expect(offer({ plans: [] })).toEqual({ kind: 'plans' });
    expect(offer({ plans: PLANS('eligible').slice(1) })).toEqual({ kind: 'plans' });
  });

  it('does not call a paid introductory price a free trial', () => {
    const paidIntro: WeeklyReportPlan[] = [{
      eligibility: 'eligible',
      product: {
        priceString: '$29.99',
        subscriptionPeriod: 'P1Y',
        introPrice: { price: 1.99, priceString: '$1.99', cycles: 1, periodUnit: 'MONTH', periodNumberOfUnits: 3 },
      },
    }];
    expect(offer({ plans: paidIntro })).toEqual({ kind: 'plans' });
    // An intro of zero length is not an offer either.
    const zeroLength = PLANS('eligible').map(plan => ({ ...plan, product: { ...plan.product, introPrice: plan.product.introPrice && { ...plan.product.introPrice, periodNumberOfUnits: 0 } } }));
    expect(offer({ plans: zeroLength })).toEqual({ kind: 'plans' });
  });

  it('never states a trial without the amount billed after it', () => {
    const result = offer({ plans: PLANS('eligible') });
    if (result.kind !== 'free_trial') throw new Error('expected the trial offer');
    expect(result.note).toContain('free, then $29.99');
  });
});

describe('the paywall it opens', () => {
  it('is the existing paywall, with the report as its source', () => {
    expect(weeklyReportPaywallRequest('day7')).toEqual({ source: 'weekly_report', trigger: 'proactive' });
    expect(weeklyReportPaywallRequest('user')).toEqual({ source: 'weekly_report', trigger: 'user' });
    expect(WEEKLY_REPORT_PAYWALL_SOURCE).toBe('weekly_report');
  });

  it('uses a trigger value the paywall already has, and the source value P2-06b added to PaywallSource', () => {
    /** Every value of `PaywallSource`; the record's type makes a missing one a compile error. */
    const EVERY_SOURCE: Record<PaywallSource, true> = {
      locking: true, daily: true, settings: true, stats: true, first_unlock: true, weekly_report: true,
    };
    expect(EVERY_SOURCE).toHaveProperty(WEEKLY_REPORT_PAYWALL_SOURCE);
    const triggers: Record<PaywallTrigger, true> = { limit: true, user: true, proactive: true };
    for (const trigger of [weeklyReportPaywallRequest('day7').trigger, weeklyReportPaywallRequest('user').trigger]) {
      expect(triggers).toHaveProperty(trigger);
    }
  });
});

describe('one presentation', () => {
  const input = { ...NO_ITEMS, blockedAttempts: record({ 0: 3, [-2]: 1 }), plans: PLANS('eligible'), now: NOW };

  it('carries the report, the offer, the paywall request and the event\'s properties', () => {
    const p = weeklyReportPresentation({ ...input, entry: 'day7', isPremium: false });
    expect(p.report.weekCount).toBe(4);
    expect(p.offer).toEqual({ kind: 'free_trial', note: '7 days free, then $29.99 per year' });
    expect(p.paywall).toEqual({ source: 'weekly_report', trigger: 'proactive' });
    expect(p.viewed).toEqual({ trigger: 'day7', attempts: '3-5', offer: 'free_trial' });
  });

  it('asks a subscriber for nothing', () => {
    const p = weeklyReportPresentation({ ...input, entry: 'day7', isPremium: true });
    expect(p.offer).toEqual({ kind: 'none' });
    expect(p.paywall).toBeNull();
    expect(p.viewed).toEqual({ trigger: 'day7', attempts: '3-5', offer: 'none' });
  });

  it('opens a report the user came for with a deliberate-tap paywall behind "See Premium"', () => {
    const p = weeklyReportPresentation({ ...input, entry: 'user', isPremium: false });
    expect(p.offer).toEqual({ kind: 'teaser' });
    expect(p.paywall).toEqual({ source: 'weekly_report', trigger: 'user' });
    expect(p.viewed).toEqual({ trigger: 'user', attempts: '3-5', offer: 'teaser' });
  });

  it('sends the headline as a bucket, never the count', () => {
    const p = weeklyReportPresentation({ ...input, entry: 'user', isPremium: false, blockedAttempts: record({ 0: 431 }) });
    expect(p.viewed.attempts).toBe('21+');
    expect(JSON.stringify(p.viewed)).not.toContain('431');
    expect(weeklyReportViewedProps(p.report, p.offer, 'user')).toEqual(p.viewed);
  });
});

describe('the attempts bucket', () => {
  it.each([
    [0, '0'], [1, '1-2'], [2, '1-2'], [3, '3-5'], [5, '3-5'], [6, '6-10'], [10, '6-10'],
    [11, '11-20'], [20, '11-20'], [21, '21+'], [1e9, '21+'],
  ])('buckets %i as %s', (n, label) => {
    expect(bucketWeeklyAttempts(n)).toBe(label);
  });

  it.each([-1, Number.NaN, Infinity, -Infinity])('cannot place %s', n => {
    expect(bucketWeeklyAttempts(n)).toBe('unknown');
  });
});

describe('the day-7 rule', () => {
  it('is any day from the seventh through the thirteenth after the install date, the install day being day 0', () => {
    expect(DAY7_REPORT_DAY).toBe(7);
    expect(DAY7_REPORT_LAST_DAY).toBe(13);
    expect(day7ReportBlockedBy(DAY7)).toBeNull();
    expect(day7ReportBlockedBy({ ...DAY7, today: '2026-12-07' })).toBe('not_day_7'); // day 6
    expect(day7ReportBlockedBy({ ...DAY7, today: '2026-12-09' })).toBeNull(); // day 8
    expect(day7ReportBlockedBy({ ...DAY7, today: '2026-12-14' })).toBeNull(); // day 13
    expect(day7ReportBlockedBy({ ...DAY7, today: '2026-12-15' })).toBe('not_day_7'); // day 14
  });

  it('does not come back on day 30, even to an install that never saw it', () => {
    expect(day7ReportBlockedBy({ ...DAY7, today: '2026-12-31', shown: false })).toBe('not_day_7');
    expect(shouldShowDay7Report({ ...DAY7, today: '2026-12-31' })).toBe(false);
  });

  it('is never the install day, nor a day before it (a clock moved back)', () => {
    expect(day7ReportBlockedBy({ ...DAY7, today: '2026-12-01' })).toBe('not_day_7');
    expect(day7ReportBlockedBy({ ...DAY7, today: '2026-11-30' })).toBe('not_day_7');
  });

  it('counts whole days across a month and a year boundary', () => {
    expect(day7ReportBlockedBy({ ...DAY7, installDate: '2026-02-25', today: '2026-03-04' })).toBeNull();
    expect(day7ReportBlockedBy({ ...DAY7, installDate: '2026-12-28', today: '2027-01-04' })).toBeNull();
    expect(day7ReportBlockedBy({ ...DAY7, installDate: '2028-02-22', today: '2028-02-29' })).toBeNull();
    expect(day7ReportBlockedBy({ ...DAY7, installDate: '2028-02-22', today: '2028-03-06' })).toBeNull(); // day 13
    expect(day7ReportBlockedBy({ ...DAY7, installDate: '2028-02-22', today: '2028-03-07' })).toBe('not_day_7'); // day 14
  });

  it.each(['pre', 'unknown', '2026-13-40', ''])('never reaches a seventh day without a recorded install date (%s)', installDate => {
    expect(day7ReportBlockedBy({ ...DAY7, installDate })).toBe('not_day_7');
  });

  it('is shown once per install: the stored flag ends it', () => {
    expect(day7ReportBlockedBy({ ...DAY7, shown: true })).toBe('already_shown');
    // Later in the window too.
    expect(day7ReportBlockedBy({ ...DAY7, today: '2026-12-11', shown: true })).toBe('already_shown'); // day 10
  });

  it('is never shown to a subscriber, a trial included', () => {
    expect(day7ReportBlockedBy({ ...DAY7, isPremium: true })).toBe('subscriber');
  });

  it('waits while the entitlement is not known yet', () => {
    expect(day7ReportBlockedBy({ ...DAY7, isPremium: null })).toBe('plan_unknown');
  });

  it('waits while the intro, the routine builder or a paywall is on screen, and only then', () => {
    expect(day7ReportBlockedBy({ ...DAY7, onboardingVisible: true })).toBe('onboarding');
    expect(day7ReportBlockedBy({ ...DAY7, paywallOpen: true })).toBe('paywall');
    expect(day7ReportBlockedBy({ ...DAY7, onboardingVisible: true, paywallOpen: true })).toBe('onboarding');
    // Both are moments, not the day: gone at the next foreground.
    expect(shouldShowDay7Report({ ...DAY7, onboardingVisible: false, paywallOpen: false })).toBe(true);
  });

  it('waits while a sheet of the web layer is on screen (the shell\'s webFront), after the native covers', () => {
    expect(day7ReportBlockedBy({ ...DAY7, webSheetVisible: true })).toBe('web_sheet');
    expect(day7ReportBlockedBy({ ...DAY7, webSheetVisible: true, paywallOpen: true })).toBe('paywall');
    // A moment too, and absent it does not count (the rule was written before the shell had a web layer in front).
    expect(day7ReportBlockedBy({ ...DAY7, webSheetVisible: false })).toBeNull();
    const { webSheetVisible: _absent, ...withoutIt } = DAY7;
    expect(day7ReportBlockedBy(withoutIt)).toBeNull();
  });

  it('a flag already stored outranks the momentary reasons', () => {
    expect(day7ReportBlockedBy({ ...DAY7, shown: true, onboardingVisible: true })).toBe('already_shown');
  });
});

describe('the day-7 decision with everything to present', () => {
  const base = {
    ...NO_ITEMS,
    ...DAY7,
    blockedAttempts: [{ date: '2026-12-08', count: 2 }, { date: '2026-12-05', count: 4 }, { date: '2026-12-01', count: 50 }],
    now: at(2026, 12, 8),
  };

  it('shows a free user the report on day 7, marks the flag and carries the whole presentation', () => {
    const result = day7WeeklyReport({ ...base, plans: PLANS('eligible') });
    expect(result.show).toBe(true);
    if (!result.show) throw new Error('expected to show');
    expect(result.markShown).toBe(true);
    expect(result.presentation.report.weekCount).toBe(6);
    expect(result.presentation.offer).toEqual({ kind: 'free_trial', note: '7 days free, then $29.99 per year' });
    expect(result.presentation.paywall).toEqual({ source: 'weekly_report', trigger: 'proactive' });
    expect(result.presentation.viewed).toEqual({ trigger: 'day7', attempts: '6-10', offer: 'free_trial' });
  });

  it.each(['ineligible', 'unknown'] as const)('shows the report to a user whose eligibility is %s, with no trial promised', eligibility => {
    const result = day7WeeklyReport({ ...base, plans: PLANS(eligibility) });
    expect(result.show).toBe(true);
    if (!result.show) throw new Error('expected to show');
    expect(result.markShown).toBe(true);
    expect(result.presentation.offer).toEqual({ kind: 'plans' });
    expect(result.presentation.viewed.offer).toBe('plans');
  });

  it('shows it before the offerings load as well', () => {
    const result = day7WeeklyReport({ ...base, plans: [] });
    expect(result.show).toBe(true);
  });

  // The day comes from `now` (the call ignores a `today` of its own), so a row moves the clock.
  it.each([
    ['day 6', { today: '2026-12-07' }, at(2026, 12, 7)],
    ['day 30', { today: '2026-12-31' }, at(2026, 12, 31)],
    ['a subscriber', { isPremium: true }, undefined],
    ['an unknown entitlement', { isPremium: null }, undefined],
    ['an install with no recorded date', { installDate: 'pre' }, undefined],
    ['a report already shown', { shown: true }, undefined],
    ['the intro on screen', { onboardingVisible: true }, undefined],
  ] as const)('shows nothing to %s, and writes no flag', (_, rule, now) => {
    const result = day7WeeklyReport({ ...base, ...rule, ...(now ? { now } : {}), plans: PLANS('eligible') });
    expect(result).toEqual({ show: false, blockedBy: day7ReportBlockedBy({ ...DAY7, ...rule }) });
    expect(result).not.toHaveProperty('markShown');
  });

  it('reads today from now, so the day and the report\'s week cannot disagree', () => {
    const justAfterMidnight = day7WeeklyReport({ ...base, today: '2026-12-01', now: at(2026, 12, 8, 0, 10), plans: PLANS('eligible') });
    expect(justAfterMidnight.show).toBe(true);
    if (!justAfterMidnight.show) throw new Error('expected to show');
    expect(justAfterMidnight.presentation.report.days[6]).toBe('2026-12-08');
  });
});

describe('the flag, as the web layer reads it back (the reference reader)', () => {
  it('is the text "true", and only that counts as shown', () => {
    expect(DAY7_REPORT_SHOWN_VALUE).toBe('true');
    expect(JSON.parse(DAY7_REPORT_SHOWN_VALUE)).toBe(true);
    for (const raw of ['true', ' true ']) expect(parseDay7ReportShown(raw), JSON.stringify(raw)).toEqual({ shown: true });
  });

  it('reads absent, false, null and anything unreadable as not shown, so a lost write can never hide the report', () => {
    for (const raw of [null, 'false', 'null', '', 'TRUE', '1', '0', '"true"', '{"shown":true}', 'yes', 'tru']) {
      expect(parseDay7ReportShown(raw), JSON.stringify(raw)).toEqual({ shown: false });
    }
  });
});

// ---- The copy ----

type Copy = string | { readonly [key: string]: Copy };
function leaves(node: Copy, path = ''): [string, string][] {
  if (typeof node === 'string') return [[path, node]];
  return Object.entries(node).flatMap(([key, value]) => leaves(value, path ? `${path}.${key}` : key));
}
const COPY_STRINGS = leaves(COPY as unknown as Copy);
const copyAt = (path: string) => COPY_STRINGS.filter(([p]) => p === path || p.startsWith(`${path}.`)).map(([, text]) => text);

describe('the English source copy', () => {
  it('says "about" wherever it carries the block-screen count, and says what zero means instead', () => {
    for (const text of [...copyAt('headline'), ...copyAt('chart.value'), ...copyAt('chart.todayValue')]) {
      expect(text, text).toContain('about {count}');
    }
    expect(copyAt('headlineZero')[0]).toContain('were counted');
    expect(copyAt('chart.none')[0]).toContain('none counted');
    for (const text of [...copyAt('headline'), ...copyAt('headlineZero')]) expect(text).not.toMatch(/about 0/);
  });

  it.each(COPY_STRINGS.map(([, text]) => text))('never bounds the count or claims precision: %s', text => {
    expect(text).not.toMatch(/\b(at least|at most|more than|less than|fewer than|nearly|almost|exactly|up to|only|just|over|under|around|precisely)\b/i);
  });

  it('never spells out the display name: it is the {appName} placeholder (rule 10)', () => {
    const spelled = new RegExp(APP_DISPLAY_NAME.split(/(?=[A-Z])/).join('[\\s-]*'), 'i');
    for (const [, text] of COPY_STRINGS) expect(text, text).not.toMatch(spelled);
    expect(copyAt('headline.other')[0]).toContain('{appName}');
    expect(copyAt('countNote')[0]).toContain('{appName}');
  });

  it('uses only named placeholders the plan lists', () => {
    const placeholders = new Set(COPY_STRINGS.flatMap(([, text]) => [...text.matchAll(/\{(\w+)\}/g)].map(m => m[1])));
    expect([...placeholders].sort()).toEqual(['appName', 'count', 'weekday']);
  });

  it('is the same text in the plan\'s copy table', () => {
    const plan = readFileSync(PLAN_DOC, 'utf8');
    for (const [path, text] of COPY_STRINGS) expect(plan, `${path} is missing from the plan`).toContain(text);
  });
});
