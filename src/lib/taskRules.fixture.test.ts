/**
 * src/lib/__fixtures__/task-rules.json is the TypeScript's own answer
 * (regenerate with `node scripts/gen-onboarding-fixture.mjs`). TaskRules.swift
 * is held to it in ios/App/TaskLockTests/TaskRulesTests.swift.
 */
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, it, expect } from 'vitest';
import { applyTaskAction } from './taskActions';
import { computeLockState } from './storeLogic';

const fixture = JSON.parse(readFileSync(join(__dirname, '__fixtures__', 'task-rules.json'), 'utf8'));

describe('the task rules fixture shared with the Swift port', () => {
  it('matches every action', () => {
    for (const c of fixture.actions) expect(applyTaskAction(fixture.tasks, c.action), c.name).toEqual(c.expect);
  });

  it('matches every lock state', () => {
    for (const c of fixture.locks) {
      const [h, m] = [Math.floor(c.nowMinutes / 60), c.nowMinutes % 60];
      const lock = computeLockState(c.tasks, c.dailies, c.today, new Date(2026, 11, 6, h, m));
      expect(lock.lockingLeft, c.name).toBe(c.expect.lockingLeft);
      expect(lock.gatingDailies.map(d => d.id), c.name).toEqual(c.expect.gatingDailyIds);
      expect(lock.nextGate?.id ?? null, c.name).toBe(c.expect.nextGateId);
    }
  });
});
