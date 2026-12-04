import type { BlockedAttemptDay } from '../native/screenTime';
import { toLocalDateStr } from './date';

export interface BlockedAttemptTotals {
  /** Counted block screens today, local time. */
  today: number;
  /** Counted over the last seven local days, today included. */
  week: number;
  /** Counted over every day the device still stores (about two weeks). */
  total: number;
}

export const BLOCKED_ATTEMPT_WEEK_DAYS = 7;

/**
 * Local `YYYY-MM-DD` keys of the `count` days ending with `now`'s day, oldest
 * first. Stepping from noon keeps a one-day step clear of daylight-saving
 * shifts.
 */
function lastLocalDateKeys(now: Date, count: number): string[] {
  const cursor = new Date(now.getFullYear(), now.getMonth(), now.getDate(), 12);
  const keys: string[] = [];
  for (let i = 0; i < count; i++) {
    keys.unshift(toLocalDateStr(cursor));
    cursor.setDate(cursor.getDate() - 1);
  }
  return keys;
}

function sanitizedCount(count: number): number {
  return Number.isFinite(count) ? Math.max(0, Math.floor(count)) : 0;
}

/**
 * Sums the block-screen counts the shield extension stores in the App Group
 * (BlockedAttempts in ios/App/Shared/TaskLockShared.swift). The counts are
 * approximate: configuration requests within a few seconds count as one block
 * screen, so read them as "about this many times", never as exact.
 */
export function blockedAttemptTotals(days: BlockedAttemptDay[], now: Date = new Date()): BlockedAttemptTotals {
  const counts = new Map<string, number>();
  for (const day of days) {
    counts.set(day.date, (counts.get(day.date) ?? 0) + sanitizedCount(day.count));
  }
  const today = toLocalDateStr(now);
  const weekKeys = new Set(lastLocalDateKeys(now, BLOCKED_ATTEMPT_WEEK_DAYS));
  let total = 0;
  let week = 0;
  for (const [date, count] of counts) {
    total += count;
    if (weekKeys.has(date)) week += count;
  }
  return { today: counts.get(today) ?? 0, week, total };
}
