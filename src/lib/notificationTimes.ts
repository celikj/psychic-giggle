import { timeToMinutes } from './storeLogic';

/**
 * When local reminders may fire (roadmap P1-15). Pure time arithmetic, so
 * the rule is unit tested; src/hooks/useNotifications.ts schedules what it
 * computes and computes no times of its own.
 */

/** The heads-up for a timed locking daily fires this long before it starts gating apps. */
export const REMINDER_LEAD_MINUTES = 15;

/**
 * Quiet hours: no reminder is scheduled from midnight to half past, local
 * time — 00:00 <= time < 00:30, minute of day 0 to 29. A routine set hours
 * earlier shouldn't reach someone just after midnight.
 */
export const QUIET_HOURS_START = 0;
export const QUIET_HOURS_END = 30;

const DAY_MINUTES = 24 * 60;

export function isQuietHour(minuteOfDay: number): boolean {
  return minuteOfDay >= QUIET_HOURS_START && minuteOfDay < QUIET_HOURS_END;
}

/**
 * A notification at `at` that falls inside the quiet hours is delivered at
 * their end instead (00:30 the same local day); any other time is returned
 * unchanged. Used for notes that can't be moved earlier, like "emergency
 * pass ended": late is better than dropped, and better than a 00:10 buzz.
 */
export function deferOutOfQuietHours(at: Date): Date {
  const minute = at.getHours() * 60 + at.getMinutes();
  if (!isQuietHour(minute)) return at;
  const moved = new Date(at);
  moved.setHours(Math.floor(QUIET_HOURS_END / 60), QUIET_HOURS_END % 60, 0, 0);
  return moved;
}

export interface LeadReminder {
  /** Local minute of day (0–1439) the reminder fires at. */
  minuteOfDay: number;
  /** -1 when it fires the day before the daily's own: the evening before a lock just after midnight. */
  dayOffset: -1 | 0;
  /**
   * Minutes from the reminder to the lock. REMINDER_LEAD_MINUTES, or more
   * when the reminder was moved out of the quiet hours; the notification
   * title states it.
   */
  leadMinutes: number;
}

/**
 * When the heads-up for a locking daily at `time` ("HH:MM") fires.
 *
 * Normally REMINDER_LEAD_MINUTES before the lock; if that crosses midnight,
 * the evening before. A lead that would land in the quiet hours (a lock from
 * 00:15 to 00:44) keeps the same lead, but counted back from the start of
 * the quiet hours instead of from the lock: it fires at 23:45 the evening
 * before, and says how long is really left. It is moved, never dropped, so
 * the lock isn't a surprise either.
 */
export function computeLeadReminder(time: string): LeadReminder {
  const lock = timeToMinutes(time);
  const nominal = lock - REMINDER_LEAD_MINUTES;
  if (!isQuietHour(nominal)) {
    return {
      minuteOfDay: nominal < 0 ? nominal + DAY_MINUTES : nominal,
      dayOffset: nominal < 0 ? -1 : 0,
      leadMinutes: REMINDER_LEAD_MINUTES,
    };
  }
  // The quiet hours start at midnight, so a nominal lead inside them is on
  // the lock's own day and the moved one is always the evening before.
  const moved = QUIET_HOURS_START - REMINDER_LEAD_MINUTES;
  return {
    minuteOfDay: moved < 0 ? moved + DAY_MINUTES : moved,
    dayOffset: moved < 0 ? -1 : 0,
    leadMinutes: lock - moved,
  };
}
