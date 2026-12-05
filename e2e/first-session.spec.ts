import { test, expect, type Page } from '@playwright/test';
import { PREMIUM_DISPLAY_NAME } from '../src/lib/appName';

// Roadmap P1-14: the first session ends with a working block.
// - The first locking item is the user's own (what, when, which apps); the
//   ideas below the field only fill it in, none is preselected.
// - Right after setup the shield is felt: the first item already locks the
//   apps, or a one-off 30–60 minute lock (a focus session) is offered.
// - With a first item, the intro lands on it, not on the routine builder.
// - onboarding_completed and first_shield_applied carry user_set.
//
// The Screen Time plugin is scripted through `window.__tlMockScreenTime`
// (src/native/screenTime.ts; web only, never on a device). Its state lives
// in sessionStorage so it survives the reloads below, like the OS does.
//
// Same pinned clock as smoke.spec.ts: Wed 15 Jul 2026, 12:00 local.
const PINNED_NOW = new Date(2026, 6, 15, 12, 0, 0);

interface DeviceSetup {
  authorization?: 'approved' | 'denied' | 'notDetermined';
  /** What the permission prompt answers. */
  grant?: 'approved' | 'denied';
  /** Apps the picker returns for the task lock. */
  pick?: number;
  /** Apps already chosen for the task lock. */
  selection?: number;
  /** Native refuses to start a focus session (as when nothing can be shielded). */
  refuseFocus?: boolean;
}

async function installDevice(page: Page, setup: DeviceSetup) {
  await page.addInitScript((cfg: DeviceSetup) => {
    type State = {
      authorization: string; selection: number; focusSelection: number;
      tasks: boolean; schedule: boolean; focus: boolean; calls: { m: string; o?: unknown }[];
    };
    const KEY = '__tlMockDevice';
    const saved = sessionStorage.getItem(KEY);
    const state: State = saved ? JSON.parse(saved) : {
      authorization: cfg.authorization ?? 'notDetermined',
      selection: cfg.selection ?? 0,
      focusSelection: 0,
      tasks: false, schedule: false, focus: false, calls: [],
    };
    const save = () => sessionStorage.setItem(KEY, JSON.stringify(state));
    const call = (m: string, o?: unknown) => { state.calls.push({ m, o }); save(); };
    const status = () => ({
      supported: true,
      authorization: state.authorization,
      selectionCount: state.selection,
      blocking: state.tasks || state.schedule,
      tasksBlocking: state.tasks,
      scheduleBlocking: state.schedule,
      focusBlocking: state.focus,
    });
    (window as unknown as { __tlMockScreenTime: unknown }).__tlMockScreenTime = {
      isSupported: async () => ({ supported: true }),
      getStatus: async () => status(),
      requestAuthorization: async () => {
        call('requestAuthorization');
        state.authorization = cfg.grant ?? 'approved';
        save();
        if (state.authorization !== 'approved') throw Object.assign(new Error('denied'), { code: 'canceled' });
        return { authorization: 'approved' };
      },
      selectApps: async (o: { type?: string }) => {
        call('selectApps', o);
        if (o?.type === 'focus') state.focusSelection = cfg.pick ?? 3;
        else state.selection = cfg.pick ?? 3;
        save();
        return { count: o?.type === 'focus' ? state.focusSelection : state.selection };
      },
      // Like ScreenTimePlugin.setShields: the main stores need main apps.
      setShields: async (o: { tasks: boolean; schedule: boolean; focus?: boolean }) => {
        call('setShields', o);
        state.tasks = o.tasks && state.selection > 0;
        state.schedule = o.schedule && state.selection > 0;
        if (o.focus !== undefined) state.focus = o.focus && state.focusSelection > 0;
        save();
        return { blocking: state.tasks || state.schedule };
      },
      stopBlocking: async () => { call('stopBlocking'); state.tasks = false; state.schedule = false; save(); return { blocking: false }; },
      updateSchedule: async (o: unknown) => { call('updateSchedule', o); return { monitoring: true }; },
      updateWidgetState: async () => {},
      // Like ScreenTimePlugin.startFocus, seedFromMain included.
      startFocus: async (o: { id: string; endsAt: string; seedFromMain?: boolean }) => {
        call('startFocus', o);
        if (cfg.refuseFocus) throw new Error('Pick at least one app for focus sessions first.');
        if (o.seedFromMain && state.focusSelection === 0 && state.selection > 0) state.focusSelection = state.selection;
        if (state.focusSelection === 0) throw new Error('Pick at least one app for focus sessions first.');
        state.focus = true;
        save();
        return { success: true };
      },
      cancelFocus: async (o: unknown) => { call('cancelFocus', o); state.focus = false; save(); return { success: true }; },
      updateScheduledBlocks: async () => ({ success: true }),
      startEmergencyPass: async () => ({ success: true }),
      updateShieldState: async () => {},
      getBlockedAttempts: async () => ({ days: [], rawDays: [] }),
      takePendingCompletions: async () => ({ items: [] }),
      addListener: async () => ({ remove: async () => {} }),
    };
    (window as unknown as { __tlRecordTelemetry: boolean }).__tlRecordTelemetry = true;
  }, setup);
}

