/**
 * Three small rules, each with its proof.
 *
 * - The reminders are native from P3-06 on (`ReminderRules` and
 *   `ReminderScheduler` in ios/App/TaskLockKit, held to
 *   src/lib/__fixtures__/settings.json): the web layer schedules nothing and
 *   does not import the Local Notifications plugin. The web rule of the cancel
 *   from P2-05b (`webOwnedNotifications`) stays as the fixture's reference.
 * - The backup is native from P3-06 on (`BackupArchive`, `AutoBackup`): the web
 *   layer writes no automatic backup, finds none at the first run, and imports
 *   neither the Filesystem nor the Share plugin.
 * - `docs/telemetry.md` stays in step with the code: every event name it can
 *   send has a row, and the two property values P2-05b makes the app send are
 *   written down.
 */
import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { TRIAL_REMINDER_ID, WEB_REMINDER_ID_LIMIT, webOwnedNotifications } from './trialReminder';
import { autoBackupToDocuments, checkForExistingBackup, isBackupData, type BackupData } from './backup';

const ROOT = fileURLToPath(new URL('../..', import.meta.url));
const read = (...parts: string[]) => readFileSync(join(ROOT, ...parts), 'utf8');

describe('the reminders are native from P3-06 on', () => {
  it('keeps the web rule of the cancel, as the fixture knows it', () => {
    const pending = [
      { id: 12 }, // hashId(id) * 10 + weekday
      { id: 99_999_999 * 10 + 6 },
      { id: 2_000_000_000 }, // the evening nudge
      { id: 2_000_000_001 }, // "emergency pass ended"
      { id: WEB_REMINDER_ID_LIMIT - 1 },
      { id: WEB_REMINDER_ID_LIMIT },
      { id: TRIAL_REMINDER_ID },
      { id: TRIAL_REMINDER_ID + 1 },
    ];
    expect(webOwnedNotifications(pending)).toEqual(pending.slice(0, 5));
    expect(webOwnedNotifications([])).toEqual([]);
  });

  it('schedules nothing from the web layer and does not import the plugin', () => {
    const source = read('src', 'hooks', 'useNotifications.ts');
    expect(source).not.toContain('@capacitor/local-notifications');
    expect(source).not.toContain('LocalNotifications');
    expect(source).not.toMatch(/\bschedule\(/);
    expect(source).not.toContain('requestPermissions');
    // The switch only keeps the flag in a browser; on a device it is the scheduler's.
    expect(source).toContain('if (!isNative) {');
    expect(source).toContain("permission: 'prompt' as PermissionState");
  });
});

describe('the backup is native from P3-06 on', () => {
  it('writes no automatic backup and finds none at the first run', async () => {
    const data: BackupData = { version: 1, exportedAt: '2026-12-07T00:00:00.000Z', tasks: [], habits: [], dailies: [] };
    expect(isBackupData(data)).toBe(true);
    expect(isBackupData({ version: 1, exportedAt: 'x', tasks: [] })).toBe(false);
    expect(await autoBackupToDocuments(data)).toBe(false);
    expect(await checkForExistingBackup()).toBeNull();
  });

  it('imports neither the Filesystem nor the Share plugin', () => {
    const source = read('src', 'lib', 'backup.ts');
    expect(source).not.toContain('@capacitor/filesystem');
    expect(source).not.toContain('@capacitor/share');
  });
});

describe('docs/telemetry.md stays in step with the code', () => {
  const doc = read('docs', 'telemetry.md');

  /** Every string of the events fixture, whichever group lists it. */
  function names(value: unknown): string[] {
    if (Array.isArray(value)) return value.flatMap(names);
    if (value && typeof value === 'object') return Object.values(value).flatMap(names);
    return typeof value === 'string' ? [value] : [];
  }

  it('has a row for every event the app can send', () => {
    const events = names(JSON.parse(read('src', 'lib', '__fixtures__', 'telemetry-events.json')));
    expect(events.length).toBeGreaterThan(40);
    for (const name of events) {
      // A family shares a row, its later members by the words after a shared head:
      // `screen_time_apps_selected` / `_apps_picker_dismissed`.
      const parts = name.split('_');
      const inARow = doc.split('\n').some(line => parts.slice(1).some((_, i) =>
        line.includes(parts.slice(0, i + 1).join('_')) && line.includes('`_' + parts.slice(i + 1).join('_') + '`')));
      expect(doc.includes(`\`${name}\``) || inARow, name).toBe(true);
    }
  });

  it("writes down notification_permission_result.source = trial_reminder, the paywall's ask", () => {
    const row = doc.split('\n').find(line => line.startsWith('| `notification_permission_result`'));
    expect(row).toBeDefined();
    expect(row).toContain('`trial_reminder`');
    expect(row).toContain('Only `prior = prompt` means the system dialog was shown');
    expect(doc).toMatch(/trial_reminder[\s\S]{0,200}P2-05b/);
  });

  it('writes down the three codes of offerings_unavailable.reason, and that they are codes since P2-05b', () => {
    const row = doc.split('\n').find(line => line.startsWith('| `offerings_unavailable`'));
    expect(row).toBeDefined();
    for (const code of ['`empty_offering`', '`no_offering`', '`error`']) expect(row).toContain(code);
    expect(doc).toMatch(/`offerings_unavailable\.reason`[\s\S]{0,300}P2-05b/);
  });

  it('says which layer sends each paywall event since P2-05b', () => {
    for (const name of [
      'paywall_viewed', 'paywall_dismissed', 'purchase_started', 'trial_started', 'purchase_completed',
      'purchase_cancelled', 'purchase_pending', 'purchase_failed', 'restore_started', 'restore_completed', 'restore_failed',
    ]) {
      expect(doc, name).toMatch(new RegExp(`^\\| \`${name}\` \\| native \\|`, 'm'));
    }
    expect(doc).toMatch(/^\| `paywall_dismiss_reason` \| web \|/m);
  });

  it("writes down weekly_report_viewed's three properties and the new paywall source, since P2-06b", () => {
    const row = doc.split('\n').find(line => line.startsWith('| `weekly_report_viewed`'));
    expect(row).toBeDefined();
    for (const prop of ['`trigger`', '`attempts`', '`offer`']) expect(row).toContain(prop);
    expect(row).toContain('P2-06b');
    // The buckets, both trigger values and the four offer values, each where the event is explained.
    const section = doc.slice(doc.indexOf('| `weekly_report_viewed`'), doc.indexOf('## Two layers'));
    for (const value of ['`day7`', '`user`', '`0`', '`1-2`', '`3-5`', '`6-10`', '`11-20`', '`21+`', '`free_trial`', '`plans`', '`teaser`', '`none`']) {
      expect(section, value).toContain(value);
    }
    expect(section).toMatch(/Never sent: the raw count/);
    // The paywall the report opens keeps paywall_viewed, with the report as its source.
    expect(doc).toMatch(/`source`: [\s\S]{0,400}`weekly_report`/);
    expect(doc).toMatch(/never after a `proactive` paywall/);
  });
});
