import { describe, it, expect } from 'vitest';
import { applyTaskAction, cleanTaskTitle, strictModeRefuses, NEW_TASK_PRIORITY, type TaskAction } from './taskActions';
import type { Task } from '../types';

const task = (over: Partial<Task> = {}): Task => ({
  id: 'a', title: 'Read', completed: false, date: '2026-12-06', priority: 'high', isLocking: false, ...over,
});
const add = (over: Partial<Extract<TaskAction, { type: 'add' }>> = {}): TaskAction => ({
  type: 'add', id: 'n', title: '  Write  ', isLocking: false, date: '2026-12-06', source: 'form', userSet: true, ...over,
});

describe('applyTaskAction', () => {
  it('adds a trimmed medium to-do for the given day, with addTask', () => {
    const r = applyTaskAction([task()], add());
    expect(r.tasks).toEqual([task(), { id: 'n', title: 'Write', completed: false, date: '2026-12-06', priority: NEW_TASK_PRIORITY, isLocking: false }]);
    expect(r.events).toEqual([{ name: 'addTask', props: { isLocking: 'false', source: 'form' } }]);
    expect(r.firstLocking).toBeUndefined();
  });

  it('asks for first_block_created when a locking to-do is added', () => {
    const r = applyTaskAction([], add({ isLocking: true, source: 'chip', userSet: false }));
    expect(r.events[0].props).toEqual({ isLocking: 'true', source: 'chip' });
    expect(r.firstLocking).toEqual({ type: 'task', source: 'chip', user_set: false });
  });

  it('adds nothing for an empty title or an id already there (a redelivered command)', () => {
    const tasks = [task()];
    expect(applyTaskAction(tasks, add({ title: '   ' }))).toEqual({ tasks, events: [] });
    expect(applyTaskAction(tasks, add({ id: 'a' }))).toEqual({ tasks, events: [] });
  });

  it('edits the title and locking flag, keeps the stored priority, and reports what changed', () => {
    const r = applyTaskAction([task()], { type: 'edit', id: 'a', title: ' Read more ', isLocking: true });
    expect(r.tasks).toEqual([task({ title: 'Read more', isLocking: true })]);
    expect(r.events).toEqual([{ name: 'item_edited', props: { type: 'task', is_locking: true, locking_changed: true } }]);
  });

  it('toggles: completeTask when done, item_unchecked when reopened', () => {
    const done = applyTaskAction([task({ isLocking: true })], { type: 'toggle', id: 'a' });
    expect(done.tasks[0].completed).toBe(true);
    expect(done.events).toEqual([{ name: 'completeTask', props: { isLocking: 'true' } }]);
    const reopened = applyTaskAction(done.tasks, { type: 'toggle', id: 'a' });
    expect(reopened.tasks[0].completed).toBe(false);
    expect(reopened.events).toEqual([{ name: 'item_unchecked', props: { type: 'task', is_locking: true } }]);
  });

  it('completes from a widget once: a repeat never reopens it', () => {
    const once = applyTaskAction([task()], { type: 'complete', id: 'a' });
    expect(once.tasks[0].completed).toBe(true);
    expect(once.events).toHaveLength(1);
    expect(applyTaskAction(once.tasks, { type: 'complete', id: 'a' })).toEqual({ tasks: once.tasks, events: [] });
  });

  it('deletes, hands the to-do to the undo toast, and undo brings it back once', () => {
    const del = applyTaskAction([task({ isLocking: true }), task({ id: 'b' })], { type: 'delete', id: 'a' });
    expect(del.tasks.map(t => t.id)).toEqual(['b']);
    expect(del.deleted).toEqual(task({ isLocking: true }));
    expect(del.events).toEqual([{ name: 'item_deleted', props: { type: 'task', is_locking: true } }]);
    const undo = applyTaskAction(del.tasks, { type: 'undo_delete', task: del.deleted! });
    expect(undo.tasks.map(t => t.id)).toEqual(['b', 'a']);
    expect(undo.events).toEqual([{ name: 'item_delete_undone', props: { type: 'task', is_locking: true } }]);
    expect(applyTaskAction(undo.tasks, { type: 'undo_delete', task: del.deleted! }).events).toEqual([]);
  });

  it('moves overdue to-dos to today, one or all, and leaves done ones where they are', () => {
    const tasks = [task({ id: 'a', date: '2026-12-01' }), task({ id: 'b', date: '2026-12-03', completed: true }), task({ id: 'c', date: '2026-12-02' })];
    expect(applyTaskAction(tasks, { type: 'move_to_today', id: 'a', today: '2026-12-06' }).tasks[0].date).toBe('2026-12-06');
    const all = applyTaskAction(tasks, { type: 'move_all_overdue', today: '2026-12-06' }).tasks;
    expect(all.map(t => t.date)).toEqual(['2026-12-06', '2026-12-03', '2026-12-06']);
    expect(applyTaskAction(all, { type: 'move_all_overdue', today: '2026-12-06' }).tasks).toBe(all);
  });

  it('reorders the named ids and keeps every other to-do in place', () => {
    const tasks = [task({ id: 'a' }), task({ id: 'x', date: '2026-12-07' }), task({ id: 'b' })];
    expect(applyTaskAction(tasks, { type: 'reorder', ids: ['b', 'a'] }).tasks.map(t => t.id)).toEqual(['b', 'x', 'a']);
  });

  it('reorders nothing when a named id matches two stored to-dos', () => {
    const tasks = [task({ id: 'a', title: 'first' }), task({ id: 'a', title: 'second' }), task({ id: 'b' })];
    expect(applyTaskAction(tasks, { type: 'reorder', ids: ['b', 'a'] }).tasks).toEqual(tasks);
  });

  it("trims like JavaScript's trim(): the byte order mark goes, the next-line character stays", () => {
    expect(cleanTaskTitle('\uFEFFWrite\u0085')).toBe('Write\u0085');
    expect(cleanTaskTitle('\u00A0 Read \u3000')).toBe('Read');
    // A character trim() keeps also protects the spaces before it.
    const r = applyTaskAction([task()], add({ title: '\uFEFF  Write  \u0085' }));
    expect(r.tasks[1].title).toBe('Write  \u0085');
    const e = applyTaskAction([task()], { type: 'edit', id: 'a', title: '\uFEFFRead\u0085', isLocking: false });
    expect(e.tasks[0].title).toBe('Read\u0085');
    // Only invisible characters: nothing to save.
    expect(applyTaskAction([task()], add({ title: '\uFEFF\u00A0\u3000' })).tasks).toEqual([task()]);
  });

  it('changes nothing for an unknown id, and reads a corrupt value as no to-dos', () => {
    const tasks = [task()];
    for (const action of [
      { type: 'edit', id: 'z', title: 'x', isLocking: false },
      { type: 'toggle', id: 'z' },
      { type: 'complete', id: 'z' },
      { type: 'delete', id: 'z' },
      { type: 'move_to_today', id: 'z', today: '2026-12-06' },
    ] as TaskAction[]) {
      expect(applyTaskAction(tasks, action)).toEqual({ tasks, events: [] });
    }
    expect(applyTaskAction({ broken: true }, add()).tasks).toHaveLength(1);
  });

  it('Strict Mode refuses only an open locking to-do: its delete and taking its locking flag off (TasksView.tsx)', () => {
    expect(strictModeRefuses(task({ completed: false }), true)).toBe(false); // not locking
    expect(strictModeRefuses(task({ completed: false, isLocking: true }), true)).toBe(true);
    expect(strictModeRefuses(task({ completed: true, isLocking: true }), true)).toBe(false); // done: no longer gating
    expect(strictModeRefuses(task({ completed: false, isLocking: true }), false)).toBe(false);
    // An overdue open locking to-do answers true too; the Overdue rows simply never ask.
    expect(strictModeRefuses(task({ completed: false, isLocking: true, date: '2026-12-01' }), true)).toBe(true);
  });
});
