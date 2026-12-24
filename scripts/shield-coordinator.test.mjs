// The shapes of the App target's ShieldCoordinator that no XCTest can reach
// (TaskLockTests links the kit only). The kit's rules behind them are XCTest's
// (BlockerRules.nextDeadline, ShieldSync.plan, ShieldTickMemory); what is
// pinned here is the wiring: a launch-time `notDetermined` reading is read
// again once, for both syncs, and the coordinator acts at the second a focus
// session or an emergency pass ends. These pins lived in the web tree's
// src/lib/shieldSync.test.ts (review 6233341048) and went with it in P3-08;
// this is their port, against the coordinator as it is now. A pin fails on a
// rename or a reformatting too: the message names the text it looked for.
import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const ROOT = fileURLToPath(new URL('..', import.meta.url));
const coordinator = readFileSync(ROOT + 'ios/App/App/ShieldCoordinator.swift', 'utf8');

/** The text from `from` up to `to`, both required. */
function slice(text, from, to) {
  const start = text.indexOf(from);
  expect(start, `"${from}" is in the coordinator`).toBeGreaterThan(-1);
  const end = text.indexOf(to, start + from.length);
  expect(end, `"${to}" follows "${from}"`).toBeGreaterThan(-1);
  return text.slice(start, end);
}

/** A function's body: from its signature to the first line that closes a member. */
function body(signature) {
  const start = coordinator.indexOf(signature);
  expect(start, `"${signature}" is in the coordinator`).toBeGreaterThan(-1);
  return coordinator.slice(start, coordinator.indexOf('\n    }\n', start));
}

describe('the shield coordinator', () => {
  it('reads a launch-time notDetermined again: one retry runs both syncs, once', () => {
    // The schedules wait with the switch on; the shields wait whatever the switch says, so a lift due at launch (the last item done from the widget just before) does not wait for the next foreground.
    expect(body('func syncSchedules() {')).toContain('syncRepeatingSchedules(');
    expect(body('private func syncRepeatingSchedules(')).toMatch(/if enabled, authorization == \.notDetermined \{ retrySync\(\) \}/);
    expect(body('func syncShields() {')).toMatch(/let status = Self\.status\(\)\s+if status\.authorization == \.notDetermined \{ retrySync\(\) \}/);
    // One work item for both; once: the item is still set while the two run, so a reading still notDetermined arms nothing more.
    const retry = body('private func retrySync() {');
    expect(retry).toMatch(/guard syncRetry == nil else \{ return \}/);
    expect(retry).toMatch(/DispatchWorkItem \{ \[weak self\] in\s+MainActor\.assumeIsolated \{ self\?\.syncRetried\(\) \}\s+\}/);
    expect(retry).toMatch(/DispatchQueue\.main\.asyncAfter\(deadline: \.now\(\) \+ 1\.5, execute: retry\)/);
    expect(body('private func syncRetried() {')).toMatch(/private func syncRetried\(\) \{\s+syncSchedules\(\)\s+syncShields\(\)\s+syncRetry = nil\s*$/);
  });

  it('acts at the second a session or a pass ends: a one-shot timer over the deadline of the kit', () => {
    const arm = body('private func armDeadline() {');
    expect(arm).toMatch(/deadlineTimer\?\.invalidate\(\)\s+deadlineTimer = nil/);
    expect(arm).toMatch(/BlockerRules\.nextDeadline\(\s+session: store\.value\(FocusSession\.self, for: \.focus\),\s+emergencyPass: store\.value\(EmergencyPass\.self, for: \.emergencyPass\),\s+now: now\s+\) else \{ return \}/);
    expect(arm).toMatch(/Timer\(timeInterval: deadline\.timeIntervalSince\(now\), repeats: false\) \{ \[weak self\] _ in\s+MainActor\.assumeIsolated \{ self\?\.deadlineReached\(\) \}/);
    // In the common modes, so a scroll under way does not hold the second back.
    expect(arm).toContain('RunLoop.main.add(timer, forMode: .common)');
    // It fires: the session settled, the shields read again (the pass's re-lock), and armed for what is stored now.
    expect(body('private func deadlineReached() {')).toMatch(/deadlineTimer = nil\s+settleFocus\(now: Date\(\)\)\s+syncShields\(\)\s+armDeadline\(\)\s*$/);
  });

  it('arms the timer wherever its inputs can move: start, the foreground, the two keys, a day change', () => {
    const start = slice(coordinator, 'func start() {', 'private func changed(');
    // At start and at the foreground, each after the settle.
    expect(start).toMatch(/settleFocus\(now: Date\(\)\)\s+armDeadline\(\)\s+storeObservation = PersistedStore\.shared\.observe/);
    expect(start).toMatch(/self\?\.settleFocus\(now: Date\(\)\)\s+self\?\.armDeadline\(\)/);
    // On a change of the session or the pass.
    expect(start).toMatch(/let turns = Self\.deadlineKeys\.contains\(change\.key\)/);
    expect(body('private func changed(')).toMatch(/if turns \{ armDeadline\(\) \}/);
    const keys = slice(coordinator, 'private static let deadlineKeys', '\n');
    for (const key of ['.focus', '.emergencyPass']) expect(keys).toContain(key);
    // At a day change while the app stays open.
    expect(body('private func tick() {')).toMatch(/syncSchedules\(\)\s+syncShields\(\)\s+armDeadline\(\)/);
  });

  it('tells this process after every shield change it makes', () => {
    // The first-unlock watch reads the shields again on the post.
    for (const name of ['func setShields(', 'func stopBlocking(', 'func startFocus(', 'func cancelFocus(', 'func startEmergencyPass(']) {
      expect(body(name), name).toContain('Self.shieldsChanged()');
    }
    expect(coordinator.match(/Self\.shieldsChanged\(\)/g)).toHaveLength(5);
    expect(body('static func shieldsChanged() {')).toMatch(/DispatchQueue\.main\.async \{\s+NotificationCenter\.default\.post\(name: \.tasklockShieldsChanged, object: nil\)/);
  });
});
