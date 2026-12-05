import { test, expect, type Page } from '@playwright/test';
import { APP_DISPLAY_NAME, PREMIUM_DISPLAY_NAME } from '../src/lib/appName';

// Every test runs at a fixed local time, midday on a mid-month day, so none
// depends on when CI happens to run (a daily locking from 00:01 is not yet
// locking at 00:00:30; "yesterday" and "this week" change at midnight; the
// emergency pass is per day). The clock keeps ticking from this instant, so
// timers and countdowns still work.
const PINNED_NOW = new Date(2026, 6, 15, 12, 0, 0); // Wed 15 Jul 2026, 12:00 local

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: PINNED_NOW });
});

async function skipOnboarding(page: Page) {
  await page.goto('/');
  // Skip jumps to the final (setup) step rather than past it.
  await page.getByRole('button', { name: 'Skip', exact: true }).click();
  await page.getByRole('button', { name: 'Get Started' }).click();
  // P1-14: the first item step comes next; leave it for the routine builder.
  await page.getByRole('button', { name: 'Not now' }).click();
  // First run also offers the starter-routine questions; dismiss those too.
  await page.getByRole('button', { name: 'Skip for now' }).click();
  // Setup no longer ends on the paywall (D11).
  await expectNoPaywall(page);
}

async function expectNoPaywall(page: Page) {
  await expect(page.getByRole('dialog', { name: PREMIUM_DISPLAY_NAME })).toHaveCount(0);
}

test('the page title is the app name from src/lib/appName.ts', async ({ page }) => {
  await page.goto('/');
  await expect(page).toHaveTitle(APP_DISPLAY_NAME);
});

