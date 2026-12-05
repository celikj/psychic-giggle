import { test, expect, type Page } from '@playwright/test';
import { PREMIUM_DISPLAY_NAME } from '../src/lib/appName';
import { DISMISS_REASON_COPY } from '../src/lib/dismissReason';

// Roadmap P1-17: the one-time paywall dismiss reason (never around a
// purchase), and the review prompt only at a positive moment (the web build's stub records calls on
// window.__tlReviewRequests).
//
// Same pinned clock as smoke.spec.ts, so nothing depends on when CI runs.
const PINNED_NOW = new Date(2026, 6, 15, 12, 0, 0); // Wed 15 Jul 2026, 12:00 local

type Recorded = { event: string; props: Record<string, string | number | boolean> };

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: PINNED_NOW });
  await page.addInitScript(() => {
    (window as unknown as { __tlRecordTelemetry: boolean }).__tlRecordTelemetry = true;
  });
});

/**
 * A returning user (intro and routine builder done, nothing else), plus any
 * extra stored keys. Seeded on the first load only, so a reload keeps what
 * the app stored since.
 */
async function loadReturningUser(page: Page, extra: Record<string, string> = {}) {
  await page.addInitScript((extra) => {
    if (sessionStorage.getItem('seeded')) return;
    sessionStorage.setItem('seeded', '1');
    localStorage.setItem('CapacitorStorage.tl_onboarded', 'true');
    localStorage.setItem('CapacitorStorage.tl_starter_done', 'true');
    for (const [k, v] of Object.entries(extra)) localStorage.setItem(`CapacitorStorage.${k}`, v);
  }, extra);
  await page.goto('/');
  await expect(page.getByText('No tasks yet')).toBeVisible();
}

const paywall = (page: Page) => page.getByRole('dialog', { name: PREMIUM_DISPLAY_NAME });
const sheet = (page: Page) => page.getByRole('dialog', { name: DISMISS_REASON_COPY.title });

const events = (page: Page, name: string) =>
  page.evaluate(n => ((window as unknown as { __tlTelemetryEvents?: Recorded[] }).__tlTelemetryEvents ?? [])
    .filter(e => e.event === n), name);

const reviewCalls = (page: Page) =>
  page.evaluate(() => (window as unknown as { __tlReviewRequests?: number[] }).__tlReviewRequests?.length ?? 0);

async function submitTask(page: Page, title: string, locking: boolean) {
  await page.getByRole('button', { name: 'Add Task' }).first().click();
  await page.getByPlaceholder('What needs to be done?').fill(title);
  if (locking) await page.getByText('Make this a locking task').click();
  await page.getByRole('button', { name: 'Add Task' }).last().click();
}

async function openSettingsPaywall(page: Page) {
  await page.getByRole('button', { name: 'Settings' }).click();
  await page.getByRole('button', { name: `Upgrade to ${PREMIUM_DISPLAY_NAME}` }).click();
  await expect(paywall(page)).toBeVisible();
}

async function letTimersRun(page: Page, ms: number) {
  await page.clock.fastForward(ms);
  await page.waitForTimeout(400);
}

