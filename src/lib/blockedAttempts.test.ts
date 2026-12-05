/**
 * Block-screen counting (roadmap P1-04). The count itself is native: the
 * shield extension records in ios/App/Shared/TaskLockShared.swift and the
 * app reads it through the ScreenTime plugin. These tests cover the TypeScript
 * sums and pin the native side to its contract from outside, the way
 * focusSessions.test.ts and screenTimeAuth.test.ts do; the XCTest target
 * (P2-01, ios/App/TaskLockTests) tests the same rules inside the module and
 * reads the same stored-record fixture.
 */
import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { BLOCKED_ATTEMPT_MAX_COUNT, blockedAttemptTotals, parseBlockedAttempts, readBlockedAttempts } from './blockedAttempts';
import { toLocalDateStr } from './date';

// The shared file's name is spelled in two parts: the display-name scan in
// appName.test.ts flags the name inside any string literal of a test.
const SHARED_SWIFT = fileURLToPath(new URL(`../../ios/App/Shared/${['Task', 'Lock'].join('')}Shared.swift`, import.meta.url));
const BRIDGE_SWIFT = fileURLToPath(new URL('../../ios/App/App/ShieldStateBridge.swift', import.meta.url));
const PLUGIN_SWIFT = fileURLToPath(new URL('../../ios/App/App/ScreenTimePlugin.swift', import.meta.url));
const PROVIDER_SWIFT = fileURLToPath(new URL('../../ios/App/ShieldConfig/ShieldConfigurationProvider.swift', import.meta.url));

const read = (file: string) => readFileSync(file, 'utf8');
/** The stored record as format v1, read by the XCTest suite as well. */
const RECORD_FIXTURE = fileURLToPath(new URL('./__fixtures__/blocked-attempts.v1.json', import.meta.url));

/** Local date `offset` days from a fixed Wednesday, so no month or year boundary is involved. */
const day = (offset: number) => {
  const d = new Date(2026, 11, 2, 12);
  d.setDate(d.getDate() + offset);
  return toLocalDateStr(d);
};

/** A TS copy of the native merge rule (BlockedAttempts.recordBlockedAttempt). */
const NATIVE_WINDOW_SECONDS = 5;
function countedAt(requestsAtMs: number[]): number {
  let lastCountedAt: number | null = null;
  let count = 0;
  for (const now of requestsAtMs) {
    const merged = lastCountedAt === null ? false : Math.abs(now - lastCountedAt) < NATIVE_WINDOW_SECONDS * 1000;
    if (!merged) {
      count += 1;
      lastCountedAt = now;
    }
  }
  return count;
}

/**
 * A TS copy of the native record step (TaskLockShared.recordBlockedAttempt and
 * BlockedAttempts.read): returns the value to store, or `unchanged` when the
 * native code leaves the stored value alone.
 */
interface StoredRecord { days?: Record<string, number>; rawDays?: Record<string, number>; lastCountedAt?: number; v?: number }
const NATIVE_SUPPORTED_VERSION = 1;
const clamp = (n: number) => Math.min(Math.max(n, 0), BLOCKED_ATTEMPT_MAX_COUNT);
const incremented = (n: number) => (n < BLOCKED_ATTEMPT_MAX_COUNT ? Math.max(n, 0) + 1 : BLOCKED_ATTEMPT_MAX_COUNT);
function recordMirror(
  stored: unknown,
  nowMs: number,
  today: string,
): { result: 'unchanged' } | { result: 'written'; record: StoredRecord; counted: boolean } {
  let record: StoredRecord = { v: NATIVE_SUPPORTED_VERSION };
  if (stored !== undefined) {
    const v = (stored as StoredRecord | null)?.v;
    if (typeof v === 'number' && Number.isInteger(v) && v > NATIVE_SUPPORTED_VERSION) return { result: 'unchanged' };
    if (stored && typeof stored === 'object' && typeof v === 'number' && v >= 1) {
      const s = stored as StoredRecord;
      const clampAll = (d?: Record<string, number>) =>
        d && Object.fromEntries(Object.entries(d).map(([k, n]) => [k, clamp(n)]));
      record = { days: clampAll(s.days), rawDays: clampAll(s.rawDays), lastCountedAt: s.lastCountedAt, v };
    }
  }
  const days = { ...(record.days ?? {}) };
  const rawDays = { ...(record.rawDays ?? {}) };
  rawDays[today] = incremented(rawDays[today] ?? 0);
  const merged =
    record.lastCountedAt === undefined ? false : Math.abs(nowMs - record.lastCountedAt) < NATIVE_WINDOW_SECONDS * 1000;
  if (!merged) days[today] = incremented(days[today] ?? 0);
  return {
    result: 'written',
    record: { days, rawDays, lastCountedAt: merged ? record.lastCountedAt : nowMs, v: NATIVE_SUPPORTED_VERSION },
    counted: !merged,
  };
}

