import { describe, it, expect } from 'vitest';
import { planStarterDailies } from './starterPlan';
import { STARTER_QUESTIONS, type StarterQuestion } from './templates';
import { LIMITS } from './monetization';
import type { Daily } from '../types';

const EVERY_DAY = [0, 1, 2, 3, 4, 5, 6];
const q = (title: string, isLocking: boolean, time = '21:00'): StarterQuestion => ({
  emoji: '•', question: `${title}?`, title, schedule: 'Every day', targetDays: EVERY_DAY, time, isLocking,
});
const QUESTIONS = [q('Lock A', true, '21:30'), q('Plain', false, '08:00'), q('Lock B', true, '22:00'), q('Lock C', true, '23:00')];
const TIMES = QUESTIONS.map(x => x.time);

const lockingDaily = (id: string): Daily => ({
  id, title: id, emoji: '•', targetDays: EVERY_DAY, isLocking: true, completedDates: [],
});

describe('planStarterDailies', () => {
  it('keeps the free plan to its locking-daily allowance, in list order', () => {
    const plan = planStarterDailies(QUESTIONS, new Set([0, 1, 2, 3]), TIMES, [], false);
    expect(plan.filter(p => p.isLocking)).toHaveLength(LIMITS.FREE_LOCKING_DAILIES);
    expect(plan.map(p => [p.title, p.isLocking, p.lockingCapped])).toEqual([
      ['Lock A', true, false],
      ['Plain', false, false],
      ['Lock B', false, true],
      ['Lock C', false, true],
    ]);
  });

  it('still adds capped routines, as regular dailies with their times', () => {
    const plan = planStarterDailies(QUESTIONS, new Set([2, 3]), ['', '', '22:15', '23:45'], [], false);
    expect(plan.map(p => [p.title, p.time, p.isLocking])).toEqual([
      ['Lock B', '22:15', true],
      ['Lock C', '23:45', false],
    ]);
  });

  it('counts locking dailies the user already has', () => {
    const plan = planStarterDailies(QUESTIONS, new Set([0]), TIMES, [lockingDaily('existing')], false);
    expect(plan).toMatchObject([{ title: 'Lock A', isLocking: false, lockingCapped: true }]);
  });

  it('does not cap Premium', () => {
    const plan = planStarterDailies(QUESTIONS, new Set([0, 2, 3]), TIMES, [lockingDaily('existing')], true);
    expect(plan.every(p => p.isLocking && !p.lockingCapped)).toBe(true);
  });

  it('adds only the selected questions', () => {
    expect(planStarterDailies(QUESTIONS, new Set(), TIMES, [], false)).toEqual([]);
    expect(planStarterDailies(QUESTIONS, new Set([1]), TIMES, [], false))
      .toMatchObject([{ index: 1, title: 'Plain', isLocking: false, lockingCapped: false }]);
  });

  it('caps the real builder: saying yes to both locking routines gives a free user one', () => {
    const all = new Set(STARTER_QUESTIONS.map((_, i) => i));
    const plan = planStarterDailies(STARTER_QUESTIONS, all, STARTER_QUESTIONS.map(x => x.time), [], false);
    expect(STARTER_QUESTIONS.filter(x => x.isLocking).length).toBeGreaterThan(LIMITS.FREE_LOCKING_DAILIES);
    expect(plan.filter(p => p.isLocking)).toHaveLength(LIMITS.FREE_LOCKING_DAILIES);
    // The preselected default keeps its lock.
    const preselected = STARTER_QUESTIONS.findIndex(x => x.preselected && x.isLocking);
    expect(plan.find(p => p.index === preselected)?.isLocking).toBe(true);
  });
});
