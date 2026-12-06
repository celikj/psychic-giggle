import { describe, it, expect } from 'vitest';
import {
  TRIAL_REMINDER_ID,
  WEB_REMINDER_ID_LIMIT,
  encodeTrialReminder,
  isWebReminderId,
  mayAskReminderPermission,
  parseTrialReminder,
  reconcileTrialReminder,
  wantsTrialReminder,
  type ReminderPermission,
  type TrialReminderRecord,
  type TrialSubscription,
} from './trialReminder';
import { DAY_MS } from './trialTimeline';

/** Local wall-clock helpers, so the cases read the same in every time zone. */
const at = (day: number, hour: number, minute = 0) => new Date(2026, 11, day, hour, minute).getTime();
/** Monday 2026-12-07, 10:00 local: the trial starts, and ends seven days later. */
const START = at(7, 10);
const END = START + 7 * DAY_MS;
/** Day 5, 10:00 local: when the reminder fires. */
const REMIND_AT = at(11, 10);

const trial = (over: Partial<TrialSubscription> = {}): TrialSubscription => ({
  active: true,
  trial: true,
  willRenew: true,
  startedAt: START,
  endsAt: END,
  ownership: 'PURCHASED',
  ...over,
});

const scheduled: TrialReminderRecord = { v: 1, trialEndsAt: END, remindAt: REMIND_AT };

/** Day 1, a minute after the purchase, unless a case says otherwise. */
const decide = (
  subscription: TrialSubscription,
  record: TrialReminderRecord | null = null,
  permission: ReminderPermission = 'granted',
  now: number = START + 60 * 1000,
) => reconcileTrialReminder({ subscription, record, permission, now });

describe('notification id ranges (ADR 0001, section 2)', () => {
  it('gives the trial reminder the lowest native id, above the web range', () => {
    expect(TRIAL_REMINDER_ID).toBe(3_000_000_000);
    expect(TRIAL_REMINDER_ID).toBeGreaterThanOrEqual(WEB_REMINDER_ID_LIMIT);
  });

  it("lets the web resync tell its own reminders from the native one", () => {
    // The web scheme: hashId(id) * 10 + weekday, with hashId below 100,000,000.
    expect(isWebReminderId(0)).toBe(true);
    expect(isWebReminderId(99_999_999 * 10 + 6)).toBe(true);
    expect(isWebReminderId(2_000_000_000)).toBe(true); // the evening nudge
    expect(isWebReminderId(2_000_000_001)).toBe(true); // "emergency pass ended"
    expect(isWebReminderId(WEB_REMINDER_ID_LIMIT - 1)).toBe(true);

    expect(isWebReminderId(WEB_REMINDER_ID_LIMIT)).toBe(false);
    expect(isWebReminderId(TRIAL_REMINDER_ID)).toBe(false);
    expect(isWebReminderId(-1)).toBe(false);
    expect(isWebReminderId(Number.NaN)).toBe(false);
    expect(isWebReminderId(1.5)).toBe(false);
  });
});

describe('mayAskReminderPermission', () => {
  it('asks only while iOS has not answered yet', () => {
    expect(mayAskReminderPermission('prompt')).toBe(true);
    expect(mayAskReminderPermission('granted')).toBe(false);
    expect(mayAskReminderPermission('denied')).toBe(false);
  });
});

describe('wantsTrialReminder', () => {
  it('is a trial that is active and will be billed', () => {
    expect(wantsTrialReminder(trial())).toBe(true);
    expect(wantsTrialReminder(trial({ active: false }))).toBe(false);
    expect(wantsTrialReminder(trial({ trial: false }))).toBe(false);
    expect(wantsTrialReminder(trial({ willRenew: false }))).toBe(false);
    // A family member is never charged for the owner's trial; unknown is treated the same.
    expect(wantsTrialReminder(trial({ ownership: 'FAMILY_SHARED' }))).toBe(false);
    expect(wantsTrialReminder(trial({ ownership: 'UNKNOWN' }))).toBe(false);
  });
});

describe('the record', () => {
  it('is written as compact, versioned JSON with a fixed field order', () => {
    expect(encodeTrialReminder(scheduled)).toBe(
      `{"v":1,"trialEndsAt":${END},"remindAt":${REMIND_AT}}`,
    );
  });

  it('reads back exactly what was written', () => {
    expect(parseTrialReminder(encodeTrialReminder(scheduled))).toEqual(scheduled);
  });

  it('reads an absent value as nothing scheduled', () => {
    expect(parseTrialReminder(null)).toBeNull();
    expect(parseTrialReminder('')).toBeNull();
  });

  // Nothing scheduled is the safe reading: the next reconciliation decides again.
  it("reads anything unreadable or of another version as nothing scheduled", () => {
    expect(parseTrialReminder('not json')).toBeNull();
    expect(parseTrialReminder('null')).toBeNull();
    expect(parseTrialReminder('[]')).toBeNull();
    expect(parseTrialReminder('{"v":2,"trialEndsAt":1,"remindAt":1}')).toBeNull();
    expect(parseTrialReminder(`{"v":1,"trialEndsAt":${END}}`)).toBeNull();
    expect(parseTrialReminder(`{"v":1,"trialEndsAt":"${END}","remindAt":${REMIND_AT}}`)).toBeNull();
    expect(parseTrialReminder(`{"v":1,"trialEndsAt":${END}.5,"remindAt":${REMIND_AT}}`)).toBeNull();
  });
});

