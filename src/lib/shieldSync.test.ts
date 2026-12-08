import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { desiredShields, planShieldSync, appliesMainShield, shouldSyncNativeSchedules, type ShieldInputs } from './shieldSync';

const inputs = (over: Partial<ShieldInputs> = {}): ShieldInputs => ({
  enabled: true, tasksPending: false, scheduleActive: false, focusActive: false, emergencyActive: false, ...over,
});

const status = (over: Partial<Parameters<typeof planShieldSync>[1]> = {}) => ({
  authorization: 'approved' as const,
  selectionCount: 3,
  tasksBlocking: false,
  scheduleBlocking: false,
  focusBlocking: false,
  ...over,
});

describe('desiredShields', () => {
  it('decides each store on its own', () => {
    expect(desiredShields(inputs({ tasksPending: true }))).toEqual({ tasks: true, schedule: false, focus: false });
    expect(desiredShields(inputs({ scheduleActive: true }))).toEqual({ tasks: false, schedule: true, focus: false });
    expect(desiredShields(inputs({ focusActive: true }))).toEqual({ tasks: false, schedule: false, focus: true });
    expect(desiredShields(inputs({ tasksPending: true, scheduleActive: true, focusActive: true })))
      .toEqual({ tasks: true, schedule: true, focus: true });
  });

  it('keeps a scheduled block shielded when the tasks are done, and the reverse', () => {
    expect(desiredShields(inputs({ tasksPending: false, scheduleActive: true })).schedule).toBe(true);
    expect(desiredShields(inputs({ tasksPending: true, scheduleActive: false })).tasks).toBe(true);
  });

  it('pauses the task lock and scheduled blocks, not focus, during an emergency pass', () => {
    expect(desiredShields(inputs({ tasksPending: true, scheduleActive: true, focusActive: true, emergencyActive: true })))
      .toEqual({ tasks: false, schedule: false, focus: true });
  });

  it('turns tasks and schedules off with the switch, but not focus', () => {
    expect(desiredShields(inputs({ enabled: false, tasksPending: true, scheduleActive: true, focusActive: true })))
      .toEqual({ tasks: false, schedule: false, focus: true });
  });
});

describe('planShieldSync', () => {
  it('does nothing when every store already matches', () => {
    expect(planShieldSync({ tasks: false, schedule: false, focus: false }, status())).toBeNull();
    expect(planShieldSync({ tasks: true, schedule: true, focus: true },
      status({ tasksBlocking: true, scheduleBlocking: true, focusBlocking: true }))).toBeNull();
  });

  it('ending a focus session lifts only the focus store', () => {
    const plan = planShieldSync({ tasks: false, schedule: true, focus: false },
      status({ scheduleBlocking: true, focusBlocking: true }));
    expect(plan).toEqual({ tasks: false, schedule: true, focus: false });
  });

  it('finishing the tasks inside a scheduled block keeps the block shielded', () => {
    const plan = planShieldSync({ tasks: false, schedule: true, focus: false },
      status({ tasksBlocking: true, scheduleBlocking: true }));
    expect(plan).toEqual({ tasks: false, schedule: true, focus: false });
  });

  it('never turns a shield on without apps to block', () => {
    expect(planShieldSync({ tasks: true, schedule: true, focus: false }, status({ selectionCount: 0 }))).toBeNull();
  });

  it('lifts a main-selection shield when there are no apps to block', () => {
    expect(planShieldSync({ tasks: true, schedule: true, focus: false },
      status({ selectionCount: 0, scheduleBlocking: true })))
      .toEqual({ tasks: false, schedule: false, focus: false });
  });

  it('changes nothing while access briefly reads notDetermined at launch, even with every shield up', () => {
    const allUp = { tasksBlocking: true, scheduleBlocking: true, focusBlocking: true };
    // The stored state may not even want them (e.g. judged before a re-read):
    // still no change, so a cold launch can't unlock anything.
    expect(planShieldSync({ tasks: false, schedule: false, focus: false },
      status({ authorization: 'notDetermined', ...allUp }))).toBeNull();
    expect(planShieldSync({ tasks: true, schedule: true, focus: true },
      status({ authorization: 'notDetermined', ...allUp }))).toBeNull();
    expect(planShieldSync({ tasks: true, schedule: true, focus: true },
      status({ authorization: 'notDetermined' }))).toBeNull();
  });

  it('changes nothing when access is denied or unavailable (iOS drops a revoked app\'s shields itself)', () => {
    for (const authorization of ['denied', 'unavailable'] as const) {
      expect(planShieldSync({ tasks: false, schedule: false, focus: false },
        status({ authorization, tasksBlocking: true, focusBlocking: true }))).toBeNull();
      expect(planShieldSync({ tasks: true, schedule: true, focus: true }, status({ authorization }))).toBeNull();
    }
  });

  it('lifts a focus shield left over after its session ended', () => {
    expect(planShieldSync({ tasks: false, schedule: false, focus: false }, status({ focusBlocking: true })))
      .toEqual({ tasks: false, schedule: false, focus: false });
  });
});

