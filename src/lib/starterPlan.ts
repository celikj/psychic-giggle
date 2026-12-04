import type { Daily } from '../types';
import { LIMITS } from './monetization';
import type { StarterQuestion } from './templates';

/** One daily the first-run routine builder will add. */
export interface StarterDailyPlan {
  /** Index of the question in the list it was planned from. */
  index: number;
  title: string;
  emoji: string;
  targetDays: number[];
  time: string;
  /** Whether the daily is added as a locking daily. */
  isLocking: boolean;
  /**
   * The question is a locking routine, but the free plan's locking-daily
   * allowance is used up, so it is added as a regular daily instead.
   */
  lockingCapped: boolean;
}

/**
 * Turns the routine builder's answers into the dailies to add, applying the
 * free plan's locking-daily limit (LIMITS.FREE_LOCKING_DAILIES, existing
 * locking dailies included) the same way the Dailies tab does. The builder
 * used to add every locking routine the user said yes to, so a free user
 * could end up with two ("Brush teeth" and "Read before bed") although the
 * free plan allows one.
 *
 * Locking routines keep their lock in list order until the allowance is
 * used; the rest are still added, as regular dailies, so the user keeps the
 * routine they asked for and can make it lock later with Premium.
 */
export function planStarterDailies(
  questions: readonly StarterQuestion[],
  selected: ReadonlySet<number>,
  times: readonly string[],
  existingDailies: readonly Daily[],
  isPremium: boolean,
): StarterDailyPlan[] {
  let lockingLeft = isPremium
    ? Infinity
    : Math.max(0, LIMITS.FREE_LOCKING_DAILIES - existingDailies.filter(d => d.isLocking).length);

  const plan: StarterDailyPlan[] = [];
  questions.forEach((q, index) => {
    if (!selected.has(index)) return;
    const keepsLock = q.isLocking && lockingLeft > 0;
    if (keepsLock) lockingLeft -= 1;
    plan.push({
      index,
      title: q.title,
      emoji: q.emoji,
      targetDays: q.targetDays,
      time: times[index] ?? q.time,
      isLocking: keepsLock,
      lockingCapped: q.isLocking && !keepsLock,
    });
  });
  return plan;
}
