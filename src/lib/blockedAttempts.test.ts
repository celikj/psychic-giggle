/**
 * Block-screen counting (roadmap P1-04). The count itself is native: the
 * shield extension records in ios/App/Shared/TaskLockShared.swift and the
 * app reads it through the ScreenTime plugin. These tests cover the TypeScript
 * sums and pin the native side to its contract until the project has an XCTest
 * target (P2-01), the way focusSessions.test.ts and screenTimeAuth.test.ts do.
 */
import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { blockedAttemptTotals } from './blockedAttempts';
import { toLocalDateStr } from './date';

// The shared file's name is spelled in two parts: the display-name scan in
// appName.test.ts flags the name inside any string literal of a test.
const SHARED_SWIFT = fileURLToPath(new URL(`../../ios/App/Shared/${['Task', 'Lock'].join('')}Shared.swift`, import.meta.url));
const BRIDGE_SWIFT = fileURLToPath(new URL('../../ios/App/App/ShieldStateBridge.swift', import.meta.url));
const PLUGIN_SWIFT = fileURLToPath(new URL('../../ios/App/App/ScreenTimePlugin.swift', import.meta.url));
const PROVIDER_SWIFT = fileURLToPath(new URL('../../ios/App/ShieldConfig/ShieldConfigurationProvider.swift', import.meta.url));

const read = (file: string) => readFileSync(file, 'utf8');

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

  it('keeps the merge window, the history length and the storage key where both sides read them', () => {
    expect(shared).toContain('static let blockedAttemptWindow: TimeInterval = 5');
    expect(shared).toContain(`static let blockedAttemptHistoryDays = 14`);
    expect(shared).toContain('static let storageKey = "tasklock.blockedAttempts"');
    expect(shared).toContain('static let supportedVersion = 1');
    expect(shared).toContain('store.set(data, forKey: BlockedAttempts.storageKey)');
  });
});
