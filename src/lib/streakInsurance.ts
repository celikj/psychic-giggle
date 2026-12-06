import { pluralMessage, msg } from './i18n';
import type { Daily, Habit } from '../types';
import { toLocalDateStr } from './date';

export interface FreezeInventory {
  used: number;
  total: number;       // free: 1/month, premium: 3/month
  remaining: number;
}

export function computeFreezeInventory(
  isPremium: boolean,
  freezesUsedThisMonth: number,
): FreezeInventory {
  const total = isPremium ? 3 : 1;
  const remaining = Math.max(0, total - freezesUsedThisMonth);
  return { used: freezesUsedThisMonth, total, remaining };
}

export function canApplyFreeze(inventory: FreezeInventory): boolean {
  return inventory.remaining > 0;
}

export interface PlannedFreeze {
  type: 'habit' | 'daily';
  id: string;
  /** Local YYYY-MM-DD being frozen (always yesterday). */
  date: string;
}

/**
 * "YYYY-MM-DD" -> that day at local noon. Noon, so adding/subtracting days
 * across a DST change can never land on a neighbouring date.
 */
export function parseLocalDate(s: string): Date {
  const [y, m, d] = s.split('-').map(Number);
  return new Date(y, m - 1, d, 12);
}

function addDays(d: Date, n: number): Date {
  const x = new Date(d);
  x.setDate(x.getDate() + n);
  return x;
}

function doneOrFrozen(item: { completedDates: string[]; frozenDates?: string[] }, date: string): boolean {
  return item.completedDates.includes(date) || !!item.frozenDates?.includes(date);
}

/**
 * Which items yesterday's automatic streak freezes should rescue, at most
 * `inventory` of them: a habit that was done (or frozen) the day before
 * yesterday but missed yesterday, or a daily that was due yesterday, missed,
 * and done (or frozen) on its previous due day.
 *
 * Everything is computed in local time. The previous inline version parsed
 * today as UTC noon and then mixed local setDate()/getDay() with UTC
 * toISOString(), so wherever local time is 12+ hours ahead of UTC (New
 * Zealand in summer, for one) "yesterday's weekday" came out a day late and
 * dailies were checked against the wrong schedule.
 */
export function planAutoFreezes(habits: Habit[], dailies: Daily[], today: string, inventory: number): PlannedFreeze[] {
  const plan: PlannedFreeze[] = [];
  if (inventory <= 0) return plan;

  const yesterday = addDays(parseLocalDate(today), -1);
  const yStr = toLocalDateStr(yesterday);
  const dayBeforeStr = toLocalDateStr(addDays(yesterday, -1));

  for (const h of habits) {
    if (plan.length >= inventory) return plan;
    // Only rescue a streak that exists: done/frozen the day before yesterday.
    if (!doneOrFrozen(h, yStr) && doneOrFrozen(h, dayBeforeStr)) {
      plan.push({ type: 'habit', id: h.id, date: yStr });
    }
  }

  for (const d of dailies) {
    if (plan.length >= inventory) return plan;
    if (!d.targetDays.includes(yesterday.getDay())) continue;
    if (doneOrFrozen(d, yStr)) continue;

    // The previous day this daily was due — at most a week back, since
    // yesterday's own weekday is in targetDays.
    let prev = addDays(yesterday, -1);
    for (let i = 0; i < 7 && !d.targetDays.includes(prev.getDay()); i++) prev = addDays(prev, -1);
    if (doneOrFrozen(d, toLocalDateStr(prev))) {
      plan.push({ type: 'daily', id: d.id, date: yStr });
    }
  }
  return plan;
}

/**
 * The note for a day's automatic freezes (P1-15), one for the whole batch:
 * what happened, and what is left of the month's freezes once the batch is
 * counted. Freezes apply silently at the first open of a day, so without
 * this a rescued streak was never announced.
 */
export function describeAutoFreezes(count: number, freezesLeft: number): { title: string; body: string } {
  const left = freezesLeft === 0
    ? msg('no.freezes.left.this.month')
    : pluralMessage('freeze.left.this.month', freezesLeft, { freezesLeft });
  if (count === 1) {
    return { title: msg('streak.saved'), body: msg('a.freeze.kept.it.going', { left }) };
  }
  // One freeze per item, so count freezes rescue count streaks.
  return { title: msg('streaks.saved', { count }), body: msg('freezes.kept.them.going', { count, left }) };
}
