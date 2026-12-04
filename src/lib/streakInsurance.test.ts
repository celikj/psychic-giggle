import { describe, it, expect, afterAll, beforeAll } from 'vitest';
import { computeFreezeInventory, canApplyFreeze, describeAutoFreezes, planAutoFreezes, parseLocalDate } from './streakInsurance';
import type { Daily, Habit } from '../types';

describe('streakInsurance', () => {
  describe('computeFreezeInventory', () => {
    it('free tier gets 1 freeze', () => {
      const inv = computeFreezeInventory(false, 0);
      expect(inv.total).toBe(1);
      expect(inv.remaining).toBe(1);
      expect(inv.used).toBe(0);
    });

    it('premium tier gets 3 freezes', () => {
      const inv = computeFreezeInventory(true, 1);
      expect(inv.total).toBe(3);
      expect(inv.remaining).toBe(2);
      expect(inv.used).toBe(1);
    });

    it('remaining never goes below zero', () => {
      const inv = computeFreezeInventory(false, 5);
      expect(inv.total).toBe(1);
      expect(inv.remaining).toBe(0);
      expect(inv.used).toBe(5);
    });
  });

  describe('canApplyFreeze', () => {
    it('is true when remaining > 0', () => {
      expect(canApplyFreeze({ total: 3, used: 1, remaining: 2 })).toBe(true);
    });

    it('is false when remaining is 0', () => {
      expect(canApplyFreeze({ total: 1, used: 1, remaining: 0 })).toBe(false);
    });
  });

  describe('describeAutoFreezes', () => {
    it('one freeze: a streak saved, and what is left afterwards', () => {
      expect(describeAutoFreezes(1, 2)).toEqual({
        title: 'Streak saved',
        body: 'A freeze kept it going — 2 freezes left this month.',
      });
      expect(describeAutoFreezes(1, 1).body).toBe('A freeze kept it going — 1 freeze left this month.');
    });

    it('the free plan, whose single freeze is now used: says so', () => {
      expect(describeAutoFreezes(1, 0)).toEqual({
        title: 'Streak saved',
        body: 'A freeze kept it going — no freezes left this month.',
      });
    });

    it('several freezes at once are one message, not one per streak', () => {
      expect(describeAutoFreezes(3, 0)).toEqual({
        title: '3 streaks saved',
        body: '3 freezes kept them going — no freezes left this month.',
      });
    });

    it('matches the inventory after the batch, for both plans', () => {
      // A free user's first freeze uses the whole month; a subscriber who
      // rescues two streaks still has one of three.
      expect(describeAutoFreezes(1, computeFreezeInventory(false, 1).remaining).body)
        .toContain('no freezes left this month');
      expect(describeAutoFreezes(2, computeFreezeInventory(true, 2).remaining).body)
        .toContain('1 freeze left this month');
    });
  });
});

const habit = (id: string, completedDates: string[], frozenDates?: string[]): Habit =>
  ({ id, title: id, emoji: '', color: '', targetDays: [0, 1, 2, 3, 4, 5, 6], completedDates, frozenDates });
const daily = (id: string, targetDays: number[], completedDates: string[], frozenDates?: string[]): Daily =>
  ({ id, title: id, emoji: '', targetDays, isLocking: false, completedDates, frozenDates });

// 2026-12-03 is a Thursday; yesterday (12-02) a Wednesday.
const TODAY = '2026-12-03';

function planCases() {
  it('rescues a habit missed yesterday after a done day', () => {
    expect(planAutoFreezes([habit('h', ['2026-12-01'])], [], TODAY, 1))
      .toEqual([{ type: 'habit', id: 'h', date: '2026-12-02' }]);
  });

  it('chains onto an earlier freeze, but never freezes a streak that does not exist', () => {
    expect(planAutoFreezes([habit('h', [], ['2026-12-01'])], [], TODAY, 1)).toHaveLength(1);
    expect(planAutoFreezes([habit('h', ['2026-11-20'])], [], TODAY, 1)).toEqual([]);
  });

  it('leaves done or already-frozen days alone', () => {
    expect(planAutoFreezes([habit('h', ['2026-12-01', '2026-12-02'])], [], TODAY, 1)).toEqual([]);
    expect(planAutoFreezes([habit('h', ['2026-12-01'], ['2026-12-02'])], [], TODAY, 1)).toEqual([]);
  });

  it('checks a daily against its schedule using the local weekday', () => {
    // Due Wednesdays only: done last Wednesday, missed yesterday (Wednesday).
    expect(planAutoFreezes([], [daily('d', [3], ['2026-11-25'])], TODAY, 1))
      .toEqual([{ type: 'daily', id: 'd', date: '2026-12-02' }]);
    // Due Thursdays only: yesterday wasn't a due day, nothing to rescue.
    expect(planAutoFreezes([], [daily('d', [4], ['2026-11-26'])], TODAY, 1)).toEqual([]);
  });

  it('never uses more freezes than the inventory holds', () => {
    const habits = [habit('a', ['2026-12-01']), habit('b', ['2026-12-01'])];
    const dailies = [daily('d', [3], ['2026-11-25'])];
    expect(planAutoFreezes(habits, dailies, TODAY, 2).map(p => p.id)).toEqual(['a', 'b']);
    expect(planAutoFreezes(habits, dailies, TODAY, 3)).toHaveLength(3);
    expect(planAutoFreezes(habits, dailies, TODAY, 0)).toEqual([]);
  });

  it('handles month and year boundaries', () => {
    expect(planAutoFreezes([habit('h', ['2026-12-30'])], [], '2027-01-01', 1))
      .toEqual([{ type: 'habit', id: 'h', date: '2026-12-31' }]);
  });
}

describe('planAutoFreezes', () => {
  planCases();

  // The old inline logic got the weekday wrong wherever local time is 12+
  // hours ahead of UTC. Run the same cases there to pin the fix.
  describe('in a UTC+13 time zone (New Zealand summer)', () => {
    const original = process.env.TZ;
    beforeAll(() => { process.env.TZ = 'Pacific/Auckland'; });
    afterAll(() => {
      if (original === undefined) delete process.env.TZ;
      else process.env.TZ = original;
    });

    it('is really running in that zone', () => {
      expect(new Date('2026-12-03T12:00:00Z').getDate()).toBe(4);
      expect(parseLocalDate(TODAY).getDay()).toBe(4); // Thursday
    });

    planCases();
  });
});