test.describe('onboarding', () => {
  test('shows on first launch, walks through, and never reappears after reload', async ({ page }) => {
    await page.goto('/');
    await expect(page.getByText(`Welcome to ${APP_DISPLAY_NAME}`)).toBeVisible();

    for (let i = 0; i < 3; i++) {
      await page.getByRole('button', { name: 'Next' }).click();
    }
    // The last step sets up blocking; off-device it explains it instead.
    await expect(page.getByText('Real App Blocking')).toBeVisible();
    await page.getByRole('button', { name: 'Get Started' }).click();
    // P1-14: the first item step comes next; leave it for the routine builder.
    await page.getByRole('button', { name: 'Not now' }).click();

    // The intro hands off to the starter-routine questions on first run.
    await expect(page.getByText('Build your routine')).toBeVisible();
    await page.getByRole('button', { name: 'Skip for now' }).click();

    // Setup ends on the app, not the paywall: Premium is offered after the
    // first unlock instead (D11, e2e/paywall-timing.spec.ts).
    await expect(page.getByText('No tasks yet')).toBeVisible();
    await expectNoPaywall(page);

    await page.reload();
    await expect(page.getByText('No tasks yet')).toBeVisible();
    await expect(page.getByText(`Welcome to ${APP_DISPLAY_NAME}`)).not.toBeVisible();
    await expect(page.getByText('Build your routine')).not.toBeVisible();
    await expect(page.getByText(PREMIUM_DISPLAY_NAME)).not.toBeVisible();
  });

  test('Skip lands on the setup step instead of skipping it', async ({ page }) => {
    await page.goto('/');
    await page.getByRole('button', { name: 'Skip', exact: true }).click();
    await expect(page.getByText('Real App Blocking')).toBeVisible();
    await expect(page.getByRole('button', { name: 'Skip', exact: true })).toHaveCount(0);
  });

  test('starter questions add the selected dailies with their times', async ({ page }) => {
    await page.goto('/');
    await page.getByRole('button', { name: 'Skip', exact: true }).click();
    await page.getByRole('button', { name: 'Get Started' }).click();
    // P1-14: the first item step comes next; leave it for the routine builder.
    await page.getByRole('button', { name: 'Not now' }).click();
    await expect(page.getByText('Build your routine')).toBeVisible();

    // "Brush your teeth before bed?" is preselected; say yes to one more.
    await expect(page.getByRole('button', { name: 'Brush your teeth before bed?' })).toHaveAttribute('aria-pressed', 'true');
    await page.getByRole('button', { name: 'Make your bed in the morning?' }).click();
    await page.getByRole('button', { name: 'Add 2 dailies' }).click();
    await expectNoPaywall(page);

    await page.getByRole('button', { name: 'Dailies' }).click();
    await expect(page.getByText('Brush teeth')).toBeVisible();
    await expect(page.getByText('Make the bed')).toBeVisible();
    await expect(page.getByText('Locks from 9:30 PM')).toBeVisible();

    // One-shot: never comes back, even after replaying the intro.
    await page.reload();
    await expect(page.getByText('Build your routine')).not.toBeVisible();
  });

  test('Settings > Replay the intro shows it again', async ({ page }) => {
    await skipOnboarding(page);
    await page.getByRole('button', { name: 'Settings' }).click();
    await page.getByRole('button', { name: 'Replay the intro' }).click();
    await expect(page.getByText(`Welcome to ${APP_DISPLAY_NAME}`)).toBeVisible();

    // A replay is just the walkthrough — no starter questions, no paywall.
    await page.getByRole('button', { name: 'Skip', exact: true }).click();
    await page.getByRole('button', { name: 'Get Started' }).click();
    // A replay ends at setup: no first item step (P1-14).
    await expect(page.getByText('What will you finish first?')).not.toBeVisible();
    await expect(page.getByText('Build your routine')).not.toBeVisible();
    await expect(page.getByText(PREMIUM_DISPLAY_NAME)).not.toBeVisible();
    await expect(page.getByText('Replay the intro')).toBeVisible();
  });

  test('landing tab after the starter flow is Dailies, not an empty To-Dos list', async ({ page }) => {
    await page.goto('/');
    await page.getByRole('button', { name: 'Skip', exact: true }).click();
    await page.getByRole('button', { name: 'Get Started' }).click();
    // P1-14: the first item step comes next; leave it for the routine builder.
    await page.getByRole('button', { name: 'Not now' }).click();
    await expect(page.getByText('Build your routine')).toBeVisible();

    // Preselected default (brush teeth) is the only daily added, no tasks
    // exist yet — landing anywhere but Dailies would drop the user on an
    // empty "no tasks yet" screen right after they just set up a routine.
    await page.getByRole('button', { name: 'Add 1 daily' }).click();
    await expectNoPaywall(page);
    await expect(page.getByText('Brush teeth')).toBeVisible();
    // The active nav button gets full opacity; inactive ones are dimmed.
    await expect(page.getByRole('button', { name: 'Dailies' })).toHaveClass(/opacity-100/);
    await expect(page.getByRole('button', { name: 'To-Dos' })).toHaveClass(/opacity-40/);
  });
});

test.describe('locking to-dos', () => {
  test('gate the blocker, unlock, and celebrate on completion', async ({ page }) => {
    await skipOnboarding(page);

    await page.getByRole('button', { name: 'Add Task' }).first().click();
    await page.getByPlaceholder('What needs to be done?').fill('Write report');
    await page.getByText('Make this a locking task').click();
    await page.getByRole('button', { name: 'Add Task' }).last().click();
    await expect(page.getByText('1 left to unlock')).toBeVisible();

    await page.getByRole('button', { name: 'Blocker' }).click();
    await expect(page.getByText('Finish 1 item to unlock')).toBeVisible();
    await expect(page.getByText('Locking items today')).toBeVisible();

    await page.getByRole('button', { name: 'To-Dos' }).click();
    await page.getByRole('button', { name: 'Mark "Write report" as done' }).click();
    await expect(page.getByText('Apps Unlocked!')).toBeVisible();
    await expect(page.getByText('Apps Unlocked', { exact: true }).first()).toBeVisible();
  });
});