describe('appliesMainShield', () => {
  it('is true only when the task lock or a block newly shields the main selection', () => {
    expect(appliesMainShield({ tasks: true, schedule: false, focus: false }, status())).toBe(true);
    expect(appliesMainShield({ tasks: false, schedule: true, focus: false }, status())).toBe(true);
    expect(appliesMainShield({ tasks: true, schedule: false, focus: false }, status({ tasksBlocking: true }))).toBe(false);
    expect(appliesMainShield({ tasks: false, schedule: false, focus: true }, status())).toBe(false);
  });
});

describe('shouldSyncNativeSchedules', () => {
  const ready = { storeReady: true, enabledReady: true, enabled: true };

  it('waits for the stored items and switch', () => {
    expect(shouldSyncNativeSchedules({ ...ready, storeReady: false, authorization: 'approved' })).toBe(false);
    expect(shouldSyncNativeSchedules({ ...ready, enabledReady: false, authorization: 'approved' })).toBe(false);
    expect(shouldSyncNativeSchedules({ ...ready, enabledReady: false, enabled: false, authorization: 'approved' })).toBe(false);
  });

  it("doesn't let a launch-time notDetermined (or the default before the first status) tear the schedules down", () => {
    expect(shouldSyncNativeSchedules({ ...ready, authorization: 'notDetermined' })).toBe(false);
    expect(shouldSyncNativeSchedules({ ...ready, authorization: 'unavailable' })).toBe(false);
  });

  it('syncs on a definite answer', () => {
    expect(shouldSyncNativeSchedules({ ...ready, authorization: 'approved' })).toBe(true);
    expect(shouldSyncNativeSchedules({ ...ready, authorization: 'denied' })).toBe(true);
  });

  it('always lets switching blocking off through, which only disarms', () => {
    for (const authorization of ['approved', 'denied', 'notDetermined', 'unavailable'] as const) {
      expect(shouldSyncNativeSchedules({ ...ready, enabled: false, authorization })).toBe(true);
    }
  });
});

/**
 * The schedules have one driver on a device (P3-04b, step 4): on iOS
 * `ShieldCoordinator.syncSchedules()` registers `tasklock.daily`,
 * `tasklock.time.*` and `tasklock.sched.*`, and App.tsx's two effects return
 * early there, so never two registrars and never none. These read the
 * sources as text and pin the handover's shape; the rules themselves are
 * XCTest's (`BlockerRulesTests`, `ScheduleSyncTests`).
 */
