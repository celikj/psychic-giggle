import type { Task, Daily, Habit } from '../types';
import type { BlockedAttemptDay } from '../native/screenTime';
import type { IntroEligibility } from './introEligibility';
import { parseBlockedAttempts } from './blockedAttempts';
import { toLocalDateStr } from './date';
import { hasPremiumExtras } from './premiumExtras';
import { computeLast7Days, computeWeeklyStats } from './storeLogic';
import { parseLocalDate } from './streakInsurance';
import { offerCopy, type ProductLike } from './subscriptionCopy';
import { daysBetween } from './telemetryBuckets';

/**
 * The native weekly report (roadmap P2-06): the pure decisions its SwiftUI
 * port (P2-06b) is held to. The screen is native: P2-06b ports this module
 * into TaskLockKit (`WeeklyReportRules`, `WeeklyReportModel`) with these
 * Vitest cases as its XCTest cases, and the web layer only names the way to
 * it (src/lib/weeklyReportEntry.ts).
 * The screen, its English copy and the rules are specified in
 * docs/research/native-weekly-report-plan.md.
 *
 * Three sources feed one screen:
 * - the P1-04 counter (BlockedAttempts in ios/App/Shared): the block screens
 *   the shield drew, per local day. Approximate in both directions, because
 *   iOS may reuse a shield configuration without asking, so every sentence
 *   that carries the count says "about", and zero gets its own sentence;
 * - the items (tasks, dailies, habits): the week's completions and the best
 *   current streak, counted as the Settings stats card counts them;
 * - the install date and the entitlement: who is shown the report once, on
 *   from day 7 after install (through day 13, once), with an offer.
 *
 * "This week" is the app's own definition, the one the stats card and
 * blockedAttemptTotals already share: the last seven local calendar days,
 * today included, oldest first. It has no week start, so it reads the same
 * on a device whose calendar week starts on Sunday and on one whose week
 * starts on Monday.
 */

/**
 * How the report was opened. `day7`: once per install, by the app. `user`:
 * from Settings, at any time, for everyone. Also the `trigger` of the
 * report's event and of a paywall it opens.
 */
export type WeeklyReportEntry = 'day7' | 'user';

export interface WeeklyReportBar {
  /** Local `YYYY-MM-DD`, as the shield writes its day keys. */
  date: string;
  /** 0 = Sunday to 6 = Saturday, as `Daily.targetDays` counts weekdays. */
  weekday: number;
  /** Block screens counted that day. Zero when the record has no entry. */
  count: number;
  /** The last bar. The day is not over, so the count can still grow. */
  isToday: boolean;
}

/**
 * The headline's N. Zero is its own sentence: "about 0 times" would read as
 * a measurement, and the count can miss block screens iOS never reported.
 */
export type WeeklyReportHeadline = { kind: 'zero' } | { kind: 'count'; count: number };

export function weeklyReportHeadline(weekCount: number): WeeklyReportHeadline {
  return weekCount > 0 ? { kind: 'count', count: weekCount } : { kind: 'zero' };
}

export interface WeeklyReportWeek {
  /** The seven local days "this week" means, oldest first, today last. */
  days: string[];
  bars: WeeklyReportBar[];
  /** The headline's N: the counted block screens of those seven days. */
  weekCount: number;
  headline: WeeklyReportHeadline;
}

/**
 * The counter's record turned into the days of the current week.
 * `blockedAttempts` is what the native counter holds (`days`, the counts
 * after the merge window), in any order. Only the seven day keys of the
 * window are read: anything older that the counter has not pruned yet, and
 * anything dated in the future, is left out. Malformed entries are dropped
 * and counts are sanitized as the plugin's reader does (parseBlockedAttempts);
 * a day without an entry counts as zero. N is the sum of the bars.
 */
