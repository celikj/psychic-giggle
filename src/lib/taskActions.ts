/**
 * The Tasks tab's edits as one pure reducer (roadmap P3-01a): what each user
 * action does to `tl_tasks` and which telemetry it sends. It restates what
 * `useStore.ts` does today, action for action and prop for prop, so the
 * native Tasks screen of P3-01b (the port in `TaskLockKit`, held to the same
 * cases through a shared fixture) changes nothing a user or a funnel sees.
 *
 * Nothing here talks to storage or telemetry: the caller writes `tasks` and
 * sends `events`. `firstLocking` asks the caller to send the once-per-install
 * `first_block_created` (P1-14) through its own `trackOnce` and hand the
 * result to `noteFirstLocking`, as `useStore`'s `trackFirstLocking` does.
 */

import type { Priority, Task } from '../types';
import { computeOverdueTasks, reorderByIds } from './storeLogic';
import type { ItemSource } from '../hooks/useStore';

/** Where an added to-do came from, as `addTask`'s `source` prop reports it (`ItemSource` in useStore.ts). */
export type TaskSource = ItemSource;

/** The priority every new to-do gets: the selector is hidden (D12). */
export const NEW_TASK_PRIORITY: Priority = 'medium';

export type TaskAction =
  /** The form's Add Task, or another screen adding a to-do for the selected day. */
  | { type: 'add'; id: string; title: string; isLocking: boolean; date: string; source: TaskSource; userSet: boolean }
  /** Save Changes in the editor. The priority is kept as stored. */
  | { type: 'edit'; id: string; title: string; isLocking: boolean }
  /** The checkbox or a swipe right: done, or not done again. */
  | { type: 'toggle'; id: string }
  /** A widget's "mark done" (P1-05): done, never reopened, so a repeat changes nothing. */
  | { type: 'complete'; id: string }
  /** The delete button or a swipe left, after any confirmation. */
  | { type: 'delete'; id: string }
  /** Undo on the toast: the deleted to-do comes back, at the end of the list. */
  | { type: 'undo_delete'; task: Task }
  /** "Today" on an overdue row. */
  | { type: 'move_to_today'; id: string; today: string }
  /** "Move all to today" over the overdue section. */
  | { type: 'move_all_overdue'; today: string }
  /** A drop after dragging the grip: these ids take this relative order. */
  | { type: 'reorder'; ids: string[] };

export interface TaskEvent {
  name: 'addTask' | 'item_edited' | 'completeTask' | 'item_unchecked' | 'item_deleted' | 'item_delete_undone';
  props: Record<string, string | boolean>;
}

export interface TaskActionResult {
  /** The new `tl_tasks`; the same array when nothing changed. */
  tasks: Task[];
  events: TaskEvent[];
  /** Send `first_block_created` once per install (P1-14), as `trackFirstLocking` does. */
  firstLocking?: { type: 'task'; source: TaskSource; user_set: boolean };
  /** The to-do a delete removed, for the undo toast. */
  deleted?: Task;
}

const flag = (value: boolean) => (value ? 'true' : 'false');

/** The title as the form saves it: trimmed. Empty means "nothing to save". */
export function cleanTaskTitle(title: string): string {
  return title.trim();
}

/**
 * What Strict Mode refuses on the Tasks tab, as `TasksView.tsx` decides it:
 * while Strict Mode is active (`computeStrictState`), an open locking to-do
 * can neither be deleted nor, in the editor, have its locking flag taken
 * off. The rows of the Overdue section never ask: they are past days and do
 * not gate, so their delete has no warning and no refusal.
 */
export function strictModeRefuses(task: Task, strictActive: boolean): boolean {
  return strictActive && task.isLocking && !task.completed;
}

/**
 * Applies one action. An action naming a to-do that is not there changes
 * nothing and sends nothing, as the hook's lookups do; so does an empty
 * title. `tasks` that is not an array (a corrupt read) counts as none, as
 * the hook's `Array.isArray` guards do.
 */
export function applyTaskAction(stored: readonly Task[] | unknown, action: TaskAction): TaskActionResult {
  const tasks: Task[] = Array.isArray(stored) ? (stored as Task[]) : [];
  const same = (): TaskActionResult => ({ tasks, events: [] });
  const find = (id: string) => tasks.find(t => t.id === id);

  switch (action.type) {
    case 'add': {
      const title = cleanTaskTitle(action.title);
      if (!title || find(action.id)) return same();
      const task: Task = { id: action.id, title, completed: false, date: action.date, priority: NEW_TASK_PRIORITY, isLocking: action.isLocking };
      return {
        tasks: [...tasks, task],
        events: [{ name: 'addTask', props: { isLocking: flag(action.isLocking), source: action.source } }],
        ...(action.isLocking ? { firstLocking: { type: 'task' as const, source: action.source, user_set: action.userSet } } : {}),
      };
    }
    case 'edit': {
      const before = find(action.id);
      const title = cleanTaskTitle(action.title);
      if (!before || !title) return same();
      return {
        tasks: tasks.map(t => (t.id === action.id ? { ...t, title, isLocking: action.isLocking } : t)),
        events: [{ name: 'item_edited', props: { type: 'task', is_locking: action.isLocking, locking_changed: before.isLocking !== action.isLocking } }],
      };
    }
    case 'toggle': {
      const before = find(action.id);
      if (!before) return same();
      return {
        tasks: tasks.map(t => (t.id === action.id ? { ...t, completed: !t.completed } : t)),
        events: [before.completed
          ? { name: 'item_unchecked', props: { type: 'task', is_locking: before.isLocking } }
          : { name: 'completeTask', props: { isLocking: flag(before.isLocking) } }],
      };
    }
    case 'complete': {
      const before = find(action.id);
      if (!before || before.completed) return same();
      return {
        tasks: tasks.map(t => (t.id === action.id ? { ...t, completed: true } : t)),
        events: [{ name: 'completeTask', props: { isLocking: flag(before.isLocking) } }],
      };
    }
    case 'delete': {
      const before = find(action.id);
      if (!before) return same();
      return {
        tasks: tasks.filter(t => t.id !== action.id),
        events: [{ name: 'item_deleted', props: { type: 'task', is_locking: before.isLocking } }],
        deleted: before,
      };
    }
    case 'undo_delete': {
      // Already back (a second tap on Undo): nothing twice.
      if (find(action.task.id)) return same();
      return {
        tasks: [...tasks, action.task],
        events: [{ name: 'item_delete_undone', props: { type: 'task', is_locking: !!action.task.isLocking } }],
      };
    }
    case 'move_to_today': {
      const before = find(action.id);
      if (!before || before.date === action.today) return same();
      return { tasks: tasks.map(t => (t.id === action.id ? { ...t, date: action.today } : t)), events: [] };
    }
    case 'move_all_overdue': {
      if (computeOverdueTasks(tasks, action.today).length === 0) return same();
      return {
        tasks: tasks.map(t => (!t.completed && t.date < action.today ? { ...t, date: action.today } : t)),
        events: [],
      };
    }
    case 'reorder':
      return { tasks: reorderByIds(tasks, action.ids), events: [] };
  }
}
