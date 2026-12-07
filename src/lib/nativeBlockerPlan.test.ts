import { describe, it, expect } from 'vitest';
import type { Task, Daily } from '../types';
import {
  EFFECTS, EFFECT_LIST, HANDOVER, SWITCH_KEYS, advancedOpenByDefault, authProblemKind, handoverViolations, headerLine,
  isSwitchEffect, lockingItemsToday, lockingProgress, switchLines, type Effect, type EffectId,
} from './nativeBlockerPlan';

const step = (id: string, moves: EffectId[]) => ({ id, moves });
/** The plan with one effect moved from its step into another. */
const moved = (id: EffectId, to: string) => HANDOVER.map(s => (
  s.id === to ? step(s.id, [...s.moves, id]) : s.moves.includes(id) ? step(s.id, s.moves.filter(m => m !== id)) : s));
/** The plan with one effect declared differently. */
const declared = (id: EffectId, change: Partial<Effect>) => EFFECT_LIST.map(e => (e.id === id ? { ...e, ...change } : e));
const last = HANDOVER[HANDOVER.length - 1].moves;

describe('the handover order', () => {
  it('is sound as planned', () => {
    expect(handoverViolations(EFFECT_LIST, HANDOVER)).toEqual([]);
    expect(HANDOVER.map(s => s.id)).toEqual(['ports', 'coordinator', 'snapshots', 'schedules', 'switch']);
  });

  it('counts the effects that write a shield store, and they are the switch', () => {
    expect(EFFECT_LIST.filter(isSwitchEffect).map(e => e.id).sort()).toEqual(['emergencyPass', 'focusEnd', 'focusStart', 'shieldSync', 'switchOff']);
    expect([...last].sort()).toEqual(['blockerTab', 'emergencyPass', 'firstSelection', 'focusEnd', 'focusStart', 'shieldSync', 'switchOff']);
  });

  it('moves the screen and every writer of a key the store writers read in the switch step', () => {
    expect(EFFECTS.blockerTab.withScreen).toBe(true);
    for (const key of SWITCH_KEYS) {
      for (const e of EFFECT_LIST.filter(x => x.keys.includes(key))) expect(last, `${key}: ${e.id}`).toContain(e.id);
    }
  });

  it('refuses an order that leaves two writers of a shield store in different steps', () => {
    const split = moved('focusStart', 'schedules');
    expect(handoverViolations(EFFECT_LIST, split)).toEqual([
      "the shield stores' writers move in 2 steps: switch, schedules",
      "tl_focus's writers move in 2 steps: schedules, switch",
      "tl_focus_telemetry's writers move in 2 steps: schedules, switch",
    ]);
  });

  it('refuses the writers of one key moving apart when no store is involved: the first-selection rule', () => {
    expect(handoverViolations(EFFECT_LIST, moved('firstSelection', 'schedules'))).toEqual([
      "tl_screentime_enabled's writers move in 2 steps: switch, schedules",
      "tl_screentime_enabled's writers must move in the switch step switch: firstSelection",
    ]);
  });

  it("does not let a store writer leave early by giving up its stores: its keys hold it", () => {
    const noStores = { writes: [] };
    expect(handoverViolations(declared('focusStart', noStores), moved('focusStart', 'schedules'))).toEqual([
      "tl_focus's writers move in 2 steps: schedules, switch",
      "tl_focus_telemetry's writers move in 2 steps: schedules, switch",
      "tl_focus's writers must move in the switch step switch: focusStart",
      "tl_focus_telemetry's writers must move in the switch step switch: focusStart",
    ]);
    expect(handoverViolations(declared('switchOff', noStores), moved('switchOff', 'schedules'))).toEqual([
      "tl_screentime_enabled's writers move in 2 steps: schedules, switch",
      "tl_screentime_enabled's writers must move in the switch step switch: switchOff",
    ]);
  });

  it("holds the screen by the keys its editors write, not only by its flag", () => {
    expect(handoverViolations(declared('blockerTab', { withScreen: undefined }), moved('blockerTab', 'schedules'))).toEqual([
      "tl_schedules's writers must move in the switch step switch: blockerTab",
      "tl_strict's writers must move in the switch step switch: blockerTab",
    ]);
  });

  it('refuses an effect that never moves, one that moves twice, and an unknown one', () => {
    expect(handoverViolations(EFFECT_LIST, HANDOVER.map(s => step(s.id, s.moves.filter(id => id !== 'shieldSnapshot'))))).toEqual(['shieldSnapshot never moves']);
    const twice = HANDOVER.map(s => (s.id === 'snapshots' ? step('snapshots', [...s.moves, 'midnightSchedule']) : s));
    // Moved twice, and apart from the timed schedules it shares a plugin call and three App Group entries with.
    expect(handoverViolations(EFFECT_LIST, twice)).toEqual([
      'midnightSchedule moves in 2 steps: snapshots, schedules',
      "tasklock.blockingEnabled's writers move in 2 steps: snapshots, schedules",
      "tasklock.pendingLockDates's writers move in 2 steps: snapshots, schedules",
      "tasklock.pendingTimedLockDates's writers move in 2 steps: snapshots, schedules",
    ]);
    expect(handoverViolations(EFFECT_LIST, [...HANDOVER, step('extra', ['madeUp' as EffectId])])).toEqual(expect.arrayContaining(['step extra moves madeUp, which is not an effect']));
  });

  it('refuses the screen moving apart from the store writers, and the writers moving before something else', () => {
    expect(handoverViolations(EFFECT_LIST, moved('blockerTab', 'schedules'))).toEqual([
      'blockerTab must move in the switch step switch',
      "tl_schedules's writers must move in the switch step switch: blockerTab",
      "tl_strict's writers must move in the switch step switch: blockerTab",
    ]);
    const reordered = [step('ports', []), step('coordinator', []), step('switch', HANDOVER[4].moves), step('snapshots', HANDOVER[2].moves), step('schedules', HANDOVER[3].moves)];
    expect(handoverViolations(EFFECT_LIST, reordered)).toEqual(['the switch step switch is not the last step that moves anything']);
  });

  it('refuses a preparation step after a move', () => {
    const late = [HANDOVER[0], HANDOVER[2], HANDOVER[1], HANDOVER[3], HANDOVER[4]];
    expect(handoverViolations(EFFECT_LIST, late)).toEqual(['a step that moves nothing comes after one that moves']);
  });

  it('says nothing about an empty plan beyond its effects', () => {
    expect(handoverViolations([], [step('ports', [])])).toEqual([]);
  });
});