test('the unlock celebration goes away, even if the item is unchecked right after', async ({ page }) => {
  await skipOnboarding(page);
  await page.getByRole('button', { name: 'Add Task' }).first().click();
  await page.getByPlaceholder('What needs to be done?').fill('Quick task');
  await page.getByText('Make this a locking task').click();
  await page.getByRole('button', { name: 'Add Task' }).last().click();

  await page.getByRole('button', { name: 'Mark "Quick task" as done' }).click();
  await expect(page.getByText('Apps Unlocked!')).toBeVisible();
  // A quick mis-tap used to cancel the hide timer and leave this up for good.
  await page.getByRole('button', { name: 'Mark "Quick task" as not done' }).click();
  await expect(page.getByText('Apps Unlocked!')).not.toBeVisible();

  await page.getByRole('button', { name: 'Mark "Quick task" as done' }).click();
  await expect(page.getByText('Apps Unlocked!')).toBeVisible();
  await expect(page.getByText('Apps Unlocked!')).not.toBeVisible({ timeout: 5000 });
});

test.describe('dailies', () => {
  test('a timed locking daily gates apps from its start time', async ({ page }) => {
    await skipOnboarding(page);
    await page.getByRole('button', { name: 'Dailies' }).click();

    await page.getByRole('button', { name: 'Add Daily' }).first().click();
    await page.getByPlaceholder('Daily routine name...').fill('Do laundry');
    await page.getByRole('button', { name: 'Toggle set time' }).click();
    await page.locator('input[type="time"]').fill('00:01');
    await page.getByText('Make this a locking daily').click();
    await page.getByRole('button', { name: 'Add Daily' }).last().click();

    await page.getByRole('button', { name: 'Blocker' }).click();
    await expect(page.getByText('Finish 1 item to unlock')).toBeVisible();
    await expect(page.getByText('Do laundry')).toBeVisible();

    await page.getByRole('button', { name: 'Dailies' }).click();
    await page.getByRole('button', { name: 'Check off "Do laundry" for today' }).click();
    await expect(page.getByText('Apps Unlocked!')).toBeVisible();
  });

  test('a quick-start template adds a preset daily, leaving the rest addable', async ({ page }) => {
    await skipOnboarding(page);
    await page.getByRole('button', { name: 'Dailies' }).click();
    await expect(page.getByText('Quick start')).toBeVisible();

    await page.getByRole('button', { name: /Brush teeth/ }).click();
    await expect(page.getByText('Brush teeth')).toBeVisible();
    await expect(page.getByText('Locks from 9:00 PM')).toBeVisible();

    // Adding one used to hide the whole picker, stranding the other
    // suggestions. The rest stay, and the one just added drops out of them.
    await expect(page.getByText('Quick start')).toBeVisible();
    await expect(page.getByText('Every night · 9:00 PM · locking')).not.toBeVisible();
    await page.getByRole('button', { name: /Walk the dog/ }).click();
    await expect(page.getByText('Walk the dog')).toBeVisible();

    // Dismissing is the way out, and it sticks across a reload.
    await page.getByRole('button', { name: 'Hide quick start suggestions' }).click();
    await expect(page.getByText('Quick start')).not.toBeVisible();
    await page.reload();
    await expect(page.getByText('Quick start')).not.toBeVisible();
  });

  test('the editor opens where the item is, not at the bottom of the list', async ({ page }) => {
    await skipOnboarding(page);
    await page.getByRole('button', { name: 'Dailies' }).click();
    for (const t of [/Brush teeth/, /Take vitamins/, /Walk the dog/]) {
      await page.getByRole('button', { name: t }).click();
    }

    // Edit the first routine. The form used to render after the whole list,
    // so this dropped the user at the bottom of the page.
    await page.getByRole('button', { name: 'Edit daily "Brush teeth"' }).first().click();

    const heading = page.getByText('Edit Daily', { exact: true });
    await expect(heading).toBeVisible();
    const box = await heading.boundingBox();
    expect(box).not.toBeNull();
    // Where the first card was — near the top, well inside the 844pt viewport.
    expect(box!.y).toBeLessThan(400);
    // The card it replaced is gone, and the ones below it stay.
    await expect(page.getByRole('button', { name: 'Check off "Brush teeth" for today' })).toHaveCount(0);
    await expect(page.getByText('Take vitamins')).toBeVisible();
  });

  test('a barcode daily only checks off with the registered code', async ({ page }) => {
    await skipOnboarding(page);
    await page.getByRole('button', { name: 'Dailies' }).click();

    await page.getByRole('button', { name: 'Add Daily' }).first().click();
    await page.getByPlaceholder('Daily routine name...').fill('Brush teeth');
    await page.getByRole('button', { name: /Require a barcode scan/ }).click();
    await expect(page.getByText('Camera unavailable')).toBeVisible(); // no camera in CI
    await page.getByPlaceholder('Type the code on the item…').fill('4006381333931');
    await page.getByRole('button', { name: 'OK' }).click();
    await expect(page.getByText(/Barcode registered/)).toBeVisible();
    await page.getByRole('button', { name: 'Add Daily' }).last().click();

    await page.getByRole('button', { name: 'Scan barcode to check off "Brush teeth"' }).click();
    await page.getByPlaceholder('Type the code on the item…').fill('9999');
    await page.getByRole('button', { name: 'OK' }).click();
    await expect(page.getByText(/not the registered code/)).toBeVisible();

    await page.getByPlaceholder('Type the code on the item…').fill('4006381333931');
    await page.getByRole('button', { name: 'OK' }).click();
    await expect(page.getByRole('button', { name: 'Uncheck "Brush teeth" for today' })).toBeVisible();
  });
});

