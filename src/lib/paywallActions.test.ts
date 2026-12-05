import { describe, it, expect } from 'vitest';
import {
  OFFERINGS_ATTEMPTS,
  OFFERINGS_RETRY_STEP_MS,
  createPaywallActionGate,
  defaultPackage,
  offeringsRetryDelayMs,
  offeringsUnavailableReason,
  orderPackages,
  presentPaywall,
  settlePaywall,
  stepAfterResult,
  type PackageLike,
} from './paywallActions';
import {
  classifyPurchaseError,
  classifyRestoreError,
  outcomeFromCustomerInfo,
  restoreResultFromCustomerInfo,
} from './purchases';

/** Customer info shaped as RevenueCat returns it. */
const info = (premium?: { periodType?: string }) => ({
  entitlements: { active: premium ? { premium } : {} },
});

describe('stepAfterResult: a purchase', () => {
  it('closes as converted when the entitlement arrives, and tells a trial from a paid purchase', () => {
    expect(stepAfterResult(outcomeFromCustomerInfo(info({ periodType: 'TRIAL' })))).toEqual({
      kind: 'converted',
      started: 'trial',
      message: null,
    });
    expect(stepAfterResult(outcomeFromCustomerInfo(info({ periodType: 'NORMAL' })))).toEqual({
      kind: 'converted',
      started: 'purchased',
      message: null,
    });
  });

  // Parity with PR #27: a plain cancel is silent. No alert, no notice.
  it('is silent when the user cancels the App Store sheet', () => {
    expect(stepAfterResult(classifyPurchaseError({ code: '1', message: 'Purchase was cancelled.' }))).toEqual({
      kind: 'silent',
      pending: false,
    });
    expect(stepAfterResult(classifyPurchaseError({ userCancelled: true }))).toEqual({ kind: 'silent', pending: false });
  });

  // Ask to Buy: not a failure. The paywall stays open and says what happens next.
  it('stays open with an info notice when the purchase is pending, and remembers that it is', () => {
    const step = stepAfterResult(classifyPurchaseError({ code: '20' }));
    expect(step).toMatchObject({ kind: 'notice', tone: 'info', pending: true });
    expect(step.kind === 'notice' && step.text).toMatch(/waiting for approval/);
  });

  it('shows a failure with its own message', () => {
    expect(stepAfterResult(classifyPurchaseError({ code: '10' }))).toMatchObject({ kind: 'notice', tone: 'error', pending: false });
    expect(stepAfterResult(outcomeFromCustomerInfo(info()))).toMatchObject({ kind: 'notice', tone: 'error' });
  });

  it('is silent for a failure that has nothing to say', () => {
    expect(stepAfterResult({ outcome: 'failed', code: 'in_progress' })).toEqual({ kind: 'silent', pending: false });
  });
});

describe('stepAfterResult: a restore', () => {
  it('closes as converted when a subscription is restored', () => {
    const step = stepAfterResult(restoreResultFromCustomerInfo(info({ periodType: 'NORMAL' })));
    expect(step).toMatchObject({ kind: 'converted', started: 'restored' });
    expect(step.kind === 'converted' && step.message).toBe('Premium restored.');
  });

  it('is information, not an error, when the Apple Account has no subscription', () => {
    const step = stepAfterResult(restoreResultFromCustomerInfo(info()));
    expect(step).toMatchObject({ kind: 'notice', tone: 'info', pending: false });
    expect(step.kind === 'notice' && step.text).toMatch(/No active .* subscription was found/);
  });

  it('shows a restore failure as an error', () => {
    expect(stepAfterResult(classifyRestoreError({ code: '16' }))).toMatchObject({ kind: 'notice', tone: 'error' });
    expect(stepAfterResult(classifyRestoreError({ code: '10' }))).toMatchObject({ kind: 'notice', tone: 'error' });
  });
});

describe('the double-tap guard', () => {
  it('admits one action and refuses the next until the first has ended', () => {
    const gate = createPaywallActionGate();
    expect(gate.busy).toBe(false);
    expect(gate.tryBegin('purchase')).toBe(true);
    expect(gate.busy).toBe(true);
    expect(gate.current).toBe('purchase');
    // A second tap on a plan while the App Store sheet is opening.
    expect(gate.tryBegin('purchase')).toBe(false);
    // Restore shares the gate: one store action at a time.
    expect(gate.tryBegin('restore')).toBe(false);
    gate.end();
    expect(gate.busy).toBe(false);
    expect(gate.tryBegin('restore')).toBe(true);
    gate.end();
  });

  it('releases on end whatever happened, and tolerates an end without a begin', () => {
    const gate = createPaywallActionGate();
    gate.end();
    expect(gate.busy).toBe(false);
    expect(gate.tryBegin('purchase')).toBe(true);
    gate.end();
    expect(gate.tryBegin('purchase')).toBe(true);
  });

  it('is independent per paywall', () => {
    const first = createPaywallActionGate();
    const second = createPaywallActionGate();
    expect(first.tryBegin('purchase')).toBe(true);
    expect(second.tryBegin('purchase')).toBe(true);
  });
});

