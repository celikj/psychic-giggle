import { test, expect, type Page } from '@playwright/test';

// Roadmap P1-05: a "mark done" tap made on a widget is applied when the app
// runs, through the same store actions as a tap in the app. On a device the
// tap arrives through ScreenTime.takePendingCompletions(); in the browser the
// queue's stand-in is window.__tlMockWidgetCompletions
// (src/hooks/useWidgetCompletion.ts). What each tap means is unit tested in
// src/lib/widgetCompletion.test.ts; this covers the moment it is applied.

const PINNED_NOW = new Date(2026, 6, 15, 12, 0, 0); // Wed 15 Jul 2026, 12:00 local
const PINNED_MS = PINNED_NOW.getTime();
const TODAY = '2026-07-15';
const EVERY_DAY = [0, 1, 2, 3, 4, 5, 6];

interface StoredTask { id: string; title: string; completed: boolean; date: string; priority: string; isLocking: boolean }
interface StoredDaily { id: string; title: string; emoji: string; targetDays: number[]; isLocking: boolean; completedDates: string[]; barcode?: string }
interface Tap { itemId: string; ageMs?: number }

const task = (o: Partial<StoredTask>): StoredTask => ({
  id: 't', title: 'To-do', completed: false, date: TODAY, priority: 'medium', isLocking: true, ...o,
});
const daily = (o: Partial<StoredDaily>): StoredDaily => ({
  id: 'd', title: 'Routine', emoji: '', targetDays: EVERY_DAY, isLocking: true, completedDates: [], ...o,
});

type Recorded = { event: string; props: Record<string, string | number | boolean> };

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: PINNED_NOW });
  await page.addInitScript(() => {
    (window as unknown as { __tlRecordTelemetry: boolean }).__tlRecordTelemetry = true;
  });
});

/** Loads the app as a returning user with these items and, unless `taps` is omitted, a queue of widget taps. */
async function loadWith(page: Page, items: { tasks?: StoredTask[]; dailies?: StoredDaily[] }, taps: Tap[] = []) {
  await page.addInitScript(
    ({ items, taps, now }) => {
      localStorage.setItem('CapacitorStorage.tl_tasks', JSON.stringify(items.tasks ?? []));
      localStorage.setItem('CapacitorStorage.tl_dailies', JSON.stringify(items.dailies ?? []));
      localStorage.setItem('CapacitorStorage.tl_onboarded', 'true');
      if (taps.length > 0) {
        (window as unknown as { __tlMockWidgetCompletion: unknown }).__tlMockWidgetCompletion = {
          items: taps.map(tap => ({ itemId: tap.itemId, at: now - (tap.ageMs ?? 1000) })),
        };
      }
    },
    { items, taps, now: PINNED_MS },
  );
  await page.goto('/');
}

/** A tap that reaches the app while it is open: queued, then the page becomes visible. */
async function tapWhileOpen(page: Page, taps: Tap[]) {
  await page.evaluate(
    ({ taps }) => {
      (window as unknown as { __tlMockWidgetCompletion: unknown }).__tlMockWidgetCompletion = {
        items: taps.map(tap => ({ itemId: tap.itemId, at: Date.now() - (tap.ageMs ?? 1000) })),
      };
      document.dispatchEvent(new Event('visibilitychange'));
    },
    { taps },
  );
}

const storedTasks = (page: Page) =>
  page.evaluate(() => JSON.parse(localStorage.getItem('CapacitorStorage.tl_tasks') ?? '[]') as StoredTask[]);
const storedDailies = (page: Page) =>
  page.evaluate(() => JSON.parse(localStorage.getItem('CapacitorStorage.tl_dailies') ?? '[]') as StoredDaily[]);

async function recorded(page: Page, event: string): Promise<Recorded[]> {
  const all = await page.evaluate(() => (window as unknown as { __tlTelemetryEvents?: Recorded[] }).__tlTelemetryEvents ?? []);
  return all.filter(e => e.event === event);
}

