import { describe, it, expect } from 'vitest';
import type { Task, Daily } from '../types';
import type { FocusSession, ScheduledBlock } from './focusSessions';
import {
  activeScheduleIds, applyScheduleAction, appsPickerEvent, blockerInputs, blockingSwitchEvent, emergencyActive,
  firstSelectionEnablesBlocking, focusEndedCompletedEvent, focusEndedEarlyEvent, focusMarker, focusStartedEvent,
  mainShieldContext, pendingLockSchedules, shouldReportFocusEnd, strictModeEvent,
} from './blockerActions';
import { desiredShields, planShieldSync } from './shieldSync';

const block = (id: string, over: Partial<ScheduledBlock> = {}): ScheduledBlock =>
  ({ id, label: `Block ${id}`, startTime: '09:00', endTime: '17:00', days: [1, 2, 3, 4, 5], enabled: true, ...over });
const stored = [block('a'), block('b', { enabled: false }), block('c', { startTime: '22:00', endTime: '06:00' })];

describe('applyScheduleAction', () => {
  it('appends a block and reports the count after it', () => {
    const r = applyScheduleAction(stored, { type: 'add', block: block('n') });
    expect(r.blocks.map(b => b.id)).toEqual(['a', 'b', 'c', 'n']);
    expect(r.event).toEqual({ name: 'scheduled_block_changed', props: { action: 'added', blocks: '3+' } });
  });

  it('merges an edit and reports edited with the same count', () => {
    const r = applyScheduleAction(stored, { type: 'edit', id: 'a', updates: { label: 'Work', enabled: false } });
    expect(r.blocks[0]).toEqual({ ...stored[0], label: 'Work', enabled: false });
    expect(r.blocks[1]).toBe(stored[1]);
    expect(r.event).toEqual({ name: 'scheduled_block_changed', props: { action: 'edited', blocks: '3+' } });
  });

  it('changes nothing and sends nothing for an unknown id', () => {
    for (const action of [
      { type: 'edit', id: 'z', updates: { label: 'x' } },
      { type: 'delete', id: 'z' },
      { type: 'toggle', id: 'z' },
    ] as const) {
      const r = applyScheduleAction(stored, action);
      expect(r.blocks).toBe(stored);
      expect(r.event).toBeUndefined();
    }
  });

  it('deletes a block and reports one fewer', () => {
    const r = applyScheduleAction(stored.slice(0, 2), { type: 'delete', id: 'a' });
    expect(r.blocks.map(b => b.id)).toEqual(['b']);
    expect(r.event).toEqual({ name: 'scheduled_block_changed', props: { action: 'deleted', blocks: '1' } });
  });

  it('toggles a block and says which way, with the count unchanged', () => {
    const off = applyScheduleAction(stored, { type: 'toggle', id: 'a' });
    expect(off.blocks[0].enabled).toBe(false);
    expect(off.event).toEqual({ name: 'scheduled_block_changed', props: { action: 'disabled', blocks: '3+' } });
    const on = applyScheduleAction(stored, { type: 'toggle', id: 'b' });
    expect(on.blocks[1].enabled).toBe(true);
    expect(on.event).toEqual({ name: 'scheduled_block_changed', props: { action: 'enabled', blocks: '3+' } });
  });

  it('reads text that is not a list as empty, as the web hook does', () => {
    const r = applyScheduleAction('not a list', { type: 'add', block: block('n') });
    expect(r.blocks.map(b => b.id)).toEqual(['n']);
  });
});