type Recorded = { event: string; props: Record<string, unknown> };

async function recorded(page: Page): Promise<Recorded[]> {
  return page.evaluate(() => (window as unknown as { __tlTelemetryEvents?: Recorded[] }).__tlTelemetryEvents ?? []);
}

async function named(page: Page, event: string) {
  return (await recorded(page)).filter(e => e.event === event).map(e => e.props);
}

async function device(page: Page) {
  return page.evaluate(() => JSON.parse(sessionStorage.getItem('__tlMockDevice') ?? '{}') as {
    authorization: string; selection: number; focusSelection: number;
    tasks: boolean; focus: boolean; calls: { m: string; o?: Record<string, unknown> }[];
  });
}

const paywall = (page: Page) => page.getByRole('dialog', { name: PREMIUM_DISPLAY_NAME });

/** Slides skipped; Screen Time allowed and apps chosen. */
async function setUpBlocking(page: Page) {
  await page.goto('/');
  await page.getByRole('button', { name: 'Skip', exact: true }).click();
  await page.getByRole('button', { name: 'Allow Screen Time access', exact: true }).click();
  await page.getByRole('button', { name: 'Choose apps', exact: true }).click();
  await expect(page.getByText("You're all set")).toBeVisible();
  await page.getByRole('button', { name: 'Get Started', exact: true }).click();
  await expect(page.getByRole('heading', { name: 'What will you finish first?' })).toBeVisible();
}

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: PINNED_NOW });
});

test.describe('the first locking item is the user\'s own', () => {
  test('nothing is preselected; a typed to-do for today locks the apps at once, and the intro lands on it', async ({ page }) => {
    await installDevice(page, {});
    await setUpBlocking(page);

    // An empty field and no chosen idea: nothing to lock yet.
    await expect(page.getByLabel('What will you finish first?')).toHaveValue('');
    await expect(page.getByRole('button', { name: 'Lock until it’s done', exact: true })).toBeDisabled();
    await expect(page.getByRole('radio', { name: 'Today' })).toHaveAttribute('aria-checked', 'true');
    // Which apps: the ones chosen a moment ago.
    await expect(page.getByText('Locks the 3 apps & categories you chose.')).toBeVisible();

    await page.getByLabel('What will you finish first?').fill('Write the essay');
    await page.getByRole('button', { name: 'Lock until it’s done', exact: true }).click();

    // The item already locks the apps: no timed lock on top, it says so.
    await expect(page.getByText('Your apps are locked')).toBeVisible();
    await expect(page.getByText(/“Write the essay” is done/)).toBeVisible();
    await expect.poll(async () => (await device(page)).tasks).toBe(true);
    await expect(page.getByRole('button', { name: /Lock for/ })).toHaveCount(0);
    await page.getByRole('button', { name: 'Continue', exact: true }).click();

    // One next action: the item itself, not the routine builder's list.
    await expect(page.getByText('Write the essay')).toBeVisible();
    await expect(page.getByText('Build your routine')).toHaveCount(0);
    await expect(page.getByText('1 left to unlock')).toBeVisible();
    // No paywall at the end of setup (D11).
    await page.clock.fastForward(5000);
    await expect(paywall(page)).toHaveCount(0);

    expect((await named(page, 'first_block_created'))[0]).toMatchObject({ type: 'task', source: 'form', user_set: true });
    expect(await named(page, 'onboarding_completed')).toEqual([expect.objectContaining({
      screen_time: 'approved', apps_selected: true, blocking_on: true,
      first_item: 'typed', user_set: true, try_now: 'locked_by_item',
    })]);
    await expect.poll(() => named(page, 'first_shield_applied')).toEqual([
      expect.objectContaining({ context: 'tasks', try_now: false, user_set: true }),
    ]);
    const steps = (await named(page, 'onboarding_step_viewed')).map(p => p.name);
    expect(steps).toEqual(['welcome', 'setup', 'first_item', 'try_now']);
    // Never the typed text.
    expect(JSON.stringify(await recorded(page))).not.toContain('Write the essay');
  });

  test('an idea fills the field; an everyday routine lands on Dailies', async ({ page }) => {
    await installDevice(page, {});
    await setUpBlocking(page);
    await page.getByRole('button', { name: 'Morning routine', exact: true }).click();
    await expect(page.getByLabel('What will you finish first?')).toHaveValue('Morning routine');
    await expect(page.getByRole('radio', { name: 'Every day' })).toHaveAttribute('aria-checked', 'true');
    await expect(page.getByLabel('Locks from')).toHaveValue('07:30');
    await page.getByRole('button', { name: 'Lock until it’s done', exact: true }).click();

    // 07:30 has passed at noon: it locks now.
    await expect(page.getByText('Your apps are locked')).toBeVisible();
    await page.getByRole('button', { name: 'Continue', exact: true }).click();
    await expect(page.getByRole('button', { name: 'Dailies', exact: true })).toHaveClass(/opacity-100/);
    await expect(page.getByText('Morning routine')).toBeVisible();

    expect((await named(page, 'addDaily'))[0]).toMatchObject({ isLocking: 'true', source: 'chip' });
    expect((await named(page, 'onboarding_completed'))[0]).toMatchObject({ first_item: 'suggestion', user_set: true });
  });

  test('the step survives a web view reload (P1-13)', async ({ page }) => {
    await installDevice(page, {});
    await setUpBlocking(page);
    await page.waitForTimeout(300);
    await page.reload();
    await expect(page.getByRole('heading', { name: 'What will you finish first?' })).toBeVisible();
  });
});

