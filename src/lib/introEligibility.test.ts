import { describe, it, expect } from 'vitest';
import { INTRO_ELIGIBILITY_STATUS } from '@revenuecat/purchases-capacitor';
import {
  eligibilityFromStatus,
  eligibilityFromResult,
  eligibilityAfterError,
  productIdsToCheck,
  RC_INTRO_ELIGIBILITY_STATUS,
} from './introEligibility';
import { offerCopy } from './subscriptionCopy';

describe('RC_INTRO_ELIGIBILITY_STATUS', () => {
  // Mirrored so the pure module needn't import the SDK; an SDK update that
  // renumbered the enum would otherwise silently flip the mapping.
  it('matches the installed SDK enum', () => {
    expect(RC_INTRO_ELIGIBILITY_STATUS).toEqual({
      UNKNOWN: INTRO_ELIGIBILITY_STATUS.INTRO_ELIGIBILITY_STATUS_UNKNOWN,
      INELIGIBLE: INTRO_ELIGIBILITY_STATUS.INTRO_ELIGIBILITY_STATUS_INELIGIBLE,
      ELIGIBLE: INTRO_ELIGIBILITY_STATUS.INTRO_ELIGIBILITY_STATUS_ELIGIBLE,
      NO_INTRO_OFFER_EXISTS: INTRO_ELIGIBILITY_STATUS.INTRO_ELIGIBILITY_STATUS_NO_INTRO_OFFER_EXISTS,
    });
  });
});

describe('eligibilityFromStatus', () => {
  it('maps eligible', () => {
    expect(eligibilityFromStatus(2)).toBe('eligible');
    expect(eligibilityFromStatus('2')).toBe('eligible');
  });

  it('maps ineligible, and "no intro offer" to ineligible', () => {
    expect(eligibilityFromStatus(1)).toBe('ineligible');
    expect(eligibilityFromStatus(3)).toBe('ineligible');
  });

  it('maps unknown, and anything unrecognised, to unknown', () => {
    expect(eligibilityFromStatus(0)).toBe('unknown');
    for (const odd of [undefined, null, '', ' ', 'eligible', 4, -1, 2.5, NaN, true, {}, []]) {
      expect(eligibilityFromStatus(odd)).toBe('unknown');
    }
  });
});

describe('eligibilityFromResult', () => {
  it('reads the per-product map the SDK resolves with', () => {
    const result = {
      tasklock_annual: { status: 2, description: 'ELIGIBLE' },
      tasklock_monthly: { status: 3, description: 'NO_INTRO_OFFER_EXISTS' },
    };
    expect(eligibilityFromResult(['tasklock_annual', 'tasklock_monthly'], result)).toEqual({
      tasklock_annual: 'eligible',
      tasklock_monthly: 'ineligible',
    });
  });

  it('reports an Apple ID that already used the trial as ineligible', () => {
    expect(eligibilityFromResult(['tasklock_annual'], { tasklock_annual: { status: 1, description: '' } })).toEqual({
      tasklock_annual: 'ineligible',
    });
  });

  it('reports unknown as unknown', () => {
    expect(eligibilityFromResult(['tasklock_annual'], { tasklock_annual: { status: 0, description: '' } })).toEqual({
      tasklock_annual: 'unknown',
    });
  });

  it('marks requested products missing from the result as unknown', () => {
    expect(eligibilityFromResult(['a', 'b'], { a: { status: 2 } })).toEqual({ a: 'eligible', b: 'unknown' });
  });

  it('ignores products that were not asked about', () => {
    expect(eligibilityFromResult(['a'], { a: { status: 1 }, other: { status: 2 } })).toEqual({ a: 'ineligible' });
  });

  it('treats a malformed result as unknown for every product', () => {
    for (const bad of [null, undefined, 'oops', 42, [], { a: null }, { a: 2 }, { a: { description: 'no status' } }]) {
      expect(eligibilityFromResult(['a'], bad)).toEqual({ a: 'unknown' });
    }
  });

  it('does not read inherited properties as products', () => {
    expect(eligibilityFromResult(['toString'], {})).toEqual({ toString: 'unknown' });
  });
});

describe('eligibilityAfterError', () => {
  it('confirms nothing when the check fails', () => {
    expect(eligibilityAfterError(['a', 'b'])).toEqual({ a: 'unknown', b: 'unknown' });
    expect(eligibilityAfterError([])).toEqual({});
  });
});

describe('productIdsToCheck', () => {
  it('collects each product identifier once, skipping blanks', () => {
    expect(productIdsToCheck([
      { identifier: 'tasklock_annual' },
      { identifier: 'tasklock_monthly' },
      { identifier: 'tasklock_annual' },
      { identifier: '' },
      { identifier: null },
      {},
      null,
      undefined,
    ])).toEqual(['tasklock_annual', 'tasklock_monthly']);
  });
});

// The whole path the paywall takes: SDK result -> map -> copy.
describe('paywall copy from an eligibility check', () => {
  const annual = {
    identifier: 'tasklock_annual',
    priceString: '$29.99',
    subscriptionPeriod: 'P1Y',
    introPrice: { price: 0, priceString: '$0.00', cycles: 1, periodUnit: 'DAY', periodNumberOfUnits: 7 },
  };
  const copyAfter = (result: unknown) =>
    offerCopy(annual, eligibilityFromResult([annual.identifier], result)[annual.identifier]);

  it('eligible: states the trial and the price after it', () => {
    expect(copyAfter({ tasklock_annual: { status: 2 } }).offerNote).toBe('7 days free, then $29.99 per year');
  });

  it('ineligible: plain price, no trial', () => {
    const copy = copyAfter({ tasklock_annual: { status: 1 } });
    expect(copy.offerNote).toBeNull();
    expect(copy.terms).not.toMatch(/free|trial/i);
  });

  it('unknown: plain price, no trial', () => {
    const copy = copyAfter({ tasklock_annual: { status: 0 } });
    expect(copy.offerNote).toBeNull();
    expect(copy.terms).not.toMatch(/free|trial/i);
  });

  it('error: plain price, no trial', () => {
    const copy = offerCopy(annual, eligibilityAfterError([annual.identifier])[annual.identifier]);
    expect(copy.offerNote).toBeNull();
    expect(copy.terms).not.toMatch(/free|trial/i);
  });

  it('still loading (no entry yet): plain price, no trial', () => {
    const notChecked: Record<string, 'eligible' | 'ineligible' | 'unknown'> = {};
    const copy = offerCopy(annual, notChecked[annual.identifier]);
    expect(copy.offerNote).toBeNull();
    expect(copy.terms).not.toMatch(/free|trial/i);
  });
});
