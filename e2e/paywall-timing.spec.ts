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

// Roadmap P1-12: when the paywall opens, and the ways past a free limit.
// - D11: no paywall at the end of first-run setup; offered once after the
//   first unlock instead.
// - D10: finished locking to-dos don't count toward the free per-day limit.
// - At a limit, "Add without locking" keeps the typed item.
// - A per-trigger throttle: after a dismiss, the same limit explains itself
//   inline for a few minutes instead of reopening the paywall.
// - Item stats: past months are a soft, in-place upsell.
//
// Same pinned clock as smoke.spec.ts, so nothing depends on when CI runs.
// The clock keeps ticking from this instant; fastForward skips ahead.
const PINNED_NOW = new Date(2026, 6, 15, 12, 0, 0); // Wed 15 Jul 2026, 12:00 local

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: PINNED_NOW });
});

const paywall = (page: Page) => page.getByRole('dialog', { name: PREMIUM_DISPLAY_NAME });

async function expectNoPaywall(page: Page) {
  await expect(paywall(page)).toHaveCount(0);
}

async function finishFirstRun(page: Page) {
  await page.goto('/');
  await page.getByRole('button', { name: 'Skip', exact: true }).click();
  await page.getByRole('button', { name: 'Get Started' }).click();
  // P1-14: the first item step comes next; leave it for the routine builder.
  await page.getByRole('button', { name: 'Not now' }).click();
  await page.getByRole('button', { name: 'Skip for now' }).click();
  await expect(page.getByText('No tasks yet')).toBeVisible();
}

/** Opens the to-do form, types a title, turns locking on and submits. */
async function submitTask(page: Page, title: string, locking: boolean) {
  await page.getByRole('button', { name: 'Add Task' }).first().click();
  await page.getByPlaceholder('What needs to be done?').fill(title);
  if (locking) await page.getByText('Make this a locking task').click();
  await page.getByRole('button', { name: 'Add Task' }).last().click();
}

/**
 * Lets a timer-driven effect run, then gives React a moment to render, so
 * a "nothing appeared" check isn't made before it could have appeared.
 */
async function letTimersRun(page: Page, ms: number) {
  await page.clock.fastForward(ms);
  await page.waitForTimeout(400);
}

/** The limit explained in place (LimitNotice). */
const limitNote = (page: Page, text: RegExp) => page.getByRole('status').filter({ hasText: text });

test.describe('end of first-run setup (D11)', () => {
  test('ends on the app, not the paywall, and never shows it later on its own', async ({ page }) => {
    await page.goto('/');
    await page.getByRole('button', { name: 'Skip', exact: true }).click();
    await page.getByRole('button', { name: 'Get Started' }).click();
    // P1-14: the first item step comes next; leave it for the routine builder.
    await page.getByRole('button', { name: 'Not now' }).click();
    await expect(page.getByText('Build your routine')).toBeVisible();
    await page.getByRole('button', { name: 'Add 1 daily' }).click();

    await expect(page.getByText('Brush teeth')).toBeVisible();
    await letTimersRun(page, 5000);
    await expectNoPaywall(page);

    await page.reload();
    await page.getByRole('button', { name: 'Dailies' }).click();
    await expect(page.getByText('Brush teeth')).toBeVisible();
    await expectNoPaywall(page);
  });
});

