/**
 * The Blocker tab's edits and the shield drivers' inputs as pure functions
 * (roadmap P3-04a; docs/research/native-blocker-plan.md, section 4): what
 * each action does to `tl_schedules`, `tl_focus`, `tl_focus_telemetry`,
 * `tl_strict` and `tl_screentime_enabled`, which telemetry it sends, and the
 * inputs the shield sync is planned from. They restate `useStore.ts`,
 * `useScreenTime.ts` and `BlockerView.tsx` action for action and prop for
 * prop, as `taskActions.ts` and `itemActions.ts` do for their tabs, so the
 * native driver of P3-04b (`BlockerRules` and `ShieldCoordinator`, held to
 * the same cases through `src/lib/__fixtures__/blocker-rules.json`) changes
 * nothing a user, the OS or a funnel sees.
 *
 * Nothing here talks to storage, telemetry or the Screen Time plugin: the
 * caller writes the key and sends `events`. The plans themselves
 * (`desiredShields`, `planShieldSync`, `appliesMainShield`,
 * `shouldSyncNativeSchedules`) stay in `shieldSync.ts` and are ported
 * verbatim; this module only names what feeds them.
 */

import type { Task, Daily } from '../types';
import type { FocusSession, ScheduledBlock } from './focusSessions';
import { computeActiveSchedules, isFocusActive } from './focusSessions';
import { computeLockState, computePendingLockDates, computePendingTimedLockDates } from './storeLogic';
import type { ShieldInputs, ShieldTargets } from './shieldSync';
import { bucketForegroundTime, bucketSmallCount } from './telemetryBuckets';

export type BlockerSource = 'onboarding' | 'blocker' | 'focus' | 'scheduled' | 'toggle' | 'auto';

export interface BlockerEvent {
  name: 'screen_time_apps_selected' | 'screen_time_apps_picker_dismissed' | 'blocking_enabled' | 'blocking_disabled'
    | 'focus_started' | 'focus_ended' | 'scheduled_block_changed' | 'strict_mode_changed';
  props?: Record<string, string | number | boolean>;
}

// ---- Scheduled blocks (`useStore`'s addSchedule, editSchedule, deleteSchedule, toggleSchedule) ----

export type ScheduleAction =
  | { type: 'add'; block: ScheduledBlock }
  | { type: 'edit'; id: string; updates: Partial<ScheduledBlock> }
  | { type: 'delete'; id: string }
  /** The row's switch: enabled, or disabled. */
  | { type: 'toggle'; id: string };

export interface ScheduleActionResult {
  /** The new list; the same array when nothing changed. */
  blocks: ScheduledBlock[];
  /** `scheduled_block_changed`, with the count after the change; absent when the id is unknown. */
  event?: BlockerEvent;
}

const list = <T>(stored: readonly T[] | unknown): T[] => (Array.isArray(stored) ? (stored as T[]) : []);

export function applyScheduleAction(stored: readonly ScheduledBlock[] | unknown, action: ScheduleAction): ScheduleActionResult {
  const blocks = list<ScheduledBlock>(stored);
  const same = (): ScheduleActionResult => ({ blocks });
  const change = (kind: 'added' | 'edited' | 'enabled' | 'disabled' | 'deleted', after: number): BlockerEvent =>
    ({ name: 'scheduled_block_changed', props: { action: kind, blocks: bucketSmallCount(after) } });

  switch (action.type) {
    case 'add':
      return { blocks: [...blocks, action.block], event: change('added', blocks.length + 1) };
    case 'edit': {
      if (!blocks.some(s => s.id === action.id)) return same();
      return {
        blocks: blocks.map(s => (s.id === action.id ? { ...s, ...action.updates } : s)),
        event: change('edited', blocks.length),
      };
    }
    case 'delete': {
      if (!blocks.some(s => s.id === action.id)) return same();
      return { blocks: blocks.filter(s => s.id !== action.id), event: change('deleted', blocks.length - 1) };
    }
    case 'toggle': {
      const before = blocks.find(s => s.id === action.id);
      if (!before) return same();
      return {
        blocks: blocks.map(s => (s.id === action.id ? { ...s, enabled: !s.enabled } : s)),
        event: change(before.enabled ? 'disabled' : 'enabled', blocks.length),
      };
    }
  }
}

// ---- Strict Mode and the blocking switch ----

/** `strict_mode_changed` when the setting really changes; nothing for the value it already had. */
export function strictModeEvent(before: boolean, value: boolean): BlockerEvent | null {
  return value === before ? null : { name: 'strict_mode_changed', props: { enabled: value } };
}

/**
 * `blocking_enabled` / `blocking_disabled` for a deliberate toggle or an automatic switch. No `source`, no event: the
 * hook only reports a change that says where it came from (`setEnabled(value)` with none writes the key silently).
 */
export function blockingSwitchEvent(value: boolean, source?: 'toggle' | 'auto' | BlockerSource): BlockerEvent | null {
  if (!source) return null;
  return { name: value ? 'blocking_enabled' : 'blocking_disabled', props: { source } };
}

/**
 * `useScreenTime.chooseApps`: choosing apps for the task lock for the first time *is* the decision to block them, so
 * the switch turns on by itself; only then, so a deliberate "off" is never overridden later. The focus list and an
 * empty pick never turn it on.
 */
export function firstSelectionEnablesBlocking(i: { count: number; hadSelection: boolean; enabled: boolean; type: 'tasks' | 'focus' }): boolean {
  return i.type === 'tasks' && i.count > 0 && !i.hadSelection && !i.enabled;
}