test('a quick-start template adds a preset habit, leaving the rest addable', async ({ page }) => {
  await skipOnboarding(page);
  await page.getByRole('button', { name: 'Habits' }).click();
  await expect(page.getByText('Quick start')).toBeVisible();

  await page.getByRole('button', { name: /Meditate/ }).click();
  await expect(page.getByText('Meditate')).toBeVisible();

  await expect(page.getByText('Quick start')).toBeVisible();
  await page.getByRole('button', { name: /Drink water/ }).click();
  await expect(page.getByText('Drink water')).toBeVisible();

  await page.getByRole('button', { name: 'Hide quick start suggestions' }).click();
  await expect(page.getByText('Quick start')).not.toBeVisible();
});

test.describe('editing', () => {
  test('a to-do can be edited in place, and deleting a locking one warns first', async ({ page }) => {
    await skipOnboarding(page);

    await page.getByRole('button', { name: 'Add Task' }).first().click();
    await page.getByPlaceholder('What needs to be done?').fill('Original title');
    await page.getByRole('button', { name: 'Add Task' }).last().click();

    await page.getByRole('button', { name: 'Edit "Original title"' }).click();
    await expect(page.getByPlaceholder('What needs to be done?')).toHaveValue('Original title');
    await page.getByPlaceholder('What needs to be done?').fill('Edited title');
    await page.getByText('Make this a locking task').click();
    await page.getByRole('button', { name: 'Save Changes' }).click();
    await expect(page.getByText('Edited title')).toBeVisible();
    await expect(page.getByText('Lock', { exact: true })).toBeVisible();

    // Cancelling the confirm dialog must not delete anything.
    page.once('dialog', dialog => dialog.dismiss());
    await page.getByRole('button', { name: 'Delete "Edited title"' }).click();
    await expect(page.getByText('Edited title')).toBeVisible();

    // Accepting it does, after warning that it's currently locking apps.
    page.once('dialog', dialog => {
      expect(dialog.message()).toContain('locking your apps');
      dialog.accept();
    });
    await page.getByRole('button', { name: 'Delete "Edited title"' }).click();
    // Soft delete: the row is gone, and a 5-second undo toast appears.
    await expect(page.getByRole('button', { name: 'Delete "Edited title"' })).toHaveCount(0);
    await expect(page.getByText('Deleted Edited title')).toBeVisible();
  });
});

