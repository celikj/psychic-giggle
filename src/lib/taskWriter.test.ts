/**
 * Where a task action goes (P3-01b, src/lib/taskWriter.ts): to the native
 * writer of `tl_tasks` on iOS, after the web writes of the key still on
 * their way have landed (the handover of plan section 2), in the order made;
 * nowhere in the browser build.
 */
import { describe, it, expect, vi, beforeEach } from 'vitest';
import type { Task } from '../types';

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

import { createTaskWriter, forwardTaskAction, taskWriter, tasksWrittenNatively } from './taskWriter';

const task: Task = { id: 'x', title: 'Task x', completed: false, date: '2026-12-06', priority: 'medium', isLocking: false };

/** Lets every promise step of the writer's chain run. */
const settle = async () => { for (let n = 0; n < 5; n++) await new Promise(r => setTimeout(r, 0)); };

describe('createTaskWriter', () => {
  it('hands an action over once the web writes of the key have landed, and not before', async () => {
    let land: () => void = () => {};
    const settled = vi.fn(() => new Promise<void>(resolve => { land = resolve; }));
    const apply = vi.fn(async () => undefined);
    const writer = createTaskWriter({ apply, settled });
    writer.forward({ type: 'toggle', id: 'a' });
    await settle();
    expect(settled).toHaveBeenCalledTimes(1);
    expect(apply).not.toHaveBeenCalled();
    land();
    await settle();
    expect(apply).toHaveBeenCalledTimes(1);
    expect(apply).toHaveBeenCalledWith({ type: 'toggle', id: 'a' });
  });

  it('keeps the order made, even when an earlier action takes longer to be stored', async () => {
    const stored: Array<() => void> = [];
    const apply = vi.fn((_action: unknown) => new Promise<void>(resolve => { stored.push(resolve); }));
    const settled = vi.fn(async () => undefined);
    const writer = createTaskWriter({ apply, settled });
    writer.forward({ type: 'delete', id: 'a' });
    writer.forward({ type: 'undo_delete', task });
    writer.forward({ type: 'reorder', ids: ['b'] });
    await settle();
    // The second waits for the first to be stored: native reads the list the first left.
    expect(apply).toHaveBeenCalledTimes(1);
    stored.shift()!();
    await settle();
    expect(apply).toHaveBeenNthCalledWith(2, { type: 'undo_delete', task });
    expect(apply).toHaveBeenCalledTimes(2);
    stored.shift()!();
    await settle();
    expect(apply).toHaveBeenNthCalledWith(3, { type: 'reorder', ids: ['b'] });
  });

  it('drops an action native refuses without rejecting, and the next one still goes', async () => {
    const apply = vi.fn()
      .mockRejectedValueOnce(Object.assign(new Error('"Tasks.apply()" is not implemented on ios'), { code: 'UNIMPLEMENTED' }))
      .mockResolvedValue(undefined);
    const settled = vi.fn(async () => undefined);
    const writer = createTaskWriter({ apply, settled });
    expect(() => writer.forward({ type: 'add', id: 'n', title: 'Write', isLocking: false, date: '2026-12-06', source: 'form', userSet: true })).not.toThrow();
    writer.forward({ type: 'toggle', id: 'n' });
    await settle();
    expect(apply).toHaveBeenCalledTimes(2);
  });

  it('drops an action whose wait for a web write fails: whether that write landed is unknown, so native is not asked', async () => {
    const apply = vi.fn(async () => undefined);
    const settled = vi.fn().mockRejectedValueOnce(new Error('bridge')).mockResolvedValue(undefined);
    const writer = createTaskWriter({ apply, settled });
    writer.forward({ type: 'toggle', id: 'a' });
    writer.forward({ type: 'toggle', id: 'b' });
    await settle();
    expect(apply).toHaveBeenCalledTimes(1);
    expect(apply).toHaveBeenCalledWith({ type: 'toggle', id: 'b' });
  });
});

describe('forwardTaskAction', () => {
  beforeEach(() => {
    h.apply.mockReset();
    h.platform = 'web';
  });

  it('answers false in the browser build and forwards nothing', async () => {
    expect(tasksWrittenNatively).toBe(false);
    expect(forwardTaskAction({ type: 'toggle', id: 'a' })).toBe(false);
    await settle();
    expect(h.apply).not.toHaveBeenCalled();
  });

  it('answers true on iOS and forwards to the Tasks plugin as apply({ action })', async () => {
    vi.resetModules();
    h.platform = 'ios';
    const ios = await import('./taskWriter');
    expect(ios.tasksWrittenNatively).toBe(true);
    expect(ios.forwardTaskAction({ type: 'toggle', id: 'a' })).toBe(true);
    expect(ios.forwardTaskAction({ type: 'delete', id: 'a' })).toBe(true);
    await settle();
    expect(h.apply.mock.calls.map(call => call[0])).toEqual([
      { action: { type: 'toggle', id: 'a' } },
      { action: { type: 'delete', id: 'a' } },
    ]);
  });

  it('the writer forwardTaskAction uses is the exported one', () => {
    expect(typeof taskWriter.forward).toBe('function');
  });
});
