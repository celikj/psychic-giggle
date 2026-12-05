import { test, expect } from '@playwright/test';
import { PREMIUM_DISPLAY_NAME } from '../src/lib/appName';

// Roadmap P1-06 (PR #27 finding): the first-run routine builder must respect
// the free plan's one locking routine, like the Dailies tab does.
test('the routine builder gives a free user one locking routine and adds the rest unlocked', async ({ page }) => {
  await page.goto('/');
  await page.getByRole('button', { name: 'Skip', exact: true }).click();
  await page.getByRole('button', { name: 'Get Started' }).click();
  // P1-14: the first item step comes next; leave it for the routine builder.
  await page.getByRole('button', { name: 'Not now' }).click();
  await expect(page.getByText('Build your routine')).toBeVisible();

  // "Brush teeth" is preselected and locking; also say yes to "Read before
  // sleep?", another locking routine.
  const read = page.getByRole('button', { name: 'Read before sleep?' });
  await expect(read).toHaveAccessibleDescription(/Locks apps from 10:00 PM/);
  await read.click();
  await expect(read).toHaveAccessibleDescription('Locking needs Premium');
  await expect(page.getByRole('button', { name: 'Brush your teeth before bed?' }))
    .toHaveAccessibleDescription(/Locks apps from 9:30 PM/);

  await page.getByRole('button', { name: 'Add 2 dailies' }).click();
  // The builder adds the rest unlocked instead of opening the paywall, and
  // setup no longer ends on it (D11).
  await expect(page.getByRole('dialog', { name: PREMIUM_DISPLAY_NAME })).toHaveCount(0);

  await page.getByRole('button', { name: 'Dailies' }).click();
  await expect(page.getByText('Brush teeth')).toBeVisible();
  await expect(page.getByText('Read before bed')).toBeVisible();
  await expect(page.getByText('Locks from 9:30 PM')).toBeVisible();
  await expect(page.getByText('Locks from 10:00 PM')).toHaveCount(0);
});

// Roadmap P1-15: a locking morning routine is among the first-run choices.
// Exactly one suggestion is preselected (the evening one), and the free plan
// still ends up with one locking routine.
test('a locking morning routine is offered; picked alone it takes the free plan\'s one lock', async ({ page }) => {
  await page.goto('/');
  await page.getByRole('button', { name: 'Skip', exact: true }).click();
  await page.getByRole('button', { name: 'Get Started' }).click();
  // P1-14: the first item step comes next; leave it for the routine builder.
  await page.getByRole('button', { name: 'Not now' }).click();
  await expect(page.getByText('Build your routine')).toBeVisible();

  const evening = page.getByRole('button', { name: 'Brush your teeth before bed?' });
  const morning = page.getByRole('button', { name: 'A morning routine before you check your phone?' });
  // Only the evening routine starts checked.
  await expect(evening).toHaveAttribute('aria-pressed', 'true');
  await expect(morning).toHaveAttribute('aria-pressed', 'false');
  await expect(morning).toHaveAccessibleDescription(/Locks apps from 7:30 AM/);

  // Both picked on the free plan: the evening one keeps the lock.
  await morning.click();
  await expect(morning).toHaveAccessibleDescription('Locking needs Premium');
  await expect(evening).toHaveAccessibleDescription(/Locks apps from 9:30 PM/);

  // Unpick the evening one: the morning routine now gets the lock.
  await evening.click();
  await expect(morning).toHaveAccessibleDescription(/Locks apps from 7:30 AM/);
  await expect(page.getByRole('dialog', { name: PREMIUM_DISPLAY_NAME })).toHaveCount(0);

  await page.getByRole('button', { name: 'Add 1 daily' }).click();
  await expect(page.getByRole('dialog', { name: PREMIUM_DISPLAY_NAME })).toHaveCount(0);
  await page.getByRole('button', { name: 'Dailies' }).click();
  await expect(page.getByText('Morning routine')).toBeVisible();
  await expect(page.getByText('Locks from 7:30 AM')).toBeVisible();
  // Only that one daily was added ("Brush teeth" itself is still offered
  // under Quick start, so look at the cards).
  await expect(page.getByRole('button', { name: 'Check off "Morning routine" for today' })).toBeVisible();
  await expect(page.getByRole('button', { name: 'Check off "Brush teeth" for today' })).toHaveCount(0);
});