describe('the schedules have one driver on a device (P3-04b, step 4)', () => {
  const read = (path: string) => readFileSync(fileURLToPath(new URL(path, import.meta.url)), 'utf8');
  // The shared enum's name spells the app's: built in parts here, as widgetCompletion.test.ts does.
  const tl = ['Task', 'Lock'].join('');
  const coordinator = read('../../ios/App/App/ShieldCoordinator.swift');
  const plugin = read('../../ios/App/App/ScreenTimePlugin.swift');
  const shared = read(`../../ios/App/Shared/${tl}Shared.swift`);
  const app = read('../App.tsx');
  const screenTime = read('../native/screenTime.ts');

  /** The text from `from` to `to`, checked to have found `from` (an empty slice would pass anything). */
  const slice = (text: string, from: string, to: string) => {
    const part = text.slice(text.indexOf(from), text.indexOf(to));
    expect(part.startsWith(from)).toBe(true);
    return part;
  };

  it("App.tsx's two schedule effects return early where the coordinator drives", () => {
    expect(app).toMatch(/if \(!store\.ready \|\| blockerDrivenNatively\) return;\s+st\.updateScheduledBlocks\(true, store\.scheduledBlocks\)/);
    expect(app).toMatch(/if \(blockerDrivenNatively\) return;\s+if \(!shouldSyncNativeSchedules\(\{/);
    // The browser build's effects keep their bodies behind the guards; computeActiveSchedules (the sync's input) stays the web's until the switch step.
    expect(app).toContain('computeActiveSchedules(');
  });

  it('no page can register a schedule: the two plugin methods are gone', () => {
    for (const name of ['updateSchedule', 'updateScheduledBlocks']) {
      expect(plugin).not.toContain(`CAPPluginMethod(name: "${name}"`);
      expect(plugin).not.toMatch(new RegExp(`func ${name}\\(_ call: CAPPluginCall\\)`));
    }
    expect(plugin).not.toContain('syncSchedules()');
    expect(plugin.match(/ShieldCoordinator\.shared\.(selectionSaved|authorizationAnswered)\(\)/g)).toHaveLength(2);
    expect(screenTime.match(/Browser build only \(P3-04b, step 4\)/g)).toHaveLength(2);
  });

  it('the coordinator registers on the web effects’ events, gated as they were', () => {
    const sync = slice(coordinator, 'func syncSchedules() {', 'private func retrySync()');
    // The blocks first, whatever the switch and the answer say, as the web effect did.
    expect(sync).toMatch(/_ = updateScheduledBlocks\(enabled: true, blocks: blocks\)\s+guard ShieldSync\.shouldSyncNativeSchedules\(storeReady: true, enabledReady: true, enabled: enabled, authorization: authorization\) else/);
    expect(sync).toContain('store.value(Bool.self, for: .screenTimeEnabled) ?? false');
    expect(sync).toContain('let authorization = Self.authorization()');
    // The pending dates from the kit's port of the store's functions, then the midnight and timed families.
    expect(sync).toMatch(/let pending = BlockerRules\.pendingLockSchedules\([\s\S]*?now: now\s+\)\s+\/\/[^\n]*\n\s+_ = try\? updateSchedule\(dates: pending\.dates, enabled: enabled, timedDates: pending\.timedDates\)/);
    // A launch-time notDetermined is read again, with the switch on (the retry itself is pinned below, for both syncs).
    expect(sync).toMatch(/if enabled, authorization == \.notDetermined \{ retrySync\(\) \}/);
    expect(coordinator).toMatch(/DispatchQueue\.main\.asyncAfter\(deadline: \.now\(\) \+ 1\.5, execute: retry\)/);

    // The events: start, the keys, every foreground, the day. (Step 5 added the shield sync on the same events; its own block below holds it.)
    const start = slice(coordinator, 'func start() {', 'private func refreshSnapshots()');
    expect(start).toMatch(/refreshSnapshots\(\)\s+syncSchedules\(\)\s+syncShields\(\)/);
    expect(start).toMatch(/let schedules = Self\.scheduleKeys\.contains\(change\.key\)/);
    expect(coordinator).toMatch(/private func changed\(snapshots: Bool, schedules: Bool, shields: Bool, turns: Bool\) \{\s+if snapshots \{ refreshSnapshots\(\) \}\s+if schedules \{ syncSchedules\(\) \}\s+if shields \{ syncShields\(\) \}\s+if turns \{ armDeadline\(\) \}/);
    expect(start).toMatch(/didBecomeActiveNotification, object: nil, queue: \.main\) \{ \[weak self\] _ in\s+MainActor\.assumeIsolated \{\s+self\?\.refreshSnapshots\(\)\s+self\?\.syncSchedules\(\)\s+self\?\.syncShields\(\)/);
    const keys = slice(coordinator, 'private static let scheduleKeys', 'private var syncRetry');
    for (const key of ['tasks', 'dailies', 'schedules', 'screenTimeEnabled']) expect(keys).toContain(`.${key}`);
    const tick = slice(coordinator, 'private func tick() {', 'private func inputs(now: Date)');
    expect(tick).toMatch(/snapshotDay = today\s+writeShieldSnapshot\(inputs\)\s+syncSchedules\(\)/);

    // The two callers that tell it: a saved main selection, and the plugin's and the onboarding's authorization request.
    expect(plugin).toMatch(/TaskLockShared\.setShield\(context, on: true, selection: result\)\s+\}\s+\/\/[^\n]*\n(?:\s*\/\/[^\n]*\n)*\s+MainActor\.assumeIsolated \{ ShieldCoordinator\.shared\.selectionSaved\(\) \}/);
    expect(plugin).toMatch(/await MainActor\.run \{ ShieldCoordinator\.shared\.authorizationAnswered\(\) \}/);
    expect(read('../../ios/App/App/NativeOnboarding.swift')).toMatch(/refreshStatus\(\)\n\s+(?:\/\/[^\n]*\n\s*)*ShieldCoordinator\.shared\.authorizationAnswered\(\)/);
  });

  it('a switch-off reaches the monitor: the App Group keys are written before either gate, with the arming rule', () => {
    const update = slice(coordinator, 'func updateSchedule(dates: [String], enabled: Bool, timedDates: [String: [String]]) throws -> Bool {', 'func updateScheduledBlocks(enabled: Bool');
    expect(update).toMatch(/TaskLockShared\.saveScheduleInputs\(dates: dates, timedDates: timedDates, enabled: enabled, store: TaskLockShared\.defaults\)\s+let center = DeviceActivityCenter\(\)/);
    expect(update).toMatch(/if enabled && authorization == \.notDetermined \{/);
    expect(update).toContain('let arming = BlockerRules.scheduleArming(');
    expect(update).toMatch(/let shouldMonitorMidnight = arming\.midnight/);
    expect(update).toMatch(/let desiredTimes = arming\.times/);
    expect(update).toContain('center.stopMonitoring([midnight])');
    // The blocks' cross-midnight end weekday is the shared rule's, the one XCTest holds.
    const blocks = slice(coordinator, 'func updateScheduledBlocks(enabled: Bool, blocks: [[String: Any]]) -> Bool {', '// MARK: Focus sessions');
    expect(blocks).toContain(`endComps.weekday = ${tl}Shared.blockEndWeekday(day: day, startMinutes: startMinutes, endMinutes: endMinutes)`);
    expect(blocks).not.toMatch(/endMinutes <= startMinutes/);
    // The three writes, each as the plugin wrote it.
    expect(shared).toMatch(/store\?\.set\(dates, forKey: pendingDatesKey\)\s+if let data = try\? JSONEncoder\(\)\.encode\(timedDates\) \{\s+store\?\.set\(data, forKey: pendingTimedDatesKey\)\s+\}\s+store\?\.set\(enabled, forKey: enabledKey\)/);
  });
});

/**
 * The shield stores have one driver on a device (P3-04b, step 5): on iOS
 * `ShieldCoordinator.syncShields()` plans the three stores from the stored
 * keys, the native Blocker screen is the tab, and no page can set a shield.
 * Read as text, like step 4's; the rules are XCTest's (`ShieldSyncTests`,
 * `BlockerRulesTests`, `BlockerModelTests`).
 */
describe('the shield stores have one driver on a device (P3-04b, step 5)', () => {
  const read = (path: string) => readFileSync(fileURLToPath(new URL(path, import.meta.url)), 'utf8');
  const tl = ['Task', 'Lock'].join('');
  const coordinator = read('../../ios/App/App/ShieldCoordinator.swift');
  const plugin = read('../../ios/App/App/ScreenTimePlugin.swift');
  const slice = (text: string, from: string, to: string) => {
    const part = text.slice(text.indexOf(from), text.indexOf(to));
    expect(part.startsWith(from)).toBe(true);
    return part;
  };

  it('no page can set a shield: the five plugin methods are gone, and the Blocker bridge is registered', () => {
    for (const name of ['setShields', 'stopBlocking', 'startFocus', 'cancelFocus', 'startEmergencyPass']) {
      expect(plugin).not.toContain(`CAPPluginMethod(name: "${name}"`);
      expect(plugin).not.toMatch(new RegExp(`func ${name}\\(_ call: CAPPluginCall\\)`));
    }
    const main = read('../../ios/App/App/MainViewController.swift');
    expect(main).toContain('bridge?.registerPluginInstance(BlockerPlugin())');
    const tasks = read('../../ios/App/App/TasksPlugin.swift');
    expect(tasks).toContain('public let jsName = "Blocker"');
    expect(tasks).toContain('CAPPluginMethod(name: "apply", returnType: CAPPluginReturnPromise)');
    expect(tasks).toContain('CAPPluginMethod(name: "takeFirstShield", returnType: CAPPluginReturnPromise)');
    expect(tasks).toContain('static let firstShieldEvent = "firstShield"');
  });

  it('the coordinator plans the three stores with the web\'s rule, on its keys, and reports the first shield once', () => {
    const sync = slice(coordinator, 'func syncShields() {', 'nonisolated static func status() -> ShieldSync.Status');
    expect(sync).toContain('let status = Self.status()');
    expect(sync).toMatch(/guard let plan = ShieldSync\.plan\(ShieldSync\.desiredShields\(BlockerRules\.blockerInputs\(inputs\)\), status: status\) else \{ return \}/);
    expect(sync).toMatch(/_ = setShields\(tasks: plan\.tasks, schedule: plan\.schedule, focus: plan\.focus\)/);
    expect(sync).toMatch(/if let context = BlockerRules\.mainShieldContext\(plan, status: status\) \{\s+firstShieldApplied\(context, tryNow: false\)/);
    const keys = slice(coordinator, 'private static let syncKeys', 'private var focusSettled');
    for (const key of ['tasks', 'dailies', 'focus', 'schedules', 'strict', 'emergencyPass', 'screenTimeEnabled']) expect(keys).toContain(`.${key}`);
    // At start the old store's handover runs first, before any sync.
    const start = slice(coordinator, 'func start() {', 'private func changed(');
    expect(start.indexOf(`${tl}Shared.migrateLegacyShieldIfNeeded(`)).toBeGreaterThan(-1);
    expect(start.indexOf('migrateLegacyShieldIfNeeded')).toBeLessThan(start.indexOf('syncSchedules()'));
    expect(start.indexOf('migrateLegacyShieldIfNeeded')).toBeLessThan(start.indexOf('syncShields()'));
    expect(plugin).not.toContain('migrateLegacyShieldIfNeeded');
    // The clock reads the stores again only while something could turn, and settles a session that ran out. (The fix round arms the one-shot timer at a day change too.)
    const tick = slice(coordinator, 'private func tick() {', 'private func inputs(now: Date)');
    expect(tick).toMatch(/syncSchedules\(\)\s+syncShields\(\)\s+armDeadline\(\)\s+\} else if !inputs\.scheduledBlocks\.isEmpty \|\| inputs\.focusSession != nil \|\| inputs\.emergencyPass != nil \{\s+syncShields\(\)/);
    expect(tick).toContain('settleFocus(now: inputs.now)');
    const settle = slice(coordinator, 'private func settleFocus(now: Date) {', 'private static let firstShieldKey');
    expect(settle).toMatch(/!BlockerRules\.isFocusActive\(session, now: now\) else \{ return \}\s+focusSettled = session\.id\s+cancelFocus\(\)/);
    expect(settle).toContain('BlockerRules.reportFocusEndIfDue(in: store, now: now)');
  });

  it('a switch-off and every other shield change tell this process, and a focus start reports the first shield', () => {
    expect(coordinator.match(/Self\.shieldsChanged\(\)/g)?.length).toBe(5);
    // Each body, from its declaration to the function's closing brace.
    const bodyOf = (name: string) => {
      const at = coordinator.indexOf(`func ${name}(`);
      expect(at, name).toBeGreaterThan(-1);
      return coordinator.slice(at, coordinator.indexOf('\n    }\n', at));
    };
    for (const name of ['setShields', 'stopBlocking', 'startFocus', 'cancelFocus', 'startEmergencyPass']) {
      expect(bodyOf(name), name).toContain('Self.shieldsChanged()');
    }
    const startFocus = slice(coordinator, 'func startFocus(id:', 'static func dateFromJS(');
    expect(startFocus).toContain(`if ${tl}Shared.isShielding(.focus) { firstShieldApplied("focus", tryNow: seedFromMain) }`);
    const first = slice(coordinator, 'private func firstShieldApplied(', 'private func dropStaleFirstShield(');
    expect(first).toContain('telemetry.trackOnce(.firstShieldApplied, telemetry.firstShieldProps(context: context, tryNow: tryNow))');
    expect(first).toContain('BlockerPlugin.firstShieldApplied(context: context)');
    expect(first).toContain('UserDefaults.standard.set(context, forKey: Self.firstShieldKey)');
    // Taking clears: a value is handed over once.
    const take = slice(coordinator, 'func takeFirstShield() -> String? {', 'private func dropStaleFirstShield(');
    expect(take).toContain('if context != nil { UserDefaults.standard.removeObject(forKey: Self.firstShieldKey) }');
  });

  it('the shell shows the native Blocker screen, which reaches Screen Time through the one implementation', () => {
    const rules = read(`../../ios/App/${tl}Kit/Sources/${tl}Kit/ShellRules.swift`);
    expect(rules).toContain('case blockerScreen');
    expect(rules).toMatch(/case \.blocker: return \.blockerScreen/);
    const view = read('../../ios/App/App/ShellView.swift');
    expect(view).toMatch(/case \.blockerScreen:\s+BlockerScreen\(model: models\.blocker\)/);
    const env = read('../../ios/App/App/TasksEnvironment.swift');
    expect(env).toContain('let blocker = BlockerModel(screenTime: ShellBlockerScreenTime.shared, haptics: haptics, appName: AppBrand.displayName)');
    expect(env).toMatch(/final class ShellBlockerScreenTime: BlockerScreenTime/);
    expect(env).toContain('ShieldCoordinator.shared.stopBlocking()');
    expect(env).toContain('ShieldCoordinator.shared.startEmergencyPass(minutes: minutes)');
    expect(env).toMatch(/\(try\? ShieldCoordinator\.shared\.startFocus\(id: id, endsAt: endsAt, seedFromMain: tryNow\)\) != nil/);
    expect(env).toContain('ShieldCoordinator.shared.cancelFocus()');
    expect(env).toContain('ShieldCoordinator.shared.authorizationAnswered()');
    expect(env).toContain('private final class UIKitHaptics: TasksHaptics, BlockerHaptics');
    expect(env).toContain('UINotificationFeedbackGenerator().notificationOccurred(.warning)');
  });

  it('a launch-time notDetermined is read again: one retry runs both syncs, once', () => {
    // The schedules wait with the switch on; the shields wait whatever the switch says: a lift that is due at launch (the last item done from the widget just before) must not wait for the next foreground.
    const schedules = slice(coordinator, 'func syncSchedules() {', 'private func retrySync()');
    expect(schedules).toMatch(/if enabled, authorization == \.notDetermined \{ retrySync\(\) \}/);
    const shields = slice(coordinator, 'func syncShields() {', 'nonisolated static func status() -> ShieldSync.Status');
    expect(shields).toMatch(/let status = Self\.status\(\)\s+if status\.authorization == \.notDetermined \{ retrySync\(\) \}/);
    // One work item for both: the retry runs the two, so a sync left out of it fails here. Once: the item is still set while the two run, so a reading that is still notDetermined arms nothing (the web refreshed once).
    const retry = slice(coordinator, 'private func retrySync() {', 'private func syncRetried() {');
    expect(retry).toMatch(/guard syncRetry == nil else \{ return \}/);
    expect(retry).toMatch(/DispatchWorkItem \{ \[weak self\] in\s+MainActor\.assumeIsolated \{ self\?\.syncRetried\(\) \}\s+\}/);
    expect(retry).toMatch(/DispatchQueue\.main\.asyncAfter\(deadline: \.now\(\) \+ 1\.5, execute: retry\)/);
    const retried = slice(coordinator, 'private func syncRetried() {', 'func authorizationAnswered()');
    expect(retried).toMatch(/private func syncRetried\(\) \{\s+syncSchedules\(\)\s+syncShields\(\)\s+syncRetry = nil\s+\}/);
    // The schedules' own retry, which re-armed itself every 1.5 s, is gone.
    expect(coordinator).not.toMatch(/retrySchedules|schedulesRetried|schedulesRetry/);
  });

  it('the coordinator acts at the second a session or a pass ends: a one-shot timer over the kit’s deadline', () => {
    // Armed from the store through the kit's rule (XCTest: BlockerRulesTests), cancelled and armed again wherever its inputs can have moved.
    const arm = slice(coordinator, 'private func armDeadline() {', 'private func deadlineReached() {');
    expect(arm).toMatch(/deadlineTimer\?\.invalidate\(\)\s+deadlineTimer = nil/);
    expect(arm).toMatch(/BlockerRules\.nextDeadline\(\s+session: store\.value\(FocusSession\.self, for: \.focus\),\s+emergencyPass: store\.value\(EmergencyPass\.self, for: \.emergencyPass\),\s+now: now\s+\) else \{ return \}/);
    expect(arm).toMatch(/Timer\(timeInterval: deadline\.timeIntervalSince\(now\), repeats: false\) \{ \[weak self\] _ in\s+MainActor\.assumeIsolated \{ self\?\.deadlineReached\(\) \}/);
    expect(arm).toContain('RunLoop.main.add(timer, forMode: .common)');
    // It fires: the session settled (its shield lifted, its end reported once through the marker), the shields read again (the pass's re-lock), and armed for what is stored now.
    const fired = slice(coordinator, 'private func deadlineReached() {', 'private static let firstShieldKey');
    expect(fired).toMatch(/private func deadlineReached\(\) \{\s+deadlineTimer = nil\s+settleFocus\(now: Date\(\)\)\s+syncShields\(\)\s+armDeadline\(\)/);
    // At start and at the foreground, after the settle.
    const start = slice(coordinator, 'func start() {', 'private func refreshSnapshots()');
    expect(start).toMatch(/settleFocus\(now: Date\(\)\)\s+armDeadline\(\)\s+storeObservation = PersistedStore\.shared\.observe/);
    expect(start).toMatch(/self\?\.settleFocus\(now: Date\(\)\)\s+self\?\.armDeadline\(\)/);
    // On a change of the session or the pass, and at a day change.
    expect(start).toMatch(/let turns = Self\.deadlineKeys\.contains\(change\.key\)/);
    expect(start).toMatch(/changed\(snapshots: snapshots, schedules: schedules, shields: shields, turns: turns\)/);
    const keys = slice(coordinator, 'private static let deadlineKeys', 'private var deadlineTimer');
    for (const key of ['focus', 'emergencyPass']) expect(keys).toContain(`.${key}`);
    const tick = slice(coordinator, 'private func tick() {', 'private func inputs(now: Date)');
    expect(tick).toMatch(/syncSchedules\(\)\s+syncShields\(\)\s+armDeadline\(\)/);
    // Whatever the timer does, a start never loses the end of the session it writes over: the writer reports it first, so the screen's model and the bridge both get it.
    const writers = read(`../../ios/App/${tl}Kit/Sources/${tl}Kit/BlockerWriters.swift`);
    const writer = slice(writers, 'public static func startFocus(durationMinutes', 'public static func cancelFocus(');
    expect(writer).toMatch(/let events = try reportFocusEndIfDue\(in: store, now: now\)\.map \{ \[\$0, started\] \} \?\? \[started\]\s+let session = createFocusSession/);
  });
});