test.describe('paywall dismiss reason', () => {
  test('asks once after closing a limit paywall, with fixed choices and a skip', async ({ page }) => {
    await loadReturningUser(page);
    await submitTask(page, 'Write report', true);
    await submitTask(page, 'Call the bank', true);
    await expect(paywall(page)).toBeVisible();
    await paywall(page).getByRole('button', { name: 'Close' }).click();

    await expect(sheet(page)).toBeVisible();
    for (const label of Object.values(DISMISS_REASON_COPY.choices)) {
      await expect(sheet(page).getByRole('button', { name: label })).toBeVisible();
    }
    await expect(sheet(page).getByRole('button', { name: DISMISS_REASON_COPY.skip })).toBeVisible();
    // Enums only: nothing to type into.
    await expect(sheet(page).locator('input, textarea')).toHaveCount(0);

    await sheet(page).getByRole('button', { name: DISMISS_REASON_COPY.choices.too_expensive }).click();
    await expect(sheet(page)).toHaveCount(0);
    const sent = await events(page, 'paywall_dismiss_reason');
    expect(sent).toHaveLength(1);
    expect(sent[0].props).toMatchObject({ reason: 'too_expensive', source: 'locking', trigger: 'limit' });
    // The install cohort rides along on every event.
    expect(sent[0].props).toHaveProperty('install_week');
    expect(sent[0].props).toHaveProperty('days_since_install');
    expect(sent[0].props).toMatchObject({ plan: 'free' });

    // Once per install: not after the next paywall...
    await page.getByRole('button', { name: 'Cancel' }).click().catch(() => { /* form may be closed */ });
    await openSettingsPaywall(page);
    await paywall(page).getByRole('button', { name: 'Close' }).click();
    await letTimersRun(page, 500);
    await expect(sheet(page)).toHaveCount(0);

    // ...nor after a relaunch.
    await page.reload();
    await openSettingsPaywall(page);
    await paywall(page).getByRole('button', { name: 'Close' }).click();
    await letTimersRun(page, 500);
    await expect(sheet(page)).toHaveCount(0);
    expect(await events(page, 'paywall_dismiss_reason')).toHaveLength(0); // this page load sent none
  });

  test('Skip is an answer too, and uses up the one question', async ({ page }) => {
    await loadReturningUser(page);
    await openSettingsPaywall(page);
    await paywall(page).getByRole('button', { name: 'Close' }).click();
    await sheet(page).getByRole('button', { name: DISMISS_REASON_COPY.skip }).click();
    await expect(sheet(page)).toHaveCount(0);
    const sent = await events(page, 'paywall_dismiss_reason');
    expect(sent.map(e => e.props)).toEqual([expect.objectContaining({ reason: 'skipped', source: 'settings', trigger: 'user' })]);

    await page.getByRole('button', { name: `Upgrade to ${PREMIUM_DISPLAY_NAME}` }).click();
    await paywall(page).getByRole('button', { name: 'Close' }).click();
    await letTimersRun(page, 500);
    await expect(sheet(page)).toHaveCount(0);
  });

  test('not after "Add without locking", and not after the first-unlock offer', async ({ page }) => {
    await page.addInitScript(() => {
      (window as { __tlMockShield?: boolean }).__tlMockShield = true;
    });
    await loadReturningUser(page);
    await submitTask(page, 'Write report', true);
    await submitTask(page, 'Call the bank', true);
    await paywall(page).getByRole('button', { name: 'Add without locking' }).click();
    await letTimersRun(page, 500);
    await expect(sheet(page)).toHaveCount(0);

    // The first unlock offers Premium (D11); closing it asks nothing.
    await page.getByRole('button', { name: 'Mark "Write report" as done' }).click();
    await page.clock.fastForward(4000);
    await expect(paywall(page)).toHaveAttribute('data-source', 'first_unlock', { timeout: 8000 });
    await paywall(page).getByRole('button', { name: 'Close' }).click();
    await letTimersRun(page, 500);
    await expect(sheet(page)).toHaveCount(0);

    // Neither used up the question: the next close of a paywall asks it.
    await openSettingsPaywall(page);
    await paywall(page).getByRole('button', { name: 'Close' }).click();
    await expect(sheet(page)).toBeVisible();
  });
});

test.describe('dismiss reason around purchases (review of #64)', () => {
  /** The web mock purchase and restore: `delayMs` in flight, or ending `pending` (Ask to Buy). */
  async function mockPurchase(page: Page, mock: { delayMs?: number; outcome?: 'pending' }) {
    await page.addInitScript(m => {
      (window as unknown as { __tlMockPurchase: unknown }).__tlMockPurchase = m;
    }, mock);
  }
  const subscribe = (page: Page) => paywall(page).getByRole('button', { name: /^Subscribe/ }).first();

  test('closing while a purchase is still running asks nothing, and the purchase still lands', async ({ page }) => {
    await mockPurchase(page, { delayMs: 5000 });
    await loadReturningUser(page);
    await openSettingsPaywall(page);
    await subscribe(page).click();
    await expect(paywall(page).getByText('Waiting for the App Store…')).toBeVisible();
    await paywall(page).getByRole('button', { name: 'Close' }).click();
    await letTimersRun(page, 500);
    await expect(sheet(page)).toHaveCount(0);

    await letTimersRun(page, 6000); // the purchase completes
    await expect(sheet(page)).toHaveCount(0);
    expect(await events(page, 'purchase_completed')).toHaveLength(1);
    expect(await events(page, 'paywall_dismiss_reason')).toHaveLength(0);
  });

  test('closing while a restore is still running asks nothing', async ({ page }) => {
    await mockPurchase(page, { delayMs: 5000 });
    await loadReturningUser(page);
    await openSettingsPaywall(page);
    await paywall(page).getByRole('button', { name: 'Restore Purchases' }).click();
    await expect(paywall(page).getByText('Restoring…')).toBeVisible();
    await paywall(page).getByRole('button', { name: 'Close' }).click();
    await letTimersRun(page, 6000);
    await expect(sheet(page)).toHaveCount(0);
    expect(await events(page, 'paywall_dismiss_reason')).toHaveLength(0);
  });

  test('after a pending purchase (Ask to Buy) it asks nothing; a later paywall still can', async ({ page }) => {
    await mockPurchase(page, { outcome: 'pending' });
    await loadReturningUser(page);
    await openSettingsPaywall(page);
    await subscribe(page).click();
    await expect.poll(async () => (await events(page, 'purchase_pending')).length).toBe(1);
    await paywall(page).getByRole('button', { name: 'Close' }).click();
    await letTimersRun(page, 500);
    await expect(sheet(page)).toHaveCount(0);

    // Not used up: a later paywall without a purchase attempt asks.
    await page.getByRole('button', { name: `Upgrade to ${PREMIUM_DISPLAY_NAME}` }).click();
    await paywall(page).getByRole('button', { name: 'Close' }).click();
    await expect(sheet(page)).toBeVisible();
  });

  test('Premium arriving while the question is open closes it, and nothing is sent', async ({ page }) => {
    await mockPurchase(page, {});
    await loadReturningUser(page);
    await openSettingsPaywall(page);
    await paywall(page).getByRole('button', { name: 'Close' }).click();
    await expect(sheet(page)).toBeVisible();

    // An Ask to Buy approval (or a purchase that finished late) lands now.
    await page.evaluate(() => (window as unknown as { __tlMockSetPremium: (v: boolean) => void }).__tlMockSetPremium(true));
    await expect(sheet(page)).toHaveCount(0);
    await letTimersRun(page, 500);
    expect(await events(page, 'paywall_dismiss_reason')).toHaveLength(0);
    // It still counts as asked.
    expect(await page.evaluate(() => localStorage.getItem('CapacitorStorage.tl_paywall_reason_asked'))).not.toBeNull();
  });
});

