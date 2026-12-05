import { getDeviceLanguageTag, msg } from './i18n';
/**
 * Purchase-flow copy, derived from StoreKit's own price data.
 *
 * App Review guideline 3.1.2(c) requires the amount that will actually be
 * billed to be at least as clear and conspicuous as any free trial or
 * introductory price. TaskLock was rejected under it, so none of this text
 * comes from the App Store Connect display name or description any more —
 * those are free-form and can end up leading with "Free". Everything the
 * paywall shows is built here from the structured numbers, so a trial can
 * never be stated without the price that follows it.
 *
 * An offer is also only stated when RevenueCat has confirmed this Apple ID
 * can still get it (see introEligibility.ts): Apple charges anyone who
 * already used the trial straight away, so for them the copy is the plain
 * price.
 */

import type { IntroEligibility } from './introEligibility';

/** The slice of RevenueCat's PurchasesIntroPrice this module needs. */
export interface IntroOffer {
  /** 0 for a free trial; non-zero for discounted introductory pricing. */
  price: number;
  priceString: string;
  /** Billing periods the offer covers, e.g. 3 months at the intro price. */
  cycles: number;
  /** DAY | WEEK | MONTH | YEAR */
  periodUnit: string;
  periodNumberOfUnits: number;
}

/** The slice of RevenueCat's PurchasesStoreProduct this module needs. */
export interface ProductLike {
  priceString: string;
  /** ISO 8601 duration, e.g. P1M, P1Y, P3M. Null on some stores. */
  subscriptionPeriod?: string | null;
  introPrice?: IntroOffer | null;
  /** Only used as a last resort when the period is unknown. */
  title?: string;
}

export interface OfferCopy {
  /** Plan name, e.g. "Annual". Never carries offer wording. */
  planName: string;
  /** The billed amount — the most prominent thing in the row. */
  priceString: string;
  /** Billing cadence shown under the price, e.g. "per year". */
  cadence: string;
  /**
   * Offer line, only when there is one. Always names the billed amount so it
   * can never advertise a trial on its own, e.g.
   * "7 days free, then $29.99 per year".
   */
  offerNote: string | null;
  /** Full-sentence disclosure for the terms block. */
  terms: string;
}

const UNIT_NAMES: Record<string, Intl.NumberFormatOptions['unit']> = {
  DAY: 'day',
  WEEK: 'week',
  MONTH: 'month',
  YEAR: 'year',
};

function countedUnits(count: number, unit: string): string {
  const locale = getDeviceLanguageTag();
  const name = UNIT_NAMES[unit?.toUpperCase()];
  if (name) {
    return new Intl.NumberFormat(locale, { style: 'unit', unit: name, unitDisplay: 'long' }).format(count);
  }
  return msg('billing.period.count', { count });
}

/** "P1M" -> { count: 1, unit: 'MONTH' }; null for anything unparseable. */
export function parsePeriod(iso: string | null | undefined): { count: number; unit: string } | null {
  if (!iso) return null;
  const m = /^P(\d+)([DWMY])$/.exec(iso.trim().toUpperCase());
  if (!m) return null;
  const unit = { D: 'DAY', W: 'WEEK', M: 'MONTH', Y: 'YEAR' }[m[2]];
  return unit ? { count: Number(m[1]), unit } : null;
}

/** "per year" for P1Y, "per 3 months" for P3M. */
function cadenceFor(period: { count: number; unit: string } | null): string {
  if (!period) return '';
  if (period.count === 1) {
    switch (period.unit) {
      case 'YEAR': return msg('billing.per.year');
      case 'MONTH': return msg('billing.per.month');
      case 'WEEK': return msg('billing.per.week');
      case 'DAY': return msg('billing.per.day');
    }
  }
  return msg('billing.per.duration', { duration: countedUnits(period.count, period.unit) });
}

/** "Annual" for P1Y, "Monthly" for P1M, "Every 3 months" for P3M. */
function planNameFor(period: { count: number; unit: string } | null, fallback?: string): string {
  if (!period) return fallback?.trim() || msg('subscription');
  if (period.count === 1) {
    switch (period.unit) {
      case 'YEAR': return msg('annual');
      case 'MONTH': return msg('monthly');
      case 'WEEK': return msg('weekly');
      case 'DAY': return msg('daily');
    }
  }
  return msg('every', { value: countedUnits(period.count, period.unit) });
}

/**
 * Everything the paywall needs to describe one package, with the billed
 * amount present in every line that mentions an offer.
 *
 * `eligibility` is required on purpose, so no caller can forget it: the intro
 * offer is described only when it is `'eligible'`. `'ineligible'`,
 * `'unknown'` and `undefined` (not checked yet, still loading) all get the
 * plain price, because a trial we can't confirm must never be promised.
 */
export function offerCopy(product: ProductLike, eligibility: IntroEligibility | undefined): OfferCopy {
  const period = parsePeriod(product.subscriptionPeriod);
  const cadence = cadenceFor(period);
  const planName = planNameFor(period, product.title);
  // "$29.99 per year" — or just "$29.99" when the store didn't give a period.
  const billed = cadence ? `${product.priceString} ${cadence}` : product.priceString;

  const intro = eligibility === 'eligible' ? product.introPrice : null;
  if (!intro || intro.periodNumberOfUnits <= 0) {
    return {
      planName,
      priceString: product.priceString,
      cadence,
      offerNote: null,
      terms: msg('renews.automatically.until.cancelled.manage.or.cancel', { billed }),
    };
  }

  const introSpan = countedUnits(intro.periodNumberOfUnits, intro.periodUnit);

  if (intro.price === 0) {
    return {
      planName,
      priceString: product.priceString,
      cadence,
      offerNote: msg('free.then', { introSpan, billed }),
      terms: msg('free.for.then.the.subscription.renews.automatically', { introSpan, billed }),
    };
  }

  // Discounted introductory pricing rather than a free trial.
  const introSpanTotal = intro.cycles > 1
    ? countedUnits(intro.periodNumberOfUnits * intro.cycles, intro.periodUnit)
    : introSpan;
  return {
    planName,
    priceString: product.priceString,
    cadence,
    offerNote: msg('for.then', { priceString: intro.priceString, introSpanTotal, billed }),
    terms: msg('for.the.first.then.renews.automatically.until', { priceString: intro.priceString, introSpanTotal, billed }),
  };
}
