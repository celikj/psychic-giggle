import { test, expect, type Page } from '@playwright/test';
import { isoWeek } from '../src/lib/telemetryBuckets';

// Roadmap P1-11: what the measurement events carry, read from the web-only
// recorder provider in src/lib/telemetry.ts (docs/telemetry.md).

const PINNED_NOW = new Date(2026, 6, 15, 12, 0, 0); // Wed 15 Jul 2026, 12:00 local
const PINNED_DAY = '2026-07-15';

type Recorded = { event: string; props: Record<string, string | number | boolean> };

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: PINNED_NOW });
  await page.addInitScript(() => {
    (window as unknown as { __tlRecordTelemetry: boolean }).__tlRecordTelemetry = true;
  });
});

async function recorded(page: Page): Promise<Recorded[]> {
  return page.evaluate(() => (window as unknown as { __tlTelemetryEvents?: Recorded[] }).__tlTelemetryEvents ?? []);
}

async function named(page: Page, event: string): Promise<Recorded[]> {
  return (await recorded(page)).filter(e => e.event === event);
}

/** Premium may or may not be offered after first-run setup (P1-12 changes that); close it if it is. */
async function closePaywallIfShown(page: Page) {
  await page.getByRole('button', { name: 'Close' }).click({ timeout: 2000 }).catch(() => { /* not shown */ });
}

async function skipOnboarding(page: Page) {
  await page.goto('/');
  await page.getByRole('button', { name: 'Skip', exact: true }).click();
  await page.getByRole('button', { name: 'Get Started' }).click();
  // P1-14: the first item step comes next; leave it for the routine builder.
  await page.getByRole('button', { name: 'Not now' }).click();
  await page.getByRole('button', { name: 'Skip for now' }).click();
  await closePaywallIfShown(page);
}

async function setHidden(page: Page, hidden: boolean) {
  await page.evaluate(h => {
    Object.defineProperty(document, 'hidden', { configurable: true, get: () => h });
    Object.defineProperty(document, 'visibilityState', { configurable: true, get: () => (h ? 'hidden' : 'visible') });
    document.dispatchEvent(new Event('visibilitychange'));
  }, hidden);
}

test('a launch starts with appLaunched and the cold-start open, both with context', async ({ page }) => {
  await page.goto('/');
  await expect.poll(async () => (await recorded(page)).length).toBeGreaterThanOrEqual(2);
  const [launchedRaw, openedRaw] = await recorded(page);
  const context = { build: 'web', ios_major: 'unknown', distribution: 'web' };
  // P1-17: `plan` is on every event: `unknown` until the monetization state
  // sets it (`free` in the browser), which can land just before or just
  // after the launch, so it is checked apart.
  const withoutPlan = (e: Recorded) => {
    const { plan, ...props } = e.props;
    expect(['unknown', 'free']).toContain(plan);
    return { ...e, props };
  };
  const launched = withoutPlan(launchedRaw);
  const opened = withoutPlan(openedRaw);
  expect(launched).toEqual({
    event: 'appLaunched',
    props: {
      install_week: isoWeek(PINNED_DAY),
      days_since_install: '0',
      session_index: '1',
      active_days_total: '1',
      ...context,
    },
  });
  expect(opened).toEqual({
    event: 'app_open',
    // P1-17: the install cohort is on every event, not only appLaunched.
    props: {
      trigger: 'cold_start', since_last_open: 'first', session_index: '1',
      install_week: isoWeek(PINNED_DAY), days_since_install: '0', ...context,
    },
  });
  // Every event carries the context and the cohort, including ones tracked during the launch.
  for (const e of await recorded(page)) {
    expect(e.props).toMatchObject({ ...context, install_week: isoWeek(PINNED_DAY), days_since_install: '0' });
  }
});

test('going to the background and back sends app_background and a resume open', async ({ page }) => {
  await page.goto('/');
  await expect.poll(async () => (await named(page, 'app_open')).length).toBe(1);

  await page.clock.fastForward(3 * 60_000);
  await setHidden(page, true);
  await page.clock.fastForward(20 * 60_000);
  await setHidden(page, false);

  await expect.poll(async () => (await named(page, 'app_open')).length).toBe(2);
  expect((await named(page, 'app_background'))[0].props.foreground).toBe('2-5m');
  expect((await named(page, 'app_open'))[1].props).toMatchObject({
    trigger: 'resume',
    since_last_open: '5-30m',
    session_index: '2',
  });

  // A reload is a new launch on the same day: the install date stays.
  await page.reload();
  await expect.poll(async () => (await named(page, 'appLaunched')).length).toBe(1);
  expect((await named(page, 'appLaunched'))[0].props).toMatchObject({
    install_week: isoWeek(PINNED_DAY),
    session_index: '3',
    active_days_total: '1',
  });
});

