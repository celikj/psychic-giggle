/**
 * useStore's telemetry rule (P1-11): events are decided from the state the
 * user acted on and tracked once, never inside a state updater. React may
 * run an updater twice (StrictMode, or rebasing queued updates), which used
 * to send completeTask, checkoffDaily, checkoffHabit and applyFreeze twice.
 *
 * The unit suite has no DOM renderer, so this runs the real hook on a
 * minimal stand-in for React's hooks: state lives in slots, setters queue
 * their updates, and `act` applies each functional update the way
 * StrictMode does (called twice, first result discarded). Effects don't
 * run here; nothing below depends on them.
 *
 * The same stand-in runs the hook as on iOS, where native code writes
 * `tl_tasks` (P3-01b): the task actions then hand their `TaskAction` over
 * (src/lib/taskWriter.ts, mocked here) and do nothing else.
 */
import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest';

const h = vi.hoisted(() => ({
  slots: [] as unknown[],
  i: 0,
  queue: [] as (() => void)[],
  inUpdater: false,
  events: [] as { event: string; props?: Record<string, unknown>; inUpdater: boolean }[],
  // Whether this build is iOS, where native writes tl_tasks, and what was handed over.
  native: { on: false, forward: vi.fn() },
}));

vi.mock('react', () => ({
  useState: (init: unknown) => {
    const i = h.i++;
    if (!(i in h.slots)) h.slots[i] = typeof init === 'function' ? (init as () => unknown)() : init;
    const set = (u: unknown) => {
      h.queue.push(() => {
        if (typeof u !== 'function') {
          h.slots[i] = u;
          return;
        }
        const updater = u as (prev: unknown) => unknown;
        h.inUpdater = true;
        try {
          updater(h.slots[i]); // StrictMode's extra call; its result is dropped
          h.slots[i] = updater(h.slots[i]);
        } finally {
          h.inUpdater = false;
        }
      });
    };
    return [h.slots[i], set];
  },
  useRef: (init: unknown) => {
    const i = h.i++;
    if (!(i in h.slots)) h.slots[i] = { current: init };
    return h.slots[i];
  },
  useCallback: (fn: unknown) => fn,
  useMemo: (fn: () => unknown) => fn(),
  useEffect: () => {},
}));

vi.mock('../lib/telemetry', () => {
  const record = (event: string, props?: Record<string, unknown>) => {
    h.events.push({ event, props, inUpdater: h.inUpdater });
  };
  return { telemetry: { track: record, trackOnce: record } };
});

vi.mock('@capacitor/preferences', () => ({
  Preferences: { get: async () => ({ value: null }), set: async () => {} },
}));
vi.mock('../lib/backup', () => ({ autoBackupToDocuments: async () => false }));
vi.mock('../lib/taskWriter', () => ({
  get tasksWrittenNatively() { return h.native.on; },
  // As the real one decides: on iOS the action is handed over and the caller stops; elsewhere nothing is forwarded.
  forwardTaskAction: (action: unknown) => h.native.on && h.native.forward(action),
}));

import { useStore, type Store } from './useStore';
import type { TaskAction } from '../lib/taskActions';

function render(): Store {
  h.i = 0;
  return useStore();
}

/** Runs an action on the current render, applies its queued updates, re-renders. */
function act(action: (s: Store) => void): Store {
  action(render());
  while (h.queue.length) h.queue.shift()!();
  return render();
}

const events = () => h.events.map(e => [e.event, e.props]);

beforeEach(() => {
  h.slots = [];
  h.queue = [];
  h.events = [];
  h.inUpdater = false;
  h.native.on = false;
  h.native.forward.mockReset();
});