test.describe('try it now', () => {
  test('a lock starts on the chosen apps, shields them, and ends on its own', async ({ page }) => {
    await installDevice(page, {});
    await setUpBlocking(page);

    // An evening routine doesn't lock anything at noon, so a lock is offered.
    await page.getByLabel('What will you finish first?').fill('Read 20 pages');
    await page.getByRole('radio', { name: 'Every day' }).click();
    await page.getByLabel('Locks from').fill('21:00');
    await page.getByRole('button', { name: 'Lock until it’s done', exact: true }).click();

    await expect(page.getByText('Try a lock now')).toBeVisible();
    // 30 to 60 minutes, the shortest preselected.
    await expect(page.getByRole('radio', { name: '30 min' })).toHaveAttribute('aria-checked', 'true');
    await expect(page.getByRole('radio')).toHaveCount(3);
    await page.getByRole('radio', { name: '45 min' }).click();
    await page.getByRole('button', { name: 'Lock for 45 min', exact: true }).click();

    // Native was asked to use the task-lock apps, since no focus apps exist.
    await expect(page.getByText('Your apps are locked')).toBeVisible();
    await expect(page.getByLabel('Time left')).toHaveText(/^4[45]:\d\d$/);
    const d = await device(page);
    expect(d.focus).toBe(true);
    expect(d.focusSelection).toBe(3);
    expect(d.tasks).toBe(false);
    expect(d.calls.find(c => c.m === 'startFocus')?.o).toMatchObject({ seedFromMain: true });

    expect(await named(page, 'focus_started')).toEqual([expect.objectContaining({ duration_min: '45', source: 'try_now' })]);
    await expect.poll(() => named(page, 'first_shield_applied')).toEqual([
      expect.objectContaining({ context: 'focus', try_now: true, user_set: true }),
    ]);

    await page.getByRole('button', { name: 'Continue', exact: true }).click();
    expect((await named(page, 'onboarding_completed'))[0]).toMatchObject({ first_item: 'typed', try_now: 'started' });
    await expect(page.getByRole('button', { name: 'Dailies', exact: true })).toHaveClass(/opacity-100/);
    await expect(paywall(page)).toHaveCount(0);

    // It ends by itself: the focus shield is lifted, the task lock untouched.
    await page.clock.fastForward(46 * 60_000);
    await expect.poll(async () => (await device(page)).focus).toBe(false);
    expect((await device(page)).calls.some(c => c.m === 'cancelFocus')).toBe(true);
    await expect.poll(() => named(page, 'focus_ended')).toEqual([expect.objectContaining({ reason: 'completed', duration_min: '45' })]);
    await expect(paywall(page)).toHaveCount(0);
  });

  test('it can be ended early, and declining it starts nothing', async ({ page }) => {
    await installDevice(page, {});
    await setUpBlocking(page);
    await page.getByRole('button', { name: 'Not now', exact: true }).click();
    await expect(page.getByText('Try a lock now')).toBeVisible();
    await page.getByRole('button', { name: 'Lock for 30 min', exact: true }).click();
    await page.getByRole('button', { name: 'End lock early', exact: true }).click();
    await expect(page.getByText('Lock ended')).toBeVisible();
    await expect.poll(async () => (await device(page)).focus).toBe(false);
    await page.getByRole('button', { name: 'Continue', exact: true }).click();
    // No first item: the routine builder is still the way to a first routine.
    await expect(page.getByText('Build your routine')).toBeVisible();
    expect((await named(page, 'onboarding_completed'))[0]).toMatchObject({ first_item: 'none', try_now: 'started' });
    expect((await named(page, 'onboarding_completed'))[0].user_set).toBeUndefined();
  });

  test('"Not now" ends the intro without a lock', async ({ page }) => {
    await installDevice(page, {});
    await setUpBlocking(page);
    await page.getByRole('button', { name: 'Not now', exact: true }).click();
    await page.getByRole('button', { name: 'Not now', exact: true }).click();
    await expect(page.getByText('Build your routine')).toBeVisible();
    expect((await device(page)).calls.some(c => c.m === 'startFocus')).toBe(false);
    expect((await named(page, 'onboarding_completed'))[0]).toMatchObject({ try_now: 'declined' });
  });

  test('when native refuses, no timer runs over nothing', async ({ page }) => {
    await installDevice(page, { refuseFocus: true });
    await setUpBlocking(page);
    await page.getByRole('button', { name: 'Not now', exact: true }).click();
    await page.getByRole('button', { name: 'Lock for 30 min', exact: true }).click();
    await expect(page.getByText('The lock couldn’t start.', { exact: false })).toBeVisible();
    await expect(page.getByText('Try a lock now')).toBeVisible();
    expect(await named(page, 'focus_ended')).toEqual([expect.objectContaining({ reason: 'start_failed' })]);
    expect(await named(page, 'first_shield_applied')).toEqual([]);
    await page.getByRole('button', { name: 'Not now', exact: true }).click();
    expect((await named(page, 'onboarding_completed'))[0]).toMatchObject({ try_now: 'declined' });
  });

  test('a running lock is still shown after a web view reload', async ({ page }) => {
    await installDevice(page, {});
    await setUpBlocking(page);
    await page.getByRole('button', { name: 'Not now', exact: true }).click();
    await page.getByRole('button', { name: 'Lock for 30 min', exact: true }).click();
    await expect(page.getByLabel('Time left')).toBeVisible();
    await page.waitForTimeout(300);
    await page.reload();
    await expect(page.getByLabel('Time left')).toBeVisible();
    await expect(page.getByRole('button', { name: 'End lock early', exact: true })).toBeVisible();
  });
});

