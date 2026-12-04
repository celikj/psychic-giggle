import { test, expect, type Page } from '@playwright/test';
import { PREMIUM_DISPLAY_NAME } from '../src/lib/appName';

// Roadmap P1-15: what's gating apps sits on top of the Tasks and Dailies
// lists, as a stable partition — the user's own order is kept inside each
// group. The rule itself is unit tested (src/lib/storeLogic.test.ts); this
// covers the wiring in the two views, including drag-to-reorder.

// Same anchor as smoke.spec.ts, so nothing depends on when CI runs.
const PINNED_NOW = new Date(2026, 6, 15, 12, 0, 0); // Wed 15 Jul 2026, 12:00 local

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: PINNED_NOW });
});

async function skipOnboarding(page: Page) {
  await page.goto('/');
  await page.getByRole('button', { name: 'Skip', exact: true }).click();
  await page.getByRole('button', { name: 'Get Started' }).click();
  await page.getByRole('button', { name: 'Skip for now' }).click();
}

async function addToDo(page: Page, title: string, locking = false) {
  await page.getByRole('button', { name: 'Add Task' }).first().click();
  await page.getByPlaceholder('What needs to be done?').fill(title);
  if (locking) await page.getByText('Make this a locking task').click();
  await page.getByRole('button', { name: 'Add Task' }).last().click();
}

const toDoTitles = (page: Page) => page.locator('[data-task-row] span.truncate').allTextContents();

/** Card order on the Dailies tab, by the edit affordances on each card. */
async function dailyTitles(page: Page): Promise<string[]> {
  const labels = await page.locator('button[aria-label^="Edit daily "]')
    .evaluateAll(els => els.map(e => e.getAttribute('aria-label') ?? ''));
  return [...new Set(labels)].map(l => l.replace(/^Edit daily "|"$/g, ''));
}

/**
 * The free plan allows one open locking to-do a day, so a list with two of
 * them needs Premium. Off-device the purchase is mocked.
 */
async function goPremium(page: Page) {
  await page.getByRole('button', { name: 'Settings' }).click();
  await page.getByRole('button', { name: `Upgrade to ${PREMIUM_DISPLAY_NAME}` }).click();
  await page.getByRole('button', { name: /Subscribe Annual/ }).click();
  await expect(page.getByText('Active — unlimited locking tasks and routines')).toBeVisible();
  await page.getByRole('button', { name: 'To-Dos' }).click();
}

test.describe('Tasks list', () => {
  test('open locking to-dos sort to the top, keeping the order inside each group', async ({ page }) => {
    await skipOnboarding(page);
    await goPremium(page);
    await addToDo(page, 'Plain first');
    await addToDo(page, 'Lock one', true);
    await addToDo(page, 'Plain second');
    await addToDo(page, 'Lock two', true);

    // Added plain-locking-plain-locking; shown locking first, plain in their
    // own order behind them.
    expect(await toDoTitles(page)).toEqual(['Lock one', 'Lock two', 'Plain first', 'Plain second']);

    // A finished locking to-do is no longer gating anything: it sinks below
    // the open ones, like any completed to-do.
    await page.getByRole('button', { name: 'Mark "Lock one" as done' }).click();
    expect(await toDoTitles(page)).toEqual(['Lock two', 'Plain first', 'Plain second', 'Lock one']);

    // It survives a reload, so it isn't just a render-time sort.
    await page.reload();
    expect(await toDoTitles(page)).toEqual(['Lock two', 'Plain first', 'Plain second', 'Lock one']);
  });

  test('a drag stays inside its own group: a plain to-do lands first among the plain ones, below the locking one', async ({ page }) => {
    await skipOnboarding(page);
    await addToDo(page, 'Plain first');
    await addToDo(page, 'Plain second');
    await addToDo(page, 'Lock one', true);
    expect(await toDoTitles(page)).toEqual(['Lock one', 'Plain first', 'Plain second']);

    // Drag "Plain second" to the very top of the list — above the locking
    // to-do, which the partition would put straight back.
    const grip = page.getByRole('button', { name: 'Reorder "Plain second"' });
    const from = (await grip.boundingBox())!;
    const top = await page.getByRole('button', { name: 'Reorder "Lock one"' }).boundingBox();
    await page.mouse.move(from.x + from.width / 2, from.y + from.height / 2);
    await page.mouse.down();
    await page.mouse.move(from.x + from.width / 2, top ? top.y : from.y - 120, { steps: 8 });
    await page.mouse.up();

    expect(await toDoTitles(page)).toEqual(['Lock one', 'Plain second', 'Plain first']);
    await page.reload();
    expect(await toDoTitles(page)).toEqual(['Lock one', 'Plain second', 'Plain first']);
  });

  test('locking to-dos can still be dragged among themselves', async ({ page }) => {
    await skipOnboarding(page);
    await goPremium(page);

    await addToDo(page, 'Lock one', true);
    await addToDo(page, 'Lock two', true);
    expect(await toDoTitles(page)).toEqual(['Lock one', 'Lock two']);

    const grip = page.getByRole('button', { name: 'Reorder "Lock two"' });
    const from = (await grip.boundingBox())!;
    const to = await page.getByRole('button', { name: 'Reorder "Lock one"' }).boundingBox();
    await page.mouse.move(from.x + from.width / 2, from.y + from.height / 2);
    await page.mouse.down();
    await page.mouse.move(from.x + from.width / 2, to ? to.y : from.y - 120, { steps: 8 });
    await page.mouse.up();

    expect(await toDoTitles(page)).toEqual(['Lock two', 'Lock one']);
  });
});

test.describe('Dailies list', () => {
  test('locking dailies due today sort to the top and stay put when checked off', async ({ page }) => {
    await skipOnboarding(page);
    await page.getByRole('button', { name: 'Dailies' }).click();
    // Added plain first, then the locking one, then another plain one.
    await page.getByRole('button', { name: /Take vitamins/ }).click();
    await page.getByRole('button', { name: /Brush teeth/ }).click();
    await page.getByRole('button', { name: /Walk the dog/ }).click();

    expect(await dailyTitles(page)).toEqual(['Brush teeth', 'Take vitamins', 'Walk the dog']);

    // Done doesn't move it down the list under the finger that tapped it.
    await page.getByRole('button', { name: 'Check off "Brush teeth" for today' }).click();
    expect(await dailyTitles(page)).toEqual(['Brush teeth', 'Take vitamins', 'Walk the dog']);
  });
});