describe('useStore telemetry', () => {
  it('tracks to-do events once each, outside updaters', () => {
    let s = act(st => st.addTask('Send the invoice', 'medium', true));
    const id = s.tasks[0].id;
    s = act(st => st.toggleTask(id));
    expect(s.tasks[0].completed).toBe(true);
    s = act(st => st.toggleTask(id));
    expect(s.tasks[0].completed).toBe(false);
    s = act(st => st.editTask(id, { title: 'Send it', priority: 'high', isLocking: false }));
    s = act(st => st.deleteTask(id));
    expect(s.tasks).toHaveLength(0);
    expect(s.pendingDeletes).toHaveLength(1); // not one per updater run
    s = act(st => st.undoDelete(st.pendingDeletes[0].item));
    expect(s.tasks).toHaveLength(1);

    expect(events()).toEqual([
      ['addTask', { isLocking: 'true', source: 'form' }],
      ['first_block_created', { type: 'task', source: 'form', user_set: true }],
      ['completeTask', { isLocking: 'true' }],
      ['item_unchecked', { type: 'task', is_locking: true }],
      ['item_edited', { type: 'task', is_locking: false, locking_changed: true }],
      ['item_deleted', { type: 'task', is_locking: false }],
      ['item_delete_undone', { type: 'task', is_locking: false }],
    ]);
    expect(h.events.every(e => !e.inUpdater)).toBe(true);
  });

  it('tracks daily and habit events once each, outside updaters', () => {
    let s = act(st => st.addDaily(
      { title: 'Brush teeth', emoji: '🪥', targetDays: [0, 1, 2, 3, 4, 5, 6], time: '21:30', isLocking: true },
      { source: 'builder', userSet: false },
    ));
    const dailyId = s.dailies[0].id;
    s = act(st => st.toggleDaily(dailyId));
    expect(s.dailies[0].completedDates).toEqual([s.today]);
    s = act(st => st.toggleDaily(dailyId));
    expect(s.dailies[0].completedDates).toEqual([]);
    s = act(st => st.applyFreeze('daily', dailyId, '2026-12-01'));
    expect(s.dailies[0].frozenDates).toEqual(['2026-12-01']); // not frozen twice
    s = act(st => st.editDaily(dailyId, { title: 'Brush', emoji: '🪥', targetDays: [1], isLocking: true }));
    s = act(st => st.deleteDaily(dailyId));

    s = act(st => st.addHabit('Read', '📖', '#fff', [1, 2]));
    const habitId = s.habits[0].id;
    s = act(st => st.toggleHabit(habitId));
    s = act(st => st.toggleHabit(habitId));
    s = act(st => st.applyFreeze('habit', habitId, '2026-12-01'));
    s = act(st => st.editHabit(habitId, { title: 'Read more', emoji: '📖', color: '#fff', targetDays: [1] }));
    s = act(st => st.deleteHabit(habitId));

    expect(events()).toEqual([
      ['addDaily', { isLocking: 'true', source: 'builder' }],
      ['first_block_created', { type: 'daily', source: 'builder', user_set: false }],
      ['checkoffDaily', { isLocking: 'true' }],
      ['item_unchecked', { type: 'daily', is_locking: true }],
      ['applyFreeze', { type: 'daily' }],
      ['item_edited', { type: 'daily', is_locking: true, locking_changed: false }],
      ['item_deleted', { type: 'daily', is_locking: true }],
      ['addHabit', undefined],
      ['checkoffHabit', undefined],
      ['item_unchecked', { type: 'habit', is_locking: false }],
      ['applyFreeze', { type: 'habit' }],
      ['item_edited', { type: 'habit', is_locking: false, locking_changed: false }],
      ['item_deleted', { type: 'habit', is_locking: false }],
    ]);
    expect(h.events.every(e => !e.inUpdater)).toBe(true);
  });

  it('completeTask and completeDaily only ever set done, and record the completion once (P1-05 widget taps)', () => {
    let s = act(st => st.addTask('Send the invoice', 'medium', true));
    const taskId = s.tasks[0].id;
    s = act(st => st.addDaily({ title: 'Stretch', emoji: '', targetDays: [0, 1, 2, 3, 4, 5, 6], isLocking: true }));
    const dailyId = s.dailies[0].id;
    h.events = [];

    s = act(st => st.completeTask(taskId));
    expect(s.tasks[0].completed).toBe(true);
    s = act(st => st.completeTask(taskId)); // a second tap: still done
    expect(s.tasks[0].completed).toBe(true);

    s = act(st => st.completeDaily(dailyId));
    expect(s.dailies[0].completedDates).toEqual([s.today]);
    s = act(st => st.completeDaily(dailyId));
    expect(s.dailies[0].completedDates).toEqual([s.today]);

    // Two completions queued before a re-render: the second can't flip it back.
    s = act(st => st.toggleTask(taskId));
    s = act(st => st.toggleDaily(dailyId));
    expect(s.tasks[0].completed).toBe(false);
    h.events = [];
    s = act(st => { st.completeTask(taskId); st.completeTask(taskId); st.completeDaily(dailyId); st.completeDaily(dailyId); });
    expect(s.tasks[0].completed).toBe(true);
    expect(s.dailies[0].completedDates).toEqual([s.today]);
    expect(h.events.every(e => !e.inUpdater)).toBe(true);
    expect(events().filter(([e]) => e === 'item_unchecked')).toEqual([]);

    h.events = [];
    act(st => st.completeTask('missing'));
    act(st => st.completeDaily('missing'));
    expect(h.events).toEqual([]);
  });

  it('sends nothing for an action on an item that no longer exists', () => {
    act(st => st.toggleTask('missing'));
    act(st => st.deleteDaily('missing'));
    act(st => st.applyFreeze('habit', 'missing', '2026-12-01'));
    act(st => st.toggleSchedule('missing'));
    expect(h.events).toEqual([]);
  });

  it('tracks focus, scheduled block, Strict Mode and Emergency Pass changes once each', () => {
    let s = act(st => { st.startFocus(25); });
    expect(s.focusSession?.completed).toBe(false);
    s = act(st => st.cancelFocus());
    expect(s.focusSession?.completed).toBe(true);
    s = act(st => st.cancelFocus()); // already over: no second end

    s = act(st => st.addSchedule({ id: 'b1', label: 'Work', startTime: '09:00', endTime: '17:00', days: [1, 2, 3, 4, 5], enabled: true }));
    s = act(st => st.toggleSchedule('b1'));
    s = act(st => st.toggleSchedule('b1'));
    s = act(st => st.deleteSchedule('b1'));

    s = act(st => st.setStrictEnabled(true));
    s = act(st => st.setStrictEnabled(true)); // no change, no event
    s = act(st => st.setStrictEnabled(false));

    s = act(st => st.startEmergencyPass());
    s = act(st => st.startEmergencyPass()); // once per day
    expect(s.emergencyUsedToday).toBe(true);

    const [started, ended, ...rest] = events();
    expect(started).toEqual(['focus_started', { duration_min: '25' }]);
    expect(ended[0]).toBe('focus_ended');
    expect(ended[1]).toMatchObject({ reason: 'cancelled', duration_min: '25', elapsed: '<10s' });
    expect(rest).toEqual([
      ['scheduled_block_changed', { action: 'added', blocks: '1' }],
      ['scheduled_block_changed', { action: 'disabled', blocks: '1' }],
      ['scheduled_block_changed', { action: 'enabled', blocks: '1' }],
      ['scheduled_block_changed', { action: 'deleted', blocks: '0' }],
      ['strict_mode_changed', { enabled: true }],
      ['strict_mode_changed', { enabled: false }],
      ['emergency_pass_used', { strict_mode: false }],
    ]);
    expect(h.events.every(e => !e.inUpdater)).toBe(true);
  });

  it('reports a focus start that native refused as start_failed', () => {
    act(st => { st.startFocus(50); });
    act(st => st.cancelFocus('start_failed'));
    expect(events()[1][0]).toBe('focus_ended');
    expect(events()[1][1]).toMatchObject({ reason: 'start_failed', duration_min: '50' });
  });

  it('never puts typed text into an event', () => {
    act(st => st.addTask('my secret task', 'low', false));
    act(st => st.addHabit('my secret habit', '🤫', '#000', [1]));
    act(st => st.addDaily({ title: 'my secret daily', emoji: '🤫', targetDays: [1], isLocking: false }));
    expect(JSON.stringify(h.events)).not.toContain('secret');
  });

  it('reports no priority on addTask: the selector is hidden (D12), so the stored value says nothing', () => {
    act(st => st.addTask('One', 'low', false));
    act(st => st.addTask('Two', 'high', false));
    expect(events().filter(([name]) => name === 'addTask')).toEqual([
      ['addTask', { isLocking: 'false', source: 'form' }],
      ['addTask', { isLocking: 'false', source: 'form' }],
    ]);
    expect(h.native.forward).not.toHaveBeenCalled();
  });
});