describe('reconcileTrialReminder: scheduling', () => {
  it('schedules the reminder on day 1 of a trial that will be billed, for day 5 at 10:00', () => {
    expect(decide(trial())).toEqual({ action: 'schedule', record: scheduled });
  });

  it('leaves a reminder alone that is already the one wanted', () => {
    expect(decide(trial(), scheduled)).toEqual({ action: 'keep', record: scheduled });
  });

  // A restore on a second device, or a first launch after the purchase elsewhere.
  it('schedules on a later day too, as long as the reminder is still ahead', () => {
    const day3 = at(10, 18);
    expect(decide(trial(), null, 'granted', day3)).toEqual({ action: 'schedule', record: scheduled });
  });

  it('schedules anew when the store reports other dates for the trial', () => {
    const later = END + DAY_MS;
    expect(decide(trial({ endsAt: later }), scheduled)).toEqual({ action: 'schedule', record: { v: 1, trialEndsAt: later, remindAt: at(12, 10) } });
  });

  it('honours a custom reminder hour', () => {
    const decision = reconcileTrialReminder({ subscription: trial(), record: null, permission: 'granted', now: START, reminderHour: 9 });
    expect(decide(trial())).toEqual({ action: 'schedule', record: scheduled });
    expect(decision).toEqual({ action: 'schedule', record: { v: 1, trialEndsAt: END, remindAt: at(11, 9) } });
  });
});

describe('reconcileTrialReminder: no notification permission', () => {
  // Show the date and promise nothing (the research's strongest reassurance is a reminder that comes).
  it('does not schedule without the permission, and records nothing', () => {
    expect(decide(trial(), null, 'denied')).toEqual({ action: 'blocked', record: scheduled });
    expect(decide(trial(), null, 'prompt')).toEqual({ action: 'blocked', record: scheduled });
  });

  it('removes a reminder that is no longer the wanted one instead of leaving it stale', () => {
    const stale: TrialReminderRecord = { v: 1, trialEndsAt: END - 7 * DAY_MS, remindAt: REMIND_AT - 7 * DAY_MS };
    expect(decide(trial(), stale, 'denied')).toEqual({ action: 'blocked', record: scheduled });
  });

  // If the permission comes back, the request the user was promised is delivered.
  it('keeps the wanted reminder when the permission is taken away after it was set', () => {
    expect(decide(trial(), scheduled, 'denied')).toEqual({ action: 'keep', record: scheduled });
  });
});

describe('reconcileTrialReminder: cancelling', () => {
  // The roadmap's rule: cancel it if the subscription will not renew.
  it('cancels once the user turned off renewal: nothing will be charged', () => {
    expect(decide(trial({ willRenew: false }), scheduled)).toEqual({ action: 'cancel' });
    expect(decide(trial({ willRenew: false }))).toEqual({ action: 'cancel' });
  });

  it('cancels when the trial is over: expired, refunded or removed', () => {
    expect(decide(trial({ active: false }), scheduled)).toEqual({ action: 'cancel' });
  });

  it('cancels when the trial converted to a paid subscription', () => {
    expect(decide(trial({ trial: false, startedAt: null }), scheduled)).toEqual({ action: 'cancel' });
  });

  it('clears any leftover request for a free user (cancelling nothing is harmless)', () => {
    expect(decide(trial({ active: false, trial: false, willRenew: false }))).toEqual({ action: 'cancel' });
  });

  // Ask to Buy: no entitlement until the approval lands; then the scheduler runs again.
  it('clears any leftover request while a purchase waits for approval', () => {
    expect(decide({ active: false, trial: false, willRenew: false, startedAt: null, endsAt: null, ownership: 'UNKNOWN' })).toEqual({ action: 'cancel' });
  });

  it('cancels when the store gave no dates to place the reminder by', () => {
    expect(decide(trial({ startedAt: null }), scheduled)).toEqual({ action: 'cancel' });
    expect(decide(trial({ endsAt: null }))).toEqual({ action: 'cancel' });
  });
});

describe('reconcileTrialReminder: a reminder whose time has passed', () => {
  // A restore on day 6, or a permission granted too late: a late reminder is not set.
  it('is not scheduled any more, even with the permission', () => {
    expect(decide(trial(), null, 'granted', at(13, 12))).toEqual({ action: 'cancel' });
    expect(decide(trial(), null, 'granted', at(11, 10))).toEqual({ action: 'cancel' });
  });

  it('clears what is on record once its time is past', () => {
    expect(decide(trial(), scheduled, 'granted', REMIND_AT)).toEqual({ action: 'cancel' });
  });

  it('is kept until its exact time', () => {
    expect(decide(trial(), scheduled, 'granted', REMIND_AT - 1)).toEqual({ action: 'keep', record: scheduled });
  });
});

describe('reconcileTrialReminder: a trial too short for a reminder', () => {
  it('schedules nothing and clears anything left over', () => {
    const threeDays = trial({ endsAt: START + 3 * DAY_MS });
    expect(decide(threeDays)).toEqual({ action: 'cancel' });
    expect(decide(threeDays, scheduled)).toEqual({ action: 'cancel' });
  });
});