describe('the switch and Strict Mode', () => {
  it('reports Strict Mode only when it changes', () => {
    expect(strictModeEvent(false, false)).toBeNull();
    expect(strictModeEvent(true, true)).toBeNull();
    expect(strictModeEvent(false, true)).toEqual({ name: 'strict_mode_changed', props: { enabled: true } });
    expect(strictModeEvent(true, false)).toEqual({ name: 'strict_mode_changed', props: { enabled: false } });
  });

  it('reports a blocking switch only when the caller says where it came from', () => {
    expect(blockingSwitchEvent(true)).toBeNull();
    expect(blockingSwitchEvent(false)).toBeNull();
    expect(blockingSwitchEvent(true, 'auto')).toEqual({ name: 'blocking_enabled', props: { source: 'auto' } });
    expect(blockingSwitchEvent(false, 'toggle')).toEqual({ name: 'blocking_disabled', props: { source: 'toggle' } });
  });

  it('turns blocking on by itself only for a first selection of task-lock apps while it is off', () => {
    const on = { count: 3, hadSelection: false, enabled: false, type: 'tasks' as const };
    expect(firstSelectionEnablesBlocking(on)).toBe(true);
    expect(firstSelectionEnablesBlocking({ ...on, count: 0 })).toBe(false);
    expect(firstSelectionEnablesBlocking({ ...on, hadSelection: true })).toBe(false);
    expect(firstSelectionEnablesBlocking({ ...on, enabled: true })).toBe(false);
    expect(firstSelectionEnablesBlocking({ ...on, type: 'focus' })).toBe(false);
  });

  it('reports the picker: a selection with its count, or a dismissal', () => {
    expect(appsPickerEvent(4, 'blocker', 'tasks')).toEqual({ name: 'screen_time_apps_selected', props: { source: 'blocker', type: 'tasks', count: 4 } });
    expect(appsPickerEvent(0, 'focus', 'focus')).toEqual({ name: 'screen_time_apps_picker_dismissed', props: { source: 'focus', type: 'focus' } });
  });
});

const session = (over: Partial<FocusSession> = {}): FocusSession =>
  ({ id: 'f1', duration: 25, startedAt: '2026-12-07T10:00:00.000Z', endsAt: '2026-12-07T10:25:00.000Z', completed: false, ...over });
const started = Date.parse('2026-12-07T10:00:00.000Z');

describe('focus sessions', () => {
  it('reports a start with the preset as a label, and try_now only for the first run', () => {
    expect(focusStartedEvent(25)).toEqual({ name: 'focus_started', props: { duration_min: '25' } });
    expect(focusStartedEvent(30, 'try_now')).toEqual({ name: 'focus_started', props: { duration_min: '30', source: 'try_now' } });
  });

  it('reports an early end with the time in foreground as a bucket; nothing for a session already over', () => {
    expect(focusEndedEarlyEvent(session(), 'cancelled', started + 3 * 60_000)).toEqual({
      name: 'focus_ended', props: { reason: 'cancelled', duration_min: '25', elapsed: '2-5m' },
    });
    expect(focusEndedEarlyEvent(session(), 'start_failed', started + 1000)).toEqual({
      name: 'focus_ended', props: { reason: 'start_failed', duration_min: '25', elapsed: '<10s' },
    });
    expect(focusEndedEarlyEvent(session({ completed: true }), 'cancelled', started + 1000)).toBeNull();
  });

  it('reports a completed session without elapsed', () => {
    expect(focusEndedCompletedEvent(session())).toEqual({ name: 'focus_ended', props: { reason: 'completed', duration_min: '25' } });
  });

  it('reports a full-length end once, only for a session this build started', () => {
    expect(shouldReportFocusEnd(focusMarker('f1', false), session())).toBe(true);
    expect(shouldReportFocusEnd(focusMarker('f1', true), session())).toBe(false);
    expect(shouldReportFocusEnd(focusMarker('other', false), session())).toBe(false);
    expect(shouldReportFocusEnd(null, session())).toBe(false);
    expect(shouldReportFocusEnd(focusMarker('f1', false), session({ completed: true }))).toBe(false);
    expect(shouldReportFocusEnd(focusMarker('f1', false), null)).toBe(false);
  });
});

const todo = (id: string, over: Partial<Task> = {}): Task => ({ id, title: `Task ${id}`, completed: false, date: '2026-12-07', priority: 'medium', isLocking: false, ...over });
const daily = (id: string, over: Partial<Daily> = {}): Daily => ({ id, title: `Daily ${id}`, emoji: '', targetDays: [1], isLocking: true, completedDates: [], ...over });
// Monday 7 December 2026, 12:00 local.
const noon = new Date(2026, 11, 7, 12, 0, 0);
const base = {
  tasks: [todo('t', { isLocking: true })], dailies: [daily('d')], scheduledBlocks: [block('a')],
  focusSession: null, emergencyPass: null, enabled: true, today: '2026-12-07', now: noon,
};

