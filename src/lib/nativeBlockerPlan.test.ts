import { describe, it, expect } from 'vitest';
import type { Task, Daily } from '../types';
import {
  EFFECTS, HANDOVER, advancedOpenByDefault, authProblemKind, handoverViolations, headerLine, isSwitchEffect,
  lockingItemsToday, lockingProgress, switchLines,
} from './nativeBlockerPlan';

const step = (id: string, moves: string[]) => ({ id, moves });

describe('the handover order', () => {
  it('is sound as planned', () => {
    expect(handoverViolations(EFFECTS, HANDOVER)).toEqual([]);
    expect(HANDOVER.map(s => s.id)).toEqual(['ports', 'coordinator', 'snapshots', 'schedules', 'switch']);
  });

  it('counts the effects that write a shield store, and they are the switch', () => {
    expect(EFFECTS.filter(isSwitchEffect).map(e => e.id).sort()).toEqual(['emergencyPass', 'focusEnd', 'focusStart', 'shieldSync', 'switchOff']);
    expect([...HANDOVER[HANDOVER.length - 1].moves].sort()).toEqual(['blockerTab', 'emergencyPass', 'firstSelection', 'focusEnd', 'focusStart', 'shieldSync', 'switchOff']);
  });

  it('refuses an order that leaves two writers of a shield store in different steps', () => {
    const split = HANDOVER.map(s => (s.id === 'schedules'
      ? step('schedules', [...s.moves, 'focusStart'])
      : s.id === 'switch' ? step('switch', s.moves.filter(id => id !== 'focusStart')) : s));
    expect(handoverViolations(EFFECTS, split)).toEqual(["the shield stores' writers move in 2 steps: switch, schedules"]);
  });

  it('refuses an effect that never moves, one that moves twice, and an unknown one', () => {
    expect(handoverViolations(EFFECTS, HANDOVER.map(s => step(s.id, s.moves.filter(id => id !== 'shieldSnapshot'))))).toEqual(['shieldSnapshot never moves']);
    const twice = HANDOVER.map(s => (s.id === 'snapshots' ? step('snapshots', [...s.moves, 'midnightSchedule']) : s));
    expect(handoverViolations(EFFECTS, twice)).toEqual(['midnightSchedule moves in 2 steps: snapshots, schedules']);
    expect(handoverViolations(EFFECTS, [...HANDOVER, step('extra', ['madeUp'])])).toEqual(expect.arrayContaining(['step extra moves madeUp, which is not an effect']));
  });

  it('refuses the screen moving apart from the store writers, and the writers moving before something else', () => {
    const screenEarly = HANDOVER.map(s => (s.id === 'schedules' ? step('schedules', [...s.moves, 'blockerTab']) : s.id === 'switch' ? step('switch', s.moves.filter(id => id !== 'blockerTab')) : s));
    expect(handoverViolations(EFFECTS, screenEarly)).toEqual(['blockerTab must move in the switch step switch']);
    const reordered = [step('ports', []), step('coordinator', []), step('switch', HANDOVER[4].moves), step('snapshots', HANDOVER[2].moves), step('schedules', HANDOVER[3].moves)];
    expect(handoverViolations(EFFECTS, reordered)).toEqual(['the switch step switch is not the last step that moves anything']);
  });

  it('refuses a preparation step after a move', () => {
    const late = [HANDOVER[0], HANDOVER[2], HANDOVER[1], HANDOVER[3], HANDOVER[4]];
    expect(handoverViolations(EFFECTS, late)).toEqual(['a step that moves nothing comes after one that moves']);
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