test('the routine builder default is marked as not user-set', async ({ page }) => {
  await page.goto('/');
  await page.getByRole('button', { name: 'Skip', exact: true }).click();
  await page.getByRole('button', { name: 'Get Started' }).click();
  // P1-14: the first item step comes next; leave it for the routine builder.
  await page.getByRole('button', { name: 'Not now' }).click();
  // "Brush teeth" is preselected and locking; add it as it is.
  await page.getByRole('button', { name: 'Add 1 daily' }).click();

  expect((await named(page, 'starter_setup_completed'))[0].props).toMatchObject({ dailies: 1, locking: 1, user_set: false });
  expect((await named(page, 'addDaily'))[0].props).toMatchObject({ isLocking: 'true', source: 'builder' });
  expect((await named(page, 'first_block_created'))[0].props).toMatchObject({ type: 'daily', source: 'builder', user_set: false });
});

test('item lifecycle: form and chip sources, uncheck, edit, delete and undo', async ({ page }) => {
  await skipOnboarding(page);

  await page.getByRole('button', { name: 'Add Task' }).first().click();
  await page.getByPlaceholder('What needs to be done?').fill('Private title');
  await page.getByText('Make this a locking task').click();
  await page.getByRole('button', { name: 'Add Task' }).last().click();

  await page.getByRole('button', { name: 'Mark "Private title" as done' }).click();
  await page.getByRole('button', { name: 'Mark "Private title" as not done' }).click();

  await page.getByRole('button', { name: 'Edit "Private title"' }).click();
  await page.getByText('Locking task — blocks apps until done').click();
  await page.getByRole('button', { name: 'Save Changes' }).click();

  page.on('dialog', dialog => dialog.accept());
  await page.getByRole('button', { name: 'Delete "Private title"' }).click();
  await page.getByRole('button', { name: 'Undo: Deleted Private title' }).click();
  await expect(page.getByText('Private title')).toBeVisible();

  await page.getByRole('button', { name: 'Dailies' }).click();
  await page.getByRole('button', { name: /Walk the dog/ }).click();

  const events = (await recorded(page)).map(e => [e.event, e.props]);
  const item = (e: string) => events.filter(([name]) => name === e).map(([, p]) => p);
  expect(item('addTask')).toEqual([expect.objectContaining({ isLocking: 'true', source: 'form' })]);
  expect(item('first_block_created')).toEqual([expect.objectContaining({ type: 'task', source: 'form', user_set: true })]);
  expect(item('completeTask')).toHaveLength(1);
  expect(item('item_unchecked')).toEqual([expect.objectContaining({ type: 'task', is_locking: true })]);
  expect(item('item_edited')).toEqual([expect.objectContaining({ type: 'task', is_locking: false, locking_changed: true })]);
  expect(item('item_deleted')).toEqual([expect.objectContaining({ type: 'task', is_locking: false })]);
  expect(item('item_delete_undone')).toEqual([expect.objectContaining({ type: 'task' })]);
  expect(item('addDaily')).toEqual([expect.objectContaining({ isLocking: 'false', source: 'chip' })]);

  // Nothing the user typed leaves the device.
  expect(JSON.stringify(events)).not.toContain('Private');
});

test('focus, scheduled block and Strict Mode changes are reported', async ({ page }) => {
  await skipOnboarding(page);
  await page.getByRole('button', { name: 'Blocker' }).click();

  await page.getByRole('button', { name: '25 min' }).click();
  await page.getByRole('button', { name: 'Cancel' }).click();

  await page.getByRole('button', { name: 'Advanced' }).click();
  await page.getByRole('switch', { name: 'Strict Mode' }).click();
  await page.getByRole('button', { name: 'Enable' }).click();

  await page.getByRole('button', { name: 'Add Schedule' }).click();
  await page.getByPlaceholder('Label (e.g. Work hours)').fill('Private label');
  await page.getByRole('button', { name: 'Save' }).click();
  await page.getByRole('switch', { name: 'Private label schedule' }).click();

  expect((await named(page, 'focus_started'))[0].props).toMatchObject({ duration_min: '25' });
  expect((await named(page, 'focus_ended'))[0].props).toMatchObject({ reason: 'cancelled', duration_min: '25' });
  expect((await named(page, 'strict_mode_changed'))[0].props).toMatchObject({ enabled: true });
  expect((await named(page, 'scheduled_block_changed')).map(e => e.props.action)).toEqual(['added', 'disabled']);
  expect(JSON.stringify(await recorded(page))).not.toContain('Private');
});