describe('the Blocker screen, as BlockerView.tsx derives it', () => {
  it('picks the header line', () => {
    expect(headerLine({ allLockingDone: false, nextGate: null }, 2)).toBe('finishItem');
    expect(headerLine({ allLockingDone: true, nextGate: { time: '21:00' } }, 1)).toBe('lockAgainAt');
    expect(headerLine({ allLockingDone: true, nextGate: null }, 2)).toBe('appsOpen');
    expect(headerLine({ allLockingDone: true, nextGate: null }, 0)).toBe('noLockingItems');
    // A next gate without a readable time is no gate to name.
    expect(headerLine({ allLockingDone: true, nextGate: {} }, 1)).toBe('appsOpen');
  });

  const todo = (id: string, over: Partial<Task> = {}): Task => ({ id, title: `Task ${id}`, completed: false, date: '2026-12-07', priority: 'medium', isLocking: true, ...over });
  const daily = (id: string, over: Partial<Daily> = {}): Daily => ({ id, title: `Daily ${id}`, emoji: '📚', targetDays: [1], isLocking: true, completedDates: [], ...over });
  // Monday 7 December 2026, noon.
  const noon = new Date(2026, 11, 7, 12, 0, 0);
  const isDone = (d: Daily) => d.completedDates.includes('2026-12-07');

  it("merges today's locking to-dos and due locking dailies into one list, always today's", () => {
    const items = lockingItemsToday(
      [todo('t1'), todo('done', { completed: true }), todo('other', { isLocking: false }), todo('tomorrow', { date: '2026-12-08' }), todo('past', { date: '2026-12-06' })],
      [daily('d1', { time: '21:00' }), daily('d2', { completedDates: ['2026-12-07'] }), daily('plain', { isLocking: false }), daily('tuesday', { targetDays: [2] })],
      '2026-12-07', noon, isDone,
    );
    expect(items).toEqual([
      { id: 't-t1', title: 'Task t1', done: false },
      { id: 't-done', title: 'Task done', done: true },
      { id: 'd-d1', title: 'Daily d1', done: false, time: '21:00' },
      { id: 'd-d2', title: 'Daily d2', done: true, time: undefined },
    ]);
  });

  it('rounds the progress and calls an empty day 100', () => {
    expect(lockingProgress([{ id: 'a', title: 'a', done: true }, { id: 'b', title: 'b', done: false }, { id: 'c', title: 'c', done: true }])).toEqual({ done: 2, total: 3, percent: 67 });
    expect(lockingProgress([])).toEqual({ done: 0, total: 0, percent: 100 });
    expect(lockingProgress([{ id: 'a', title: 'a', done: false }])).toEqual({ done: 0, total: 1, percent: 0 });
  });

  it('reads the switch line and the pill from the switch and the real shield', () => {
    expect(switchLines(false, false)).toEqual({ line: 'off', pill: 'unlocked' });
    expect(switchLines(true, true)).toEqual({ line: 'lockedNow', pill: 'locked' });
    expect(switchLines(true, false)).toEqual({ line: 'unlockedAllDone', pill: 'unlocked' });
    // A focus session can shield while the switch is off: the pill follows the real shield.
    expect(switchLines(false, true)).toEqual({ line: 'off', pill: 'locked' });
  });

  it('opens Advanced once Strict Mode or a block is in use', () => {
    expect(advancedOpenByDefault(false, [])).toBe(false);
    expect(advancedOpenByDefault(true, [])).toBe(true);
    expect(advancedOpenByDefault(false, [{}])).toBe(true);
  });

  it('explains a failed tap by its own result, a denied status otherwise', () => {
    expect(authProblemKind(null, 'approved')).toBeNull();
    expect(authProblemKind({ outcome: 'granted' }, 'approved')).toBeNull();
    expect(authProblemKind({ outcome: 'denied', code: 'canceled', message: 'no' }, 'denied')).toBe('result');
    expect(authProblemKind({ outcome: 'granted' }, 'denied')).toBe('denied');
    expect(authProblemKind(null, 'denied')).toBe('denied');
    expect(authProblemKind(null, 'notDetermined')).toBeNull();
  });
});
