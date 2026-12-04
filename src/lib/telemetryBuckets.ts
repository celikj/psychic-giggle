/**
 * Coarse buckets for analytics properties (roadmap P1-11). Events carry
 * these labels, never raw timestamps, counts or dates, so no event can be
 * lined up with another install's exact timeline.
 *
 * Every function is pure; `src/lib/telemetryBuckets.test.ts` pins each edge.
 * Changing a bucket's edges splits a dashboard's history, so add new
 * functions rather than editing these.
 */

type Edge = readonly [upperExclusive: number, label: string];

function bucket(value: number, edges: readonly Edge[], last: string): string {
  for (const [upper, label] of edges) {
    if (value < upper) return label;
  }
  return last;
}

const MINUTE = 60_000;
const HOUR = 60 * MINUTE;
const DAY = 24 * HOUR;

/** Parses a local `YYYY-MM-DD` day key to a UTC-midnight timestamp (no DST drift). */
function dayKeyToUtc(day: string): number | null {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(day);
  if (!m) return null;
  const t = Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3]));
  return Number.isNaN(t) ? null : t;
}

/** Whole calendar days from `from` to `to` (both local `YYYY-MM-DD`); null if either is malformed. */
export function daysBetween(from: string, to: string): number | null {
  const a = dayKeyToUtc(from);
  const b = dayKeyToUtc(to);
  if (a === null || b === null) return null;
  return Math.round((b - a) / DAY);
}

/**
 * ISO 8601 week of a local `YYYY-MM-DD` day, as `2026-W49`. Weeks start on
 * Monday, and the week belongs to the year its Thursday falls in, so the
 * first days of January can be in the previous year's last week.
 */
export function isoWeek(day: string): string | null {
  const t = dayKeyToUtc(day);
  if (t === null) return null;
  const d = new Date(t);
  const weekday = d.getUTCDay() || 7; // Monday 1 … Sunday 7
  d.setUTCDate(d.getUTCDate() + 4 - weekday); // that week's Thursday
  const year = d.getUTCFullYear();
  const week = Math.ceil(((d.getTime() - Date.UTC(year, 0, 1)) / DAY + 1) / 7);
  return `${year}-W${String(week).padStart(2, '0')}`;
}

/** `days_since_install`: `0` is the install day. */
export function bucketDaysSinceInstall(days: number): string {
  if (!Number.isFinite(days) || days < 0) return 'unknown';
  return bucket(days, [[1, '0'], [2, '1'], [3, '2'], [7, '3-6'], [14, '7-13'], [30, '14-29'], [60, '30-59'], [90, '60-89']], '90+');
}

/** `session_index`: the how-many-th open of the app this is on the local day (1 = first). */
export function bucketSessionIndex(n: number): string {
  if (!Number.isFinite(n) || n < 1) return 'unknown';
  return bucket(n, [[2, '1'], [3, '2'], [4, '3'], [6, '4-5'], [11, '6-10']], '11+');
}

/** `active_days_total`: distinct local days with at least one open (this one included). */
export function bucketActiveDays(n: number): string {
  if (!Number.isFinite(n) || n < 1) return 'unknown';
  return bucket(n, [[2, '1'], [3, '2'], [4, '3'], [8, '4-7'], [15, '8-14'], [31, '15-30'], [61, '31-60']], '61+');
}

/** `since_last_open` on `app_open`: `first` when there is no earlier open on record. */
export function bucketSinceLastOpen(ms: number | null): string {
  if (ms === null) return 'first';
  // A clock moved backwards (manual change, time zone travel) can't be placed.
  if (!Number.isFinite(ms) || ms < 0) return 'unknown';
  return bucket(ms, [
    [MINUTE, '<1m'], [5 * MINUTE, '1-5m'], [30 * MINUTE, '5-30m'], [2 * HOUR, '30m-2h'],
    [8 * HOUR, '2-8h'], [DAY, '8-24h'], [3 * DAY, '1-3d'], [7 * DAY, '3-7d'],
  ], '7d+');
}

/** `foreground` on `app_background`: how long the app was in front this time. */
export function bucketForegroundTime(ms: number): string {
  if (!Number.isFinite(ms) || ms < 0) return 'unknown';
  return bucket(ms, [
    [10_000, '<10s'], [30_000, '10-30s'], [2 * MINUTE, '30s-2m'], [5 * MINUTE, '2-5m'],
    [15 * MINUTE, '5-15m'], [HOUR, '15-60m'],
  ], '60m+');
}

/** Small counts (scheduled blocks): `0`, `1`, `2`, `3+`. */
export function bucketSmallCount(n: number): string {
  if (!Number.isFinite(n) || n < 0) return 'unknown';
  return bucket(n, [[1, '0'], [2, '1'], [3, '2']], '3+');
}
