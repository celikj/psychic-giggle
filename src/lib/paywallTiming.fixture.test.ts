/**
 * src/lib/__fixtures__/first-unlock.json is the TypeScript's own answer
 * (regenerate with `node scripts/gen-fixtures.mjs`). FirstUnlockRules in
 * ios/App/TaskLockKit/Sources/TaskLockKit/FirstRun.swift is held to it by
 * FirstUnlockRulesTests (P3-02b).
 */
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, it, expect } from 'vitest';
import { countCompletedLocking, FIRST_UNLOCK_OFFER_DELAY_MS, shouldOfferAfterUnlock, stepUnlockWatch } from './paywallTiming';

const f = JSON.parse(readFileSync(join(__dirname, '__fixtures__', 'first-unlock.json'), 'utf8'));

describe('the first-unlock fixture shared with the Swift port', () => {
  it('matches every step of the watch', () => {
    expect(f.steps.length).toBeGreaterThan(0);
    for (const c of f.steps) expect(stepUnlockWatch(c.prev, c.obs), JSON.stringify(c)).toEqual(c.expect);
  });

  it('matches every offer decision, every count and the delay', () => {
    for (const c of f.offers) expect(shouldOfferAfterUnlock(c.input)).toBe(c.expect);
    for (const c of f.count.cases) expect(countCompletedLocking(f.count.tasks, f.count.dailies, c.today), c.today).toBe(c.expect);
    expect(f.offerDelayMs).toBe(FIRST_UNLOCK_OFFER_DELAY_MS);
  });
});
