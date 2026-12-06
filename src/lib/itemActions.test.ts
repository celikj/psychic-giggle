import { describe, it, expect } from 'vitest';
import { applyDailyAction, applyHabitAction, startEmergencyPass } from './itemActions';
import type { Daily, Habit } from '../types';

const daily = (over: Partial<Daily> = {}): Daily => ({
  id: 'd', title: 'Read', emoji: '📚', targetDays: [1, 2, 3], isLocking: true, completedDates: [], ...over,
});
const habit = (over: Partial<Habit> = {}): Habit => ({
  id: 'h', title: 'Walk', emoji: '🚶', completedDates: [], color: '#fff', targetDays: [0, 1, 2, 3, 4, 5, 6], ...over,
});
const fields = { title: 'Read', emoji: '📚', targetDays: [1], time: '09:00', isLocking: true };

describe('applyDailyAction', () => {
  it('adds with addDaily and asks for first_block_created when locking', () => {
    const r = applyDailyAction([], { type: 'add', id: 'n', daily: fields, source: 'builder', userSet: false });
    expect(r.items).toEqual([{ ...fields, id: 'n', completedDates: [] }]);
    expect(r.events).toEqual([{ name: 'addDaily', props: { isLocking: 'true', source: 'builder' } }]);
    expect(r.firstLocking).toEqual({ type: 'daily', source: 'builder', user_set: false });
    expect(applyDailyAction(r.items, { type: 'add', id: 'n', daily: fields, source: 'form', userSet: true }).events).toEqual([]);
  });

  it('edits every field but the id and the done days', () => {
    const r = applyDailyAction([daily({ completedDates: ['2026-12-01'] })], { type: 'edit', id: 'd', daily: { ...fields, isLocking: false } });
    expect(r.items[0]).toEqual({ ...fields, isLocking: false, id: 'd', completedDates: ['2026-12-01'] });
    expect(r.events).toEqual([{ name: 'item_edited', props: { type: 'daily', is_locking: false, locking_changed: true } }]);
  });

  it('toggles today, and a widget completion never reopens', () => {
    const done = applyDailyAction([daily()], { type: 'toggle', id: 'd', today: '2026-12-07' });
    expect(done.items[0].completedDates).toEqual(['2026-12-07']);
    expect(done.events).toEqual([{ name: 'checkoffDaily', props: { isLocking: 'true' } }]);
    const open = applyDailyAction(done.items, { type: 'toggle', id: 'd', today: '2026-12-07' });
    expect(open.items[0].completedDates).toEqual([]);
    expect(open.events).toEqual([{ name: 'item_unchecked', props: { type: 'daily', is_locking: true } }]);
    expect(applyDailyAction(done.items, { type: 'complete', id: 'd', today: '2026-12-07' }).events).toEqual([]);
  });

  it('deletes with an undo item, undoes once, and freezes a day', () => {
    const del = applyDailyAction([daily()], { type: 'delete', id: 'd' });
    expect(del.items).toEqual([]);
    expect(del.deleted).toEqual(daily());
    const undo = applyDailyAction(del.items, { type: 'undo_delete', daily: del.deleted! });
    expect(undo.events).toEqual([{ name: 'item_delete_undone', props: { type: 'daily', is_locking: true } }]);
    expect(applyDailyAction(undo.items, { type: 'undo_delete', daily: del.deleted! }).events).toEqual([]);
    const frozen = applyDailyAction([daily()], { type: 'apply_freeze', id: 'd', date: '2026-12-05' });
    expect(frozen.items[0].frozenDates).toEqual(['2026-12-05']);
    expect(frozen.events).toEqual([{ name: 'applyFreeze', props: { type: 'daily' } }]);
  });

  it('changes nothing for an unknown id or a corrupt list', () => {
    const items = [daily()];
    expect(applyDailyAction(items, { type: 'toggle', id: 'z', today: '2026-12-07' })).toEqual({ items, events: [] });
    expect(applyDailyAction({ broken: true }, { type: 'delete', id: 'd' })).toEqual({ items: [], events: [] });
  });
});

describe('applyHabitAction', () => {
  it('adds, edits, toggles a picked day, deletes and freezes as useStore does', () => {
    const add = applyHabitAction([], { type: 'add', id: 'h', habit: { title: 'Walk', emoji: '🚶', color: '#fff', targetDays: [0] } });
    expect(add.events).toEqual([{ name: 'addHabit' }]);
    expect(add.items[0].completedDates).toEqual([]);
    expect(applyHabitAction([habit()], { type: 'edit', id: 'h', habit: { title: 'Run', emoji: '🏃', color: '#000', targetDays: [1] } }).events)
      .toEqual([{ name: 'item_edited', props: { type: 'habit', is_locking: false, locking_changed: false } }]);
    const done = applyHabitAction([habit()], { type: 'toggle', id: 'h', date: '2026-12-03' });
    expect(done.items[0].completedDates).toEqual(['2026-12-03']);
    expect(done.events).toEqual([{ name: 'checkoffHabit' }]);
    expect(applyHabitAction(done.items, { type: 'toggle', id: 'h', date: '2026-12-03' }).events)
      .toEqual([{ name: 'item_unchecked', props: { type: 'habit', is_locking: false } }]);
    expect(applyHabitAction([habit()], { type: 'delete', id: 'h' }).events).toEqual([{ name: 'item_deleted', props: { type: 'habit', is_locking: false } }]);
    expect(applyHabitAction([habit()], { type: 'apply_freeze', id: 'h', date: '2026-12-05' }).events).toEqual([{ name: 'applyFreeze', props: { type: 'habit' } }]);
  });
});

describe('startEmergencyPass', () => {
  it('starts once per day with emergency_pass_used', () => {
    const r = startEmergencyPass({ pass: null, today: '2026-12-07', now: 1000, minutes: 5, strictEnabled: true });
    expect(r.pass).toEqual({ date: '2026-12-07', expiresAt: 1000 + 5 * 60_000 });
    expect(r.events).toEqual([{ name: 'emergency_pass_used', props: { strict_mode: true } }]);
    expect(startEmergencyPass({ pass: r.pass, today: '2026-12-07', now: 9e9, minutes: 5, strictEnabled: false })).toEqual({ pass: r.pass, events: [] });
    expect(startEmergencyPass({ pass: r.pass, today: '2026-12-08', now: 2000, minutes: 5, strictEnabled: false }).pass?.date).toBe('2026-12-08');
  });
});
