/**
 * The shared fixture of P3-06 is the TypeScript's own answer: regenerate it
 * with `node scripts/gen-fixtures.mjs` when a rule changes. The Swift ports
 * (Reminders.swift, BackupArchive.swift, ShieldSettingsRules.swift) are held to
 * it in ios/App/TaskLockTests/TrialReminderTests.swift and
 * StoredValueLeniencyTests.swift. Runs in the fixture's zone; Vitest gives each
 * file its own process.
 */
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, it, expect, beforeAll } from 'vitest';
import { hashId } from './reminderHash';
import { computeLeadReminder, deferOutOfQuietHours, QUIET_HOURS_END, QUIET_HOURS_START, REMINDER_LEAD_MINUTES } from './notificationTimes';
import { isBackupData } from './backup';
import { canSetShieldMessage, canUseShieldTheme, isPremiumShieldTheme, SHIELD_THEMES, shieldThemeById } from './shieldThemes';

const fixture = JSON.parse(readFileSync(join(__dirname, '__fixtures__', 'settings.json'), 'utf8'));

beforeAll(() => {
  process.env.TZ = fixture.timeZone;
});

describe('the settings fixture shared with the Swift ports', () => {
  it('is in a zone with daylight saving', () => {
    expect(new Date(2026, 9, 26, 12).getTimezoneOffset()).not.toBe(new Date(2026, 11, 7, 12).getTimezoneOffset());
  });

  it('has the constants', () => {
    expect(fixture.leadMinutes).toBe(REMINDER_LEAD_MINUTES);
    expect(fixture.quietHours).toEqual({ start: QUIET_HOURS_START, end: QUIET_HOURS_END });
  });

  it('matches every hashed id', () => {
    expect(fixture.hashIds.length).toBeGreaterThan(30);
    // Ids whose hash has the sign bit set are among them: `Math.imul` wraps to int32, and the id is the absolute value.
    let negative = 0;
    for (const c of fixture.hashIds) {
      expect(hashId(c.id), JSON.stringify(c.id)).toBe(c.expect);
      let h = 2166136261;
      for (let i = 0; i < c.id.length; i++) {
        h ^= c.id.charCodeAt(i);
        h = Math.imul(h, 16777619);
      }
      if (h < 0) negative++;
    }
    expect(negative).toBeGreaterThan(20);
    // The id is below the limit the daily id is built from: hash * 10 + weekday stays below 1,000,000,000.
    for (const c of fixture.hashIds) expect(c.expect).toBeLessThan(100_000_000);
  });

  it('matches the lead of every minute of a day, and of the texts that read otherwise', () => {
    expect(fixture.leads.length).toBe(24 * 60 + 8);
    for (const c of fixture.leads) {
      const { minuteOfDay, dayOffset, leadMinutes } = computeLeadReminder(c.time);
      // A NaN minute is null in the fixture, as JSON writes it.
      expect([Number.isNaN(minuteOfDay) ? null : minuteOfDay, dayOffset, leadMinutes], c.time).toEqual(c.expect);
    }
  });

  it('matches every deferred time', () => {
    expect(fixture.defers.length).toBeGreaterThan(8);
    for (const c of fixture.defers) expect(deferOutOfQuietHours(new Date(c.at)).getTime(), c.name).toBe(c.expect);
  });

  it('matches every backup text', () => {
    for (const c of fixture.backupValidity) expect(isBackupData(JSON.parse(c.text)), c.name).toBe(c.expect);
    // Nothing but the three lists is checked: not the version, not the members, not what the lists hold.
    expect(fixture.backupValidity.filter((c: { expect: boolean }) => c.expect).length).toBe(6);
  });

  it('matches every theme gate', () => {
    expect(fixture.themes.themes.map((t: { id: string }) => t.id)).toEqual(SHIELD_THEMES.map(t => t.id));
    for (const c of fixture.themes.premiumTheme) expect(isPremiumShieldTheme(c.id), c.id).toBe(c.expect);
    for (const c of fixture.themes.byId) expect(shieldThemeById(c.id).id, String(c.id)).toBe(c.expect);
    for (const c of fixture.themes.use) expect(canUseShieldTheme(c.id, c.isPremium), `${c.id} ${c.isPremium}`).toBe(c.expect);
    for (const c of fixture.themes.canMessage) expect(canSetShieldMessage(c.isPremium)).toBe(c.expect);
  });
});
