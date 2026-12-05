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

// Settings › Block Screen (roadmap P1-03): the shield's preview, color themes
// and custom message. Themes and the message are Premium extras (D4). Off
// device the purchase is mocked and lasts until a reload, which lets these
// tests cover both tiers.

async function skipOnboarding(page: Page) {
  await page.goto('/');
  await page.getByRole('button', { name: 'Skip', exact: true }).click();
  await page.getByRole('button', { name: 'Get Started' }).click();
  // P1-14: the first item step comes next; leave it for the routine builder.
  await page.getByRole('button', { name: 'Not now' }).click();
  await page.getByRole('button', { name: 'Skip for now' }).click();
  // No paywall at the end of setup any more (D11).
  await expect(page.getByRole('dialog', { name: PREMIUM_DISPLAY_NAME })).toHaveCount(0);
}

async function openSettings(page: Page) {
  await page.getByRole('button', { name: 'Settings' }).click();
  await expect(page.getByTestId('shield-preview')).toBeVisible();
}

async function closePaywall(page: Page) {
  await expect(page.getByText(PREMIUM_DISPLAY_NAME).first()).toBeVisible();
  await page.getByRole('button', { name: 'Close' }).click();
}

async function subscribeFromSettings(page: Page) {
  await page.getByRole('button', { name: `Upgrade to ${PREMIUM_DISPLAY_NAME}` }).click();
  await page.getByRole('button', { name: /Subscribe Annual/ }).click();
  await expect(page.getByText('Active — unlimited locking tasks and routines')).toBeVisible();
}

const preview = (page: Page) => page.getByTestId('shield-preview');
const theme = (page: Page, name: RegExp) => page.getByRole('radiogroup', { name: 'Block screen color' }).getByRole('radio', { name });

test.describe('block screen settings', () => {
  test('free users see the default shield and are offered Premium for the extras', async ({ page }) => {
    await skipOnboarding(page);
    await openSettings(page);

    await expect(preview(page)).toHaveAttribute('data-theme', 'ember');
    await expect(page.getByTestId('shield-preview-line')).toHaveText('A new line every day');
    await expect(theme(page, /^Ember$/)).toHaveAttribute('aria-checked', 'true');

    // A Premium theme opens the paywall instead of applying.
    await theme(page, /^Ocean \(Premium\)$/).click();
    await closePaywall(page);
    await expect(preview(page)).toHaveAttribute('data-theme', 'ember');
    await expect(theme(page, /^Ocean/)).toHaveAttribute('aria-checked', 'false');

    // So does the custom message; there is no field to type into.
    await expect(page.getByRole('textbox', { name: 'Block screen message' })).toHaveCount(0);
    await page.getByRole('button', { name: 'Write your own block screen message (Premium)' }).click();
    await closePaywall(page);
  });

  test('Premium users pick a theme and a message, kept across launches', async ({ page }) => {
    await skipOnboarding(page);
    await page.getByRole('button', { name: 'Settings' }).click();
    await subscribeFromSettings(page);

    await theme(page, /^Ocean$/).click();
    await expect(preview(page)).toHaveAttribute('data-theme', 'ocean');
    await expect(theme(page, /^Ocean$/)).toHaveAttribute('aria-checked', 'true');

    const field = page.getByRole('textbox', { name: 'Block screen message' });
    await field.fill('  Go for a walk  first ');
    await page.getByRole('button', { name: 'Save', exact: true }).click();
    await expect(page.getByTestId('shield-preview-line')).toHaveText('Go for a walk first');
    await expect(field).toHaveValue('Go for a walk first');
    await expect(page.getByRole('button', { name: 'Save', exact: true })).toHaveCount(0);

    // The mocked subscription ends with the page; the choices are kept, but
    // a free user sees the default shield...
    await page.reload();
    await openSettings(page);
    await expect(preview(page)).toHaveAttribute('data-theme', 'ember');
    await expect(page.getByTestId('shield-preview-line')).toHaveText('A new line every day');

    // ...and gets them back on subscribing again.
    await subscribeFromSettings(page);
    await expect(preview(page)).toHaveAttribute('data-theme', 'ocean');
    await expect(page.getByTestId('shield-preview-line')).toHaveText('Go for a walk first');
  });

  test('an empty message brings back the daily line', async ({ page }) => {
    await skipOnboarding(page);
    await page.getByRole('button', { name: 'Settings' }).click();
    await subscribeFromSettings(page);

    const field = page.getByRole('textbox', { name: 'Block screen message' });
    await field.fill('Not now');
    await field.press('Enter');
    await expect(page.getByTestId('shield-preview-line')).toHaveText('Not now');

    await field.fill('   ');
    await field.press('Enter');
    await expect(page.getByTestId('shield-preview-line')).toHaveText('A new line every day');
  });
});
