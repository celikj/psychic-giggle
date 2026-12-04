/**
 * The monitor extension decides the task lock on its own when TaskLock isn't
 * running: at midnight, at each timed daily's start, at the 23:59 end of the
 * day schedules and when an emergency pass ends. It can only use what the
 * app last synced to the App Group (computePendingLockDates and
 * computePendingTimedLockDates). These tests check, with TS copies of the two
 * Swift rules involved, that those decisions match what the app itself
 * would do at the same moment (`!allLockingDone`), around midnight in
 * particular (roadmap P1-06: a lock re-applied at 23:59 used to carry into
 * the next morning).
 *
 * Keep the copies in step with the Swift:
 * - tasksLockShouldHold: TaskLockShared.tasksLockShouldHold in
 *   ios/App/Shared/TaskLockShield.swift
 * - dayEndReference: DeviceActivityMonitorExtension.dayEndReference in
 *   ios/App/TaskMonitor/DeviceActivityMonitorExtension.swift
 */
import { describe, it, expect } from 'vitest';
import { computeLockState, computePendingLockDates, computePendingTimedLockDates } from './storeLogic';
import { toLocalDateStr } from './date';
import type { Daily, Task } from '../types';

function tasksLockShouldHold(pendingDates: string[], pendingTimed: Record<string, string[]>, at: Date): boolean {
  const day = toLocalDateStr(at);
  if (pendingDates.includes(day)) return true;
  const minutes = at.getHours() * 60 + at.getMinutes();
  return Object.entries(pendingTimed).some(([time, dates]) => {
    const [h, m] = time.split(':').map(Number);
    return dates.includes(day) && h * 60 + m <= minutes;
  });
}

function dayEndReference(now: Date): Date {
  if (now.getHours() !== 23 || now.getMinutes() !== 59) return now;
  const next = new Date(now);
  next.setHours(0, 0, 0, 0);
  next.setDate(next.getDate() + 1);
  return next;
}

const EVERY_DAY = [0, 1, 2, 3, 4, 5, 6];
const WEEKDAYS = [1, 2, 3, 4, 5];
const daily = (id: string, over: Partial<Daily> = {}): Daily => ({
  id, title: id, emoji: '•', targetDays: EVERY_DAY, isLocking: true, completedDates: [], ...over,
});
const todo = (id: string, date: string, over: Partial<Task> = {}): Task => ({
  id, title: id, completed: false, date, priority: 'medium', isLocking: true, ...over,
});

// Monday 20 July 2026, local time. The app last synced at 20:00.
const SYNC = new Date('2026-07-20T20:00:00');
const MON = '2026-07-20';
const TUE = '2026-07-21';

/** The native decision at `at`, from what the app synced at SYNC. */
function native(tasks: Task[], dailies: Daily[], at: Date): boolean {
  const pending = computePendingLockDates(tasks, dailies, toLocalDateStr(SYNC), SYNC);
  const timed = computePendingTimedLockDates(dailies, SYNC);
  return tasksLockShouldHold(pending, timed, at);
}

/** What the app itself would decide at `at`. */
function app(tasks: Task[], dailies: Daily[], at: Date): boolean {
  return !computeLockState(tasks, dailies, toLocalDateStr(at), at).allLockingDone;
}

const at = (iso: string) => new Date(iso);

describe('the native task lock around midnight', () => {
  const scenarios: Array<{ name: string; tasks: Task[]; dailies: Daily[] }> = [
    { name: "a locking to-do left undone on Monday", tasks: [todo('report', MON)], dailies: [] },
    { name: 'a locking to-do due Tuesday', tasks: [todo('call', TUE)], dailies: [] },
    { name: 'an all-day locking daily, undone Monday', tasks: [], dailies: [daily('laundry')] },
    { name: 'a weekday all-day locking daily', tasks: [], dailies: [daily('standup', { targetDays: WEEKDAYS })] },
    { name: 'a 21:30 timed daily, undone Monday', tasks: [], dailies: [daily('teeth', { time: '21:30' })] },
    { name: 'a timed daily at 00:00', tasks: [], dailies: [daily('journal', { time: '00:00' })] },
    { name: 'a timed daily done Monday', tasks: [], dailies: [daily('read', { time: '22:00', completedDates: [MON] })] },
    { name: 'nothing locking', tasks: [todo('plain', MON, { isLocking: false })], dailies: [daily('walk', { isLocking: false })] },
  ];

  for (const s of scenarios) {
    it(`agrees with the app every 15 minutes from Monday 20:00 to Wednesday 01:00: ${s.name}`, () => {
      for (let t = SYNC.getTime(); t <= at('2026-07-22T01:00:00').getTime(); t += 15 * 60_000) {
        const when = new Date(t);
        expect(native(s.tasks, s.dailies, when), when.toString()).toBe(app(s.tasks, s.dailies, when));
      }
    });

    it(`judges the 23:59 end by the coming day: ${s.name}`, () => {
      const endOnTime = dayEndReference(at('2026-07-20T23:59:20'));
      expect(native(s.tasks, s.dailies, endOnTime)).toBe(app(s.tasks, s.dailies, at('2026-07-21T00:00:00')));
      // Delivered late, at the first use of the device on Tuesday morning.
      const endLate = dayEndReference(at('2026-07-21T07:10:00'));
      expect(native(s.tasks, s.dailies, endLate)).toBe(app(s.tasks, s.dailies, at('2026-07-21T07:10:00')));
    });
  }

  it("never carries Monday's undone to-do into Tuesday", () => {
    const tasks = [todo('report', MON)];
    expect(native(tasks, [], at('2026-07-20T23:58:00'))).toBe(true);
    expect(native(tasks, [], dayEndReference(at('2026-07-20T23:59:00')))).toBe(false);
    expect(native(tasks, [], at('2026-07-21T00:00:00'))).toBe(false);
    expect(native(tasks, [], at('2026-07-21T08:00:00'))).toBe(false);
  });

  it('keeps an every-day locking daily locked through midnight', () => {
    const dailies = [daily('laundry')];
    expect(native([], dailies, dayEndReference(at('2026-07-20T23:59:00')))).toBe(true);
    expect(native([], dailies, at('2026-07-21T00:00:00'))).toBe(true);
  });
});

describe('dayEndReference', () => {
  it('is the coming midnight during the last minute of the day', () => {
    expect(dayEndReference(at('2026-07-20T23:59:00'))).toEqual(at('2026-07-21T00:00:00'));
    expect(dayEndReference(at('2026-07-20T23:59:59'))).toEqual(at('2026-07-21T00:00:00'));
    // Month and year boundaries.
    expect(dayEndReference(at('2026-07-31T23:59:10'))).toEqual(at('2026-08-01T00:00:00'));
    expect(dayEndReference(at('2026-12-31T23:59:10'))).toEqual(at('2027-01-01T00:00:00'));
  });

  it('is the actual time when the end is delivered late', () => {
    expect(dayEndReference(at('2026-07-21T00:00:30'))).toEqual(at('2026-07-21T00:00:30'));
    expect(dayEndReference(at('2026-07-21T07:10:00'))).toEqual(at('2026-07-21T07:10:00'));
    expect(dayEndReference(at('2026-07-20T23:58:59'))).toEqual(at('2026-07-20T23:58:59'));
  });
});
