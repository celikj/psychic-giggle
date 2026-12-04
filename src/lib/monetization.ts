import type { Task, Daily } from '../types';

export const LIMITS = {
  /** Open (not yet completed) locking to-dos per date on the free tier (D10). */
  FREE_LOCKING_TASKS_PER_DAY: 1,
  FREE_LOCKING_DAILIES: 1,
} as const;

export function canAddLockingDaily(dailies: Daily[], isPremium: boolean): boolean {
  if (isPremium) return true;
  const lockingDailies = dailies.filter(d => d.isLocking).length;
  return lockingDailies < LIMITS.FREE_LOCKING_DAILIES;
}

export function canMakeDailyLocking(dailies: Daily[], dailyId: string, isPremium: boolean): boolean {
  if (isPremium) return true;
  const existing = dailies.find(d => d.id === dailyId);
  if (existing?.isLocking) return true;
  const lockingDailies = dailies.filter(d => d.isLocking).length;
  return lockingDailies < LIMITS.FREE_LOCKING_DAILIES;
}

/**
 * Open locking to-dos on `date`: the ones the free per-day limit counts.
 *
 * D10: a completed locking to-do no longer counts. It used to, so finishing
 * the day's one free locking to-do and then adding the next thing to do hit
 * the paywall at exactly the moment the app had worked.
 */
export function openLockingTasksOn(tasks: Task[], date: string): number {
  return tasks.filter(t => t.date === date && t.isLocking && !t.completed).length;
}

/**
 * Whether a free user may add another locking to-do on `date`.
 *
 * Un-checking a completed locking to-do is never limited (it is how a
 * mis-tap is undone), so a free user can end up with more open locking
 * to-dos than the limit: complete one, add another, un-check the first.
 * That is the same state a lapsed subscriber's items are in, and nothing
 * depends on the count staying under the limit: every open locking to-do
 * keeps gating apps until it is done, and existing ones stay editable
 * (canMakeTaskLocking). Only adding or converting more waits until the open
 * count is back under the limit.
 */
export function canAddLockingTask(tasks: Task[], date: string, isPremium: boolean): boolean {
  if (isPremium) return true;
  return openLockingTasksOn(tasks, date) < LIMITS.FREE_LOCKING_TASKS_PER_DAY;
}

/**
 * Saving an edited to-do as locking. A to-do that is already locking on
 * that date passes, so editing one never hits the limit, even when the user
 * is above it (see canAddLockingTask). Turning any other to-do into a
 * locking one counts like adding a new one.
 */
export function canMakeTaskLocking(tasks: Task[], taskId: string, date: string, isPremium: boolean): boolean {
  if (isPremium) return true;
  const existing = tasks.find(t => t.id === taskId);
  if (existing?.isLocking && existing.date === date) return true;
  return openLockingTasksOn(tasks, date) < LIMITS.FREE_LOCKING_TASKS_PER_DAY;
}
