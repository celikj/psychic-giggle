import { describe, it, expect } from 'vitest';
import prefs10 from './__fixtures__/preferences-1.0.json';
import {
  parseUsage,
  recordOpen,
  resolveInstallDate,
  installProps,
  createUsageTracker,
  EMPTY_USAGE,
  KEYS_1_0_0,
  INSTALL_DATE_KEY,
  USAGE_KEY,
  type KeyValueStore,
} from './telemetryUsage';

function memoryStore(seed: Record<string, string> = {}) {
  const data = new Map(Object.entries(seed));
  const store: KeyValueStore = {
    get: async ({ key }) => ({ value: data.get(key) ?? null }),
    set: async ({ key, value }) => { data.set(key, value); },
    keys: async () => ({ keys: [...data.keys()] }),
  };
  return { data, store };
}

/** A local clock that can be moved: `at('2026-12-04T09:00')`. */
function clock(start: string) {
  let t = new Date(start);
  return { now: () => t, at: (s: string) => { t = new Date(s); } };
}

describe('parseUsage', () => {
  it('starts over on anything missing, corrupted or from an unknown version', () => {
    expect(parseUsage(null)).toEqual(EMPTY_USAGE);
    expect(parseUsage('not json')).toEqual(EMPTY_USAGE);
    expect(parseUsage('{"v":2,"opensToday":3}')).toEqual(EMPTY_USAGE);
    expect(parseUsage('[]')).toEqual(EMPTY_USAGE);
  });

  it('keeps valid fields and drops invalid ones', () => {
    expect(parseUsage(JSON.stringify({ v: 1, lastOpenAt: 5, day: '2026-12-04', opensToday: 2, activeDays: 9 })))
      .toEqual({ v: 1, lastOpenAt: 5, day: '2026-12-04', opensToday: 2, activeDays: 9 });
    expect(parseUsage(JSON.stringify({ v: 1, lastOpenAt: 'x', day: 'today', opensToday: -1, activeDays: 1.5 })))
      .toEqual(EMPTY_USAGE);
  });
});

describe('recordOpen', () => {
  it('counts opens per local day and distinct active days', () => {
    const a = recordOpen(EMPTY_USAGE, 1000, '2026-12-04');
    expect(a).toMatchObject({ sessionIndex: 1, activeDays: 1, sinceLastOpenMs: null });
    const b = recordOpen(a.next, 61_000, '2026-12-04');
    expect(b).toMatchObject({ sessionIndex: 2, activeDays: 1, sinceLastOpenMs: 60_000 });
    const c = recordOpen(b.next, 90_000_000, '2026-12-05');
    expect(c).toMatchObject({ sessionIndex: 1, activeDays: 2 });
  });
});

describe('resolveInstallDate', () => {
  it('keeps a stored date or pre', () => {
    expect(resolveInstallDate('"2026-12-01"', [], '2026-12-04')).toEqual({ installDate: '2026-12-01', write: false });
    expect(resolveInstallDate('"pre"', [], '2026-12-04')).toEqual({ installDate: 'pre', write: false });
  });

  it('is today for a fresh install', () => {
    expect(resolveInstallDate(null, [], '2026-12-04')).toEqual({ installDate: '2026-12-04', write: true });
    // Keys newer than 1.0.0 (its own counters, P1-13's page session, anything
    // a later build writes early in a launch) don't make it an old install.
    expect(resolveInstallDate(null, [USAGE_KEY, 'tl_page_session', 'tl_telemetry_once', 'CapacitorStorage.x'], '2026-12-04').installDate)
      .toBe('2026-12-04');
  });

  it('knows exactly the keys 1.0.0 wrote', () => {
    expect([...KEYS_1_0_0].sort()).toEqual(Object.keys(prefs10).sort());
    for (const key of KEYS_1_0_0) expect(resolveInstallDate(null, [key], '2026-12-04').installDate).toBe('pre');
  });

  it('is pre for an install that already has 1.0 data', () => {
    expect(resolveInstallDate(null, Object.keys(prefs10), '2026-12-04')).toEqual({ installDate: 'pre', write: true });
    expect(resolveInstallDate('garbage', Object.keys(prefs10), '2026-12-04').installDate).toBe('pre');
  });
});

