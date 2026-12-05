import { Capacitor } from '@capacitor/core';
import ScreenTime, { type BlockedAttemptDay } from '../native/screenTime';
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

/** The native ceiling for one stored count (BlockedAttempts.maxCount). */
export const BLOCKED_ATTEMPT_MAX_COUNT = 1_000_000;

function sanitizedCount(count: number): number {
  return Number.isFinite(count) ? Math.min(BLOCKED_ATTEMPT_MAX_COUNT, Math.max(0, Math.floor(count))) : 0;
}

export interface BlockedAttemptLists {
  days: BlockedAttemptDay[];
  rawDays: BlockedAttemptDay[];
}

const DATE_KEY = /^\d{4}-\d{2}-\d{2}$/;

function parseDays(raw: unknown): BlockedAttemptDay[] {
  if (!Array.isArray(raw)) return [];
  const out: BlockedAttemptDay[] = [];
  for (const entry of raw) {
    if (!entry || typeof entry !== 'object') continue;
    const { date, count } = entry as { date?: unknown; count?: unknown };
    if (typeof date !== 'string' || !DATE_KEY.test(date)) continue;
    if (typeof count !== 'number') continue;
    out.push({ date, count: sanitizedCount(count) });
  }
  return out;
}

/** Reads what ScreenTime.getBlockedAttempts() returns, dropping anything malformed. */
export function parseBlockedAttempts(raw: unknown): BlockedAttemptLists {
  if (!raw || typeof raw !== 'object') return { days: [], rawDays: [] };
  const { days, rawDays } = raw as { days?: unknown; rawDays?: unknown };
  return { days: parseDays(days), rawDays: parseDays(rawDays) };
}

/**
 * The stored block-screen counts, or empty lists wherever the native plugin
 * does not exist: the web build and screenshot mode (which fakes the iOS UI
 * in a browser) get nothing rather than a rejected call. A native failure
 * also reads as empty, since the count is optional.
 */
export async function readBlockedAttempts(): Promise<BlockedAttemptLists> {
  if (Capacitor.getPlatform() !== 'ios') return { days: [], rawDays: [] };
  try {
    return parseBlockedAttempts(await ScreenTime.getBlockedAttempts());
  } catch {
    return { days: [], rawDays: [] };
  }
}

/**
 * Sums the block-screen counts the shield extension stores in the App Group
 * (BlockedAttempts in ios/App/Shared/TaskLockShared.swift). The counts are
 * approximate in both directions: configuration requests within a few
 * seconds count as one block screen, and iOS may reuse a configuration
 * without asking, so some block screens are never counted. Show them as
 * "about N times", never as exact, and never as a minimum or maximum.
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
