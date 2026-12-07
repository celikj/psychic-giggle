/**
 * The Blocker plan's own decisions (roadmap P3-04a; docs/research/native-blocker-plan.md,
 * sections 3 and 5), as data and pure functions, so the plan's rules are
 * checked rather than only read. Nothing here runs in the app: P3-04b builds
 * from it, and P3-08 deletes it with the web layer.
 *
 * - The handover: which Screen Time effect moves to native in which step, and
 *   the rules every order must keep (ADR 0001 decision 6, one driver per
 *   effect: a native driver starts in the very step the web one is taken out).
 * - What the native Blocker screen derives from the store for display
 *   (`BlockerView.tsx`'s merged list, progress and header lines), so the
 *   Swift model is held to the same answers.
 */

import type { Task, Daily } from '../types';
import { computeLockState } from './storeLogic';
import type { AuthorizationState } from '../native/screenTime';
import type { AuthResult } from './screenTimeAuth';

// ---- The handover ----

/** The shield stores of `ShieldContext` (ios/App/Shared/TaskLockShield.swift). */
export type ShieldStore = 'tasks' | 'schedule' | 'focus';

export interface Effect {
  id: string;
  /** The shield stores the effect sets or clears itself; empty for an effect that only registers schedules or writes a snapshot. */
  writes: ShieldStore[];
  /** The screen whose actions are the effect's only trigger on a device. */
  withScreen?: boolean;
}

/**
 * Every Screen Time effect the web layer drives today (plan section 2). `shieldSync` is also the re-lock: when a pass
 * ends with the app open it is the sync that applies the shields again.
 */
export const EFFECTS: readonly Effect[] = [
  { id: 'widgetSnapshot', writes: [] },
  { id: 'shieldSnapshot', writes: [] },
  { id: 'midnightSchedule', writes: [] },
  { id: 'timedSchedules', writes: [] },
  { id: 'scheduledBlocks', writes: [] },
  { id: 'shieldSync', writes: ['tasks', 'schedule', 'focus'] },
  { id: 'switchOff', writes: ['tasks', 'schedule'] },
  { id: 'focusStart', writes: ['focus'] },
  { id: 'focusEnd', writes: ['focus'] },
  { id: 'emergencyPass', writes: ['tasks', 'schedule'] },
  { id: 'firstSelection', writes: [] },
  { id: 'blockerTab', writes: [], withScreen: true },
];

export interface HandoverStep {
  id: string;
  /** The effects that become native in this step; each in one step only. */
  moves: string[];
}

/**
 * The order P3-04b builds in (plan sections 3 and 9): the kit ports and the fixture (nothing moves), the
 * coordinator as a move of the plugin's bodies (nothing moves), then the snapshots, then the schedules, then the
 * switch: every effect that writes a shield store, with the screen and the first-selection rule, in one step.
 */
export const HANDOVER: readonly HandoverStep[] = [
  { id: 'ports', moves: [] },
  { id: 'coordinator', moves: [] },
  { id: 'snapshots', moves: ['widgetSnapshot', 'shieldSnapshot'] },
  { id: 'schedules', moves: ['midnightSchedule', 'timedSchedules', 'scheduledBlocks'] },
  { id: 'switch', moves: ['shieldSync', 'switchOff', 'focusStart', 'focusEnd', 'emergencyPass', 'firstSelection', 'blockerTab'] },
];

/** The step whose effects are the reason the others go first: the ones that write a shield store. */
export function isSwitchEffect(effect: Effect): boolean {
  return effect.writes.length > 0;
}

/**
 * What an order gets wrong. Empty for a sound one.
 *
 * - every effect moves, exactly once;
 * - nothing unknown moves;
 * - the effects that write a shield store move in one step: two code paths deciding a store is the risk the record
 *   names, so the web's last direct write and native's first are the same commit;
 * - the screen moves in that step too: its actions are what trigger those effects, and a screen that writes the keys
 *   while the web still drives them has no native end for a session it starts;
 * - that step is the last one that moves anything: the gentler moves (snapshots, schedules) are checked on a device
 *   first;
 * - the steps that move nothing come first: the ports and the coordinator exist before anything is handed over.
 */
