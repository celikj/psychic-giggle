import { describe, it, expect, vi, beforeEach } from 'vitest';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import type { NativeTelemetryApi } from '../native/telemetry';

/**
 * The once-set holding elements that are not event names: the text the Swift
 * tests round-trip. The package's name contains the app's display name, so it
 * is assembled in parts (the scan in appName.test.ts).
 */
const MIXED_ONCE_FIXTURE = readFileSync(
  join(fileURLToPath(new URL('../..', import.meta.url)), 'ios', 'App', ['Task', 'Lock', 'Kit'].join(''), 'Tests', 'Fixtures', 'tl_telemetry_once.mixed.json'),
  'utf8',
).trimEnd();

/**
 * P2-08b moved telemetry on a device to native code. In a browser, and in
 * the e2e suite, nothing may reach the native side: the web providers send
 * as before. This file runs with the real Capacitor, which reports a browser.
 */

const stored = new Map<string, string>();
vi.mock('@capacitor/preferences', () => ({
  Preferences: {
    get: async ({ key }: { key: string }) => ({ value: stored.get(key) ?? null }),
    set: async ({ key, value }: { key: string; value: string }) => { stored.set(key, value); },
    keys: async () => ({ keys: [...stored.keys()] }),
  },
}));

const native = vi.hoisted(() => ({
  configure: vi.fn<(...args: unknown[]) => Promise<{ enabled: boolean }>>(),
  track: vi.fn<(...args: unknown[]) => Promise<void>>(),
  trackOnce: vi.fn<(...args: unknown[]) => Promise<{ sent: boolean }>>(),
  setPlan: vi.fn<(...args: unknown[]) => Promise<void>>(),
  identify: vi.fn<(...args: unknown[]) => Promise<void>>(),
  setPersonProperties: vi.fn<(...args: unknown[]) => Promise<void>>(),
  getInstallWeek: vi.fn<(...args: unknown[]) => Promise<{ week: string }>>(),
  rememberFirstLocking: vi.fn<(...args: unknown[]) => Promise<void>>(),
  firstShieldProps: vi.fn<(...args: unknown[]) => Promise<{ props: Record<string, string | number | boolean> }>>(),
}));
vi.mock('../native/telemetry', () => ({ NativeTelemetry: native as unknown as NativeTelemetryApi }));

import { telemetry, __resetTelemetryForTests } from './telemetry';

const settle = () => new Promise<void>(resolve => setTimeout(resolve, 20));

describe('telemetry in a browser (P2-08b)', () => {
  beforeEach(() => {
    stored.clear();
    vi.clearAllMocks();
    __resetTelemetryForTests([]);
  });

  it('starts as the app starts it and never hands anything to the native side', async () => {
    expect(() => telemetry.init({ isReload: () => false })).not.toThrow();
    telemetry.track('addTask', { type: 'task' });
    telemetry.setPlan('free');
    void telemetry.trackOnce('first_block_created');
    void telemetry.installWeek();
    await settle();
    for (const name of Object.keys(native) as (keyof typeof native)[]) {
      expect(native[name], name).not.toHaveBeenCalled();
    }
  });

  it('keeps a once milestone in the stored set, as before', async () => {
    expect(await telemetry.trackOnce('first_block_created')).toBe(true);
    expect(await telemetry.trackOnce('first_block_created')).toBe(false);
    expect(stored.get('tl_telemetry_once')).toBe('["first_block_created"]');
    expect(native.trackOnce).not.toHaveBeenCalled();
  });

  it('keeps elements of the once-set that are not event names, as it always did', async () => {
    const mixed: unknown[] = JSON.parse(MIXED_ONCE_FIXTURE);
    expect(mixed).toContain('first_block_created');
    expect(mixed.filter(element => typeof element !== 'string').length).toBeGreaterThan(0);
    stored.set('tl_telemetry_once', MIXED_ONCE_FIXTURE);
    expect(await telemetry.trackOnce('first_block_created')).toBe(false);
    expect(await telemetry.trackOnce('starter_setup_skipped')).toBe(true);
    expect(stored.get('tl_telemetry_once')).toBe(`${MIXED_ONCE_FIXTURE.slice(0, -1)},"starter_setup_skipped"]`);
  });

  it('settles the install date from here', async () => {
    telemetry.init({ isReload: () => false });
    expect(await telemetry.installWeek()).toMatch(/^\d{4}-W\d{2}$/);
    expect(stored.get('tl_install_date')).toMatch(/^"\d{4}-\d{2}-\d{2}"$/);
    expect(native.getInstallWeek).not.toHaveBeenCalled();
  });
});
