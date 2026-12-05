import { describe, it, expect } from 'vitest';
import {
  isoWeek,
  daysBetween,
  bucketDaysSinceInstall,
  bucketSessionIndex,
  bucketActiveDays,
  bucketSinceLastOpen,
  bucketForegroundTime,
  bucketSmallCount,
} from './telemetryBuckets';

const S = 1000;
const M = 60 * S;
const H = 60 * M;
const D = 24 * H;

describe('isoWeek', () => {
  it('numbers weeks from Monday, by the year their Thursday is in', () => {
    expect(isoWeek('2026-12-04')).toBe('2026-W49');
    expect(isoWeek('2026-01-01')).toBe('2026-W01');
    expect(isoWeek('2025-12-29')).toBe('2026-W01'); // Monday of 2026's first week
    expect(isoWeek('2025-12-28')).toBe('2025-W52'); // the Sunday before
    expect(isoWeek('2021-01-03')).toBe('2020-W53');
    expect(isoWeek('2024-12-30')).toBe('2025-W01');
    expect(isoWeek('2027-01-01')).toBe('2026-W53');
    expect(isoWeek('2027-01-04')).toBe('2027-W01');
    // P1-17: every event now carries this, so pin more year ends.
    expect(isoWeek('2026-12-28')).toBe('2026-W53'); // 2026 has 53 weeks
    expect(isoWeek('2027-01-03')).toBe('2026-W53'); // its last day, a Sunday in January
    expect(isoWeek('2029-12-31')).toBe('2030-W01'); // a Monday in December
    expect(isoWeek('2028-01-02')).toBe('2027-W52'); // 2027 has 52 weeks
    expect(isoWeek('2028-02-29')).toBe('2028-W09'); // leap day
  });

  it('rejects anything that is not a day key', () => {
    expect(isoWeek('pre')).toBeNull();
    expect(isoWeek('2026-12-04T10:00:00Z')).toBeNull();
    expect(isoWeek('')).toBeNull();
  });
});

describe('daysBetween', () => {
  it('counts calendar days, across DST changes and years', () => {
    expect(daysBetween('2026-12-04', '2026-12-04')).toBe(0);
    expect(daysBetween('2026-03-28', '2026-03-30')).toBe(2); // EU DST starts 29 March
    expect(daysBetween('2026-12-31', '2027-01-01')).toBe(1);
    expect(daysBetween('2026-12-05', '2026-12-04')).toBe(-1);
    expect(daysBetween('pre', '2026-12-04')).toBeNull();
  });
});

describe('bucketDaysSinceInstall', () => {
  it.each([
    [0, '0'], [1, '1'], [2, '2'], [3, '3-6'], [6, '3-6'], [7, '7-13'], [13, '7-13'],
    [14, '14-29'], [29, '14-29'], [30, '30-59'], [59, '30-59'], [60, '60-89'], [89, '60-89'],
    [90, '90+'], [400, '90+'], [-1, 'unknown'], [NaN, 'unknown'],
  ])('%s days -> %s', (days, label) => {
    expect(bucketDaysSinceInstall(days)).toBe(label);
  });
});

describe('bucketSessionIndex', () => {
  it.each([
    [1, '1'], [2, '2'], [3, '3'], [4, '4-5'], [5, '4-5'], [6, '6-10'], [10, '6-10'],
    [11, '11+'], [99, '11+'], [0, 'unknown'],
  ])('open #%s -> %s', (n, label) => {
    expect(bucketSessionIndex(n)).toBe(label);
  });
});

describe('bucketActiveDays', () => {
  it.each([
    [1, '1'], [2, '2'], [3, '3'], [4, '4-7'], [7, '4-7'], [8, '8-14'], [14, '8-14'],
    [15, '15-30'], [30, '15-30'], [31, '31-60'], [60, '31-60'], [61, '61+'], [0, 'unknown'],
  ])('%s active days -> %s', (n, label) => {
    expect(bucketActiveDays(n)).toBe(label);
  });
});

describe('bucketSinceLastOpen', () => {
  it.each([
    [null, 'first'], [0, '<1m'], [59 * S, '<1m'], [M, '1-5m'], [5 * M, '5-30m'],
    [30 * M, '30m-2h'], [2 * H, '2-8h'], [8 * H, '8-24h'], [D, '1-3d'], [3 * D, '3-7d'],
    [7 * D, '7d+'], [-5 * M, 'unknown'],
  ])('%s ms -> %s', (ms, label) => {
    expect(bucketSinceLastOpen(ms)).toBe(label);
  });
});

describe('bucketForegroundTime', () => {
  it.each([
    [0, '<10s'], [9_999, '<10s'], [10 * S, '10-30s'], [30 * S, '30s-2m'], [2 * M, '2-5m'],
    [5 * M, '5-15m'], [15 * M, '15-60m'], [H, '60m+'], [-1, 'unknown'],
  ])('%s ms -> %s', (ms, label) => {
    expect(bucketForegroundTime(ms)).toBe(label);
  });
});

describe('bucketSmallCount', () => {
  it.each([[0, '0'], [1, '1'], [2, '2'], [3, '3+'], [12, '3+'], [-1, 'unknown']])('%s -> %s', (n, label) => {
    expect(bucketSmallCount(n)).toBe(label);
  });
});
