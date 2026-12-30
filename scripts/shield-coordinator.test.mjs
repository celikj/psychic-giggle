import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const ROOT = fileURLToPath(new URL('..', import.meta.url));
const coordinator = readFileSync(ROOT + 'ios/App/App/ShieldCoordinator.swift', 'utf8');

function slice(text, from, to) {
  const start = text.indexOf(from);
  expect(start, `"${from}" is in the coordinator`).toBeGreaterThan(-1);
  const end = text.indexOf(to, start + from.length);
  expect(end, `"${to}" follows "${from}"`).toBeGreaterThan(-1);
  return text.slice(start, end);
}

function body(signature) {
  const start = coordinator.indexOf(signature);
  expect(start, `"${signature}" is in the coordinator`).toBeGreaterThan(-1);
  return coordinator.slice(start, coordinator.indexOf('\n    }\n', start));
}

describe('the shield coordinator', () => {
  it('reads a launch-time notDetermined again: one retry runs both syncs, once', () => {
    expect(body('func syncSchedules() {')).toContain('syncRepeatingSchedules(');
    expect(body('private func syncRepeatingSchedules(')).toMatch(/if enabled, authorization == \.notDetermined \{ retrySync\(\) \}/);
    expect(body('func syncShields() {')).toMatch(/let status = Self\.status\(\)\s+if status\.authorization == \.notDetermined \{ retrySync\(\) \}/);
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
    expect(arm).toContain('RunLoop.main.add(timer, forMode: .common)');
    expect(body('private func deadlineReached() {')).toMatch(/deadlineTimer = nil\s+settleFocus\(now: Date\(\)\)\s+syncShields\(\)\s+armDeadline\(\)\s*$/);
  });

  it('arms the timer wherever its inputs can move: start, the foreground, the two keys, a day change', () => {
    const start = slice(coordinator, 'func start() {', 'private func changed(');
    expect(start).toMatch(/settleFocus\(now: Date\(\)\)\s+armDeadline\(\)\s+storeObservation = PersistedStore\.shared\.observe/);
    expect(start).toMatch(/self\?\.settleFocus\(now: Date\(\)\)\s+self\?\.armDeadline\(\)/);
    expect(start).toMatch(/let turns = Self\.deadlineKeys\.contains\(change\.key\)/);
    expect(body('private func changed(')).toMatch(/if turns \{ armDeadline\(\) \}/);
    const keys = slice(coordinator, 'private static let deadlineKeys', '\n');
    for (const key of ['.focus', '.emergencyPass']) expect(keys).toContain(key);
    expect(body('private func tick() {')).toMatch(/syncSchedules\(\)\s+syncShields\(\)\s+armDeadline\(\)/);
  });

  it('tells this process after every shield change it makes', () => {
    for (const name of ['func setShields(', 'func stopBlocking(', 'func startFocus(', 'func cancelFocus(', 'func startEmergencyPass(']) {
      expect(body(name), name).toContain('Self.shieldsChanged()');
    }
    expect(coordinator.match(/Self\.shieldsChanged\(\)/g)).toHaveLength(5);
    expect(body('static func shieldsChanged() {')).toMatch(/DispatchQueue\.main\.async \{\s+NotificationCenter\.default\.post\(name: \.tasklockShieldsChanged, object: nil\)/);
  });

  it('registers a block again when its stored times are no longer the ones iOS holds', () => {
    const stop = body('private func stopOldBlockSchedules(');
    expect(stop).toMatch(/guard approved, let registered = center\.schedule\(for: name\) else \{ return false \}/);
    expect(stop).toContain('sameWeeklyTime(registered.intervalStart, wanted.intervalStart)');
    expect(stop).toContain('sameWeeklyTime(registered.intervalEnd, wanted.intervalEnd)');
    expect(body('private func syncRepeatingSchedules(')).toMatch(/stopOldBlockSchedules\(desired, approved: authorization == \.approved\)\s+defer \{ startNewBlockSchedules\(desired\) \}/);
  });

  it('keeps the monitor from locking during an emergency pass, only when the pass can end by itself', () => {
    expect(body('func startEmergencyPass(')).toMatch(/if startMonitoringFirst\([^\n]+\) == nil \{\s+TaskLockShared\.savePassEnd\(end\)/);
    const monitor = readFileSync(ROOT + 'ios/App/TaskMonitor/DeviceActivityMonitorExtension.swift', 'utf8');
    expect(monitor).toMatch(/blockSnoozed\(activityName: name\) \|\| TaskLockShared\.passRuns\(\) \{ return \}/);
    expect(monitor).toMatch(/setShield\(\.tasks, on: on && !TaskLockShared\.passRuns\(\)/);
    expect(monitor.match(/setShield\(\.tasks/g)).toHaveLength(2);
  });
});