export function weeklyReportWeek(blockedAttempts: BlockedAttemptDay[], now: Date = new Date()): WeeklyReportWeek {
  const counts = new Map<string, number>();
  for (const day of parseBlockedAttempts({ days: blockedAttempts }).days) {
    counts.set(day.date, (counts.get(day.date) ?? 0) + day.count);
  }
  const days = computeLast7Days(now);
  const bars = days.map((date, i) => ({
    date,
    weekday: parseLocalDate(date).getDay(),
    count: counts.get(date) ?? 0,
    isToday: i === days.length - 1,
  }));
  const weekCount = bars.reduce((sum, bar) => sum + bar.count, 0);
  return { days, bars, weekCount, headline: weeklyReportHeadline(weekCount) };
}

export interface WeeklyReportInput {
  blockedAttempts: BlockedAttemptDay[];
  tasks: Task[];
  dailies: Daily[];
  habits: Habit[];
  isPremium: boolean;
  now?: Date;
}

export interface WeeklyReportModel {
  days: string[];
  headline: WeeklyReportHeadline;
  /** The headline's N, the sum of `bars`. */
  weekCount: number;
  /**
   * One bar per day of `days`. Decision D4 makes the per-day breakdown
   * Premium: a free view may draw them only as a blurred teaser, with no
   * value shown or read by VoiceOver.
   */
  bars: WeeklyReportBar[];
  /** True when the per-day numbers may be shown (hasPremiumExtras, D4). */
  breakdownUnlocked: boolean;
  /** The stats card's "Done this week" and "Active days" for the same seven days. */
  completions: { total: number; activeDays: number };
  /**
   * The best current streak over all dailies and habits, in days: the
   * "Best streak" of the stats card and the streak the shield shows. A day
   * still open does not break it. Zero means there is none, and the report
   * then shows no streak at all rather than "0".
   */
  bestStreak: number;
}

/** Everything the screen shows that does not depend on how it was opened. */
export function buildWeeklyReport(input: WeeklyReportInput): WeeklyReportModel {
  const now = input.now ?? new Date();
  const week = weeklyReportWeek(input.blockedAttempts, now);
  // The same seven days, computed the same way (computeLast7Days), so the
  // completions and the block screens share one definition of "this week".
  const stats = computeWeeklyStats(input.tasks, input.dailies, input.habits, now);
  return {
    days: week.days,
    headline: week.headline,
    weekCount: week.weekCount,
    bars: week.bars,
    breakdownUnlocked: hasPremiumExtras(input.isPremium),
    completions: { total: stats.totalCompletions, activeDays: stats.activeDays },
    bestStreak: stats.bestStreak,
  };
}

// ---- The offer ----

/** A plan as the paywall shows it, with RevenueCat's answer for its store product. */
export interface WeeklyReportPlan {
  product: ProductLike;
  /** The paywall's `introEligibility` entry for this product; not checked yet is `undefined`. */
  eligibility: IntroEligibility | undefined;
}

export interface WeeklyReportOfferInput {
  entry: WeeklyReportEntry;
  isPremium: boolean;
  /** The paywall's packages, in its order (the trial is on the annual one). Empty until the offerings load. */
  plans: WeeklyReportPlan[];
}

/**
 * What asks for the purchase:
 * - `none`: a subscriber; nothing to sell.
 * - `teaser`: a report the user opened. Only the locked chart's "See Premium".
 * - `free_trial`: the day-7 report, and RevenueCat confirmed this Apple ID
 *   can still get the free trial (P1-02). `note` is the paywall's own offer
 *   line, which always names the amount billed after the trial.
 * - `plans`: the day-7 report for everyone else. No trial is promised.
 */
export type WeeklyReportOffer =
  | { kind: 'none' }
  | { kind: 'teaser' }
  | { kind: 'free_trial'; note: string }
  | { kind: 'plans' };

/** A product whose introductory price is a free trial. */
function hasFreeTrial(product: ProductLike): boolean {
  const intro = product.introPrice;
  return !!intro && intro.price === 0 && intro.periodNumberOfUnits > 0;
}

/**
 * The offer of one presentation. The trial is described only for an Apple ID
 * RevenueCat reports `eligible`, exactly as the paywall describes it
 * (offerCopy): `ineligible`, `unknown` and not-checked-yet all get the plain
 * plans button, so a trial is never promised to someone Apple would charge
 * at once. The report offers nothing else: it opens the existing paywall.
 */