test.describe('a web view reload on the try-now step (P1-13)', () => {
  test('still reports the first item and lands on it', async ({ page }) => {
    await installDevice(page, {});
    await setUpBlocking(page);
    await page.getByLabel('What will you finish first?').fill('Write the essay');
    await page.getByRole('button', { name: 'Lock until it’s done', exact: true }).click();
    await expect(page.getByText('Your apps are locked')).toBeVisible();

    // The shield change is when WKWebView tends to go away.
    await page.waitForTimeout(300);
    await page.reload();
    await expect(page.getByText('Your apps are locked')).toBeVisible();
    await page.getByRole('button', { name: 'Continue', exact: true }).click();

    await expect(page.getByText('Write the essay')).toBeVisible();
    await expect(page.getByText('Build your routine')).toHaveCount(0);
    await expect(page.getByRole('button', { name: 'To-Dos' })).toHaveClass(/opacity-100/);
    expect(await named(page, 'onboarding_completed')).toEqual([expect.objectContaining({
      first_item: 'typed', user_set: true, try_now: 'locked_by_item',
    })]);
  });

  test('a lock that ends after a reload says it ended instead of offering another', async ({ page }) => {
    await installDevice(page, {});
    await setUpBlocking(page);
    await page.getByLabel('What will you finish first?').fill('Read 20 pages');
    await page.getByRole('radio', { name: 'Every day' }).click();
    await page.getByLabel('Locks from').fill('21:00');
    await page.getByRole('button', { name: 'Lock until it’s done', exact: true }).click();
    await page.getByRole('button', { name: 'Lock for 30 min', exact: true }).click();
    await expect(page.getByLabel('Time left')).toBeVisible();

    await page.waitForTimeout(300);
    await page.reload();
    await expect(page.getByLabel('Time left')).toBeVisible();

    await page.clock.fastForward(31 * 60_000);
    await expect(page.getByText('Lock ended')).toBeVisible();
    await expect(page.getByText('Try a lock now')).toHaveCount(0);
    await expect.poll(async () => (await device(page)).focus).toBe(false);

    await page.getByRole('button', { name: 'Continue', exact: true }).click();
    await expect(page.getByRole('button', { name: 'Dailies' })).toHaveClass(/opacity-100/);
    expect(await named(page, 'onboarding_completed')).toEqual([expect.objectContaining({
      first_item: 'typed', user_set: true, try_now: 'started',
    })]);
  });
});