describe('blockerInputs', () => {
  it('feeds the shield sync what App.tsx feeds it today', () => {
    expect(blockerInputs(base)).toEqual({ enabled: true, tasksPending: true, scheduleActive: true, focusActive: false, emergencyActive: false });
    expect(blockerInputs({ ...base, tasks: [todo('t', { isLocking: true, completed: true })], dailies: [daily('d', { completedDates: ['2026-12-07'] })] }).tasksPending).toBe(false);
    expect(blockerInputs({ ...base, now: new Date(2026, 11, 7, 20, 0, 0) }).scheduleActive).toBe(false);
    expect(blockerInputs({ ...base, focusSession: session({ startedAt: noon.toISOString(), endsAt: new Date(2026, 11, 7, 12, 25).toISOString() }) }).focusActive).toBe(true);
    expect(blockerInputs({ ...base, emergencyPass: { date: '2026-12-07', expiresAt: noon.getTime() + 60_000 } }).emergencyActive).toBe(true);
    expect(blockerInputs({ ...base, enabled: false }).enabled).toBe(false);
  });

  it('plans the same shields the web sync plans from them', () => {
    const inputs = blockerInputs({ ...base, tasks: [], emergencyPass: { date: '2026-12-07', expiresAt: noon.getTime() + 60_000 } });
    expect(desiredShields(inputs)).toEqual({ tasks: false, schedule: false, focus: false });
    const pass = blockerInputs({ ...base, emergencyPass: { date: '2026-12-07', expiresAt: noon.getTime() + 60_000 } });
    expect(desiredShields(pass)).toEqual({ tasks: false, schedule: false, focus: false });
    expect(planShieldSync(desiredShields(pass), { authorization: 'approved', selectionCount: 3, tasksBlocking: true, scheduleBlocking: true, focusBlocking: false }))
      .toEqual({ tasks: false, schedule: false, focus: false });
  });

  it('a pass is active until its expiry, not at it', () => {
    expect(emergencyActive({ date: '2026-12-07', expiresAt: 1000 }, 999)).toBe(true);
    expect(emergencyActive({ date: '2026-12-07', expiresAt: 1000 }, 1000)).toBe(false);
    expect(emergencyActive(null, 0)).toBe(false);
  });

  it('names the shield a plan newly applies, for first_shield_applied', () => {
    const off = { tasksBlocking: false, scheduleBlocking: false };
    expect(mainShieldContext({ tasks: true, schedule: false, focus: false }, off)).toBe('tasks');
    expect(mainShieldContext({ tasks: false, schedule: true, focus: false }, off)).toBe('schedule');
    expect(mainShieldContext({ tasks: true, schedule: true, focus: false }, off)).toBe('tasks');
    expect(mainShieldContext({ tasks: true, schedule: false, focus: false }, { tasksBlocking: true, scheduleBlocking: false })).toBeNull();
    expect(mainShieldContext({ tasks: false, schedule: false, focus: true }, off)).toBeNull();
  });
});

describe('the re-arm schedules and the active blocks', () => {
  it('collects the pending dates for the midnight and timed schedules', () => {
    const tasks = [todo('t', { isLocking: true }), todo('done', { isLocking: true, completed: true, date: '2026-12-08' }), todo('past', { isLocking: true, date: '2026-12-01' })];
    const dailies = [daily('all', { targetDays: [1, 3] }), daily('nine', { time: '09:00', targetDays: [1] }), daily('done', { time: '09:00', targetDays: [2], completedDates: ['2026-12-08'] })];
    const s = pendingLockSchedules({ tasks, dailies, today: '2026-12-07', now: noon });
    expect(s.dates).toContain('2026-12-07');
    expect(s.dates).toContain('2026-12-09');
    expect(s.dates).not.toContain('2026-12-08');
    expect(s.dates).not.toContain('2026-12-01');
    expect(s.timedDates['09:00']).toContain('2026-12-07');
    expect(s.timedDates['09:00']).not.toContain('2026-12-08');
  });

  it('marks the blocks in their window now, a cross-midnight one included', () => {
    expect(activeScheduleIds(stored, new Date(2026, 11, 7, 10, 0, 0))).toEqual(['a']);
    expect(activeScheduleIds(stored, new Date(2026, 11, 7, 23, 0, 0))).toEqual(['c']);
    expect(activeScheduleIds(stored, new Date(2026, 11, 8, 5, 0, 0))).toEqual(['c']);
    expect(activeScheduleIds(stored, new Date(2026, 11, 8, 6, 0, 0))).toEqual([]);
    expect(activeScheduleIds(stored, new Date(2026, 11, 6, 10, 0, 0))).toEqual([]);
  });
});
