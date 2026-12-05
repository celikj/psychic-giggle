import { describe, it, expect } from 'vitest';
import {
  computeLeadReminder,
  deferOutOfQuietHours,
  isQuietHour,
  QUIET_HOURS_END,
  QUIET_HOURS_START,
  REMINDER_LEAD_MINUTES,
} from './notificationTimes';

const hhmm = (minuteOfDay: number) =>
  `${String(Math.floor(minuteOfDay / 60)).padStart(2, '0')}:${String(minuteOfDay % 60).padStart(2, '0')}`;

describe('isQuietHour', () => {
  it('is the first half hour after midnight, end exclusive', () => {
    expect(QUIET_HOURS_START).toBe(0);
    expect(QUIET_HOURS_END).toBe(30);
    expect(isQuietHour(0)).toBe(true);
    expect(isQuietHour(29)).toBe(true);
    expect(isQuietHour(30)).toBe(false);
  });

  it('is false for the rest of the day, and for out-of-range input', () => {
    expect(isQuietHour(480)).toBe(false); // 08:00
    expect(isQuietHour(1439)).toBe(false); // 23:59
    expect(isQuietHour(-1)).toBe(false);
    expect(isQuietHour(1440)).toBe(false);
  });
});

describe('computeLeadReminder', () => {
  it('reminds the usual lead before the lock, on the same day', () => {
    expect(computeLeadReminder('21:00')).toEqual({ minuteOfDay: 20 * 60 + 45, dayOffset: 0, leadMinutes: 15 });
    expect(computeLeadReminder('12:00')).toEqual({ minuteOfDay: 11 * 60 + 45, dayOffset: 0, leadMinutes: REMINDER_LEAD_MINUTES });
  });

  it('a lead that crosses midnight falls on the evening before', () => {
    expect(computeLeadReminder('00:10')).toEqual({ minuteOfDay: 23 * 60 + 55, dayOffset: -1, leadMinutes: 15 });
    expect(computeLeadReminder('00:00')).toEqual({ minuteOfDay: 23 * 60 + 45, dayOffset: -1, leadMinutes: 15 });
  });

  it('moves a lead that would land in the quiet hours to 23:45 the evening before', () => {
    // 00:15 used to remind at 00:00, 00:20 at 00:05, 00:44 at 00:29.
    expect(computeLeadReminder('00:15')).toEqual({ minuteOfDay: 23 * 60 + 45, dayOffset: -1, leadMinutes: 30 });
    expect(computeLeadReminder('00:20')).toEqual({ minuteOfDay: 23 * 60 + 45, dayOffset: -1, leadMinutes: 35 });
    expect(computeLeadReminder('00:44')).toEqual({ minuteOfDay: 23 * 60 + 45, dayOffset: -1, leadMinutes: 59 });
  });

  it('the usual lead again from 00:45, the first lock whose lead is past the quiet hours', () => {
    expect(computeLeadReminder('00:45')).toEqual({ minuteOfDay: 30, dayOffset: 0, leadMinutes: 15 });
    expect(computeLeadReminder('01:00')).toEqual({ minuteOfDay: 45, dayOffset: 0, leadMinutes: 15 });
  });

  it('never schedules inside the quiet hours, for every lock time of the day', () => {
    for (let lock = 0; lock < 24 * 60; lock++) {
      const r = computeLeadReminder(hhmm(lock));
      expect(isQuietHour(r.minuteOfDay), `lock ${hhmm(lock)}`).toBe(false);
      expect(r.minuteOfDay, `lock ${hhmm(lock)}`).toBeGreaterThanOrEqual(0);
      expect(r.minuteOfDay, `lock ${hhmm(lock)}`).toBeLessThan(24 * 60);
    }
  });

  it('always fires before its lock, by at least the usual lead', () => {
    for (let lock = 0; lock < 24 * 60; lock++) {
      const r = computeLeadReminder(hhmm(lock));
      // Absolute minute of the reminder, on the lock's day (negative = the evening before).
      const at = r.minuteOfDay + r.dayOffset * 24 * 60;
      expect(at, `lock ${hhmm(lock)}`).toBe(lock - r.leadMinutes);
      expect(r.leadMinutes, `lock ${hhmm(lock)}`).toBeGreaterThanOrEqual(REMINDER_LEAD_MINUTES);
    }
  });
});

describe('deferOutOfQuietHours', () => {
  const at = (h: number, m: number, sec = 0) => new Date(2026, 11, 5, h, m, sec, 0);

  it('moves a pass ending at 00:10 to 00:30 the same day', () => {
    expect(deferOutOfQuietHours(at(0, 10, 25)).getTime()).toBe(at(0, 30).getTime());
  });

  it('leaves 23:50, 00:30 and 00:31 unchanged', () => {
    for (const [h, m] of [[23, 50], [0, 30], [0, 31]]) {
      expect(deferOutOfQuietHours(at(h, m, 15)).getTime()).toBe(at(h, m, 15).getTime());
    }
  });

  it('does not mutate its argument', () => {
    const d = at(0, 5);
    deferOutOfQuietHours(d);
    expect(d.getTime()).toBe(at(0, 5).getTime());
  });

  it('a 1440-minute sweep never lands in the quiet hours and never moves earlier', () => {
    for (let min = 0; min < 24 * 60; min++) {
      const input = at(Math.floor(min / 60), min % 60);
      const out = deferOutOfQuietHours(input);
      expect(isQuietHour(out.getHours() * 60 + out.getMinutes()), hhmm(min)).toBe(false);
      expect(out.getTime(), hhmm(min)).toBeGreaterThanOrEqual(input.getTime());
      expect(out.getDate(), hhmm(min)).toBe(input.getDate());
    }
  });
});
