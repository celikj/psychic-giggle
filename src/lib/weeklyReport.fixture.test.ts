/**
 * src/lib/__fixtures__/weekly-report.json is the TypeScript's own answer
 * (regenerate with `node scripts/gen-fixtures.mjs`).
 * WeeklyReportRules.swift is held to it in P2-06b's XCTest
 * (`WeeklyReportRulesTests`, at the end of PaywallRulesTests.swift).
 */
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, it, expect } from 'vitest';
import { bucketWeeklyAttempts, day7ReportBlockedBy, weeklyReportOffer, weeklyReportWeek } from './nativeWeeklyReportPlan';

const f = JSON.parse(readFileSync(join(__dirname, '__fixtures__', 'weekly-report.json'), 'utf8'));
const noon = (day: string) => { const [y, m, d] = day.split('-').map(Number); return new Date(y, m - 1, d, 12); };

describe('the weekly report fixture shared with the Swift port', () => {
  it('matches every week, offer, bucket and day-7 check', () => {
    for (const c of f.weeks) {
      const w = weeklyReportWeek(f.attempts, noon(c.today));
      expect({ days: w.days, bars: w.bars, weekCount: w.weekCount, headline: w.headline }, c.today).toEqual(c.expect);
    }
    for (const c of f.offers) expect(weeklyReportOffer({ entry: c.entry, isPremium: c.isPremium, plans: c.plans }), c.name).toEqual(c.expect);
    for (const c of f.buckets) expect(bucketWeeklyAttempts(c.n)).toBe(c.expect);
    for (const c of f.blocks) expect(day7ReportBlockedBy(c.input), JSON.stringify(c.input)).toBe(c.expect);
  });
});