export function handoverViolations(effects: readonly Effect[], steps: readonly HandoverStep[]): string[] {
  const problems: string[] = [];
  const known = new Set(effects.map(e => e.id));
  const movedIn = new Map<string, string[]>();
  for (const step of steps) {
    for (const id of step.moves) {
      if (!known.has(id)) problems.push(`step ${step.id} moves ${id}, which is not an effect`);
      movedIn.set(id, [...(movedIn.get(id) ?? []), step.id]);
    }
  }
  for (const e of effects) {
    const inSteps = movedIn.get(e.id) ?? [];
    if (inSteps.length === 0) problems.push(`${e.id} never moves`);
    if (inSteps.length > 1) problems.push(`${e.id} moves in ${inSteps.length} steps: ${inSteps.join(', ')}`);
  }
  const writerSteps = new Set(effects.filter(isSwitchEffect).map(e => (movedIn.get(e.id) ?? [])[0]));
  if (writerSteps.size > 1) problems.push(`the shield stores' writers move in ${writerSteps.size} steps: ${[...writerSteps].join(', ')}`);
  const switchStep = [...writerSteps][0];
  if (switchStep) {
    for (const e of effects.filter(x => x.withScreen)) {
      if ((movedIn.get(e.id) ?? [])[0] !== switchStep) problems.push(`${e.id} must move in the switch step ${switchStep}`);
    }
    const moving = steps.filter(s => s.moves.length > 0);
    if (moving[moving.length - 1]?.id !== switchStep) problems.push(`the switch step ${switchStep} is not the last step that moves anything`);
  }
  const firstMove = steps.findIndex(s => s.moves.length > 0);
  if (firstMove >= 0 && steps.slice(firstMove + 1).some(s => s.moves.length === 0)) {
    problems.push('a step that moves nothing comes after one that moves');
  }
  return problems;
}

// ---- What the Blocker screen derives ----

/** One row of "Locking items today": a to-do as `t-<id>`, a daily as `d-<id>`, so the two never share a key. */
export interface LockingItem {
  id: string;
  title: string;
  done: boolean;
  /** "HH:MM" for a timed locking daily, shown while it is open. */
  time?: string;
}

export type HeaderTitle = 'appsLocked' | 'appsUnlocked';
export type HeaderLine = 'finishItem' | 'lockAgainAt' | 'appsOpen' | 'noLockingItems';
export type SwitchLine = 'off' | 'lockedNow' | 'unlockedAllDone';
export type LockPill = 'locked' | 'unlocked';

/**
 * The header's subtitle (`BlockerView.tsx`): the lock is on, so N items to finish; or the apps are open and lock
 * again at the next gate; or everything is done and there was something to do; or nothing gates today.
 */
export function headerLine(lock: { allLockingDone: boolean; nextGate: { time?: string } | null }, lockingItemCount: number): HeaderLine {
  if (!lock.allLockingDone) return 'finishItem';
  if (lock.nextGate && lock.nextGate.time) return 'lockAgainAt';
  if (lockingItemCount > 0) return 'appsOpen';
  return 'noLockingItems';
}

/**
 * Everything that gates apps today, always today's items: today's locking to-dos in stored order, then the locking
 * dailies due today (the lock state's `dueDailies`, stored order). Each with whether it is done today.
 */
export function lockingItemsToday(
  tasks: readonly Task[], dailies: readonly Daily[], today: string, now: Date, isDailyDone: (d: Daily) => boolean,
): LockingItem[] {
  const lock = computeLockState([...tasks], [...dailies], today, now);
  return [
    ...tasks.filter(t => t.date === today && t.isLocking).map(t => ({ id: `t-${t.id}`, title: t.title, done: t.completed })),
    ...lock.dueDailies.filter(d => d.isLocking).map(d => ({ id: `d-${d.id}`, title: d.title, done: isDailyDone(d), time: d.time || undefined })),
  ];
}

/** "Progress toward unlock": done over all gating items, rounded; 100 with nothing to do. */
export function lockingProgress(items: readonly LockingItem[]): { done: number; total: number; percent: number } {
  const done = items.filter(i => i.done).length;
  return { done, total: items.length, percent: items.length === 0 ? 100 : Math.round((done / items.length) * 100) };
}

/** The line under "Lock until tasks done" and the pill below it, from the switch and the real shield status. */
export function switchLines(enabled: boolean, blocking: boolean): { line: SwitchLine; pill: LockPill } {
  return {
    line: !enabled ? 'off' : blocking ? 'lockedNow' : 'unlockedAllDone',
    pill: blocking ? 'locked' : 'unlocked',
  };
}

/** The Advanced disclosure opens by default once Strict Mode or a block is in use, so returning users need not re-expand it. */
export function advancedOpenByDefault(strictEnabled: boolean, scheduledBlocks: readonly unknown[]): boolean {
  return strictEnabled || scheduledBlocks.length > 0;
}

/**
 * Why the "Allow Screen Time access" step shows a warning: the last tap's result when it was not granted (its own
 * message, else the denied one), or the status reading "denied". Null: nothing to explain.
 */
export function authProblemKind(lastResult: AuthResult | null, authorization: AuthorizationState): 'result' | 'denied' | null {
  if (lastResult && lastResult.outcome !== 'granted') return 'result';
  if (authorization === 'denied') return 'denied';
  return null;
}