export function weeklyReportOffer(i: WeeklyReportOfferInput): WeeklyReportOffer {
  if (i.isPremium) return { kind: 'none' };
  if (i.entry !== 'day7') return { kind: 'teaser' };
  const trial = i.plans.find(plan => hasFreeTrial(plan.product));
  const note = trial ? offerCopy(trial.product, trial.eligibility).offerNote : null;
  return note === null ? { kind: 'plans' } : { kind: 'free_trial', note };
}

// ---- The paywall it opens ----

/**
 * The `source` of `paywall_viewed` and `paywall_dismissed` for a paywall
 * opened from the report. A new value of the existing property: P2-06b adds
 * it to `PaywallSource` and to the Swift list.
 */
export const WEEKLY_REPORT_PAYWALL_SOURCE = 'weekly_report';

export interface WeeklyReportPaywallRequest {
  source: typeof WEEKLY_REPORT_PAYWALL_SOURCE;
  /** `proactive`: the app put the day-7 report in front of the user. `user`: the user opened the report. */
  trigger: 'proactive' | 'user';
}

/** What to present when the offer's button is tapped: the existing paywall, nothing new. */
export function weeklyReportPaywallRequest(entry: WeeklyReportEntry): WeeklyReportPaywallRequest {
  return { source: WEEKLY_REPORT_PAYWALL_SOURCE, trigger: entry === 'day7' ? 'proactive' : 'user' };
}

// ---- Telemetry ----

/** Coarse bucket of a week's counted block screens, for the report's event. */
export type WeeklyAttemptsBucket = '0' | '1-2' | '3-5' | '6-10' | '11-20' | '21+' | 'unknown';

const ATTEMPT_EDGES: readonly [upperExclusive: number, label: WeeklyAttemptsBucket][] = [
  [1, '0'], [3, '1-2'], [6, '3-5'], [11, '6-10'], [21, '11-20'],
];

/**
 * `attempts` of `weekly_report_viewed`: the headline's N as a bucket, never
 * the raw count. New with that event; P2-06b moves it next to the other
 * buckets, in both layers and the shared fixture.
 */
export function bucketWeeklyAttempts(n: number): WeeklyAttemptsBucket {
  if (typeof n !== 'number' || !Number.isFinite(n) || n < 0) return 'unknown';
  for (const [upper, label] of ATTEMPT_EDGES) {
    if (n < upper) return label;
  }
  return '21+';
}

export interface WeeklyReportViewedProps {
  /** How the report was opened. */
  trigger: WeeklyReportEntry;
  /** The week's counted block screens, bucketed. */
  attempts: WeeklyAttemptsBucket;
  /** The offer that was on screen. */
  offer: WeeklyReportOffer['kind'];
}

/**
 * The properties of `weekly_report_viewed`, the one event the screen sends,
 * each time it appears. No existing event fits a report view, so P2-06b adds
 * this one through the single entry point in both layers; the paywall the
 * report opens sends the existing `paywall_viewed` with the source above.
 */
export function weeklyReportViewedProps(
  report: WeeklyReportModel,
  offer: WeeklyReportOffer,
  entry: WeeklyReportEntry,
): WeeklyReportViewedProps {
  return { trigger: entry, attempts: bucketWeeklyAttempts(report.weekCount), offer: offer.kind };
}

// ---- One presentation ----

/** Everything one showing of the report needs, whichever way it was opened. */
export interface WeeklyReportPresentationInput extends WeeklyReportInput, WeeklyReportOfferInput {
  entry: WeeklyReportEntry;
}

export interface WeeklyReportPresentation {
  report: WeeklyReportModel;
  offer: WeeklyReportOffer;
  /** The paywall to present when the offer's button is tapped; null when there is no button. */
  paywall: WeeklyReportPaywallRequest | null;
  /** What to send as the report appears. */
  viewed: WeeklyReportViewedProps;
}