describe('installProps', () => {
  it('maps the install date to its ISO week and an age bucket', () => {
    expect(installProps('2026-12-01', '2026-12-04')).toEqual({ install_week: '2026-W49', days_since_install: '3-6' });
    expect(installProps('2026-12-04', '2026-12-04')).toEqual({ install_week: '2026-W49', days_since_install: '0' });
    expect(installProps('pre', '2026-12-04')).toEqual({ install_week: 'pre', days_since_install: 'pre' });
  });

  it('keeps the install week of the install day across a year boundary (P1-17)', () => {
    // 2027-01-01 is a Friday in ISO week 2026-W53; four days later is 2027-W01.
    expect(installProps('2027-01-01', '2027-01-05')).toEqual({ install_week: '2026-W53', days_since_install: '3-6' });
    expect(installProps('2025-12-29', '2026-01-28')).toEqual({ install_week: '2026-W01', days_since_install: '30-59' });
    expect(installProps('2026-12-31', '2027-01-01')).toEqual({ install_week: '2026-W53', days_since_install: '1' });
  });

  it('says unknown, never inventing a date, when there is none to go by', () => {
    expect(installProps('unknown', '2026-12-04')).toEqual({ install_week: 'unknown', days_since_install: 'unknown' });
    expect(installProps('garbage', '2026-12-04')).toEqual({ install_week: 'unknown', days_since_install: 'unknown' });
    // A clock set back before the install day can't be placed either.
    expect(installProps('2026-12-04', '2026-12-01').days_since_install).toBe('unknown');
  });
});

describe('createUsageTracker', () => {
  it('upgrading from 1.0: marks the install pre and leaves every 1.0 key untouched', async () => {
    const { data, store } = memoryStore(prefs10 as Record<string, string>);
    const c = clock('2026-12-04T09:00:00');
    const { launch, open } = await createUsageTracker(store, c.now).launch();
    expect(launch).toEqual({ install_week: 'pre', days_since_install: 'pre', session_index: '1', active_days_total: '1' });
    expect(open).toEqual({ since_last_open: 'first', session_index: '1' });
    for (const [k, v] of Object.entries(prefs10)) expect(data.get(k)).toBe(v);
    expect(JSON.parse(data.get(INSTALL_DATE_KEY)!)).toBe('pre');
  });

  it('fresh install: dates the install, then counts opens across launches and days', async () => {
    const { data, store } = memoryStore();
    const c = clock('2026-12-04T09:00:00');
    const first = await createUsageTracker(store, c.now).launch();
    expect(first.launch).toEqual({ install_week: '2026-W49', days_since_install: '0', session_index: '1', active_days_total: '1' });
    expect(JSON.parse(data.get(INSTALL_DATE_KEY)!)).toBe('2026-12-04');

    // Same process, back from the background 20 minutes later.
    c.at('2026-12-04T09:20:00');
    const tracker = createUsageTracker(store, c.now);
    expect(await tracker.resume()).toEqual({ since_last_open: '5-30m', session_index: '2' });

    // A new launch two days later (a new process, so a new tracker).
    c.at('2026-12-06T08:00:00');
    const later = await createUsageTracker(store, c.now).launch();
    expect(later.launch).toEqual({ install_week: '2026-W49', days_since_install: '2', session_index: '1', active_days_total: '2' });
    expect(later.open?.since_last_open).toBe('1-3d');
  });

  it('serializes opens, so a resume during the launch is not lost', async () => {
    const { data, store } = memoryStore();
    const c = clock('2026-12-04T09:00:00');
    const tracker = createUsageTracker(store, c.now);
    const [launched, resumed] = await Promise.all([tracker.launch(), tracker.resume()]);
    expect(launched.open?.session_index).toBe('1');
    expect(resumed.session_index).toBe('2');
    expect(JSON.parse(data.get(USAGE_KEY)!).opensToday).toBe(2);
  });

  it('a page load in the background dates the install but counts no open', async () => {
    const { data, store } = memoryStore();
    const c = clock('2026-12-04T09:00:00');
    const { launch, open } = await createUsageTracker(store, c.now).launch(false);
    expect(open).toBeNull();
    expect(launch).toEqual({ install_week: '2026-W49', days_since_install: '0', active_days_total: 'unknown' });
    expect(data.has(USAGE_KEY)).toBe(false);
    expect(JSON.parse(data.get(INSTALL_DATE_KEY)!)).toBe('2026-12-04');
  });

  it('still reports when storage fails', async () => {
    const broken: KeyValueStore = {
      get: async () => { throw new Error('no storage'); },
      set: async () => { throw new Error('no storage'); },
      keys: async () => { throw new Error('no storage'); },
    };
    const { launch, open } = await createUsageTracker(broken, () => new Date('2026-12-04T09:00:00')).launch();
    expect(launch).toEqual({ install_week: 'unknown', days_since_install: 'unknown', session_index: '1', active_days_total: '1' });
    expect(open?.since_last_open).toBe('first');
  });
});