/**
 * On iOS native code writes `tl_tasks` (P3-01b): each task action hands the
 * matching `TaskAction` to the `Tasks` plugin and stops. Native applies it
 * to the stored list (trimming, refusing a repeated add or an empty title,
 * keeping the stored priority) and sends the events, so this layer sends
 * none and changes no list: it sees the write through the Store change event.
 */
describe('useStore on iOS, where native writes tl_tasks (P3-01b)', () => {
  beforeEach(() => {
    h.native.on = true;
    h.native.forward.mockReset();
    h.native.forward.mockReturnValue(true);
  });

  afterEach(() => {
    h.native.on = false;
  });

  const handed = (): TaskAction[] => h.native.forward.mock.calls.map(call => call[0] as TaskAction);

  it('hands every task action over as the matching TaskAction, with the fields native applies', () => {
    let s = act(st => st.setSelectedDate('2026-12-20'));
    s = act(st => st.addTask('  Send the invoice  ', 'low', true, { source: 'chip', userSet: false, id: 'first' }));
    s = act(st => st.addTask('Buy stamps', 'medium', false));
    const [first, second] = handed();
    expect(first).toEqual({ type: 'add', id: 'first', title: '  Send the invoice  ', isLocking: true, date: '2026-12-20', source: 'chip', userSet: false });
    expect(second).toMatchObject({ type: 'add', title: 'Buy stamps', isLocking: false, date: '2026-12-20', source: 'form', userSet: true });
    expect(((second as Extract<TaskAction, { type: 'add' }>).id).length).toBeGreaterThan(0);

    s = act(st => st.editTask('first', { title: 'Send it', priority: 'high', isLocking: false }));
    s = act(st => st.toggleTask('first'));
    s = act(st => st.completeTask('first'));
    s = act(st => st.moveTaskToToday('old'));
    s = act(st => st.moveAllOverdueToToday());
    s = act(st => st.reorderTasks(['b', 'a']));
    expect(handed().slice(2)).toEqual([
      { type: 'edit', id: 'first', title: 'Send it', isLocking: false },
      { type: 'toggle', id: 'first' },
      { type: 'complete', id: 'first' },
      { type: 'move_to_today', id: 'old', today: s.today },
      { type: 'move_all_overdue', today: s.today },
      { type: 'reorder', ids: ['b', 'a'] },
    ]);
  });

  it('hands a delete over with its toast, and the undo from the to-do as last shown here', () => {
    // The list as last rendered: the tasks slot is the third useState of the hook.
    render();
    const shown = { id: 'u', title: 'Task u', completed: false, date: '2026-12-06', priority: 'high' as const, isLocking: true };
    h.slots[2] = [shown];
    let s = act(st => st.deleteTask('u'));
    expect(s.pendingDeletes).toEqual([{ type: 'task', item: shown }]);
    s = act(st => st.undoDelete(s.pendingDeletes[0].item));
    expect(s.pendingDeletes).toEqual([]);
    expect(handed()).toEqual([{ type: 'delete', id: 'u' }, { type: 'undo_delete', task: shown }]);
  });

  it('does not judge on this render\'s copy: an action on a to-do this layer has not heard of yet is still handed over', () => {
    act(st => st.toggleTask('not-shown-yet'));
    act(st => st.completeTask('not-shown-yet'));
    act(st => st.deleteTask('not-shown-yet'));
    expect(handed()).toEqual([
      { type: 'toggle', id: 'not-shown-yet' },
      { type: 'complete', id: 'not-shown-yet' },
      { type: 'delete', id: 'not-shown-yet' },
    ]);
    expect(render().pendingDeletes).toEqual([]);
  });

  it('sends no event, first_block_created included, and changes no list: native sends the events of what it applied', () => {
    let s = act(st => st.addTask('Send the invoice', 'medium', true));
    s = act(st => st.toggleTask('x'));
    s = act(st => st.completeTask('x'));
    s = act(st => st.editTask('x', { title: 'Send it', priority: 'medium', isLocking: false }));
    s = act(st => st.deleteTask('x'));
    s = act(st => st.moveAllOverdueToToday());
    s = act(st => st.reorderTasks(['x']));
    expect(handed()).toHaveLength(7);
    expect(events()).toEqual([]);
    expect(s.tasks).toEqual([]);
  });
});