const doneToggle = (page: Page, title: string) => page.getByRole('button', { name: `Mark "${title}" as not done` });
const openToggle = (page: Page, title: string) => page.getByRole('button', { name: `Mark "${title}" as done` });

test('a to-do tapped on the widget before the app opened is completed as the app loads', async ({ page }) => {
  await loadWith(page, {
    tasks: [task({ id: 't1', title: 'Send the invoice' }), task({ id: 't2', title: 'Buy stamps', isLocking: false })],
  }, [{ itemId: 't1' }]);

  await expect(doneToggle(page, 'Send the invoice')).toBeVisible();
  await expect(openToggle(page, 'Buy stamps')).toBeVisible();

  const tasks = await storedTasks(page);
  expect(tasks.map(t => [t.id, t.completed])).toEqual([['t1', true], ['t2', false]]);

  // Recorded like any other completion, plus what became of the widget tap.
  expect(await recorded(page, 'completeTask')).toHaveLength(1);
  expect(await recorded(page, 'widget_mark_done')).toEqual([
    { event: 'widget_mark_done', props: expect.objectContaining({ item_type: 'task', outcome: 'completed' }) },
  ]);
});

test('a routine tapped on the widget is completed, and the app shows its list', async ({ page }) => {
  await loadWith(page, { dailies: [daily({ id: 'd1', title: 'Stretch' }), daily({ id: 'd2', title: 'Read' })] }, [{ itemId: 'd1' }]);

  // It lands on Dailies, where the routine is checked off.
  await expect(page.getByRole('button', { name: 'Uncheck "Stretch" for today' })).toBeVisible();
  await expect(page.getByRole('button', { name: 'Check off "Read" for today' })).toBeVisible();

  const dailies = await storedDailies(page);
  expect(dailies.map(d => [d.id, d.completedDates])).toEqual([['d1', [TODAY]], ['d2', []]]);
  expect(await recorded(page, 'checkoffDaily')).toHaveLength(1);
});

test('a routine that needs a barcode is never completed from the widget: the app opens its scanner instead', async ({ page }) => {
  await loadWith(page, { dailies: [daily({ id: 'd1', title: 'Take vitamins', barcode: '4006381333931' })] }, [{ itemId: 'd1' }]);

  await expect(page.getByRole('heading', { name: 'Verify: Take vitamins' })).toBeVisible();

  // Closing the scanner without a scan leaves the routine open.
  await page.getByRole('button', { name: 'Close scanner' }).click();
  await expect(page.getByRole('button', { name: 'Scan barcode to check off "Take vitamins"' })).toBeVisible();
  expect((await storedDailies(page))[0].completedDates).toEqual([]);
  expect(await recorded(page, 'checkoffDaily')).toHaveLength(0);
  expect(await recorded(page, 'widget_mark_done')).toEqual([
    { event: 'widget_mark_done', props: expect.objectContaining({ item_type: 'daily', outcome: 'open_scanner' }) },
  ]);
});

test('a tap that reaches the app while it is open is applied at once', async ({ page }) => {
  await loadWith(page, { tasks: [task({ id: 't1', title: 'Water the plants' })] });
  await expect(openToggle(page, 'Water the plants')).toBeVisible();

  await tapWhileOpen(page, [{ itemId: 't1' }]);

  await expect(doneToggle(page, 'Water the plants')).toBeVisible();
  expect((await storedTasks(page))[0].completed).toBe(true);
});

test('a tap read a second time never undoes its completion', async ({ page }) => {
  await loadWith(page, { tasks: [task({ id: 't1', title: 'Call the bank' })] }, [{ itemId: 't1' }]);
  await expect(doneToggle(page, 'Call the bank')).toBeVisible();

  // The same tap queued again (the app resumed before the queue was cleared,
  // a page that loaded twice): it is dropped, and the to-do stays done.
  await tapWhileOpen(page, [{ itemId: 't1' }]);
  await page.clock.fastForward(2000);
  await expect(doneToggle(page, 'Call the bank')).toBeVisible();
  expect(await recorded(page, 'item_unchecked')).toHaveLength(0);
  expect((await recorded(page, 'widget_mark_done')).map(e => e.props.outcome)).toEqual(['completed', 'dropped_already_done']);
});