test.describe('first unlock (D11)', () => {
  test('offers Premium once, after the celebration, when completing a locking item lifts the shield', async ({ page }) => {
    // Stand-in for a device with blocking set up (useFirstUnlockOffer).
    await page.addInitScript(() => {
      (window as { __tlMockShield?: boolean }).__tlMockShield = true;
    });
    await finishFirstRun(page);
    await submitTask(page, 'Write report', true);
    await expect(page.getByText('1 left to unlock')).toBeVisible();

    await page.getByRole('button', { name: 'Mark "Write report" as done' }).click();
    await expect(page.getByText('Apps Unlocked!')).toBeVisible();
    // Not on top of the celebration.
    await expectNoPaywall(page);

    await page.clock.fastForward(4000);
    await expect(paywall(page)).toBeVisible({ timeout: 8000 });
    await expect(paywall(page)).toHaveAttribute('data-source', 'first_unlock');
    await expect(paywall(page)).toHaveAttribute('data-trigger', 'proactive');
    // An offer, not a "you hit a limit" wall.
    await expect(paywall(page).getByText(/Free tier is limited to/)).toHaveCount(0);
    await expect(paywall(page).getByRole('button', { name: /without locking/ })).toHaveCount(0);
    await paywall(page).getByRole('button', { name: 'Close' }).click();
    await expectNoPaywall(page);

    // Once: the next unlock doesn't offer it again...
    await page.getByRole('button', { name: 'Mark "Write report" as not done' }).click();
    await page.getByRole('button', { name: 'Mark "Write report" as done' }).click();
    await letTimersRun(page, 5000);
    await expectNoPaywall(page);

    // ...nor after a relaunch (stored per install).
    await page.reload();
    await page.getByRole('button', { name: 'Mark "Write report" as not done' }).click();
    await page.getByRole('button', { name: 'Mark "Write report" as done' }).click();
    await letTimersRun(page, 5000);
    await expectNoPaywall(page);
  });

  test('an unlock undone during the celebration is not an unlock', async ({ page }) => {
    await page.addInitScript(() => {
      (window as { __tlMockShield?: boolean }).__tlMockShield = true;
    });
    await finishFirstRun(page);
    await submitTask(page, 'Write report', true);
    await page.getByRole('button', { name: 'Mark "Write report" as done' }).click();
    await page.getByRole('button', { name: 'Mark "Write report" as not done' }).click();
    await letTimersRun(page, 5000);
    await expectNoPaywall(page);

    // Still owed: the next real unlock offers it.
    await page.getByRole('button', { name: 'Mark "Write report" as done' }).click();
    await page.clock.fastForward(4000);
    await expect(paywall(page)).toBeVisible({ timeout: 8000 });
    await expect(paywall(page)).toHaveAttribute('data-source', 'first_unlock');
  });

  test('completing a locking item with no shield to lift (Screen Time not set up) offers nothing', async ({ page }) => {
    await finishFirstRun(page);
    await submitTask(page, 'Write report', true);
    await page.getByRole('button', { name: 'Mark "Write report" as done' }).click();
    await expect(page.getByText('Apps Unlocked!')).toBeVisible();
    await letTimersRun(page, 5000);
    await expectNoPaywall(page);
  });
});

test.describe('free limits', () => {
  test('locking to-dos: "Add without locking" keeps the typed to-do, and finished ones free the slot (D10)', async ({ page }) => {
    await finishFirstRun(page);
    await submitTask(page, 'Write report', true);
    await expect(page.getByText('1 left to unlock')).toBeVisible();

    // A second open locking to-do is over the free limit.
    await submitTask(page, 'Call the bank', true);
    await expect(paywall(page)).toBeVisible();
    await expect(paywall(page)).toHaveAttribute('data-source', 'locking');
    await expect(paywall(page)).toHaveAttribute('data-trigger', 'limit');
    await expect(paywall(page).getByText(/Free tier is limited to/)).toBeVisible();
    // The purchase stays the main action, with its price (3.1.2(c)).
    await expect(paywall(page).getByRole('button', { name: /^Subscribe Annual:/ })).toBeVisible();

    await paywall(page).getByRole('button', { name: 'Add without locking' }).click();
    await expectNoPaywall(page);
    // Kept as typed, just not locking.
    await expect(page.getByText('Call the bank')).toBeVisible();
    await expect(page.getByText('1 left to unlock')).toBeVisible();
    await expect(page.getByText('Lock', { exact: true })).toHaveCount(1);
    await expect(page.getByPlaceholder('What needs to be done?')).toHaveCount(0);

    // D10: once the locking to-do is done, the next one fits.
    await page.getByRole('button', { name: 'Mark "Write report" as done' }).click();
    await submitTask(page, 'Pay rent', true);
    await expectNoPaywall(page);
    await expect(page.getByText('Pay rent')).toBeVisible();
    await expect(page.getByText('1 left to unlock')).toBeVisible();
  });

  test('locking dailies: a locking suggestion over the limit can be added without locking', async ({ page }) => {
    await finishFirstRun(page);
    await page.getByRole('button', { name: 'Dailies' }).click();
    await page.getByRole('button', { name: /Brush teeth/ }).click();
    await expect(page.getByText('Locks from 9:00 PM')).toBeVisible();

    // "Do laundry" is a locking suggestion too: one locking daily is free.
    await page.getByRole('button', { name: /Do laundry/ }).click();
    await expect(paywall(page)).toBeVisible();
    await expect(paywall(page)).toHaveAttribute('data-source', 'daily');
    await paywall(page).getByRole('button', { name: 'Add "Do laundry" without locking' }).click();
    await expectNoPaywall(page);
    await expect(page.getByRole('button', { name: 'Check off "Do laundry" for today' })).toBeVisible();
    await expect(page.getByText('Locks all day')).toHaveCount(0);
  });
});

