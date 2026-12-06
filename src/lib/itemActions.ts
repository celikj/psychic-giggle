/**
 * The Dailies and Habits tabs' edits as pure reducers (roadmap P3-02): what
 * each user action does to `tl_dailies`, `tl_habits` and `tl_emergency_pass`,
 * and which telemetry it sends. They restate `useStore.ts` action for action
 * and prop for prop, as `taskActions.ts` does for to-dos (P3-01a), so the
 * native screens of P3-02 (ports in `TaskLockKit`, held to the same cases
 * through `src/lib/__fixtures__/item-rules.json`) change nothing a user or a
 * funnel sees.
 *
 * Nothing here talks to storage or telemetry: the caller writes the list and
 * sends `events`. `firstLocking` asks the caller to send the once-per-install
 * `first_block_created` and hand the result to `noteFirstLocking`, as
 * `useStore`'s `trackFirstLocking` does.
 */

import type { Daily, Habit } from '../types';
import type { ItemSource } from '../hooks/useStore';

export interface ItemEvent {
  name: 'addDaily' | 'addHabit' | 'checkoffDaily' | 'checkoffHabit' | 'item_edited' | 'item_unchecked'
    | 'item_deleted' | 'item_delete_undone' | 'applyFreeze' | 'emergency_pass_used';
  props?: Record<string, string | boolean>;
}

export interface ItemActionResult<T> {
  /** The new list; the same array when nothing changed. */
  items: T[];
  events: ItemEvent[];
  /** Send `first_block_created` once per install (P1-14). */
  firstLocking?: { type: 'daily'; source: ItemSource; user_set: boolean };
  /** The item a delete removed, for the undo toast. */
  deleted?: T;
}

/** What a daily's form saves: everything but the id and the done days. */
export type DailyFields = Omit<Daily, 'id' | 'completedDates'>;

export type DailyAction =
  | { type: 'add'; id: string; daily: DailyFields; source: ItemSource; userSet: boolean }
  | { type: 'edit'; id: string; daily: DailyFields }
  /** The checkbox: done today, or not done again. */
  | { type: 'toggle'; id: string; today: string }
  /** A widget's "mark done" (P1-05): done today, never reopened. */
  | { type: 'complete'; id: string; today: string }
  | { type: 'delete'; id: string }
  | { type: 'undo_delete'; daily: Daily }
  /** A streak freeze stands in for `date` (the freeze planner decides the date). */
  | { type: 'apply_freeze'; id: string; date: string };

export type HabitFields = Pick<Habit, 'title' | 'emoji' | 'color' | 'targetDays'>;

export type HabitAction =
  | { type: 'add'; id: string; habit: HabitFields }
  | { type: 'edit'; id: string; habit: HabitFields }
  /** Done on `date` (today, or a day picked in the habit's history), or not done again. */
  | { type: 'toggle'; id: string; date: string }
  | { type: 'delete'; id: string }
  | { type: 'undo_delete'; habit: Habit }
  | { type: 'apply_freeze'; id: string; date: string };

const flag = (value: boolean) => (value ? 'true' : 'false');
const list = <T>(stored: readonly T[] | unknown): T[] => (Array.isArray(stored) ? (stored as T[]) : []);

