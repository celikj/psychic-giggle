/**
 * src/lib/__fixtures__/task-actions.json is the TypeScript's own answer
 * (regenerate with `node scripts/gen-fixtures.mjs`). TaskRules.swift
 * is held to it in ios/App/TaskLockTests/TaskRulesTests.swift, so every
 * member checked here has a counterpart there: add a member on both sides.
 */
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, it, expect } from 'vitest';
import { applyTaskAction } from './taskActions';
import { computeCompletedDates, computeLockState, computeOverdueTasks, computeStrictState, orderTasksForList } from './storeLogic';
import { canAddLockingTask, canMakeTaskLocking, LIMITS } from './monetization';

const fixture = JSON.parse(readFileSync(join(__dirname, '__fixtures__', 'task-actions.json'), 'utf8'));

const pick = (l: ReturnType<typeof computeLockState>) => ({
  dueDailyIds: l.dueDailies.map(d => d.id), gatingDailyIds: l.gatingDailies.map(d => d.id), nextGateId: l.nextGate?.id ?? null,
  lockingTaskIdsToday: l.lockingTasksToday.map(t => t.id), lockingLeft: l.lockingLeft, allLockingDone: l.allLockingDone, hasLockingToday: l.hasLockingToday,
});

describe('the task rules fixture shared with the Swift port', () => {
  it('pins the free per-day limit', () => {
    expect(fixture.freeLockingTasksPerDay).toBe(LIMITS.FREE_LOCKING_TASKS_PER_DAY);
  });

  it('matches every action, on the shared list or on the case\'s own', () => {
    expect(fixture.actions.length).toBeGreaterThan(30);
    for (const c of fixture.actions) expect(applyTaskAction(c.tasks ?? fixture.tasks, c.action), c.name).toEqual(c.expect);
  });

  it('matches every lock state and Strict Mode state', () => {
    expect(fixture.locks.length).toBeGreaterThan(10);
    for (const c of fixture.locks) {
      const [h, m] = [Math.floor(c.nowMinutes / 60), c.nowMinutes % 60];
      const lock = computeLockState(c.tasks, c.dailies, c.today, new Date(2026, 11, 6, h, m));
      expect(pick(lock), c.name).toEqual(c.expect);
      for (const s of c.strict) {
        const strict = computeStrictState(s.strictEnabled, lock, s.emergencyUsedToday);
        const { isActive, canToggleBlocker, canDeleteLockingItem, canRemoveLocking, canUseEmergencyPass } = strict;
        expect({ isActive, canToggleBlocker, canDeleteLockingItem, canRemoveLocking, canUseEmergencyPass }, `${c.name} strict ${s.strictEnabled}`).toEqual(s.expect);
      }
    }
  });

  it('matches the list helpers and the limits', () => {
    const { tasks, helpers } = fixture;
    expect(computeOverdueTasks(tasks, '2026-12-06').map(t => t.id)).toEqual(helpers.overdue);
    expect(orderTasksForList(tasks.filter(t => t.date === '2026-12-06')).map(t => t.id)).toEqual(helpers.orderForList);
    const withDoneDay = [...tasks, { id: 'h', title: 'Task h', completed: true, date: '2026-12-02', priority: 'high' as const, isLocking: false }];
    expect([...computeCompletedDates(withDoneDay)].sort()).toEqual(helpers.completedDates);
    for (const limit of helpers.limits) {
      expect(canAddLockingTask(tasks, limit.date, limit.isPremium), `${limit.date} premium ${limit.isPremium}`).toBe(limit.canAdd);
      for (const [id, expected] of Object.entries(limit.canMake)) {
        expect(canMakeTaskLocking(tasks, id, limit.date, limit.isPremium), `${id} ${limit.date} premium ${limit.isPremium}`).toBe(expected);
      }
    }
  });
});