test.describe('throttle', () => {
  test('after a dismiss the same limit explains itself in place for a few minutes, then opens again', async ({ page }) => {
    await finishFirstRun(page);
    await submitTask(page, 'Write report', true);

    await submitTask(page, 'Call the bank', true);
    await expect(paywall(page)).toBeVisible();
    await paywall(page).getByRole('button', { name: 'Close' }).click();
    await expectNoPaywall(page);
    // The form and what was typed are still there.
    await expect(page.getByPlaceholder('What needs to be done?')).toHaveValue('Call the bank');

    // Retrying right away: no second paywall, the limit is explained inline.
    await page.getByRole('button', { name: 'Add Task' }).last().click();
    await expect(limitNote(page, /open locking to-do per day/)).toBeVisible();
    await expectNoPaywall(page);

    // "See Premium" there is a deliberate tap: never held back.
    await limitNote(page, /open locking to-do per day/).getByRole('button', { name: 'See Premium' }).click();
    await expect(paywall(page)).toBeVisible();
    await expect(paywall(page)).toHaveAttribute('data-trigger', 'user');
    // Still at the limit, so its way out is offered too.
    await expect(paywall(page).getByRole('button', { name: 'Add without locking' })).toBeVisible();
    await paywall(page).getByRole('button', { name: 'Close' }).click();

    // Once the window has passed, the limit opens the paywall again.
    await page.clock.fastForward('05:01');
    await page.getByRole('button', { name: 'Add Task' }).last().click();
    await expect(paywall(page)).toBeVisible();
    await expect(paywall(page)).toHaveAttribute('data-trigger', 'limit');
    await paywall(page).getByRole('button', { name: 'Close' }).click();

    // The inline note's own "Add without locking" keeps the to-do too.
    await page.getByRole('button', { name: 'Add Task' }).last().click();
    await limitNote(page, /open locking to-do per day/).getByRole('button', { name: 'Add without locking' }).click();
    await expect(page.getByText('Call the bank')).toBeVisible();
    await expect(page.getByText('Lock', { exact: true })).toHaveCount(1);
  });

  test('editing to locking while held back offers "Save without locking", keeping the edit', async ({ page }) => {
    await finishFirstRun(page);
    await submitTask(page, 'Write report', true);
    await submitTask(page, 'Call bank', false);

    await page.getByRole('button', { name: 'Edit "Call bank"' }).click();
    await page.getByPlaceholder('What needs to be done?').fill('Call the bank');
    await page.getByText('Make this a locking task').click();
    await page.getByRole('button', { name: 'Save Changes' }).click();
    await expect(paywall(page)).toBeVisible();
    await expect(paywall(page).getByRole('button', { name: 'Save without locking' })).toBeVisible();
    await paywall(page).getByRole('button', { name: 'Close' }).click();

    await page.getByRole('button', { name: 'Save Changes' }).click();
    await expectNoPaywall(page);
    await limitNote(page, /open locking to-do per day/).getByRole('button', { name: 'Save without locking' }).click();
    await expect(page.getByText('Call the bank')).toBeVisible();
    await expect(page.getByText('Lock', { exact: true })).toHaveCount(1);
  });

  test('locking dailies: the form explains the limit in place after a dismiss', async ({ page }) => {
    await finishFirstRun(page);
    await page.getByRole('button', { name: 'Dailies' }).click();
    await page.getByRole('button', { name: /Brush teeth/ }).click();

    await page.getByRole('button', { name: 'Add Daily' }).first().click();
    await page.getByPlaceholder('Daily routine name...').fill('Stretch');
    await page.getByText('Make this a locking daily').click();
    await page.getByRole('button', { name: 'Add Daily' }).last().click();
    await expect(paywall(page)).toBeVisible();
    await paywall(page).getByRole('button', { name: 'Close' }).click();

    await page.getByRole('button', { name: 'Add Daily' }).last().click();
    await expectNoPaywall(page);
    await expect(limitNote(page, /locking daily/)).toBeVisible();
    // A change made while the note is up is what gets saved.
    await page.getByPlaceholder('Daily routine name...').fill('Stretch for 5 minutes');
    await limitNote(page, /locking daily/).getByRole('button', { name: 'Add without locking' }).click();
    await expect(page.getByRole('button', { name: 'Check off "Stretch for 5 minutes" for today' })).toBeVisible();
    await expect(page.getByText('Locks all day')).toHaveCount(0);
  });

  test('the Upgrade row in Settings always opens, even right after a dismiss', async ({ page }) => {
    await finishFirstRun(page);
    await page.getByRole('button', { name: 'Settings' }).click();
    for (let i = 0; i < 3; i++) {
      await page.getByRole('button', { name: `Upgrade to ${PREMIUM_DISPLAY_NAME}` }).click();
      await expect(paywall(page)).toBeVisible();
      await expect(paywall(page)).toHaveAttribute('data-source', 'settings');
      await paywall(page).getByRole('button', { name: 'Close' }).click();
      await expectNoPaywall(page);
    }
  });
});