test('a tap for an item that is done already is dropped instead of reopening it', async ({ page }) => {
  await loadWith(page, { tasks: [task({ id: 't1', title: 'Renew the passport', completed: true })] }, [{ itemId: 't1' }]);

  await expect(doneToggle(page, 'Renew the passport')).toBeVisible();
  expect((await storedTasks(page))[0].completed).toBe(true);
  expect(await recorded(page, 'item_unchecked')).toHaveLength(0);
  expect(await recorded(page, 'widget_mark_done')).toEqual([
    { event: 'widget_mark_done', props: expect.objectContaining({ outcome: 'dropped_already_done' }) },
  ]);
});

test('a tap that waited too long, or names a missing item, changes nothing', async ({ page }) => {
  await loadWith(page, { tasks: [task({ id: 't1', title: 'Book the train' }), task({ id: 't2', title: 'Print tickets' })] }, [
    { itemId: 't1', ageMs: 3 * 60_000 },
    { itemId: 'no-longer-here' },
  ]);

  await expect(openToggle(page, 'Book the train')).toBeVisible();
  await expect(openToggle(page, 'Print tickets')).toBeVisible();
  expect((await storedTasks(page)).map(t => t.completed)).toEqual([false, false]);

  const dropped = await recorded(page, 'widget_mark_done');
  expect(dropped.map(e => e.props.outcome).sort()).toEqual(['dropped_expired', 'dropped_unknown_item']);
});

test('two taps on one item complete it once', async ({ page }) => {
  await loadWith(page, { dailies: [daily({ id: 'd1', title: 'Meditate' })] }, [{ itemId: 'd1', ageMs: 4000 }, { itemId: 'd1', ageMs: 1000 }]);

  await expect(page.getByRole('button', { name: 'Uncheck "Meditate" for today' })).toBeVisible();
  expect((await storedDailies(page))[0].completedDates).toEqual([TODAY]);
  expect(await recorded(page, 'checkoffDaily')).toHaveLength(1);
});

test('with no tap queued, nothing is completed and nothing is reported', async ({ page }) => {
  await loadWith(page, { tasks: [task({ id: 't1', title: 'Tidy the desk' })] });

  await expect(openToggle(page, 'Tidy the desk')).toBeVisible();
  expect(await recorded(page, 'widget_mark_done')).toHaveLength(0);
});

test('a tap for an item the widget never offers (not locking, or a routine not due today) changes nothing', async ({ page }) => {
  // The intent can be run with any id; the app only applies what the widget would show.
  await loadWith(
    page,
    {
      tasks: [task({ id: 't1', title: 'Buy milk', isLocking: false })],
      dailies: [daily({ id: 'd1', title: 'Long run', targetDays: [6] })], // Saturdays; today is a Wednesday
    },
    [{ itemId: 't1' }, { itemId: 'd1' }],
  );

  await expect(openToggle(page, 'Buy milk')).toBeVisible();
  await expect.poll(async () => (await recorded(page, 'widget_mark_done')).length).toBe(2);
  expect((await storedTasks(page))[0].completed).toBe(false);
  expect((await storedDailies(page))[0].completedDates).toEqual([]);
  expect(await recorded(page, 'completeTask')).toHaveLength(0);
  expect(await recorded(page, 'checkoffDaily')).toHaveLength(0);
  const outcomes = (await recorded(page, 'widget_mark_done')).map(e => `${e.props.item_type}:${e.props.outcome}`).sort();
  expect(outcomes).toEqual(['daily:dropped_not_offered', 'task:dropped_not_offered']);
});