test.describe('without Screen Time access', () => {
  test('denied: the first item is still created, no lock is offered, and no shield is touched', async ({ page }) => {
    await installDevice(page, { grant: 'denied' });
    await page.goto('/');
    await page.getByRole('button', { name: 'Skip', exact: true }).click();
    await page.getByRole('button', { name: 'Allow Screen Time access', exact: true }).click();
    await expect(page.getByText("Screen Time access wasn't allowed", { exact: false })).toBeVisible();
    await page.getByRole('button', { name: 'Set up later', exact: true }).click();

    await expect(page.getByText('Apps lock once Screen Time is on.', { exact: false })).toBeVisible();
    await page.getByLabel('What will you finish first?').fill('Call the bank');
    await page.getByRole('button', { name: 'Lock until it’s done', exact: true }).click();

    // No try-it-now step: nothing can be locked here.
    await expect(page.getByText('Call the bank')).toBeVisible();
    await expect(page.getByText('Try a lock now')).toHaveCount(0);
    const d = await device(page);
    expect(d.calls.filter(c => c.m === 'setShields' || c.m === 'startFocus')).toEqual([]);
    expect((await named(page, 'onboarding_completed'))[0]).toMatchObject({
      screen_time: 'denied', first_item: 'typed', user_set: true, try_now: 'unavailable',
    });
    expect(await named(page, 'first_shield_applied')).toEqual([]);
  });

  test('not determined: set up later, nothing is shielded and no lock is offered', async ({ page }) => {
    await installDevice(page, { authorization: 'notDetermined' });
    await page.goto('/');
    await page.getByRole('button', { name: 'Skip', exact: true }).click();
    await expect(page.getByRole('button', { name: 'Allow Screen Time access', exact: true })).toBeVisible();
    await page.getByRole('button', { name: 'Set up later', exact: true }).click();
    await page.getByLabel('What will you finish first?').fill('Finish slides');
    await page.getByRole('button', { name: 'Lock until it’s done', exact: true }).click();
    await expect(page.getByText('Finish slides')).toBeVisible();
    await expect(page.getByText('Try a lock now')).toHaveCount(0);
    await page.clock.fastForward(3000);
    const d = await device(page);
    expect(d.calls.filter(c => c.m === 'setShields' || c.m === 'startFocus' || c.m === 'requestAuthorization')).toEqual([]);
    expect((await named(page, 'onboarding_completed'))[0]).toMatchObject({ screen_time: 'notDetermined', try_now: 'unavailable' });
  });

  test('approved but no apps chosen: no lock is offered', async ({ page }) => {
    await installDevice(page, { authorization: 'approved', selection: 0 });
    await page.goto('/');
    await page.getByRole('button', { name: 'Skip', exact: true }).click();
    await expect(page.getByText('Choose apps to lock')).toBeVisible();
    await page.getByRole('button', { name: 'Set up later', exact: true }).click();
    await page.getByLabel('What will you finish first?').fill('Tidy desk');
    await page.getByRole('button', { name: 'Lock until it’s done', exact: true }).click();
    await expect(page.getByText('Tidy desk')).toBeVisible();
    await expect(page.getByText('Try a lock now')).toHaveCount(0);
    expect((await device(page)).calls.some(c => c.m === 'startFocus')).toBe(false);
  });
});
