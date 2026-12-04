import { test, expect, type Page } from '@playwright/test';
import { APP_DISPLAY_NAME, PREMIUM_DISPLAY_NAME } from '../src/lib/appName';

// Roadmap P1-13: a web view reload (on device, WKWebView's content process
// dying and Capacitor reloading the page) keeps the user's place. In the
// browser a page.reload() is the same kind of load. No pinned clock here:
// the restore window is measured against the real time between the loads.

const RECORD_KEY = 'CapacitorStorage.tl_page_session';

// First-run setup ends on the app itself: no paywall there since D11 (P1-12).
async function finishFirstRun(page: Page) {
  await page.goto('/');
  await page.getByRole('button', { name: 'Skip', exact: true }).click();
  await page.getByRole('button', { name: 'Get Started' }).click();
  await page.getByRole('button', { name: 'Skip for now' }).click();
  await expect(page.getByText('No tasks yet')).toBeVisible();
  await expect(page.getByRole('dialog', { name: PREMIUM_DISPLAY_NAME })).toHaveCount(0);
}

test('the open tab survives a reload', async ({ page }) => {
  await finishFirstRun(page);
  await page.getByRole('button', { name: 'Settings' }).click();
  await expect(page.getByText('Replay the intro')).toBeVisible();

  await page.reload();
  await expect(page.getByText('Replay the intro')).toBeVisible();
  await expect(page.getByText('No tasks yet')).not.toBeVisible();
});

test('the intro resumes at the step it was on', async ({ page }) => {
  await page.goto('/');
  await page.getByRole('button', { name: 'Next' }).click();
  await page.getByRole('button', { name: 'Next' }).click();
  await expect(page.getByText('Prove It')).toBeVisible();

  await page.reload();
  await expect(page.getByText('Prove It')).toBeVisible();
  await expect(page.getByText(`Welcome to ${APP_DISPLAY_NAME}`)).not.toBeVisible();
  // The user can carry on from there.
  await page.getByRole('button', { name: 'Next' }).click();
  await expect(page.getByText('Real App Blocking')).toBeVisible();
});

test('the starter questions come back after a reload', async ({ page }) => {
  await page.goto('/');
  await page.getByRole('button', { name: 'Skip', exact: true }).click();
  await page.getByRole('button', { name: 'Get Started' }).click();
  await expect(page.getByText('Build your routine')).toBeVisible();

  await page.reload();
  await expect(page.getByText('Build your routine')).toBeVisible();
  await expect(page.getByText(`Welcome to ${APP_DISPLAY_NAME}`)).not.toBeVisible();
});

test('an old page record is not restored', async ({ page }) => {
  await finishFirstRun(page);
  await page.getByRole('button', { name: 'Settings' }).click();
  await expect(page.getByText('Replay the intro')).toBeVisible();

  // Age the record before the next load reads it: the previous page was last
  // alive ten minutes ago, outside the restore window.
  await page.addInitScript(key => {
    const raw = localStorage.getItem(key);
    if (!raw) return;
    const record = JSON.parse(raw);
    record.aliveAt -= 10 * 60_000;
    localStorage.setItem(key, JSON.stringify(record));
  }, RECORD_KEY);
  await page.reload();
  await expect(page.getByText('No tasks yet')).toBeVisible();
  await expect(page.getByText('Replay the intro')).not.toBeVisible();
});

// The app going to the background and coming back is the OS, not the user
// doing something on the page. Playwright can't hide a page, so the
// visibilitychange pair is simulated, with the state the listeners read.
async function backgroundRoundTrip(page: Page) {
  await page.evaluate(() => {
    const doc = document as Document & { visibilityState?: string };
    Object.defineProperty(doc, 'visibilityState', { value: 'hidden', configurable: true });
    doc.dispatchEvent(new Event('visibilitychange'));
    delete doc.visibilityState;
    doc.dispatchEvent(new Event('visibilitychange'));
  });
}

test('going to the background between loads does not re-enable restores', async ({ page }) => {
  await finishFirstRun(page);
  await page.getByRole('button', { name: 'Settings' }).click();
  await expect(page.getByText('Replay the intro')).toBeVisible();

  // Two restores in a row is the limit. Leaving the app in between used to
  // count as user activity, so a screen that fails to render came back on
  // every quick relaunch.
  for (let restore = 1; restore <= 2; restore++) {
    await page.reload();
    await expect(page.getByText('Replay the intro')).toBeVisible();
    await backgroundRoundTrip(page);
    await expect.poll(() => page.evaluate(key => JSON.parse(localStorage.getItem(key) ?? 'null'), RECORD_KEY))
      .toMatchObject({ restoreCount: restore });
  }

  await page.reload();
  await expect(page.getByText('No tasks yet')).toBeVisible();
  await expect(page.getByText('Replay the intro')).not.toBeVisible();
});

test('our own reload after importing a backup starts fresh', async ({ page }) => {
  await finishFirstRun(page);
  await page.getByRole('button', { name: 'Settings' }).click();

  page.once('dialog', dialog => dialog.accept());
  const chooser = page.waitForEvent('filechooser');
  await page.getByRole('button', { name: /Import data/ }).click();
  const backup = { version: 1, exportedAt: new Date().toISOString(), tasks: [], habits: [], dailies: [] };
  await (await chooser).setFiles({ name: 'backup.json', mimeType: 'application/json', buffer: Buffer.from(JSON.stringify(backup)) });

  // reloadApp records why it reloaded, so the Settings tab isn't put back.
  await expect(page.getByText('No tasks yet')).toBeVisible();
  await expect(page.getByText('Replay the intro')).not.toBeVisible();
  // The new page's record: one reload in a row, no intent left over, nothing restored.
  await expect.poll(() => page.evaluate(key => JSON.parse(localStorage.getItem(key) ?? 'null'), RECORD_KEY))
    .toMatchObject({ v: 1, chain: 1, reloadIntent: null, ui: {}, restoreCount: 0 });
});