test.describe('task list interactions', () => {
  test('an overdue task surfaces on today and moves back with one tap', async ({ page }) => {
    await skipOnboarding(page);

    // Add a task dated yesterday by selecting it on the calendar strip.
    const yest = new Date(PINNED_NOW);
    yest.setDate(yest.getDate() - 1);
    const label = yest.toLocaleDateString('en-US', { weekday: 'long', month: 'long', day: 'numeric' });
    // exact, because getByRole matches the accessible name as a substring by
    // default: on the 2nd of a month this asked for "Saturday, August 1" and
    // also matched "Saturday, August 15" — always rendered, always the same
    // weekday — failing strict mode once a month.
    await page.getByRole('button', { name: label, exact: true }).click();
    await page.getByRole('button', { name: 'Add Task' }).first().click();
    await page.getByPlaceholder('What needs to be done?').fill('Yesterday chore');
    await page.getByRole('button', { name: 'Add Task' }).last().click();

    await page.getByRole('button', { name: 'Back to today' }).click();
    await expect(page.getByText('Overdue · 1')).toBeVisible();

    await page.getByRole('button', { name: 'Move "Yesterday chore" to today' }).click();
    await expect(page.getByText(/Overdue ·/)).not.toBeVisible();
    await expect(page.getByText('Yesterday chore')).toBeVisible();
  });

  test('tasks can be reordered by dragging the grip handle', async ({ page }) => {
    await skipOnboarding(page);
    for (const title of ['First task', 'Second task']) {
      await page.getByRole('button', { name: 'Add Task' }).first().click();
      await page.getByPlaceholder('What needs to be done?').fill(title);
      await page.getByRole('button', { name: 'Add Task' }).last().click();
    }

    const grip = page.getByRole('button', { name: 'Reorder "Second task"' });
    const from = (await grip.boundingBox())!;
    const to = (await page.getByRole('button', { name: 'Reorder "First task"' }).boundingBox())!;
    await page.mouse.move(from.x + from.width / 2, from.y + from.height / 2);
    await page.mouse.down();
    await page.mouse.move(from.x + from.width / 2, to.y, { steps: 8 });
    await page.mouse.up();

    const titles = await page.locator('[data-task-row] span.truncate').allTextContents();
    expect(titles.indexOf('Second task')).toBeLessThan(titles.indexOf('First task'));

    // The order survives a reload — it's persisted, not just visual.
    await page.reload();
    const titlesAfter = await page.locator('[data-task-row] span.truncate').allTextContents();
    expect(titlesAfter.indexOf('Second task')).toBeLessThan(titlesAfter.indexOf('First task'));
  });
});

test('emergency pass pauses the lock and counts down', async ({ page }) => {
  await skipOnboarding(page);
  await page.getByRole('button', { name: 'Add Task' }).first().click();
  await page.getByPlaceholder('What needs to be done?').fill('Locked task');
  await page.getByText('Make this a locking task').click();
  await page.getByRole('button', { name: 'Add Task' }).last().click();

  await page.getByRole('button', { name: 'Blocker' }).click();
  await page.getByRole('button', { name: /Emergency pass/ }).click();
  await expect(page.getByText('Use your emergency pass?')).toBeVisible();
  await expect(page.getByText(/one pass per day/)).toBeVisible();
  await page.getByRole('button', { name: 'Unlock' }).click();
  await expect(page.getByText(/apps lock again in/)).toBeVisible();
});

test('weekly stats card counts completions', async ({ page }) => {
  await skipOnboarding(page);
  await page.getByRole('button', { name: 'Add Task' }).first().click();
  await page.getByPlaceholder('What needs to be done?').fill('Counted task');
  await page.getByRole('button', { name: 'Add Task' }).last().click();
  await page.getByRole('button', { name: 'Mark "Counted task" as done' }).click();

  await page.getByRole('button', { name: 'Settings' }).click();
  await expect(page.getByText('Done this week')).toBeVisible();
  await expect(page.getByRole('img', { name: /Completions per day this week: 0, 0, 0, 0, 0, 0, 1/ })).toBeVisible();
});

test('tapping the To-Dos progress ring opens stats, since they were otherwise buried in Settings', async ({ page }) => {
  await skipOnboarding(page);
  await page.getByRole('button', { name: 'View your stats' }).click();
  await expect(page.getByText('Done this week')).toBeVisible();
});

