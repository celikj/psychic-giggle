import { describe, it, expect } from 'vitest';
import { offerCopy, parsePeriod } from './subscriptionCopy';
import { PREMIUM_DISPLAY_NAME } from './appName';

describe('parsePeriod', () => {
  it('reads the ISO 8601 durations StoreKit returns', () => {
    expect(parsePeriod('P1Y')).toEqual({ count: 1, unit: 'YEAR' });
    expect(parsePeriod('P1M')).toEqual({ count: 1, unit: 'MONTH' });
    expect(parsePeriod('P3M')).toEqual({ count: 3, unit: 'MONTH' });
    expect(parsePeriod('P1W')).toEqual({ count: 1, unit: 'WEEK' });
    expect(parsePeriod('P7D')).toEqual({ count: 7, unit: 'DAY' });
  });

  it('returns null rather than guessing', () => {
    expect(parsePeriod(null)).toBeNull();
    expect(parsePeriod(undefined)).toBeNull();
    expect(parsePeriod('')).toBeNull();
    expect(parsePeriod('1 year')).toBeNull();
  });
});

// How an offer is worded once it may be shown, so eligibility is confirmed
// throughout; the next block covers when it may not be shown.
describe('offerCopy', () => {
  it('names the plan and cadence from the period, not the store listing', () => {
    const copy = offerCopy({ priceString: '$29.99', subscriptionPeriod: 'P1Y', title: '7 DAYS FREE!' }, 'eligible');
    expect(copy.planName).toBe('Annual');
    expect(copy.cadence).toBe('per year');
    expect(copy.priceString).toBe('$29.99');
    expect(copy.offerNote).toBeNull();
  });

  it('handles multi-unit periods', () => {
    const copy = offerCopy({ priceString: '$9.99', subscriptionPeriod: 'P3M' }, 'eligible');
    expect(copy.planName).toBe('Every 3 months');
    expect(copy.cadence).toBe('per 3 months');
  });

  // The rejection: a trial must never appear without the amount billed after it.
  it('states the billed amount alongside a free trial', () => {
    const copy = offerCopy({
      priceString: '$29.99',
      subscriptionPeriod: 'P1Y',
      introPrice: { price: 0, priceString: '$0.00', cycles: 1, periodUnit: 'DAY', periodNumberOfUnits: 7 },
    }, 'eligible');
    expect(copy.offerNote).toBe('7 days free, then $29.99 per year');
    expect(copy.terms).toContain('Free for 7 days, then $29.99 per year');
    expect(copy.terms).toContain('cancel at least 24 hours before the trial ends');
  });

  it('states the billed amount alongside discounted introductory pricing', () => {
    const copy = offerCopy({
      priceString: '$4.99',
      subscriptionPeriod: 'P1M',
      introPrice: { price: 0.99, priceString: '$0.99', cycles: 3, periodUnit: 'MONTH', periodNumberOfUnits: 1 },
    }, 'eligible');
    expect(copy.offerNote).toBe('$0.99 for 3 months, then $4.99 per month');
    expect(copy.terms).toContain('$0.99 for the first 3 months, then $4.99 per month');
  });

  it('singularises a one-unit intro period', () => {
    const copy = offerCopy({
      priceString: '$4.99',
      subscriptionPeriod: 'P1M',
      introPrice: { price: 0, priceString: '$0.00', cycles: 1, periodUnit: 'MONTH', periodNumberOfUnits: 1 },
    }, 'eligible');
    expect(copy.offerNote).toBe('1 month free, then $4.99 per month');
  });

  it('never advertises an offer the store did not report', () => {
    const copy = offerCopy({ priceString: '$4.99', subscriptionPeriod: 'P1M', introPrice: null }, 'eligible');
    expect(copy.offerNote).toBeNull();
    expect(copy.terms).toBe(
      '$4.99 per month. Renews automatically until cancelled — manage or cancel anytime in your App Store settings.'
    );
  });

  it('degrades safely when the store gives no period', () => {
    const copy = offerCopy({ priceString: '$4.99', subscriptionPeriod: null, title: PREMIUM_DISPLAY_NAME }, 'eligible');
    expect(copy.planName).toBe(PREMIUM_DISPLAY_NAME);
    expect(copy.cadence).toBe('');
    expect(copy.terms).toContain('$4.99. Renews automatically');
  });
});

describe('offerCopy and trial eligibility', () => {
  const annualWithTrial = {
    priceString: '$29.99',
    subscriptionPeriod: 'P1Y',
    introPrice: { price: 0, priceString: '$0.00', cycles: 1, periodUnit: 'DAY', periodNumberOfUnits: 7 },
  };
  const monthlyWithIntroPrice = {
    priceString: '$4.99',
    subscriptionPeriod: 'P1M',
    introPrice: { price: 0.99, priceString: '$0.99', cycles: 3, periodUnit: 'MONTH', periodNumberOfUnits: 1 },
  };
  const plainAnnual = {
    planName: 'Annual',
    priceString: '$29.99',
    cadence: 'per year',
    offerNote: null,
    terms: '$29.99 per year. Renews automatically until cancelled — manage or cancel anytime in your App Store settings.',
  };

  it('describes the free trial to an eligible Apple ID', () => {
    const copy = offerCopy(annualWithTrial, 'eligible');
    expect(copy.offerNote).toBe('7 days free, then $29.99 per year');
    expect(copy.terms).toMatch(/^Free for 7 days, then \$29\.99 per year\./);
  });

  // Apple charges these users at once; promising a trial would be false.
  it('shows only the plain price to an Apple ID that already used the trial', () => {
    expect(offerCopy(annualWithTrial, 'ineligible')).toEqual(plainAnnual);
  });

  it('shows only the plain price when eligibility is unknown or the check failed', () => {
    expect(offerCopy(annualWithTrial, 'unknown')).toEqual(plainAnnual);
  });

  it('shows only the plain price while eligibility is still loading', () => {
    expect(offerCopy(annualWithTrial, undefined)).toEqual(plainAnnual);
  });

  it('gates discounted introductory pricing the same way', () => {
    expect(offerCopy(monthlyWithIntroPrice, 'eligible').offerNote).toBe('$0.99 for 3 months, then $4.99 per month');
    for (const eligibility of ['ineligible', 'unknown', undefined] as const) {
      const copy = offerCopy(monthlyWithIntroPrice, eligibility);
      expect(copy.offerNote).toBeNull();
      expect(copy.terms).toBe(
        '$4.99 per month. Renews automatically until cancelled — manage or cancel anytime in your App Store settings.'
      );
    }
  });

  // Guideline 3.1.2(c) holds on every branch: the billed amount is always the
  // price, and never missing from the terms.
  it('always states the billed amount, whatever the eligibility', () => {
    for (const eligibility of ['eligible', 'ineligible', 'unknown', undefined] as const) {
      const copy = offerCopy(annualWithTrial, eligibility);
      expect(copy.priceString).toBe('$29.99');
      expect(copy.cadence).toBe('per year');
      expect(copy.terms).toContain('$29.99 per year');
      if (copy.offerNote) expect(copy.offerNote).toContain('$29.99 per year');
    }
  });
});
