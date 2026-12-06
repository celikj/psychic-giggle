/**
 * The shared fixture of P2-05b1 is the TypeScript's own answer: regenerate it
 * with `node scripts/gen-onboarding-fixture.mjs` when a rule changes. The
 * Swift ports (TrialTimeline.swift, TrialReminder.swift) are held to it in
 * ios/App/TaskLockTests/TrialReminderTests.swift. Runs in the fixture's zone;
 * Vitest gives each file its own process.
 */
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, it, expect, beforeAll } from 'vitest';
import { prospectiveTrialTimeline, trialEndsAt, trialTimeline } from './trialTimeline';
import { isWebReminderId, parseTrialReminder, reconcileTrialReminder } from './trialReminder';

const fixture = JSON.parse(readFileSync(join(__dirname, '__fixtures__', 'trial-reminder.json'), 'utf8'));

beforeAll(() => {
  process.env.TZ = fixture.timeZone;
});

describe('the trial fixture shared with the Swift ports', () => {
  it('is in a zone with daylight saving', () => {
    expect(new Date(2026, 9, 26, 12).getTimezoneOffset()).not.toBe(new Date(2026, 10, 2, 12).getTimezoneOffset());
  });

  it('matches every timeline', () => {
    expect(fixture.timelines.length).toBeGreaterThan(200);
    for (const c of fixture.timelines) {
      if (c.trialDays !== undefined) {
        expect(trialEndsAt(c.startedAt, c.trialDays), c.name).toBe(c.expectEndsAt);
        expect(prospectiveTrialTimeline(c.now, c.trialDays, c.reminderHour), c.name).toEqual(c.expect);
      } else {
        expect(trialTimeline({ startedAt: c.startedAt, endsAt: c.endsAt, now: c.now, reminderHour: c.reminderHour }), c.name).toEqual(c.expect);
      }
    }
  });

  it('matches every reminder decision, record and id', () => {
    expect(fixture.reminders.length).toBeGreaterThan(300);
    for (const c of fixture.reminders) {
      expect(reconcileTrialReminder({ subscription: c.subscription, record: c.record, permission: c.permission, now: c.now }), c.name).toEqual(c.expect);
    }
    for (const c of fixture.records) expect(parseTrialReminder(c.raw), String(c.raw)).toEqual(c.expect);
    for (const c of fixture.ids) expect(isWebReminderId(c.id), String(c.id)).toBe(c.expect);
  });
});
