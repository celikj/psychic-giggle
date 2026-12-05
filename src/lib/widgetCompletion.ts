import type { Task, Daily } from '../types';
import { toLocalDateStr } from './date';

/**
 * "Mark done" taps from the widgets (roadmap P1-05). A widget never completes
 * an item itself: its button's intent queues the tap in the App Group
 * (ios/App/Shared/WidgetMarkDone.swift) and opens the app, and the web layer
 * decides here what to do with it, through the same store actions as a tap in
 * the app. So an item keeps one writer, its completion is recorded like any
 * other, the shield is lifted by the usual sync, and an item that needs a
 * barcode scan can't be checked off without one.
 *
 * Pure: the hook (src/hooks/useWidgetCompletion.ts) does the talking.
 */

export interface WidgetCompletion {
  /** The shield snapshot's item id: a to-do's or a daily's. */
  itemId: string;
  /** Epoch ms when the button was tapped. */
  at: number;
}

export type WidgetCompletionPlan =
  | { action: 'complete_task'; itemId: string }
  | { action: 'complete_daily'; itemId: string }
  /** The daily needs a barcode scan: open the scanner, never check it off. */
  | { action: 'scan_daily'; itemId: string }
  | {
      action: 'ignore';
      /**
       * `not_offered`: the item exists but the widget never shows a button
       * for it (not a locking item, or a daily not due today). The intent can
       * also be run with any id, so this is checked here, not trusted.
       */
      reason: 'expired' | 'unknown_item' | 'already_done' | 'not_offered';
      /** The item's kind when it was found, for the event only. */
      itemType: 'task' | 'daily' | 'unknown';
    };

/**
 * A tap older than this is dropped. The intent opens the app, which applies
 * the tap within seconds; minutes later the user may have meant something
 * else, and the widget shows the truth again anyway.
 */
export const WIDGET_COMPLETION_MAX_AGE_MS = 2 * 60_000;

/** Upper bound for an id read back from native, so a corrupt queue can't feed in a huge string. */
const ITEM_ID_MAX_LENGTH = 200;

export interface WidgetCompletionState {
  tasks: Task[];
  dailies: Daily[];
  /** Local YYYY-MM-DD, as the store counts "done" for a daily. */
  today: string;
}

/**
 * What one queued tap means for the app's state at `now`.
 *
 * - A tap is only applied while it is fresh and from today: a tap at 23:59
 *   must not check off the new day's routine.
 * - The item must still be open. The widget can be a moment behind the app;
 *   the store's complete actions never reopen an item, but a tap for a done
 *   item is still reported as `already_done`.
 * - Only an item the widget offers a button for: a locking to-do dated today
 *   or a locking daily due today (the shield snapshot's items,
 *   src/lib/shieldSnapshot.ts). Anything else is dropped as `not_offered`.
 * - A daily with a barcode is never completed from here; the plan says to
 *   open the scanner for it.
 */
export function planWidgetCompletion(
  completion: WidgetCompletion,
  state: WidgetCompletionState,
  now: number = Date.now(),
): WidgetCompletionPlan {
  if (!Number.isFinite(completion.at) || Math.abs(now - completion.at) > WIDGET_COMPLETION_MAX_AGE_MS) {
    return { action: 'ignore', reason: 'expired', itemType: 'unknown' };
  }
  if (toLocalDateStr(new Date(completion.at)) !== state.today) {
    return { action: 'ignore', reason: 'expired', itemType: 'unknown' };
  }

  const { itemId } = completion;
  const task = state.tasks.find(t => t.id === itemId);
  if (task) {
    if (task.completed || task.date !== state.today) {
      return task.completed
        ? { action: 'ignore', reason: 'already_done', itemType: 'task' }
        : { action: 'ignore', reason: 'unknown_item', itemType: 'task' };
    }
    if (!task.isLocking) return { action: 'ignore', reason: 'not_offered', itemType: 'task' };
    return { action: 'complete_task', itemId };
  }

  const daily = state.dailies.find(d => d.id === itemId);
  if (!daily) return { action: 'ignore', reason: 'unknown_item', itemType: 'unknown' };
  if (daily.completedDates.includes(state.today)) {
    return { action: 'ignore', reason: 'already_done', itemType: 'daily' };
  }
  // The tap is from today (checked above), so its weekday is today's.
  const weekday = new Date(completion.at).getDay();
  if (!daily.isLocking || !Array.isArray(daily.targetDays) || !daily.targetDays.includes(weekday)) {
    return { action: 'ignore', reason: 'not_offered', itemType: 'daily' };
  }
  return daily.barcode ? { action: 'scan_daily', itemId } : { action: 'complete_daily', itemId };
}

/** True when the plan changes something the user will see (the plan is then one of the three actions). */
export function appliesAnything(plan: WidgetCompletionPlan): plan is Exclude<WidgetCompletionPlan, { action: 'ignore' }> {
  return plan.action !== 'ignore';
}

/**
 * Reads what ScreenTime.takePendingCompletions() returns. Anything that isn't
 * a well-formed tap is left out: the queue is shared storage, so it is read
 * as carefully as any other stored value.
 */
export function parseWidgetCompletions(raw: unknown): WidgetCompletion[] {
  if (!raw || typeof raw !== 'object') return [];
  const items = (raw as { items?: unknown }).items;
  if (!Array.isArray(items)) return [];
  const out: WidgetCompletion[] = [];
  for (const entry of items) {
    if (!entry || typeof entry !== 'object') continue;
    const { itemId, at } = entry as { itemId?: unknown; at?: unknown };
    if (typeof itemId !== 'string' || itemId.length === 0 || itemId.length > ITEM_ID_MAX_LENGTH) continue;
    if (typeof at !== 'number' || !Number.isFinite(at)) continue;
    out.push({ itemId, at });
  }
  return out;
}

/**
 * Several taps can queue before the app runs (a widget that was a moment
 * behind, tapped twice). One item is completed once, by its newest tap.
 */
export function newestPerItem(completions: readonly WidgetCompletion[]): WidgetCompletion[] {
  const byItem = new Map<string, WidgetCompletion>();
  for (const c of completions) {
    const seen = byItem.get(c.itemId);
    if (!seen || c.at >= seen.at) byItem.set(c.itemId, c);
  }
  return [...byItem.values()];
}

/** Props of the `widget_mark_done` event: what kind of item, and what became of the tap. No id, no title. */
export function widgetCompletionEventProps(plan: WidgetCompletionPlan): Record<string, string> {
  if (plan.action === 'complete_task') return { item_type: 'task', outcome: 'completed' };
  if (plan.action === 'complete_daily') return { item_type: 'daily', outcome: 'completed' };
  if (plan.action === 'scan_daily') return { item_type: 'daily', outcome: 'open_scanner' };
  return { item_type: plan.itemType, outcome: `dropped_${plan.reason}` };
}