test.describe('review prompt', () => {
  const YESTERDAY = '2026-07-14';
  /** Two earlier days with an unlock: today's is the third. */
  const ENGAGED = { tl_review_prompt: JSON.stringify({ v: 1, unlockDays: 2, lastUnlockDay: YESTERDAY, lastRequestedAt: null, lastRequestedVersion: null }) };

  test('is requested at the day\'s unlock, after the celebration, and only once per version', async ({ page }) => {
    await loadReturningUser(page, ENGAGED);
    await submitTask(page, 'Write report', true);
    await letTimersRun(page, 6000);
    expect(await reviewCalls(page)).toBe(0); // adding an item is not the moment

    await page.getByRole('button', { name: 'Mark "Write report" as done' }).click();
    await expect(page.getByText('Apps Unlocked!')).toBeVisible();
    expect(await reviewCalls(page)).toBe(0); // not on top of the celebration
    await letTimersRun(page, 6000);
    expect(await reviewCalls(page)).toBe(1);
    const sent = await events(page, 'review_prompt_requested');
    expect(sent.map(e => e.props.trigger)).toEqual(['unlock_day']);

    // Once per app version, also after a relaunch.
    await page.getByRole('button', { name: 'Mark "Write report" as not done' }).click();
    await page.getByRole('button', { name: 'Mark "Write report" as done' }).click();
    await letTimersRun(page, 6000);
    await page.reload();
    await page.getByRole('button', { name: 'Mark "Write report" as not done' }).click();
    await page.getByRole('button', { name: 'Mark "Write report" as done' }).click();
    await letTimersRun(page, 6000);
    expect(await reviewCalls(page)).toBe(0); // this page load: none
    const stored = await page.evaluate(() => JSON.parse(localStorage.getItem('CapacitorStorage.tl_review_prompt') ?? '{}'));
    expect(stored).toMatchObject({ v: 1, unlockDays: 3, lastUnlockDay: '2026-07-15', lastRequestedVersion: expect.any(String) });
  });

  test('not before enough days with an unlock', async ({ page }) => {
    await loadReturningUser(page);
    await submitTask(page, 'Write report', true);
    await page.getByRole('button', { name: 'Mark "Write report" as done' }).click();
    await letTimersRun(page, 6000);
    expect(await reviewCalls(page)).toBe(0);
  });

  test('not right after the paywall', async ({ page }) => {
    await loadReturningUser(page, { ...ENGAGED, tl_paywall_reason_asked: '{"v":1}' });
    await openSettingsPaywall(page);
    await paywall(page).getByRole('button', { name: 'Close' }).click();
    await page.getByRole('button', { name: 'To-Dos' }).click();
    await submitTask(page, 'Write report', true);
    await page.getByRole('button', { name: 'Mark "Write report" as done' }).click();
    await letTimersRun(page, 6000);
    expect(await reviewCalls(page)).toBe(0);
  });
});
