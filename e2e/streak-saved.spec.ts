import { test, expect, type Page } from '@playwright/test';
import { PREMIUM_DISPLAY_NAME } from '../src/lib/appName';

// Roadmap P1-15: the automatic streak freeze at the first open of a day is
// announced once, briefly, with what is left of the month's freezes. The
// wording is unit tested (src/lib/streakInsurance.test.ts); this covers the
// moment it is shown.

const MONDAY = new Date(2026, 6, 13, 12, 0, 0); // Mon 13 Jul 2026, 12:00 local
const TUESDAY = new Date(2026, 6, 14, 12, 0, 0); // Tue 14 Jul 2026, 12:00 local
const WEDNESDAY = new Date(2026, 6, 15, 12, 0, 0); // Wed 15 Jul 2026, 12:00 local

async function skipOnboarding(page: Page) {
  await page.getByRole('button', { name: 'Skip', exact: true }).click();
  await page.getByRole('button', { name: 'Get Started' }).click();
  // P1-14: the first item step comes next; leave it for the routine builder.
  await page.getByRole('button', { name: 'Not now' }).click();
  await page.getByRole('button', { name: 'Skip for now' }).click();
}

const savedNote = (page: Page) => page.getByRole('status').filter({ hasText: /streaks? saved/i });

async function checkOffHabit(page: Page, title: string) {
  await page.getByRole('button', { name: `Check off "${title}" for today` }).click();
  await expect(page.getByRole('button', { name: `Uncheck "${title}" for today` })).toBeVisible();
}

/** The flame badge on a habit's card. */
const streakBadge = (page: Page, title: string) =>
  page.getByRole('button', { name: `Edit habit "${title}"` }).first().locator('span.text-orange-400');

test.beforeEach(async ({ page }) => {
  // A Monday, midday, so "yesterday" and "the day before" below are stable.
  await page.clock.install({ time: MONDAY });
  await page.goto('/');
  await skipOnboarding(page);
});

test('a streak rescued by an automatic freeze is announced on the next open, with the freezes left', async ({ page }) => {
  // A habit done on Monday, missed on Tuesday.
  await page.getByRole('button', { name: 'Habits' }).click();
  await page.getByRole('button', { name: /Meditate/ }).click();
  await checkOffHabit(page, 'Meditate');
  await expect(streakBadge(page, 'Meditate')).toHaveText('1');

  // First open on Wednesday: the freeze for Tuesday is applied at launch,
  // and the note is shown wherever the app lands (the To-Dos tab).
  await page.clock.setSystemTime(WEDNESDAY);
  await page.reload();

  const note = savedNote(page);
  await expect(note).toContainText('Streak saved');
  // The free plan's single freeze is used up by it.
  await expect(note).toContainText('A freeze kept it going — no freezes left this month.');

  // Brief: it goes away by itself (4 s, past the store's half-minute tick).
  await page.clock.fastForward(4_100);
  await expect(note).toHaveCount(0);

  // The freeze itself is on the record: Tuesday now counts for the streak.
  await page.getByRole('button', { name: 'Habits' }).click();
  await expect(page.getByRole('button', { name: 'Check off "Meditate" for today' })).toBeVisible();
  await expect(streakBadge(page, 'Meditate')).toHaveText('2');

  // Said once, not again on a later tick or revisit.
  await page.clock.fastForward(31_000);
  await page.getByRole('button', { name: 'To-Dos' }).click();
  await page.getByRole('button', { name: 'Habits' }).click();
  await expect(savedNote(page)).toHaveCount(0);
});

test('several streaks rescued at once are one message (Premium has three freezes)', async ({ page }) => {
  // Two habits done on Monday, both missed on Tuesday. Premium is in memory
  // only on the web build, so the day rolls over in this session rather than
  // by reopening the app.
  await page.getByRole('button', { name: 'Settings' }).click();
  await page.getByRole('button', { name: `Upgrade to ${PREMIUM_DISPLAY_NAME}` }).click();
  await page.getByRole('button', { name: /Subscribe Annual/ }).click();
  await expect(page.getByText('Active — unlimited locking tasks and routines')).toBeVisible();

  await page.getByRole('button', { name: 'Habits' }).click();
  await page.getByRole('button', { name: /Meditate/ }).click();
  await page.getByRole('button', { name: /Drink water/ }).click();
  await checkOffHabit(page, 'Meditate');
  await checkOffHabit(page, 'Drink water');
  await expect(savedNote(page)).toHaveCount(0);

  // Wednesday; the store re-reads the day on its half-minute tick.
  await page.clock.setSystemTime(WEDNESDAY);
  await page.clock.fastForward(31_000);

  const note = savedNote(page);
  await expect(note).toContainText('2 streaks saved');
  await expect(note).toContainText('2 freezes kept them going — 1 freeze left this month.');
});

test('nothing is announced when there was nothing to rescue', async ({ page }) => {
  // A habit done on Monday and a habit never done: opened on Tuesday, the
  // day after a done day, neither has a missed day to freeze.
  await page.getByRole('button', { name: 'Habits' }).click();
  await page.getByRole('button', { name: /Meditate/ }).click();
  await page.getByRole('button', { name: /Drink water/ }).click();
  await checkOffHabit(page, 'Meditate');

  await page.clock.setSystemTime(TUESDAY);
  await page.reload();
  await page.getByRole('button', { name: 'Habits' }).click();
  await expect(page.getByRole('button', { name: 'Check off "Meditate" for today' })).toBeVisible();
  await expect(page.getByRole('button', { name: 'Check off "Drink water" for today' })).toBeVisible();
  await expect(savedNote(page)).toHaveCount(0);
});