test.describe('settings', () => {
  test('shows the on-device privacy note and export/import rows', async ({ page }) => {
    await skipOnboarding(page);
    await page.getByRole('button', { name: 'Settings' }).click();

    await expect(page.getByText('Your data stays on this device')).toBeVisible();
    // The note must not contradict the privacy policy, which discloses
    // usage analytics with a random per-install ID (P1-18): never "anonymous".
    await expect(page.getByText(/sends usage events .* with a random ID for this install/)).toBeVisible();
    await expect(page.getByText(/anonymous/i)).toHaveCount(0);
    await expect(page.getByText(/Nothing is uploaded, tracked/)).toHaveCount(0);
    await expect(page.getByRole('button', { name: 'Export data' })).toBeVisible();
    await expect(page.getByRole('button', { name: 'Import data' })).toBeVisible();
    // Not running as a native app in this suite, so reminders can't be enabled here.
    await expect(page.getByText('Available in the iPhone app')).toBeVisible();
  });

  test('offers Premium directly, without having to hit a limit first', async ({ page }) => {
    await skipOnboarding(page);
    await page.getByRole('button', { name: 'Settings' }).click();

    await page.getByRole('button', { name: `Upgrade to ${PREMIUM_DISPLAY_NAME}` }).click();
    await expect(page.getByText(PREMIUM_DISPLAY_NAME)).toBeVisible();
    // Opened deliberately rather than by being blocked, so no limits warning.
    await expect(page.getByText(/Free tier is limited to/)).not.toBeVisible();

    await page.getByRole('button', { name: /Subscribe Annual/ }).click();
    await expect(page.getByText('Active — unlimited locking tasks and routines')).toBeVisible();
  });
});

test('data survives a reload', async ({ page }) => {
  await skipOnboarding(page);
  await page.getByRole('button', { name: 'Add Task' }).first().click();
  await page.getByPlaceholder('What needs to be done?').fill('Persisted task');
  await page.getByRole('button', { name: 'Add Task' }).last().click();
  await expect(page.getByText('Persisted task')).toBeVisible();

  await page.reload();
  await expect(page.getByText('Persisted task')).toBeVisible();
});

test.describe('strict mode', () => {
  test('disables the blocker toggle and prevents deleting locking items', async ({ page }) => {
    await skipOnboarding(page);
    
    // Add a locking task
    await page.getByRole('button', { name: 'Add Task' }).first().click();
    await page.getByPlaceholder('What needs to be done?').fill('Strict task');
    await page.getByText('Make this a locking task').click();
    await page.getByRole('button', { name: 'Add Task' }).last().click();
    
    // Enable strict mode in the Blocker tab — it lives behind the collapsed
    // "Advanced" disclosure by default.
    await page.getByRole('button', { name: 'Blocker' }).click();
    await page.getByRole('button', { name: 'Advanced' }).click();

    await expect(page.getByRole('switch', { name: 'Strict Mode' })).toHaveAttribute('aria-checked', 'false');
    await page.getByRole('switch', { name: 'Strict Mode' }).click();
    await expect(page.getByText('Enable Strict Mode?')).toBeVisible();
    await page.getByRole('button', { name: 'Enable' }).click();

    // Verify it's active
    await expect(page.getByText('Active — controls locked until tasks done')).toBeVisible();
    
    // Go back to tasks and try to delete the locking task
    await page.getByRole('button', { name: 'To-Dos' }).click();
    
    page.once('dialog', dialog => {
      expect(dialog.message()).toContain('Strict Mode is active');
      dialog.accept();
    });
    await page.getByRole('button', { name: 'Delete "Strict task"' }).click();
    // Task should still be there
    await expect(page.getByText('Strict task')).toBeVisible();
    
    // Complete the task
    await page.getByRole('button', { name: 'Mark "Strict task" as done' }).click();
    
    // Go back to Blocker, strict mode should be lifted
    await page.getByRole('button', { name: 'Blocker' }).click();
    await expect(page.getByText('Armed — activates when locking items are pending')).toBeVisible();
  });
});

