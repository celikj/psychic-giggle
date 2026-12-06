/**
 * trialEndsAt and the paywall's preview across a daylight saving change
 * (review of #74, finding 4). A zone with DST is set for this file only:
 * Vitest runs each test file in its own process, and Node reads TZ again
 * when it changes.
 */
import { describe, it, expect, beforeAll } from 'vitest';
import { prospectiveTrialTimeline, trialEndsAt } from './trialTimeline';

beforeAll(() => {
  process.env.TZ = 'America/New_York';
});

const local = (y: number, m: number, d: number, h: number, min = 0) => new Date(y, m - 1, d, h, min).getTime();

describe('a 7-day trial across a daylight saving change (America/New_York)', () => {
  it('runs in a zone with DST', () => {
    // EDT then EST: the offset changes on 2026-11-01.
    expect(new Date(local(2026, 10, 26, 12)).getTimezoneOffset()).not.toBe(new Date(local(2026, 11, 2, 12)).getTimezoneOffset());
  });

  it('ends at the same local time seven calendar days later when the clocks go back', () => {
    const start = local(2026, 10, 26, 0, 30);
    expect(trialEndsAt(start, 7)).toBe(local(2026, 11, 2, 0, 30));
    const t = prospectiveTrialTimeline(start, 7);
    expect(t.totalDays).toBe(7);
    expect(t.billedDay).toBe('2026-11-02');
    expect(t.reminderDay).toBe('2026-10-30');
  });

  it('ends at the same local time seven calendar days later when the clocks go forward', () => {
    const start = local(2026, 3, 2, 23, 30);
    expect(trialEndsAt(start, 7)).toBe(local(2026, 3, 9, 23, 30));
    const t = prospectiveTrialTimeline(start, 7);
    expect(t.totalDays).toBe(7);
    expect(t.billedDay).toBe('2026-03-09');
    expect(t.reminderDay).toBe('2026-03-06');
  });
});