/** Everything one showing of the report needs, whichever way it was opened. */
export function weeklyReportPresentation(i: WeeklyReportPresentationInput): WeeklyReportPresentation {
  const report = buildWeeklyReport(i);
  const offer = weeklyReportOffer(i);
  return {
    report,
    offer,
    paywall: offer.kind === 'none' ? null : weeklyReportPaywallRequest(i.entry),
    viewed: weeklyReportViewedProps(report, offer, i.entry),
  };
}

// ---- Day 7 ----

/** The first day after the install date on which the report is offered: a whole week in. */
export const DAY7_REPORT_DAY = 7;

/**
 * The last day it can still be offered (Ali's decision on #75, option b): the
 * first open on any day from day 7 through day 13 shows it, once per install.
 */
export const DAY7_REPORT_LAST_DAY = 13;

export interface Day7ReportInput {
  /** The stored install date: a local `YYYY-MM-DD`, or `pre` or `unknown` when it was never recorded. */
  installDate: string;
  /** Today, local `YYYY-MM-DD`. */
  today: string;
  /** Null until the entitlement is known; a trial counts as Premium. */
  isPremium: boolean | null;
  /** The persisted flag: the day-7 report was already shown on this install. */
  shown: boolean;
  /** The intro or the routine builder is on screen. */
  onboardingVisible: boolean;
  /** A paywall is open. */
  paywallOpen: boolean;
  /**
   * A sheet of the web layer is on screen (the shell's `webFront`, P3-01b:
   * the React intro, the starter questions, the dismiss-reason question).
   * It is not a tab's content, so it is something else on screen, as a
   * native cover is. Absent reads as false: the rule was written before
   * the shell had a web layer in front of it.
   */
  webSheetVisible?: boolean;
}

/**
 * Why the day-7 report is not shown now. The first three are final for the
 * day; the rest are only for this moment, and the check runs again when the
 * app next comes to the foreground.
 */
export type Day7ReportBlock =
  /** Outside days 7 to 13 after the install date (before, after), or no recorded install date. */
  | 'not_day_7'
  | 'already_shown'
  | 'subscriber'
  /** The entitlement is not known yet (RevenueCat has not answered). */
  | 'plan_unknown'
  | 'onboarding'
  | 'paywall'
  /** A sheet of the web layer is on screen. */
  | 'web_sheet';

/**
 * Who sees the report with the offer, as rules. It is shown at the first
 * chance on any day from the seventh through the thirteenth after the install
 * date (the same `daysBetween` the cohort property `days_since_install` uses,
 * so `0` is the install day), to a user known not to have a subscription,
 * whether or not that Apple ID can still get the trial (P1-02 decides the
 * wording, not the audience), once per install. Installs whose day was never
 * recorded (`pre`, `unknown`) never reach the window. The window keeps the
 * offer inside the first two weeks: after an update, only installs at most 13
 * days old can get it.
 */
export function day7ReportBlockedBy(i: Day7ReportInput): Day7ReportBlock | null {
  const day = daysBetween(i.installDate, i.today);
  if (day === null || day < DAY7_REPORT_DAY || day > DAY7_REPORT_LAST_DAY) return 'not_day_7';
  if (i.shown) return 'already_shown';
  if (i.isPremium === true) return 'subscriber';
  if (i.isPremium === null) return 'plan_unknown';
  if (i.onboardingVisible) return 'onboarding';
  if (i.paywallOpen) return 'paywall';
  if (i.webSheetVisible) return 'web_sheet';
  return null;
}

export function shouldShowDay7Report(i: Day7ReportInput): boolean {
  return day7ReportBlockedBy(i) === null;
}

/** Everything the day-7 check needs: the rule's inputs and the presentation's. */
export interface Day7WeeklyReportInput extends Day7ReportInput {
  blockedAttempts: BlockedAttemptDay[];
  tasks: Task[];
  dailies: Daily[];
  habits: Habit[];
  plans: WeeklyReportPlan[];
  now?: Date;
}

export type Day7WeeklyReport =
  | { show: false; blockedBy: Day7ReportBlock }
  | {
      show: true;
      /** Store the day-7 flag now, in the same moment the report is presented. */
      markShown: true;
      presentation: WeeklyReportPresentation;
    };

