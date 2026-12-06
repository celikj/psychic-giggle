import { describe, it, expect, vi, beforeEach } from 'vitest';
import type { NativeTelemetryProps } from '../native/telemetry';

/**
 * On a device the native telemetry keeps the first locking item's marker
 * (P2-08b, the `tl_first_locking` key): this module only asks it. In a
 * browser it keeps the marker itself (`firstSession.test.ts`).
 */

const stored = new Map<string, string>();
vi.mock('@capacitor/preferences', () => ({
  Preferences: {
    get: async ({ key }: { key: string }) => ({ value: stored.get(key) ?? null }),
    set: async ({ key, value }: { key: string; value: string }) => { stored.set(key, value); },
    keys: async () => ({ keys: [...stored.keys()] }),
  },
}));
vi.mock('@capacitor/core', () => ({
  Capacitor: { isNativePlatform: () => true },
  registerPlugin: () => ({ addListener: () => Promise.resolve({ remove: async () => { /* unused */ } }) }),
}));

const bridge = vi.hoisted(() => ({
  rememberFirstLocking: vi.fn<(options: unknown) => Promise<void>>(),
  firstShieldProps: vi.fn<(options: unknown) => Promise<{ props: NativeTelemetryProps }>>(),
}));
vi.mock('../native/telemetry', () => ({
  NativeTelemetry: {
    rememberFirstLocking: bridge.rememberFirstLocking,
    firstShieldProps: bridge.firstShieldProps,
  },
}));

import { firstShieldProps, noteFirstLocking, rememberFirstLocking } from './firstSession';

const settle = () => new Promise<void>(resolve => setTimeout(resolve, 0));

describe('the first locking item on a device', () => {
  beforeEach(() => {
    stored.clear();
    vi.clearAllMocks();
    bridge.rememberFirstLocking.mockResolvedValue(undefined);
    bridge.firstShieldProps.mockResolvedValue({ props: { context: 'tasks', try_now: false, user_set: true } });
  });

  it('is remembered by native, once there, and nothing is stored from here', async () => {
    await rememberFirstLocking(true);
    await rememberFirstLocking(false);
    expect(bridge.rememberFirstLocking.mock.calls.map(call => call[0])).toEqual([{ userSet: true }, { userSet: false }]);
    expect([...stored.keys()]).toEqual([]);
  });

  it('is remembered when the first_block_created milestone really fired, and only then', async () => {
    noteFirstLocking(Promise.resolve(true), true);
    noteFirstLocking(Promise.resolve(false), false);
    noteFirstLocking(Promise.reject(new Error('bridge gone')), true);
    await settle();
    await settle();
    expect(bridge.rememberFirstLocking.mock.calls.map(call => call[0])).toEqual([{ userSet: true }]);
  });

  it('lends its marker to first_shield_applied from native', async () => {
    expect(await firstShieldProps('tasks', false)).toEqual({ context: 'tasks', try_now: false, user_set: true });
    expect(bridge.firstShieldProps).toHaveBeenCalledWith({ context: 'tasks', tryNow: false });
  });

  it('leaves user_set out when native cannot answer', async () => {
    bridge.firstShieldProps.mockRejectedValue(new Error('bridge gone'));
    expect(await firstShieldProps('focus', true)).toEqual({ context: 'focus', try_now: true });
  });

  it('is still not counted either way when the install never noted it', async () => {
    bridge.firstShieldProps.mockResolvedValue({ props: { context: 'schedule', try_now: false } });
    expect(await firstShieldProps('schedule', false)).toEqual({ context: 'schedule', try_now: false });
  });
});