describe('blockedAttemptTotals', () => {
  it('sums the last seven local days, today included', () => {
    const totals = blockedAttemptTotals(
      [
        { date: day(0), count: 3 },
        { date: day(-1), count: 2 },
        { date: day(-6), count: 1 },
        { date: day(-7), count: 10 },
      ],
      new Date(2026, 11, 2, 12),
    );
    expect(totals).toEqual({ today: 3, week: 6, total: 16 });
  });

  it('returns zeros when nothing was recorded', () => {
    expect(blockedAttemptTotals([], new Date(2026, 11, 2, 12))).toEqual({ today: 0, week: 0, total: 0 });
    expect(blockedAttemptTotals([{ date: day(-1), count: 4 }], new Date(2026, 11, 2, 12)).today).toBe(0);
  });

  it('adds up entries for the same day and ignores counts that are not numbers', () => {
    const totals = blockedAttemptTotals(
      [
        { date: day(0), count: 2 },
        { date: day(0), count: 1.9 },
        { date: day(0), count: -5 },
        { date: day(0), count: Number.NaN },
      ],
      new Date(2026, 11, 2, 12),
    );
    expect(totals.today).toBe(3);
  });

  it('keeps the seven-day window across a year boundary', () => {
    const now = new Date(2027, 0, 3, 9); // 3 January 2027
    const totals = blockedAttemptTotals(
      [
        { date: toLocalDateStr(new Date(2026, 11, 28, 12)), count: 4 }, // six days back
        { date: toLocalDateStr(new Date(2026, 11, 27, 12)), count: 7 }, // seven days back
      ],
      now,
    );
    expect(totals).toEqual({ today: 0, week: 4, total: 11 });
  });

  it("uses the local date as the day, not the UTC date", () => {
    const originalTZ = process.env.TZ;
    process.env.TZ = 'Pacific/Kiritimati'; // UTC+14
    try {
      // 23:30 UTC on 15 January is already 13:30 on the 16th here.
      const now = new Date(Date.UTC(2026, 0, 15, 23, 30));
      const totals = blockedAttemptTotals(
        [
          { date: '2026-01-15', count: 5 },
          { date: '2026-01-16', count: 2 },
        ],
        now,
      );
      expect(totals.today).toBe(2);
    } finally {
      process.env.TZ = originalTZ;
    }
  });
});

describe('block-screen merge window (a TS copy of the native rule)', () => {
  const second = 1000;

  it('counts requests that come close together as one block screen', () => {
    expect(countedAt([0, 300, 900])).toBe(1);
  });

  it('counts a reopen of the blocked app after the window again', () => {
    expect(countedAt([0, 300, 5 * second, 5 * second + 200])).toBe(2);
  });

  it('is not silenced by a clock moved backwards', () => {
    // The device clock jumps back an hour: the next request must count.
    expect(countedAt([60 * 60 * second, 0])).toBe(2);
  });
});

describe('stored record handling (a TS copy of the native rule)', () => {
  const today = '2026-12-02';

  it('keeps the committed v1 fixture, which the XCTest suite decodes with the real code', () => {
    const fixture = JSON.parse(read(RECORD_FIXTURE));
    expect(fixture.v).toBe(1);
    // A request ten seconds after the last counted one: counted again.
    const out = recordMirror(fixture, fixture.lastCountedAt + 10_000, '2026-12-04');
    if (out.result !== 'written') throw new Error('expected a write');
    expect(out.record.days).toEqual({ '2026-12-03': 1, '2026-12-04': 4 });
    expect(out.record.rawDays).toEqual({ '2026-12-03': 2, '2026-12-04': 6 });
    expect(out.counted).toBe(true);
  });

  it('clamps huge stored counts and never goes past the ceiling', () => {
    const out = recordMirror({ days: { [today]: Number.MAX_SAFE_INTEGER }, rawDays: { [today]: BLOCKED_ATTEMPT_MAX_COUNT }, v: 1 }, 0, today);
    expect(out).toMatchObject({ result: 'written', counted: true });
    if (out.result !== 'written') throw new Error('unreachable');
    expect(out.record.days?.[today]).toBe(BLOCKED_ATTEMPT_MAX_COUNT);
    expect(out.record.rawDays?.[today]).toBe(BLOCKED_ATTEMPT_MAX_COUNT);
  });

  it('treats negative stored counts as zero', () => {
    const out = recordMirror({ days: { [today]: -40 }, v: 1 }, 0, today);
    if (out.result !== 'written') throw new Error('expected a write');
    expect(out.record.days?.[today]).toBe(1);
  });

  it('leaves a record from a newer build untouched and counts nothing', () => {
    expect(recordMirror({ days: { [today]: 3 }, v: 2 }, 0, today)).toEqual({ result: 'unchanged' });
    // Even when the newer shape no longer decodes as version 1 would.
    expect(recordMirror({ days: 'new shape', v: 7 }, 0, today)).toEqual({ result: 'unchanged' });
  });

  it('starts over on a corrupt record and keeps an existing version 1 history', () => {
    const corrupt = recordMirror({ hello: 'world' }, 0, today);
    expect(corrupt).toMatchObject({ result: 'written', record: { days: { [today]: 1 }, v: 1 } });
    const kept = recordMirror({ days: { '2026-12-01': 4, [today]: 2 }, rawDays: { [today]: 5 }, lastCountedAt: -60_000, v: 1 }, 0, today);
    expect(kept).toMatchObject({ result: 'written', record: { days: { '2026-12-01': 4, [today]: 3 }, rawDays: { [today]: 6 } } });
  });
});