/**
 * The day-7 decision and, when it is yes, everything to present: one call for
 * the check the app runs when it comes to the foreground. `today` is read
 * from `now`, so the day and the report's seven days cannot disagree.
 */
export function day7WeeklyReport(i: Day7WeeklyReportInput): Day7WeeklyReport {
  const now = i.now ?? new Date();
  const blockedBy = day7ReportBlockedBy({ ...i, today: toLocalDateStr(now) });
  if (blockedBy !== null) return { show: false, blockedBy };
  // The rule above has settled it: this is a free user in the day 7 to 13 window.
  const presentation = weeklyReportPresentation({
    entry: 'day7',
    isPremium: false,
    blockedAttempts: i.blockedAttempts,
    tasks: i.tasks,
    dailies: i.dailies,
    habits: i.habits,
    plans: i.plans,
    now,
  });
  return { show: true, markShown: true, presentation };
}

// ---- The flag ----

/** The text native writes to the day-7 flag: JSON `true`. The key itself is native's alone and is not named in `src/` (src/lib/storedFixtures.test.ts lists it as native-only). */
export const DAY7_REPORT_SHOWN_VALUE = 'true';

/**
 * Reads the stored flag. Only JSON `true` counts: absent, `false`, `null`
 * and anything unreadable read as not shown, so a write that never landed
 * can only show the report again inside the day 7 to 13 window, and can
 * never hide it. Native alone reads and writes the key (`Day7ReportShown`
 * in TaskLockKit); this reader is the reference its fixture is held to.
 */
export function parseDay7ReportShown(raw: string | null): { shown: boolean } {
  if (raw === null) return { shown: false };
  try {
    return { shown: JSON.parse(raw) === true };
  } catch {
    return { shown: false };
  }
}

// ---- English source copy ----

/**
 * The English source copy, as the source for P2-07's String Catalog and the
 * reference P2-06b's Swift strings are held to. `{appName}` is P1-07's
 * display name: the name itself is never spelled out (AGENTS.md rule 10).
 * `one` and `other` are the plural variants of one key.
 *
 * The block-screen count is approximate in both directions, so every string
 * that carries it says "about", zero says what happened (nothing was
 * counted), and no string bounds the number ("at least", "at most", "over",
 * "nearly" and the like).
 */
export const WEEKLY_REPORT_COPY = {
  title: 'Your week',
  /** The safe-area close button of every presentation. */
  close: 'Close',
  /** The way out under the day-7 offer; the same as closing. */
  notNow: 'Not now',
  headline: {
    one: '{appName} stopped you about {count} time this week.',
    other: '{appName} stopped you about {count} times this week.',
  },
  headlineZero: 'No blocked attempts were counted this week.',
  countNote: "{appName} counts each block screen it shows, but iOS doesn't report every one. The real number can be higher or lower.",
  chart: {
    title: 'Stopped per day',
    today: 'Today',
    todayNote: "Today isn't finished yet, so its bar can still grow.",
    /** VoiceOver, one bar. */
    value: {
      one: '{weekday}: about {count} time',
      other: '{weekday}: about {count} times',
    },
    todayValue: {
      one: 'Today so far: about {count} time',
      other: 'Today so far: about {count} times',
    },
    none: '{weekday}: none counted',
  },
  /** The locked chart of a free view (D4). */
  breakdown: {
    title: 'Day by day',
    body: 'Premium shows how often each day stopped you.',
    cta: 'See Premium',
  },
  tiles: {
    done: 'Done this week',
    activeDays: 'Active days',
    activeDaysValue: '{count}/7',
    streak: 'Best streak',
    streakValue: {
      one: '{count} day',
      other: '{count} days',
    },
  },
  /** The day-7 offer block of a free view. The trial's line under the button is the paywall's own `note`. */
  offer: {
    body: 'Premium also unlocks unlimited locking to-dos and dailies, your day-by-day breakdown and 3 streak freezes a month.',
    trialCta: 'Start free trial',
    plansCta: 'See Premium plans',
  },
} as const;
