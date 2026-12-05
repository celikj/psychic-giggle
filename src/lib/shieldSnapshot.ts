import type { Task, Daily, Habit } from '../types';
import type { FocusSession, ScheduledBlock } from './focusSessions';
import { isFocusActive } from './focusSessions';
import { toLocalDateStr } from './date';
import { computeDailyStreak, computeHabitStreak, timeToMinutes } from './storeLogic';
import type { ShieldStyle } from './shieldThemes';

/**
 * The block screen's (Screen Time shield's) view of the app, written to the
 * App Group so the ShieldConfig extension can draw context-aware copy without
 * running any app logic: why apps are locked (locking items, a focus session,
 * a scheduled block, Strict Mode), what's left, when it ends, the current
 * streak, and the Premium look.
 *
 * Written by the web layer through ScreenTimePlugin.updateShieldState, which
 * stores these exact bytes under the App Group key `tasklock.shieldState`.
 * Read by ios/App/Shared/ShieldSnapshot.swift.
 *
 * ## Format rules (versioning)
 *
 * - `v` is SHIELD_SNAPSHOT_VERSION. The app and its extensions ship in one
 *   bundle, so the only mismatch that can happen in the field is an OLDER
 *   snapshot (or none at all) read by a NEWER extension, e.g. right after an
 *   update, before the app is opened again. The Swift reader therefore treats
 *   every field as optional and must keep reading every older version.
 * - Adding a field is backward compatible: keep `v`, add it as optional in
 *   Swift, update the fixture in __fixtures__/.
 * - Renaming, retyping or changing the meaning of a field is not: bump `v`
 *   and teach the Swift reader to read both.
 * - shieldSnapshot.test.ts pins the format with a golden fixture and checks
 *   the Swift field names against it.
 *
 * Privacy: this stays on the device (App Group storage). Titles are the
 * user's own text and must never be copied into telemetry.
 */

export const SHIELD_SNAPSHOT_VERSION = 1;

/** Today plus the next 7 days, so the shield stays right for a week without the app being opened. */
export const SHIELD_AGENDA_DAYS = 8;

/**
 * Streaks are only written for today and tomorrow. Past that the app can't
 * know (auto-freezes are applied when it next opens), and a wrong streak is
 * worse than none.
 */
export const SHIELD_STREAK_DAYS = 2;

/** Per item; the shield only ever shows one title, on a single line. */
export const SHIELD_TITLE_MAX = 60;
/** Per scheduled block label. */
export const SHIELD_LABEL_MAX = 40;
/** Per day, to keep the snapshot small; counts above this are capped. */
export const SHIELD_ITEMS_MAX = 30;

export interface ShieldAgendaItem {
  /** What the user sees as the next item; dailies get their emoji in front. */
  title: string;
  /** "HH:MM" for a timed locking daily: it only locks from then on. Absent: locks all day. */
  from?: string;
  /**
   * The to-do's or daily's id (P1-05): the widget's "mark done" button hands
   * it back to the app, which looks the item up by it. Never sent anywhere.
   */
  id?: string;
  /** True for a daily that needs a barcode scan: the widget opens the app instead of completing it. */
  proof?: boolean;
}

export interface ShieldDay {
  /** Locking items still open that day, in the order the shield should name them. */
  items: ShieldAgendaItem[];
  /** Best current streak across dailies and habits as of that day (only when > 0). */
  streak?: number;
}

export interface ShieldSchedule {
  label: string;
  /** "HH:MM" */
  start: string;
  /** "HH:MM"; at or before `start` means it ends the next day. */
  end: string;
  /** Weekdays the block starts on, 0 = Sunday. */
  days: number[];
}

export interface ShieldSnapshot {
  v: number;
  /** When the app wrote this (ISO 8601). Diagnostic only. */
  writtenAt: string;
  /** Keyed by local YYYY-MM-DD. Days with nothing to say are left out. */
  days: Record<string, ShieldDay>;
  /** Epoch milliseconds the running focus session ends, or null. */
  focusEndsAt: number | null;
  /** Enabled scheduled blocks. */
  schedules: ShieldSchedule[];
  /** Strict Mode switched on (it only bites while locking items are open). */
  strict: boolean;
  /** Premium look (D4), already gated: null means the default shield. */
  style: ShieldStyle | null;
}

export interface ShieldSnapshotInput {
  tasks: Task[];
  dailies: Daily[];
  habits: Habit[];
  focusSession: FocusSession | null;
  scheduledBlocks: ScheduledBlock[];
  strictEnabled: boolean;
  /** From effectiveShieldStyle(), so free users always get null. */
  style: ShieldStyle | null;
  now?: Date;
}

