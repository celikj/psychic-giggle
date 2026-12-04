import { describe, it, expect } from 'vitest';
import { canAddLockingDaily, canMakeDailyLocking, canAddLockingTask, canMakeTaskLocking, openLockingTasksOn, LIMITS } from './monetization';
import type { Task, Daily } from '../types';

describe('Monetization Logic', () => {
  it('allows adding locking dailies up to the limit', () => {
    const dailies: Daily[] = [];
    expect(canAddLockingDaily(dailies, false)).toBe(true);
    
    for (let i = 0; i < LIMITS.FREE_LOCKING_DAILIES; i++) {
      dailies.push({ id: `d${i}`, isLocking: true } as Daily);
    }
    
    // Limit reached for locking dailies
    expect(canAddLockingDaily(dailies, false)).toBe(false);
    expect(canAddLockingDaily(dailies, true)).toBe(true); // Premium bypasses
    
    // Changing an existing non-locking daily to locking
    dailies.push({ id: 'free1', isLocking: false } as Daily);
    expect(canMakeDailyLocking(dailies, 'free1', false)).toBe(false);
    
    // Editing an existing locking daily is fine
    expect(canMakeDailyLocking(dailies, 'd0', false)).toBe(true);
  });

  it('limits locking tasks per day', () => {
    const tasks: Task[] = [];
    expect(canAddLockingTask(tasks, '2026-01-01', false)).toBe(true);

    // Fill up to the limit on 01-01
    for (let i = 0; i < LIMITS.FREE_LOCKING_TASKS_PER_DAY; i++) {
      expect(canAddLockingTask(tasks, '2026-01-01', false)).toBe(true);
      tasks.push({ id: `t${i}`, date: '2026-01-01', isLocking: true } as Task);
    }

    // Limit reached for 01-01
    expect(canAddLockingTask(tasks, '2026-01-01', false)).toBe(false);

    // But other days are fine
    expect(canAddLockingTask(tasks, '2026-01-02', false)).toBe(true);

    // Non-locking tasks don't count
    tasks.push({ id: 't2', date: '2026-01-01', isLocking: false } as Task);
    expect(canAddLockingTask(tasks, '2026-01-01', false)).toBe(false); // Still false for new locking ones

    // Premium bypasses
    expect(canAddLockingTask(tasks, '2026-01-01', true)).toBe(true);
  });

  it('allows editing an existing locking task without hitting limit again', () => {
    const tasks: Task[] = [];
    for (let i = 0; i < LIMITS.FREE_LOCKING_TASKS_PER_DAY; i++) {
      tasks.push({ id: `t${i}`, date: '2026-01-01', isLocking: true } as Task);
    }

    // We want to edit the first locking task and keep it locking
    expect(canMakeTaskLocking(tasks, 't0', '2026-01-01', false)).toBe(true);

    // We want to edit a non-locking task 't2' to make it locking, but limit is hit
    tasks.push({ id: 't2', date: '2026-01-01', isLocking: false } as Task);
    expect(canMakeTaskLocking(tasks, 't2', '2026-01-01', false)).toBe(false);
  });

  describe('D10: completed locking to-dos do not count toward the per-day limit', () => {
    const day = '2026-01-01';
    const task = (id: string, over: Partial<Task> = {}): Task =>
      ({ id, title: id, date: day, priority: 'medium', isLocking: true, completed: false, ...over });

    it('counts only open locking to-dos on that date', () => {
      const tasks = [
        task('open'),
        task('done', { completed: true }),
        task('plain', { isLocking: false }),
        task('other-day', { date: '2026-01-02' }),
      ];
      expect(openLockingTasksOn(tasks, day)).toBe(1);
      expect(openLockingTasksOn(tasks, '2026-01-02')).toBe(1);
      expect(openLockingTasksOn(tasks, '2026-01-03')).toBe(0);
    });

    it('lets a free user add the next locking to-do once the open one is done', () => {
      const tasks = [task('a')];
      expect(canAddLockingTask(tasks, day, false)).toBe(false);
      tasks[0] = { ...tasks[0], completed: true };
      expect(canAddLockingTask(tasks, day, false)).toBe(true);
      // ...and making an existing plain to-do locking follows the same rule.
      tasks.push(task('b', { isLocking: false }));
      expect(canMakeTaskLocking(tasks, 'b', day, false)).toBe(true);
    });

    it('still refuses a second open locking to-do', () => {
      const tasks = [task('a', { completed: true }), task('b')];
      expect(canAddLockingTask(tasks, day, false)).toBe(false);
      tasks.push(task('c', { isLocking: false }));
      expect(canMakeTaskLocking(tasks, 'c', day, false)).toBe(false);
      expect(canAddLockingTask(tasks, day, true)).toBe(true);
    });

    it('un-checking a completed one may go over the limit: existing items stay editable, new ones wait', () => {
      // Complete A, add B (allowed under D10), then un-check A.
      const tasks = [task('a', { completed: true }), task('b')];
      tasks[0] = { ...tasks[0], completed: false };
      expect(openLockingTasksOn(tasks, day)).toBe(LIMITS.FREE_LOCKING_TASKS_PER_DAY + 1);

      // Both stay locking and can still be edited and saved as locking.
      expect(canMakeTaskLocking(tasks, 'a', day, false)).toBe(true);
      expect(canMakeTaskLocking(tasks, 'b', day, false)).toBe(true);
      // Nothing new until the open count is back under the limit.
      expect(canAddLockingTask(tasks, day, false)).toBe(false);
      tasks.push(task('c', { isLocking: false }));
      expect(canMakeTaskLocking(tasks, 'c', day, false)).toBe(false);

      // Finishing one is not enough while another is still open...
      tasks[0] = { ...tasks[0], completed: true };
      expect(canAddLockingTask(tasks, day, false)).toBe(false);
      // ...finishing both is.
      tasks[1] = { ...tasks[1], completed: true };
      expect(canAddLockingTask(tasks, day, false)).toBe(true);
    });

    it('moving a locking to-do to another date is judged by the open ones there', () => {
      const tasks = [task('a', { completed: true }), task('b', { date: '2026-01-02' })];
      // b is already locking, but on another date: saving it onto `day` counts.
      expect(canMakeTaskLocking(tasks, 'b', day, false)).toBe(true);
      tasks.push(task('c', { date: day }));
      expect(canMakeTaskLocking(tasks, 'b', day, false)).toBe(false);
    });
  });
});
