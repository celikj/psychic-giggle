/**
 * src/lib/__fixtures__/stats.json is the TypeScript's own answer (regenerate
 * with `node scripts/gen-fixtures.mjs`). StatsRules.swift is held to it in
 * ios/App/TaskLockTests/TaskRulesTests.swift, so every member checked here has
 * a counterpart there: add a member on both sides. The answers do not depend
 * on the zone the suite runs in: every day is counted on the calendar.
 */
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, it, expect } from 'vitest';
import { computeItemMonthlyStats } from './monthlyStats';
import { barHeightPercent, heatmapLeading, heatmapState, navigateStats, openStatsNavigation, stripCell } from './statsView';
import { computeLast7Days, computeWeeklyStats } from './storeLogic';
import { formatPercent } from './i18n';

const fixture = JSON.parse(readFileSync(join(__dirname, '__fixtures__', 'stats.json'), 'utf8'));
const noon = (day: string) => { const [y, m, d] = day.split('-').map(Number); return new Date(y, m - 1, d, 12); };

describe('the stats fixture shared with the Swift port', () => {
  it('matches every item month, its percentage and its heatmap', () => {
    expect(fixture.months.length).toBeGreaterThan(60);
    for (const c of fixture.months) {
      const s = computeItemMonthlyStats(c.item, c.month);
      expect({ ...s, days: s.days.map(d => [d.date, d.completed, d.frozen, d.rate]) }, c.name).toEqual(c.expect);
      expect(formatPercent(s.completionRate * 100, 'en-US'), c.name).toBe(c.percent);
      expect({ leading: heatmapLeading(s), states: s.days.map(heatmapState) }, c.name).toEqual(c.heatmap);
    }
  });

  it('covers both daylight saving changes, a leap February and months that cannot be read', () => {
    const lengths = Object.fromEntries(fixture.months.map((c: { month: string; expect: { days: unknown[] } }) => [c.month, c.expect.days.length]));
    expect(lengths).toMatchObject({ '2026-03': 31, '2026-11': 30, '2028-02': 29, '2026-13': 0, '2026-00': 0, garbage: 0 });
  });

  it('pins formatPercent rounding for every done / due a month can show', () => {
    expect(fixture.percents.length).toBeGreaterThan(500);
    for (const [done, due, text] of fixture.percents) {
      expect(formatPercent((done / due) * 100, 'en-US'), `${done}/${due}`).toBe(text);
    }
  });

  it('matches every month navigation', () => {
    for (const c of fixture.navigation) {
      let state = openStatsNavigation(c.today);
      expect(state, c.name).toEqual(c.opening);
      c.actions.forEach((action: Parameters<typeof navigateStats>[1], i: number) => {
        state = navigateStats(state, action);
        expect(state, `${c.name} step ${i}`).toEqual(c.steps[i]);
      });
    }
  });

  it('matches every calendar strip cell', () => {
    const { today, completed, withTasks, cases } = fixture.strip;
    for (const c of cases) {
      expect(stripCell(c.date, c.selected, today, new Set(completed), new Set(withTasks)), `${c.date} ${c.selected}`).toEqual(c.expect);
    }
  });

  it('matches every weekly card and its bars', () => {
    for (const c of fixture.weekly.cases) {
      const tasks = c.tasks ?? fixture.weekly.tasks;
      const dailies = c.dailies ?? fixture.weekly.dailies;
      const habits = c.habits ?? fixture.weekly.habits;
      expect(computeWeeklyStats(tasks, dailies, habits, noon(c.today)), c.name).toEqual(c.expect);
      expect(computeLast7Days(noon(c.today)), c.name).toEqual(c.last7);
    }
    for (const b of fixture.bars) expect(barHeightPercent(b.total, b.max), `${b.total}/${b.max}`).toBe(b.expect);
  });
});