function clip(text: string, max: number): string {
  const oneLine = text.replace(/\s+/g, ' ').trim();
  const chars = Array.from(oneLine);
  return chars.length <= max ? oneLine : `${chars.slice(0, max - 1).join('').trimEnd()}…`;
}

const HHMM = /^([01]\d|2[0-3]):[0-5]\d$/;

/** Highest current streak across all dailies and habits, as "Best streak" in Settings counts it. */
export function bestCurrentStreak(dailies: Daily[], habits: Habit[], now: Date = new Date()): number {
  return Math.max(
    0,
    ...dailies.map(d => computeDailyStreak(d, now)),
    ...habits.map(h => computeHabitStreak(h, now)),
  );
}

/**
 * The open locking items on one date: to-dos dated that day, then dailies due
 * that weekday and not checked off, all-day ones first, then by start time.
 * Mirrors computeLockState, which decides what actually locks.
 */
export function shieldItemsForDate(tasks: Task[], dailies: Daily[], date: Date): ShieldAgendaItem[] {
  const ds = toLocalDateStr(date);
  const weekday = date.getDay();
  const fromTasks: ShieldAgendaItem[] = tasks
    .filter(t => t.isLocking && !t.completed && t.date === ds)
    .map(t => ({ id: t.id, title: clip(t.title, SHIELD_TITLE_MAX) }));
  const fromDailies = dailies
    .filter(d => d.isLocking && d.targetDays.includes(weekday) && !d.completedDates.includes(ds))
    .map(d => {
      const title = clip(d.emoji ? `${d.emoji} ${d.title}` : d.title, SHIELD_TITLE_MAX);
      const base = { id: d.id, title };
      const timed = d.time && HHMM.test(d.time) ? { from: d.time } : {};
      return d.barcode ? { ...base, ...timed, proof: true } : { ...base, ...timed };
    })
    // Stable: untimed dailies keep their order, ahead of timed ones.
    .sort((a, b) => (a.from ? timeToMinutes(a.from) : -1) - (b.from ? timeToMinutes(b.from) : -1));
  return [...fromTasks, ...fromDailies].slice(0, SHIELD_ITEMS_MAX);
}

export function buildShieldSnapshot(input: ShieldSnapshotInput): ShieldSnapshot {
  const now = input.now ?? new Date();

  const days: Record<string, ShieldDay> = {};
  for (let i = 0; i < SHIELD_AGENDA_DAYS; i++) {
    // Noon, so a DST change can never land the date on the wrong day.
    const date = new Date(now.getFullYear(), now.getMonth(), now.getDate() + i, 12);
    const items = shieldItemsForDate(input.tasks, input.dailies, date);
    const streak = i < SHIELD_STREAK_DAYS ? bestCurrentStreak(input.dailies, input.habits, date) : 0;
    if (items.length === 0 && streak === 0) continue;
    days[toLocalDateStr(date)] = streak > 0 ? { items, streak } : { items };
  }

  const focusEndsAt = input.focusSession && isFocusActive(input.focusSession, now)
    ? new Date(input.focusSession.endsAt).getTime()
    : null;

  const schedules: ShieldSchedule[] = input.scheduledBlocks
    .filter(b => b.enabled && HHMM.test(b.startTime) && HHMM.test(b.endTime) && b.days.length > 0)
    .map(b => ({
      label: clip(b.label ?? '', SHIELD_LABEL_MAX),
      start: b.startTime,
      end: b.endTime,
      days: [...new Set(b.days)].filter(d => Number.isInteger(d) && d >= 0 && d <= 6).sort((a, b) => a - b),
    }));

  return {
    v: SHIELD_SNAPSHOT_VERSION,
    writtenAt: now.toISOString(),
    days,
    focusEndsAt: focusEndsAt !== null && Number.isFinite(focusEndsAt) ? focusEndsAt : null,
    schedules,
    strict: input.strictEnabled,
    style: input.style,
  };
}

/**
 * The bytes handed to the plugin. Separate from building so callers can
 * compare content without `writtenAt` (see shieldSnapshotContentKey).
 */
export function serializeShieldSnapshot(snapshot: ShieldSnapshot): string {
  return JSON.stringify(snapshot);
}

/** The snapshot minus its timestamp: equal keys mean there is nothing new to write. */
export function shieldSnapshotContentKey(snapshot: ShieldSnapshot): string {
  return JSON.stringify({ ...snapshot, writtenAt: '' });
}
