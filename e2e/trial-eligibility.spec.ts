import { test, expect, type Page } from '@playwright/test';
import { PREMIUM_DISPLAY_NAME } from '../src/lib/appName';

// P1-17 asks once per install why the paywall was closed. This spec is about
// other things, so it starts as an install that was already asked
// (e2e/revenue-learning.spec.ts covers the question).
test.beforeEach(async ({ page }) => {
  await page.addInitScript(() => {
    localStorage.setItem('CapacitorStorage.tl_paywall_reason_asked', '{"v":1}');
  });
});

// P1-02: the free trial is only described to an Apple ID RevenueCat confirms
// can still get it. Off-device, useMonetization's web mock stands in for
// checkTrialOrIntroductoryPriceEligibility; `window.__tlMockIntroEligibility`
// picks its answer: eligible (the default), ineligible, unknown, error, or
// loading (never answers).
//
// Kept apart from smoke.spec.ts so the two can change independently.

type MockMode = 'eligible' | 'ineligible' | 'unknown' | 'error' | 'loading';

/** Anything that would promise a trial or intro price. */
const OFFER_COPY = /\d+ (day|week|month|year)s? free|free for \d|trial/i;

async function mockEligibility(page: Page, mode: MockMode) {
  await page.addInitScript(m => {
    (window as { __tlMockIntroEligibility?: string }).__tlMockIntroEligibility = m;
  }, mode);
}

async function setEligibility(page: Page, mode: MockMode) {
  await page.evaluate(m => {
    (window as { __tlMockIntroEligibility?: string }).__tlMockIntroEligibility = m;
  }, mode);
}

/**
 * Finishes first run, then opens the paywall from Settings. First run used
 * to end on the paywall; D11 (P1-12) moved that offer to the first unlock.
 */
async function finishOnboardingToPaywall(page: Page) {
  await page.goto('/');
  await page.getByRole('button', { name: 'Skip', exact: true }).click();
  await page.getByRole('button', { name: 'Get Started' }).click();
  // P1-14: the first item step comes next; leave it for the routine builder.
  await page.getByRole('button', { name: 'Not now' }).click();
  await page.getByRole('button', { name: 'Skip for now' }).click();
  await openPaywallFromSettings(page);
  return paywall(page);
}

function paywall(page: Page) {
  return page.getByRole('dialog', { name: PREMIUM_DISPLAY_NAME });
}

function annualPlan(page: Page) {
  return paywall(page).getByRole('button', { name: /^Subscribe Annual:/ });
}

async function closePaywall(page: Page) {
  await paywall(page).getByRole('button', { name: 'Close' }).click();
  await expect(paywall(page)).not.toBeVisible();
}

async function openPaywallFromSettings(page: Page) {
  await page.getByRole('button', { name: 'Settings' }).click();
  await page.getByRole('button', { name: `Upgrade to ${PREMIUM_DISPLAY_NAME}` }).click();
  await expect(paywall(page)).toBeVisible();
}

async function expectTrialCopy(page: Page) {
  const dialog = paywall(page);
  await expect(annualPlan(page)).toHaveAttribute('data-intro-eligibility', 'eligible');
  await expect(dialog.getByText('7 days free, then $29.99 per year', { exact: true })).toBeVisible();
  await expect(dialog.getByText(/Free for 7 days, then \$29\.99 per year\..*cancel at least 24 hours/)).toBeVisible();
  await expect(annualPlan(page)).toHaveAccessibleName(/^Subscribe Annual: Free for 7 days, then \$29\.99 per year\./);
}

async function expectPlainPrice(page: Page, shownEligibility: string) {
  const dialog = paywall(page);
  // Wait for the answer first, so "no trial" isn't just "not checked yet".
  await expect(annualPlan(page)).toHaveAttribute('data-intro-eligibility', shownEligibility);
  await expect(dialog.getByText(OFFER_COPY)).toHaveCount(0);
  await expect(annualPlan(page)).not.toHaveAccessibleName(OFFER_COPY);
  // The billed amount is still the most prominent thing on the row (3.1.2(c)).
  const price = annualPlan(page).getByText('$29.99', { exact: true });
  await expect(price).toBeVisible();
  await expect(price).toHaveClass(/text-xl/);
  await expect(annualPlan(page).getByText('per year', { exact: true })).toBeVisible();
  await expect(
    dialog.getByText('$29.99 per year. Renews automatically until cancelled — manage or cancel anytime in your App Store settings.')
  ).toBeVisible();
  await expect(dialog.getByText(/\$4\.99 per month\. Renews automatically until cancelled/)).toBeVisible();
}

test.describe('trial eligibility', () => {
  test('an eligible Apple ID is offered the trial, with the price after it', async ({ page }) => {
    await mockEligibility(page, 'eligible');
    await finishOnboardingToPaywall(page);
    await expectTrialCopy(page);
  });

  for (const [mode, shown] of [
    ['ineligible', 'ineligible'],
    ['unknown', 'unknown'],
    ['error', 'unknown'],
    ['loading', 'checking'],
  ] as const) {
    test(`${mode}: shows the plain price and never promises a trial`, async ({ page }) => {
      await mockEligibility(page, mode);
      await finishOnboardingToPaywall(page);
      await expectPlainPrice(page, shown);
    });
  }

  test('an Apple ID that already used the trial can still subscribe', async ({ page }) => {
    await mockEligibility(page, 'ineligible');
    await finishOnboardingToPaywall(page);
    await expectPlainPrice(page, 'ineligible');

    await annualPlan(page).click();
    await expect(paywall(page)).not.toBeVisible();
    await page.getByRole('button', { name: 'Settings' }).click();
    await expect(page.getByText('Active — unlimited locking tasks and routines')).toBeVisible();
  });

  test('opening the paywall re-checks: a failed check at launch recovers', async ({ page }) => {
    await mockEligibility(page, 'error');
    await finishOnboardingToPaywall(page);
    await expectPlainPrice(page, 'unknown');
    await closePaywall(page);

    // Back online, say: the next open asks again and gets an answer.
    await setEligibility(page, 'eligible');
    await openPaywallFromSettings(page);
    await expectTrialCopy(page);
  });

  test('opening the paywall re-checks: a trial used since launch is no longer offered', async ({ page }) => {
    await mockEligibility(page, 'eligible');
    await finishOnboardingToPaywall(page);
    await expectTrialCopy(page);
    await closePaywall(page);

    await setEligibility(page, 'ineligible');
    await openPaywallFromSettings(page);
    await expectPlainPrice(page, 'ineligible');
  });
});