export function applyDailyAction(stored: readonly Daily[] | unknown, action: DailyAction): ItemActionResult<Daily> {
  const items = list<Daily>(stored);
  const same = (): ItemActionResult<Daily> => ({ items, events: [] });
  const find = (id: string) => items.find(d => d.id === id);

  switch (action.type) {
    case 'add': {
      if (find(action.id)) return same();
      return {
        items: [...items, { ...action.daily, id: action.id, completedDates: [] }],
        events: [{ name: 'addDaily', props: { isLocking: flag(action.daily.isLocking), source: action.source } }],
        ...(action.daily.isLocking ? { firstLocking: { type: 'daily' as const, source: action.source, user_set: action.userSet } } : {}),
      };
    }
    case 'edit': {
      const before = find(action.id);
      if (!before) return same();
      return {
        items: items.map(d => (d.id === action.id ? { ...d, ...action.daily } : d)),
        events: [{ name: 'item_edited', props: { type: 'daily', is_locking: action.daily.isLocking, locking_changed: before.isLocking !== action.daily.isLocking } }],
      };
    }
    case 'toggle': {
      const before = find(action.id);
      if (!before) return same();
      const done = before.completedDates.includes(action.today);
      return {
        items: items.map(d => (d.id === action.id
          ? { ...d, completedDates: done ? d.completedDates.filter(x => x !== action.today) : [...d.completedDates, action.today] }
          : d)),
        events: [done
          ? { name: 'item_unchecked', props: { type: 'daily', is_locking: before.isLocking } }
          : { name: 'checkoffDaily', props: { isLocking: flag(before.isLocking) } }],
      };
    }
    case 'complete': {
      const before = find(action.id);
      if (!before || before.completedDates.includes(action.today)) return same();
      return {
        items: items.map(d => (d.id === action.id ? { ...d, completedDates: [...d.completedDates, action.today] } : d)),
        events: [{ name: 'checkoffDaily', props: { isLocking: flag(before.isLocking) } }],
      };
    }
    case 'delete': {
      const before = find(action.id);
      if (!before) return same();
      return {
        items: items.filter(d => d.id !== action.id),
        events: [{ name: 'item_deleted', props: { type: 'daily', is_locking: before.isLocking } }],
        deleted: before,
      };
    }
    case 'undo_delete': {
      if (find(action.daily.id)) return same();
      return {
        items: [...items, action.daily],
        events: [{ name: 'item_delete_undone', props: { type: 'daily', is_locking: action.daily.isLocking } }],
      };
    }
    case 'apply_freeze': {
      if (!find(action.id)) return same();
      return {
        items: items.map(d => (d.id === action.id ? { ...d, frozenDates: [...(d.frozenDates || []), action.date] } : d)),
        events: [{ name: 'applyFreeze', props: { type: 'daily' } }],
      };
    }
  }
}

export function applyHabitAction(stored: readonly Habit[] | unknown, action: HabitAction): ItemActionResult<Habit> {
  const items = list<Habit>(stored);
  const same = (): ItemActionResult<Habit> => ({ items, events: [] });
  const find = (id: string) => items.find(h => h.id === id);

  switch (action.type) {
    case 'add': {
      if (find(action.id)) return same();
      return {
        items: [...items, { id: action.id, title: action.habit.title, emoji: action.habit.emoji, completedDates: [], color: action.habit.color, targetDays: action.habit.targetDays }],
        events: [{ name: 'addHabit' }],
      };
    }
    case 'edit': {
      if (!find(action.id)) return same();
      return {
        items: items.map(h => (h.id === action.id ? { ...h, ...action.habit } : h)),
        events: [{ name: 'item_edited', props: { type: 'habit', is_locking: false, locking_changed: false } }],
      };
    }
    case 'toggle': {
      const before = find(action.id);
      if (!before) return same();
      const done = before.completedDates.includes(action.date);
      return {
        items: items.map(h => (h.id === action.id
          ? { ...h, completedDates: done ? h.completedDates.filter(x => x !== action.date) : [...h.completedDates, action.date] }
          : h)),
        events: [done ? { name: 'item_unchecked', props: { type: 'habit', is_locking: false } } : { name: 'checkoffHabit' }],
      };
    }
    case 'delete': {
      const before = find(action.id);
      if (!before) return same();
      return {
        items: items.filter(h => h.id !== action.id),
        events: [{ name: 'item_deleted', props: { type: 'habit', is_locking: false } }],
        deleted: before,
      };
    }
    case 'undo_delete': {
      if (find(action.habit.id)) return same();
      return {
        items: [...items, action.habit],
        events: [{ name: 'item_delete_undone', props: { type: 'habit', is_locking: false } }],
      };
    }
    case 'apply_freeze': {
      if (!find(action.id)) return same();
      return {
        items: items.map(h => (h.id === action.id ? { ...h, frozenDates: [...(h.frozenDates || []), action.date] } : h)),
        events: [{ name: 'applyFreeze', props: { type: 'habit' } }],
      };
    }
  }
}

/** `tl_emergency_pass`: the day it was used and when it ends (epoch ms). */
export interface EmergencyPassRecord {
  date: string;
  expiresAt: number;
}

/**
 * Starting the emergency pass: once per day, no exceptions (useStore's
 * `startEmergencyPass`). `minutes` is EMERGENCY_PASS_MINUTES.
 */
export function startEmergencyPass(i: { pass: EmergencyPassRecord | null; today: string; now: number; minutes: number; strictEnabled: boolean }):
  { pass: EmergencyPassRecord | null; events: ItemEvent[] } {
  if (i.pass?.date === i.today) return { pass: i.pass, events: [] };
  return {
    pass: { date: i.today, expiresAt: i.now + i.minutes * 60_000 },
    events: [{ name: 'emergency_pass_used', props: { strict_mode: i.strictEnabled } }],
  };
}
