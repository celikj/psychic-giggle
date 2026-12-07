/**
 * src/lib/__fixtures__/blocker-rules.json is the TypeScript's own answer
 * (regenerate with `node scripts/gen-fixtures.mjs`). From P3-04b,
 * ShieldSync.swift, BlockerRules.swift, BlockerModel.swift and
 * ShieldSnapshotBuilder.swift are held to it in the XCTest bundle; this file
 * keeps the TypeScript to the same bytes.
 */
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, it, expect, beforeAll } from 'vitest';
import { appliesMainShield, desiredShields, planShieldSync, shouldSyncNativeSchedules } from './shieldSync';
import { computeActiveSchedules } from './focusSessions';
import {
  activeScheduleIds, applyScheduleAction, blockerInputs, focusEndedCompletedEvent, focusEndedEarlyEvent, focusStartedEvent,
  appsPickerEvent, blockingSwitchEvent, firstSelectionEnablesBlocking, focusMarker, mainShieldContext, pendingLockSchedules,
  shouldReportFocusEnd, strictModeEvent,
} from './blockerActions';
import { advancedOpenByDefault, authProblemKind, headerLine, lockingItemsToday, lockingProgress, switchLines } from './nativeBlockerPlan';
import { buildShieldSnapshot } from './shieldSnapshot';
import { effectiveShieldStyle, normalizeShieldMessage } from './shieldThemes';

const f = JSON.parse(readFileSync(join(__dirname, '__fixtures__', 'blocker-rules.json'), 'utf8'));

describe('the Blocker rules fixture shared with the Swift port', () => {
  beforeAll(() => { process.env.TZ = f.timeZone; });

  it('matches every shield plan', () => {
    for (const c of f.shields.desired) expect(desiredShields(c.inputs), JSON.stringify(c.inputs)).toEqual(c.expect);
    for (const c of f.shields.plans) {
      const plan = planShieldSync(c.want, c.status);
      expect(plan, c.name).toEqual(c.plan);
      expect(plan ? appliesMainShield(plan, c.status) : null, c.name).toBe(c.appliesMainShield);
      expect(plan ? mainShieldContext(plan, c.status) : null, c.name).toBe(c.firstShield);
    }
    for (const c of f.scheduleGate) expect(shouldSyncNativeSchedules(c.input), JSON.stringify(c.input)).toBe(c.expect);
  });

  it('matches every block window, pending-date set and schedule action', () => {
    for (const c of f.activeSchedules) {
      const now = new Date(c.now);
      expect(computeActiveSchedules(c.blocks, now).map(b => b.id), c.name).toEqual(c.expect);
      expect(activeScheduleIds(c.blocks, now), c.name).toEqual(c.expect);
    }
    for (const c of f.pendingDates.cases) {
      expect(pendingLockSchedules({ tasks: f.pendingDates.tasks, dailies: f.pendingDates.dailies, today: c.today, now: new Date(c.now) }), c.name).toEqual(c.expect);
    }
    for (const c of f.scheduleActions.cases) expect(JSON.parse(JSON.stringify(applyScheduleAction(f.scheduleActions.blocks, c.action))), c.name).toEqual(c.expect);
  });

  it('matches every focus event, report decision and driver input', () => {
    const s = f.focus.session;
    for (const c of f.focus.events.started) expect(focusStartedEvent(30, c.source), String(c.source)).toEqual(c.expect);
    for (const c of f.focus.events.early) expect(focusEndedEarlyEvent(s, c.reason, Date.parse(s.startedAt) + c.offset), `${c.reason} ${c.offset}`).toEqual(c.expect);
    expect(focusEndedEarlyEvent({ ...s, completed: true }, 'cancelled', Date.parse(s.startedAt))).toEqual(f.focus.events.earlyOver);
    expect(focusEndedCompletedEvent(s)).toEqual(f.focus.events.completed);
    for (const c of f.focus.events.report) expect(shouldReportFocusEnd(c.marker, c.session), c.name).toBe(c.expect);
    for (const c of f.inputs) {
      const inputs = blockerInputs({ ...c.input, now: new Date(c.input.now) });
      expect(inputs, c.name).toEqual(c.expect);
      expect(desiredShields(inputs), c.name).toEqual(c.shields);
    }
  });

  it('matches the first-selection rule and the switch, Strict Mode and picker events', () => {
    const e = f.events;
    for (const c of e.firstSelection) expect(firstSelectionEnablesBlocking(c.input), JSON.stringify(c.input)).toBe(c.expect);
    for (const c of e.switch) expect(blockingSwitchEvent(c.value, c.source), c.name).toEqual(c.expect);
    for (const c of e.strict) expect(strictModeEvent(c.before, c.value)).toEqual(c.expect);
    for (const c of e.picker) expect(appsPickerEvent(c.count, c.source, c.type)).toEqual(c.expect);
    for (const c of e.marker) expect(focusMarker(c.id, c.ended)).toEqual(c.expect);
  });

  it('matches what the screen derives', () => {
    const s = f.screen;
    const now = new Date(s.now);
    const isDone = (d: { completedDates: string[] }) => d.completedDates.includes(s.today);
    expect(lockingItemsToday(s.items.tasks, s.items.dailies, s.today, now, isDone)).toEqual(s.items.expect);
    for (const c of s.progress) expect(lockingProgress(c.items)).toEqual(c.expect);
    for (const c of s.headers) expect(headerLine(c.lock, c.count)).toEqual(c.expect);
    for (const c of s.switches) expect(switchLines(c.enabled, c.blocking)).toEqual(c.expect);
    for (const c of s.advanced) expect(advancedOpenByDefault(c.strictEnabled, c.blocks)).toBe(c.expect);
    for (const c of s.auth) expect(authProblemKind(c.last, c.authorization), c.name).toBe(c.expect);
  });

  it('matches the block screen snapshot the Swift builder writes', () => {
    const s = f.snapshot;
    // The golden fixture's own input: the builder's answer is the file the shield and the widget read.
    const golden = JSON.parse(readFileSync(join(__dirname, '__fixtures__', s.golden.expectFile), 'utf8'));
    expect(buildShieldSnapshot({ ...s.golden.input, now: new Date(s.golden.input.now) }), s.golden.expectFile).toEqual(golden);
    for (const c of s.cases) expect(buildShieldSnapshot({ ...c.input, now: new Date(c.input.now) }), c.name).toEqual(c.expect);
    for (const c of s.styles) expect(effectiveShieldStyle(c.prefs, c.isPremium), c.name).toEqual(c.expect);
    for (const c of s.messages) expect(normalizeShieldMessage(c.raw), c.name).toEqual(c.expect);
  });
});