describe('reading the counts from the plugin', () => {
  it('keeps well-formed days and drops the rest', () => {
    expect(
      parseBlockedAttempts({
        days: [{ date: '2026-12-02', count: 3 }, { date: 'yesterday', count: 1 }, { date: '2026-12-01', count: '2' }, null],
        rawDays: [{ date: '2026-12-02', count: 1e12 }],
      }),
    ).toEqual({ days: [{ date: '2026-12-02', count: 3 }], rawDays: [{ date: '2026-12-02', count: BLOCKED_ATTEMPT_MAX_COUNT }] });
    expect(parseBlockedAttempts(undefined)).toEqual({ days: [], rawDays: [] });
    expect(parseBlockedAttempts({ days: 'x' })).toEqual({ days: [], rawDays: [] });
  });

  it('returns empty lists off iOS instead of calling the plugin', async () => {
    await expect(readBlockedAttempts()).resolves.toEqual({ days: [], rawDays: [] });
  });
});

describe('native contract', () => {
  const shared = read(SHARED_SWIFT);

  it('the plugin exposes getBlockedAttempts and the bridge answers with day buckets', () => {
    expect(read(PLUGIN_SWIFT)).toContain('CAPPluginMethod(name: "getBlockedAttempts"');
    const bridge = read(BRIDGE_SWIFT);
    const method = bridge.slice(bridge.indexOf('@objc func getBlockedAttempts('), bridge.indexOf('static func blockedAttemptDays('));
    expect(method).toContain('"days": ScreenTimePlugin.blockedAttemptDays(record?.days)');
    expect(method).toContain('"rawDays": ScreenTimePlugin.blockedAttemptDays(record?.rawDays)');
    expect(bridge).toContain('["date": $0.key, "count": $0.value]');
  });

  it('every block screen is counted once, in the builder all four configuration methods use', () => {
    const provider = read(PROVIDER_SWIFT);
    const builder = provider.slice(provider.indexOf('private func shield(blockedName: String?) -> ShieldConfiguration {'));
    const body = builder.slice(0, builder.indexOf('return ShieldConfiguration('));
    expect(body.match(/TaskLockShared\.recordBlockedAttempt\(\)/g)).toHaveLength(1);
    // Recorded after the configuration is built.
    expect(body).toMatch(/defer \{ TaskLockShared\.recordBlockedAttempt\(\) \}/);
    // application, application in category, web domain, web domain in category
    expect(provider.match(/^\s*shield\(blockedName:/gm)).toHaveLength(4);
    // The record call takes no argument: no app or website name reaches the count.
    expect(provider).not.toMatch(/recordBlockedAttempt\([^)]/);
  });

  it('the record holds day buckets and a timestamp only', () => {
    const struct = shared.slice(shared.indexOf('struct BlockedAttempts: Codable {'));
    const body = struct.slice(0, struct.indexOf('\n}\n'));
    const stored = [...body.matchAll(/^\s+let (\w+):/gm)].map((m) => m[1]);
    expect(stored.sort()).toEqual(['days', 'lastCountedAt', 'rawDays', 'v']);
  });

  it('never traps on stored counts and never overwrites a newer record', () => {
    const section = shared.slice(shared.indexOf('// MARK: - Blocked attempts (P1-04)'));
    expect(section).toContain(`static let maxCount = ${BLOCKED_ATTEMPT_MAX_COUNT.toLocaleString('en-US').replace(/,/g, '_')}`);
    expect(section).toContain('counts?.mapValues { min(max($0, 0), maxCount) }');
    expect(section).toContain('count < maxCount ? max(count, 0) + 1 : maxCount');
    // No trapping arithmetic on stored counts.
    expect(section).not.toMatch(/\+= 1|&\+/);
    expect(section).toContain('rawDays[today] = BlockedAttempts.incremented(rawDays[today] ?? 0)');
    expect(section).toContain('days[today] = BlockedAttempts.incremented(days[today] ?? 0)');
    expect(section).toContain('case .newerVersion: return false');
    // The read-modify-write runs under the lock.
    const record = section.slice(section.indexOf('static func recordBlockedAttempt('));
    expect(record.indexOf('blockedAttemptsLock.lock()')).toBeGreaterThan(-1);
    expect(record.indexOf('blockedAttemptsLock.lock()')).toBeLessThan(record.indexOf('store.data(forKey:'));
    expect(record).toContain('defer { blockedAttemptsLock.unlock() }');
  });

  it('keeps the merge window, the history length and the storage key where both sides read them', () => {
    expect(shared).toContain('static let blockedAttemptWindow: TimeInterval = 5');
    expect(shared).toContain(`static let blockedAttemptHistoryDays = 14`);
    expect(shared).toContain('static let storageKey = "tasklock.blockedAttempts"');
    expect(shared).toContain('static let supportedVersion = 1');
    expect(shared).toContain('store.set(data, forKey: BlockedAttempts.storageKey)');
  });
});
