import { test, expect } from '@playwright/test';
import { PREMIUM_DISPLAY_NAME } from '../src/lib/appName';

// Roadmap P1-06 (PR #27 finding): the first-run routine builder must respect
// the free plan's one locking routine, like the Dailies tab does.
test('the routine builder gives a free user one locking routine and adds the rest unlocked', async ({ page }) => {
  await page.goto('/');
  await page.getByRole('button', { name: 'Skip', exact: true }).click();
  await page.getByRole('button', { name: 'Get Started' }).click();
  await expect(page.getByText('Build your routine')).toBeVisible();

  // "Brush teeth" is preselected and locking; also say yes to "Read before sleep?",
  // the builder's second locking routine.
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