describe('orderPackages', () => {
  const pkg = (identifier: string, packageType?: string): PackageLike => ({ identifier, packageType });

  it('puts the annual plan first and the monthly second, whatever the store order', () => {
    const ordered = orderPackages([pkg('$rc_monthly', 'MONTHLY'), pkg('$rc_annual', 'ANNUAL')]);
    expect(ordered.map(p => p.identifier)).toEqual(['$rc_annual', '$rc_monthly']);
  });

  it('leaves every other package in the store order, after the two', () => {
    const ordered = orderPackages([
      pkg('$rc_custom', 'CUSTOM'),
      pkg('$rc_monthly', 'MONTHLY'),
      pkg('$rc_lifetime', 'LIFETIME'),
      pkg('$rc_annual', 'ANNUAL'),
    ]);
    expect(ordered.map(p => p.identifier)).toEqual(['$rc_annual', '$rc_monthly', '$rc_custom', '$rc_lifetime']);
  });

  // D5: code must still handle annual-only and annual + monthly.
  it('handles an offering with one plan, or none', () => {
    expect(orderPackages([pkg('$rc_annual', 'ANNUAL')]).map(p => p.identifier)).toEqual(['$rc_annual']);
    expect(orderPackages([pkg('$rc_monthly', 'MONTHLY')]).map(p => p.identifier)).toEqual(['$rc_monthly']);
    expect(orderPackages([])).toEqual([]);
  });

  it('reads the type case-insensitively and leaves a missing one last', () => {
    const ordered = orderPackages([pkg('x'), pkg('a', 'annual'), pkg('m', 'monthly')]);
    expect(ordered.map(p => p.identifier)).toEqual(['a', 'm', 'x']);
  });

  it('does not change the input', () => {
    const input = [pkg('$rc_monthly', 'MONTHLY'), pkg('$rc_annual', 'ANNUAL')];
    orderPackages(input);
    expect(input.map(p => p.identifier)).toEqual(['$rc_monthly', '$rc_annual']);
  });
});

describe('defaultPackage', () => {
  const annual = { identifier: '$rc_annual', packageType: 'ANNUAL' };
  const monthly = { identifier: '$rc_monthly', packageType: 'MONTHLY' };

  it('is the annual plan when the offering has one, else the first row', () => {
    expect(defaultPackage([monthly, annual])).toEqual(annual);
    expect(defaultPackage([monthly])).toEqual(monthly);
    expect(defaultPackage([])).toBeNull();
  });
});

describe('offerings retries', () => {
  it('reads the offerings three times, waiting a little longer between each', () => {
    expect(OFFERINGS_ATTEMPTS).toBe(3);
    expect(OFFERINGS_RETRY_STEP_MS).toBe(1500);
    expect(offeringsRetryDelayMs(1)).toBe(1500);
    expect(offeringsRetryDelayMs(2)).toBe(3000);
  });

  it('does not wait after the last attempt, or for a number that is not an attempt', () => {
    expect(offeringsRetryDelayMs(OFFERINGS_ATTEMPTS)).toBe(0);
    expect(offeringsRetryDelayMs(0)).toBe(0);
    expect(offeringsRetryDelayMs(4)).toBe(0);
    expect(offeringsRetryDelayMs(1.5)).toBe(0);
    expect(offeringsRetryDelayMs(Number.NaN)).toBe(0);
  });
});

describe('offeringsUnavailableReason: stable codes, never a sentence', () => {
  it('is an error when the SDK threw', () => {
    expect(offeringsUnavailableReason({ error: new Error('offline'), hasCurrentOffering: false })).toBe('error');
    expect(offeringsUnavailableReason({ error: { code: '35' }, hasCurrentOffering: true })).toBe('error');
  });

  // "Fix the dashboard" against "fix App Store Connect".
  it('separates a missing current offering from one without purchasable products', () => {
    expect(offeringsUnavailableReason({ error: null, hasCurrentOffering: false })).toBe('no_offering');
    expect(offeringsUnavailableReason({ hasCurrentOffering: true })).toBe('empty_offering');
  });
});

describe('presentPaywall', () => {
  it('opens for a free user when no paywall is open', () => {
    expect(presentPaywall({ open: false, isPremium: false })).toEqual({ presented: true, resolution: null });
  });

  it('refuses a second paywall, silently', () => {
    expect(presentPaywall({ open: true, isPremium: false })).toEqual({ presented: false, resolution: null });
    expect(presentPaywall({ open: true, isPremium: true })).toEqual({ presented: false, resolution: null });
  });

  it('never shows an offer to a subscriber: the request resolves converted at once', () => {
    expect(presentPaywall({ open: false, isPremium: true })).toEqual({ presented: false, resolution: { outcome: 'converted' } });
  });
});

describe('settlePaywall: what the caller makes of the resolution', () => {
  it('a paywall that never appeared is not a close', () => {
    expect(settlePaywall({ outcome: 'failed' })).toEqual({ shown: false });
  });

  it('a conversion closes the paywall as converted, with nothing else to pass on', () => {
    expect(settlePaywall({ outcome: 'converted' })).toEqual({
      shown: true,
      outcome: 'converted',
      via: null,
      purchaseInFlight: false,
      purchasePending: false,
    });
  });

  it('a dismiss carries how it closed and what was still running', () => {
    expect(settlePaywall({ outcome: 'dismissed', via: 'close', purchaseInFlight: true, purchasePending: true })).toEqual({
      shown: true,
      outcome: 'dismissed',
      via: 'close',
      purchaseInFlight: true,
      purchasePending: true,
    });
    expect(settlePaywall({ outcome: 'dismissed', via: 'without_locking' })).toEqual({
      shown: true,
      outcome: 'dismissed',
      via: 'without_locking',
      purchaseInFlight: false,
      purchasePending: false,
    });
  });
});
