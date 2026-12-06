/**
 * Where a daily, habit or emergency pass request goes (P3-02,
 * src/lib/itemWriter.ts): to the native writers on iOS, after the web writes
 * of the request's key still on their way have landed, in the order made;
 * nowhere in the browser build. The same contract as taskWriter.ts.
 */
import { describe, it, expect, vi, beforeEach } from 'vitest';
import type { Daily } from '../types';

const h = vi.hoisted(() => ({
  platform: 'web' as string,
  apply: vi.fn(),
}));

vi.mock('@capacitor/core', () => ({
  Capacitor: {
    getPlatform: () => h.platform,
    isNativePlatform: () => h.platform !== 'web',
  },
  registerPlugin: () => ({ apply: h.apply }),
}));

import { KEY_OF_REQUEST, createItemWriter, forwardItemAction, itemWriter, itemsWrittenNatively } from './itemWriter';

const daily: Daily = { id: 'x', title: 'Daily x', emoji: '📚', targetDays: [1], isLocking: false, completedDates: [] };

const settle = async () => { for (let n = 0; n < 5; n++) await new Promise(r => setTimeout(r, 0)); };

describe('createItemWriter', () => {
  it('waits for the web writes of the request\'s own key, and only then hands it over', async () => {
    let land: () => void = () => {};
    const settled = vi.fn((_key: string) => new Promise<void>(resolve => { land = resolve; }));
    const apply = vi.fn(async () => undefined);
    const writer = createItemWriter({ apply, settled });
    writer.forward({ kind: 'habit', action: { type: 'toggle', id: 'h', date: '2026-12-07' } });
    await settle();
    expect(settled).toHaveBeenCalledWith('tl_habits');
    expect(apply).not.toHaveBeenCalled();
    land();
    await settle();
    expect(apply).toHaveBeenCalledWith({ kind: 'habit', action: { type: 'toggle', id: 'h', date: '2026-12-07' } });
  });

  it('names the key each request writes', () => {
    expect(KEY_OF_REQUEST).toEqual({ daily: 'tl_dailies', habit: 'tl_habits', emergency_pass: 'tl_emergency_pass' });
  });

  it('keeps the order made across keys, even when an earlier request takes longer to be stored', async () => {
    const stored: Array<() => void> = [];
    const apply = vi.fn((_request: unknown) => new Promise<void>(resolve => { stored.push(resolve); }));
    const settled = vi.fn(async (_key: string) => undefined);
    const writer = createItemWriter({ apply, settled });
    writer.forward({ kind: 'daily', action: { type: 'delete', id: 'x' } });
    writer.forward({ kind: 'daily', action: { type: 'undo_delete', daily } });
    writer.forward({ kind: 'emergency_pass' });
    await settle();
    expect(apply).toHaveBeenCalledTimes(1);
    stored.shift()!();
    await settle();
    expect(apply).toHaveBeenNthCalledWith(2, { kind: 'daily', action: { type: 'undo_delete', daily } });
    stored.shift()!();
    await settle();
    expect(apply).toHaveBeenNthCalledWith(3, { kind: 'emergency_pass' });
    expect(settled.mock.calls.map(call => call[0])).toEqual(['tl_dailies', 'tl_dailies', 'tl_emergency_pass']);
  });

  it('drops a request native refuses without rejecting, and the next one still goes', async () => {
    const apply = vi.fn()
      .mockRejectedValueOnce(Object.assign(new Error('"Items.apply()" is not implemented on ios'), { code: 'UNIMPLEMENTED' }))
      .mockResolvedValue(undefined);
    const writer = createItemWriter({ apply, settled: async () => undefined });
    expect(() => writer.forward({ kind: 'daily', action: { type: 'toggle', id: 'a', today: '2026-12-07' } })).not.toThrow();
    writer.forward({ kind: 'daily', action: { type: 'toggle', id: 'b', today: '2026-12-07' } });
    await settle();
    expect(apply).toHaveBeenCalledTimes(2);
  });

  it('drops a request whose wait for a web write fails: whether that write landed is unknown, so native is not asked', async () => {
    const apply = vi.fn(async () => undefined);
    const settled = vi.fn().mockRejectedValueOnce(new Error('bridge')).mockResolvedValue(undefined);
    const writer = createItemWriter({ apply, settled });
    writer.forward({ kind: 'emergency_pass' });
    writer.forward({ kind: 'habit', action: { type: 'delete', id: 'h' } });
    await settle();
    expect(apply).toHaveBeenCalledTimes(1);
    expect(apply).toHaveBeenCalledWith({ kind: 'habit', action: { type: 'delete', id: 'h' } });
  });
});

describe('forwardItemAction', () => {
  beforeEach(() => {
    h.apply.mockReset();
    h.platform = 'web';
  });

  it('answers false in the browser build and forwards nothing', async () => {
    expect(itemsWrittenNatively).toBe(false);
    expect(forwardItemAction({ kind: 'emergency_pass' })).toBe(false);
    await settle();
    expect(h.apply).not.toHaveBeenCalled();
  });

  it('answers true on iOS and forwards to the Items plugin as apply(request)', async () => {
    vi.resetModules();
    h.platform = 'ios';
    const ios = await import('./itemWriter');
    expect(ios.itemsWrittenNatively).toBe(true);
    expect(ios.forwardItemAction({ kind: 'daily', action: { type: 'complete', id: 'a', today: '2026-12-07' } })).toBe(true);
    expect(ios.forwardItemAction({ kind: 'emergency_pass' })).toBe(true);
    await settle();
    expect(h.apply.mock.calls.map(call => call[0])).toEqual([
      { kind: 'daily', action: { type: 'complete', id: 'a', today: '2026-12-07' } },
      { kind: 'emergency_pass' },
    ]);
  });

  it('the writer forwardItemAction uses is the exported one', () => {
    expect(typeof itemWriter.forward).toBe('function');
  });
});
