/**
 * src/lib/__fixtures__/item-rules.json is the TypeScript's own answer
 * (regenerate with `node scripts/gen-onboarding-fixture.mjs`). ItemRules.swift
 * is held to it in P3-02's XCTest.
 */
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, it, expect } from 'vitest';
import { applyDailyAction, applyHabitAction, startEmergencyPass } from './itemActions';
import { computeDailyStreak, computeHabitStreak } from './storeLogic';
import { computeFreezeInventory, planAutoFreezes } from './streakInsurance';
import { newestPerItem, planWidgetCompletion, widgetCompletionEventProps } from './widgetCompletion';
import { planStarterDailies } from './starterPlan';

const f = JSON.parse(readFileSync(join(__dirname, '__fixtures__', 'item-rules.json'), 'utf8'));
const noon = (day: string) => { const [y, m, d] = day.split('-').map(Number); return new Date(y, m - 1, d, 12); };

describe('the item rules fixture shared with the Swift port', () => {
  it('matches every daily and habit action', () => {
    for (const c of f.dailyActions) expect(JSON.parse(JSON.stringify(applyDailyAction(f.dailies, c.action))), c.name).toEqual(c.expect);
    for (const c of f.habitActions) expect(applyHabitAction(f.habits, c.action), c.name).toEqual(c.expect);
  });

  it('matches every streak, freeze plan, inventory and pass', () => {
    for (const c of f.streaks) {
      const got = c.kind === 'daily' ? computeDailyStreak(c.item, noon(c.today)) : computeHabitStreak(c.item, noon(c.today));
      expect(got, `${c.item.id} ${c.today}`).toBe(c.expect);
    }
    for (const c of f.freezes.cases) expect(planAutoFreezes(f.freezes.habits, f.freezes.dailies, c.today, c.inventory)).toEqual(c.expect);
    for (const c of f.inventories) expect(computeFreezeInventory(c.isPremium, c.used).remaining).toBe(c.remaining);
    for (const c of f.passes) expect(startEmergencyPass(c.input)).toEqual(c.expect);
  });

  it('matches every widget tap and starter plan', () => {
    process.env.TZ = f.widget.timeZone;
    for (const c of f.widget.cases) {
      const plan = planWidgetCompletion({ itemId: c.itemId, at: c.at }, { tasks: f.widget.tasks, dailies: f.widget.dailies, today: f.widget.today }, c.now);
      expect(plan, c.itemId).toEqual(c.expect);
      expect(widgetCompletionEventProps(plan)).toEqual(c.props);
    }
    expect(newestPerItem(f.widget.newest.input)).toEqual(f.widget.newest.expect);
    for (const c of f.starter.cases) {
      expect(planStarterDailies(f.starter.questions, new Set(c.selected), c.times.map((t: string | null) => t ?? undefined), c.existing, c.isPremium)).toEqual(c.expect);
    }
  });
});