test.describe('paywall', () => {
  // App Review rejected build 31 under guideline 3.1.2(c) for promoting the
  // free trial more conspicuously than the billed amount.
  test('never states an offer without the amount that will be billed', async ({ page }) => {
    await skipOnboarding(page);
    await page.getByRole('button', { name: 'Settings' }).click();
    await page.getByRole('button', { name: `Upgrade to ${PREMIUM_DISPLAY_NAME}` }).click();

    // The trial line carries the price it converts to, not just "7 days free".
    await expect(page.getByText('7 days free, then $29.99 per year')).toBeVisible();
    // The billed amount is the biggest thing on the row.
    const price = page.getByText('$29.99', { exact: true });
    await expect(price).toBeVisible();
    await expect(price).toHaveClass(/text-xl/);
    const trialNote = page.getByText('7 days free, then $29.99 per year');
    await expect(trialNote).toHaveClass(/text-\[11px\]/);

    // Full terms, per plan, in prose.
    await expect(
      page.getByText(/Free for 7 days, then \$29\.99 per year\..*cancel at least 24 hours/)
    ).toBeVisible();
    await expect(page.getByText(/\$4\.99 per month\. Renews automatically until cancelled/)).toBeVisible();

    // A plan with no offer advertises none.
    await expect(page.getByText(/free.*then \$4\.99/i)).not.toBeVisible();
  });

  test('free tier limits daily and locking tasks', async ({ page }) => {
    await skipOnboarding(page);
    
    // Web mocks natively to free tier initially. Free tier allows 1 locking
    // daily — the 2nd should trigger the paywall.
    await page.getByRole('button', { name: 'Dailies' }).click();

    // Add the one free locking daily
    await page.getByRole('button', { name: 'Add Daily' }).first().click();
    await page.getByPlaceholder('Daily routine name...').fill('Locking Daily 1');
    await page.getByText('Make this a locking daily').click();
    await page.getByRole('button', { name: 'Add Daily' }).last().click();

    // Add a 2nd locking daily -> should trigger the paywall
    await page.getByRole('button', { name: 'Add Daily' }).first().click();
    await page.getByPlaceholder('Daily routine name...').fill('Paid Daily 2');
    await page.getByText('Make this a locking daily').click();
    await page.getByRole('button', { name: 'Add Daily' }).last().click();

    // Assert paywall is visible
    await expect(page.getByText(PREMIUM_DISPLAY_NAME)).toBeVisible();
    await expect(page.getByText(/Free tier is limited to/)).toBeVisible();

    // "Purchase" a plan — off-device the packages are stand-ins and the
    // purchase is mocked, so this exercises the real paywall layout.
    await page.getByRole('button', { name: /Subscribe Annual/ }).click();

    // Paywall should close, and now we can add the 2nd daily
    await expect(page.getByText(PREMIUM_DISPLAY_NAME)).not.toBeVisible();
    await page.getByRole('button', { name: 'Add Daily' }).last().click();
    await expect(page.getByText('Paid Daily 2')).toBeVisible();

    // 2. Try locking tasks limit
    await page.getByRole('button', { name: 'To-Dos' }).click();
    // Since we purchased premium above, we shouldn't hit the free per-day limit.
    // Let's just create 3 locking tasks and it should succeed because we are premium.

    await page.getByRole('button', { name: 'Add Task' }).first().click();
    await page.getByPlaceholder('What needs to be done?').fill('Lock 1');
    await page.getByText('Make this a locking task').click();
    await page.getByRole('button', { name: 'Add Task' }).last().click();
    
    await page.getByRole('button', { name: 'Add Task' }).first().click();
    await page.getByPlaceholder('What needs to be done?').fill('Lock 2');
    await page.getByText('Make this a locking task').click();
    await page.getByRole('button', { name: 'Add Task' }).last().click();
    
    await page.getByRole('button', { name: 'Add Task' }).first().click();
    await page.getByPlaceholder('What needs to be done?').fill('Lock 3');
    await page.getByText('Make this a locking task').click();
    await page.getByRole('button', { name: 'Add Task' }).last().click();
    
    await expect(page.getByText('Lock 3')).toBeVisible();
  });
});