test.describe('item stats', () => {
  test('past months are a soft upsell in place; "See Premium" opens the paywall above the sheet', async ({ page }) => {
    await finishFirstRun(page);
    await page.getByRole('button', { name: 'Habits' }).click();
    await page.getByRole('button', { name: /Meditate/ }).click();
    await page.getByRole('button', { name: 'View stats for "Meditate"' }).click();
    await expect(page.getByText('July 2026', { exact: true })).toBeVisible();

    await page.getByRole('button', { name: 'Previous month (Premium)' }).click();
    const note = page.getByText('Past months are part of Premium');
    await expect(note).toBeVisible();
    // Non-blocking: no paywall, and this month's stats stay on screen.
    await expectNoPaywall(page);
    await expect(page.getByText('July 2026', { exact: true })).toBeVisible();
    await page.getByRole('button', { name: 'Dismiss Premium note' }).click();
    await expect(note).toHaveCount(0);

    await page.getByRole('button', { name: 'Previous month (Premium)' }).click();
    await page.getByRole('button', { name: 'See Premium' }).click();
    await expect(paywall(page)).toBeVisible();
    await expect(paywall(page)).toHaveAttribute('data-source', 'stats');
    await expect(paywall(page)).toHaveAttribute('data-trigger', 'user');
    await expect(paywall(page).getByText(/Free tier is limited to/)).toHaveCount(0);
    // Clickable, so on top: the sheet used to cover the paywall it opened.
    await paywall(page).getByRole('button', { name: 'Close' }).click();
    await expectNoPaywall(page);
    await expect(page.getByText('Detailed Statistics')).toBeVisible();

    // A deliberate tap again right away still opens it.
    await page.getByRole('button', { name: 'See Premium' }).click();
    await expect(paywall(page)).toBeVisible();
  });

  test('on dailies too, with its own source', async ({ page }) => {
    await finishFirstRun(page);
    await page.getByRole('button', { name: 'Dailies' }).click();
    await page.getByRole('button', { name: /Walk the dog/ }).click();
    await page.getByRole('button', { name: 'View stats for "Walk the dog"' }).click();
    await page.getByRole('button', { name: 'Previous month (Premium)' }).click();
    await expectNoPaywall(page);
    await page.getByRole('button', { name: 'See Premium' }).click();
    await expect(paywall(page)).toHaveAttribute('data-source', 'stats');
  });
});