/** What the picker's close reports (`chooseApps`): a selection made, or the picker dismissed with nothing new. */
export function appsPickerEvent(count: number, source: BlockerSource, type: 'tasks' | 'focus'): BlockerEvent {
  return count > 0
    ? { name: 'screen_time_apps_selected', props: { source, type, count } }
    : { name: 'screen_time_apps_picker_dismissed', props: { source, type } };
}

// ---- Focus sessions (`useStore`'s startFocus, cancelFocus and the end report) ----

/** `focus_started`: the preset as a label, and `try_now` for the first run's one-off lock (P1-14). */
export function focusStartedEvent(durationMinutes: number, source?: 'try_now'): BlockerEvent {
  return { name: 'focus_started', props: { duration_min: String(durationMinutes), ...(source ? { source } : {}) } };
}

export type FocusEndReason = 'cancelled' | 'start_failed' | 'completed';

/**
 * `focus_ended` for a session ended before its time: cancelled by the user, or refused by native (no focus apps
 * chosen), with the time in foreground as a bucket. `nowMs` is epoch milliseconds. Nothing for a session already over.
 */
export function focusEndedEarlyEvent(session: FocusSession, reason: 'cancelled' | 'start_failed', nowMs: number): BlockerEvent | null {
  if (session.completed) return null;
  return {
    name: 'focus_ended',
    props: { reason, duration_min: String(session.duration), elapsed: bucketForegroundTime(nowMs - Date.parse(session.startedAt)) },
  };
}

/** `focus_ended` for a session that ran its full length. No `elapsed`: the duration says it. */
export function focusEndedCompletedEvent(session: FocusSession): BlockerEvent {
  return { name: 'focus_ended', props: { reason: 'completed', duration_min: String(session.duration) } };
}

/**
 * Whether the end of a session that ran its full length is this build's to report (`useStore`'s effect): only a
 * session this build reported as started (`tl_focus_telemetry` names it) whose end was not reported yet. A session
 * started by an older build has no marker and never reports an end.
 */
export function shouldReportFocusEnd(marker: { id: string; ended: boolean } | null | undefined, session: FocusSession | null): boolean {
  if (!session || session.completed || !marker || marker.ended) return false;
  return marker.id === session.id;
}

/** The new `tl_focus_telemetry` marker after a session started or its end was reported. */
export function focusMarker(id: string, ended: boolean): { id: string; ended: boolean } {
  return { id, ended };
}

// ---- The shield drivers' inputs ----

export interface BlockerInput {
  tasks: Task[];
  dailies: Daily[];
  scheduledBlocks: ScheduledBlock[];
  focusSession: FocusSession | null;
  /** `tl_emergency_pass`: when the shield comes back. */
  emergencyPass: { date: string; expiresAt: number } | null;
  /** `tl_screentime_enabled`. */
  enabled: boolean;
  /** The local day, `YYYY-MM-DD`. */
  today: string;
  now: Date;
}

/** When the pass pauses the task lock and the blocks (`useStore`'s `emergencyActive`). */
export function emergencyActive(pass: BlockerInput['emergencyPass'], nowMs: number): boolean {
  return !!pass && pass.expiresAt > nowMs;
}

/**
 * What `App.tsx` hands the shield sync (ADR 0001 decision 6; `planShieldSync(desiredShields(inputs), status)`):
 * the lock state over today's items, a block in its window, a session still running, a pass still running.
 * Always today's items: the lock ignores the calendar's selected date.
 */
export function blockerInputs(i: BlockerInput): ShieldInputs {
  const lock = computeLockState(i.tasks, i.dailies, i.today, i.now);
  return {
    enabled: i.enabled,
    tasksPending: !lock.allLockingDone,
    scheduleActive: computeActiveSchedules(i.scheduledBlocks, i.now).length > 0,
    focusActive: isFocusActive(i.focusSession, i.now),
    emergencyActive: emergencyActive(i.emergencyPass, i.now.getTime()),
  };
}

/**
 * The context of the `first_shield_applied` a plan causes (`useScreenTime.sync`): the task lock when it newly
 * shields the main selection, else a block when that does; null when the plan changes neither (a focus shield is
 * reported by the focus start, with its own `try_now`). `status` is what the plugin's `getStatus` last said.
 */
export function mainShieldContext(plan: ShieldTargets, status: { tasksBlocking: boolean; scheduleBlocking: boolean }): 'tasks' | 'schedule' | null {
  if (plan.tasks && !status.tasksBlocking) return 'tasks';
  if (plan.schedule && !status.scheduleBlocking) return 'schedule';
  return null;
}

/** The dates and times the native re-arm schedules are registered for (`App.tsx`'s `pendingLockDates`, `pendingTimedLockDates`). */
export function pendingLockSchedules(i: Pick<BlockerInput, 'tasks' | 'dailies' | 'today' | 'now'>): { dates: string[]; timedDates: Record<string, string[]> } {
  return {
    dates: computePendingLockDates(i.tasks, i.dailies, i.today, i.now),
    timedDates: computePendingTimedLockDates(i.dailies, i.now),
  };
}

/** The blocks in their window now, by id: what the screen marks "Active" (`ScheduledBlocksCard`). */
export function activeScheduleIds(blocks: ScheduledBlock[], now: Date): string[] {
  return computeActiveSchedules(blocks, now).map(b => b.id);
}
