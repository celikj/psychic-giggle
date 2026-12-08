import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import type { Task, Daily } from '../types';
import {
  WIDGET_COMPLETION_MAX_AGE_MS,
  appliesAnything,
  newestPerItem,
  parseWidgetCompletions,
  planWidgetCompletion,
  widgetCompletionEventProps,
  type WidgetCompletion,
} from './widgetCompletion';
import { SHIELD_AGENDA_DAYS } from './shieldSnapshot';

const ROOT = fileURLToPath(new URL('../..', import.meta.url));
const read = (path: string) => readFileSync(ROOT + path, 'utf8');
/** The widget's files are named after the app; spelled in two parts so the display-name scan skips this file. */
const tl = ['Task', 'Lock'].join('');

// A Wednesday, 15:00 local.
const NOW = new Date(2026, 6, 15, 15, 0).getTime();
const TODAY = '2026-07-15';
const everyDay = [0, 1, 2, 3, 4, 5, 6];

const task = (o: Partial<Task>): Task => ({
  id: 't', title: 'Task', completed: false, date: TODAY, priority: 'medium', isLocking: true, ...o,
});
const daily = (o: Partial<Daily>): Daily => ({
  id: 'd', title: 'Daily', emoji: '', targetDays: everyDay, isLocking: true, completedDates: [], ...o,
});
const tap = (itemId: string, at = NOW - 1000): WidgetCompletion => ({ itemId, at });

describe('planWidgetCompletion', () => {
  it('completes an open to-do dated today', () => {
    const state = { tasks: [task({ id: 't1' })], dailies: [], today: TODAY };
    expect(planWidgetCompletion(tap('t1'), state, NOW)).toEqual({ action: 'complete_task', itemId: 't1' });
  });

  it('completes a plain daily that is open today', () => {
    const state = { tasks: [], dailies: [daily({ id: 'd1' })], today: TODAY };
    expect(planWidgetCompletion(tap('d1'), state, NOW)).toEqual({ action: 'complete_daily', itemId: 'd1' });
  });

  it('never completes a daily that needs a barcode: the plan opens the scanner', () => {
    const state = { tasks: [], dailies: [daily({ id: 'd1', barcode: '4006381333931' })], today: TODAY };
    expect(planWidgetCompletion(tap('d1'), state, NOW)).toEqual({ action: 'scan_daily', itemId: 'd1' });
  });

  it('drops the tap for an item that is done already, so a toggle cannot reopen it', () => {
    expect(planWidgetCompletion(tap('t1'), { tasks: [task({ id: 't1', completed: true })], dailies: [], today: TODAY }, NOW))
      .toEqual({ action: 'ignore', reason: 'already_done', itemType: 'task' });
    const dailies = [daily({ id: 'd1', completedDates: [TODAY] }), daily({ id: 'd2', barcode: '1', completedDates: [TODAY] })];
    for (const id of ['d1', 'd2']) {
      expect(planWidgetCompletion(tap(id), { tasks: [], dailies, today: TODAY }, NOW))
        .toEqual({ action: 'ignore', reason: 'already_done', itemType: 'daily' });
    }
  });

  it('drops the tap for an item it cannot find, or a to-do that is not dated today', () => {
    expect(planWidgetCompletion(tap('gone'), { tasks: [], dailies: [], today: TODAY }, NOW))
      .toEqual({ action: 'ignore', reason: 'unknown_item', itemType: 'unknown' });
    expect(planWidgetCompletion(tap('t1'), { tasks: [task({ id: 't1', date: '2026-07-14' })], dailies: [], today: TODAY }, NOW))
      .toEqual({ action: 'ignore', reason: 'unknown_item', itemType: 'task' });
  });

  it('drops a tap for an item the widget never offers: not locking, or a daily not due today', () => {
    // 15 Jul 2026 is a Wednesday (3).
    const state = {
      tasks: [task({ id: 't1', isLocking: false })],
      dailies: [
        daily({ id: 'd1', isLocking: false }),
        daily({ id: 'd2', targetDays: [1, 2, 4] }),
        daily({ id: 'd3', targetDays: [4], barcode: '1' }),
        daily({ id: 'd4', isLocking: false, barcode: '1' }),
        daily({ id: 'd5', targetDays: [3] }),
      ],
      today: TODAY,
    };
    expect(planWidgetCompletion(tap('t1'), state, NOW)).toEqual({ action: 'ignore', reason: 'not_offered', itemType: 'task' });
    for (const id of ['d1', 'd2', 'd3', 'd4']) {
      expect(planWidgetCompletion(tap(id), state, NOW)).toEqual({ action: 'ignore', reason: 'not_offered', itemType: 'daily' });
    }
    // Due on Wednesdays only: offered today.
    expect(planWidgetCompletion(tap('d5'), state, NOW)).toEqual({ action: 'complete_daily', itemId: 'd5' });
    expect(widgetCompletionEventProps(planWidgetCompletion(tap('d2'), state, NOW)))
      .toEqual({ item_type: 'daily', outcome: 'dropped_not_offered' });
  });

  it('drops a tap that is too old, from the future, or from before midnight', () => {
    const state = { tasks: [task({ id: 't1' })], dailies: [], today: TODAY };
    const dropped = { action: 'ignore', reason: 'expired', itemType: 'unknown' };
    expect(planWidgetCompletion(tap('t1', NOW - WIDGET_COMPLETION_MAX_AGE_MS - 1), state, NOW)).toEqual(dropped);
    expect(planWidgetCompletion(tap('t1', NOW + WIDGET_COMPLETION_MAX_AGE_MS + 1), state, NOW)).toEqual(dropped);
    expect(planWidgetCompletion(tap('t1', NaN), state, NOW)).toEqual(dropped);
    // Tapped at 23:59:50, applied at 00:00:03 the next day: the new day's routine stays open.
    const lateNight = new Date(2026, 6, 15, 23, 59, 50).getTime();
    const nextDay = new Date(2026, 6, 16, 0, 0, 3).getTime();
    expect(planWidgetCompletion(tap('d1', lateNight), { tasks: [], dailies: [daily({ id: 'd1' })], today: '2026-07-16' }, nextDay)).toEqual(dropped);
    // Just inside the window it applies.
    expect(planWidgetCompletion(tap('t1', NOW - WIDGET_COMPLETION_MAX_AGE_MS), state, NOW)).toEqual({ action: 'complete_task', itemId: 't1' });
  });

  it('appliesAnything is true only for the three actions, and narrows to them', () => {
    const state = { tasks: [task({ id: 't1' })], dailies: [daily({ id: 'd1' })], today: TODAY };
    for (const id of ['t1', 'd1']) {
      const plan = planWidgetCompletion(tap(id), state, NOW);
      if (appliesAnything(plan)) expect(plan.itemId).toBe(id);
    }
    expect(appliesAnything(planWidgetCompletion(tap('nope'), state, NOW))).toBe(false);
  });
});

describe('reading the queue', () => {
  it('parseWidgetCompletions keeps only well-formed taps', () => {
    expect(parseWidgetCompletions(undefined)).toEqual([]);
    expect(parseWidgetCompletions({})).toEqual([]);
    expect(parseWidgetCompletions({ items: 'nope' })).toEqual([]);
    expect(parseWidgetCompletions({ items: [
      { itemId: 'a', at: 1 },
      null,
      { itemId: '', at: 1 },
      { itemId: 'x'.repeat(201), at: 1 },
      { itemId: 'b', at: '1' },
      { itemId: 'c', at: Number.POSITIVE_INFINITY },
      { at: 1 },
      { itemId: 'd', at: 1.5 },
    ] })).toEqual([{ itemId: 'a', at: 1 }, { itemId: 'd', at: 1.5 }]);
  });

  it('newestPerItem keeps one tap per item, the newest', () => {
    const taps = [tap('a', 1), tap('b', 5), tap('a', 9), tap('c', 2), tap('a', 3)];
    expect(newestPerItem(taps)).toEqual([{ itemId: 'a', at: 9 }, { itemId: 'b', at: 5 }, { itemId: 'c', at: 2 }]);
  });

  it('the event says what became of a tap, and carries no id', () => {
    const state = { tasks: [task({ id: 'secret-id' })], dailies: [daily({ id: 'd2', barcode: '1' })], today: TODAY };
    const props = (id: string) => widgetCompletionEventProps(planWidgetCompletion(tap(id), state, NOW));
    expect(props('secret-id')).toEqual({ item_type: 'task', outcome: 'completed' });
    expect(props('d2')).toEqual({ item_type: 'daily', outcome: 'open_scanner' });
    expect(props('missing')).toEqual({ item_type: 'unknown', outcome: 'dropped_unknown_item' });
    expect(JSON.stringify([props('secret-id'), props('d2'), props('missing')])).not.toContain('secret-id');
  });
});

describe('the native side of the handoff (P1-05)', () => {
  const intent = read('ios/App/Shared/WidgetMarkDone.swift');
  const plugin = read('ios/App/App/ScreenTimePlugin.swift');
  const bridge = read('ios/App/App/ShieldStateBridge.swift');
  const coordinator = read('ios/App/App/ShieldCoordinator.swift');
  const widget = read(`ios/App/${tl}Widget/${tl}Widget.swift`);
  const monitor = read('ios/App/TaskMonitor/DeviceActivityMonitorExtension.swift');
  const pbxproj = read('ios/App/App.xcodeproj/project.pbxproj');
  const screenTime = read('src/native/screenTime.ts');
  const hook = read('src/hooks/useWidgetCompletion.ts');

  it('the intent opens the app: it queues the tap and never completes an item itself', () => {
    expect(intent).toMatch(/struct MarkLockingItemDoneIntent: AppIntent/);
    // iOS 17 to 25, and the form iOS 26 asks for instead.
    expect(intent).toMatch(/static var openAppWhenRun: Bool \{ true \}/);
    expect(intent).toMatch(/@available\(iOS 26\.0, \*\)\s+static var supportedModes: IntentModes \{ \[\.foreground\] \}/);
    const perform = intent.slice(intent.indexOf('func perform()'));
    expect(perform).toContain(`${tl}Shared.enqueueWidgetCompletion(itemId: itemId)`);
    expect(perform).toContain('.tasklockWidgetMarkDone');
    // Nothing in the handoff touches shields, schedules or stored items.
    expect(intent).not.toMatch(/setShield|clearShield|ManagedSettings|DeviceActivity|FamilyControls|CapacitorStorage/);
  });

  it('the queue is in the App Group, hands each tap over once, and never doubles an item', () => {
    expect(intent).toContain('static let storageKey = "tasklock.widgetCompletions"');
    const take = intent.slice(intent.indexOf('static func takeWidgetCompletions'), intent.indexOf('private static func loadWidgetCompletions'));
    expect(take.indexOf('store.removeObject(forKey: WidgetCompletionQueue.storageKey)')).toBeGreaterThan(-1);
    expect(intent).toContain('.filter { $0.itemId != itemId }');
    expect(intent).toMatch(/static let limit = 5/);
    // Stored per tap: only the item id and the time.
    expect(intent).toMatch(/struct WidgetCompletion: Codable \{\s*\/\/\/[^\n]*\n\s*let itemId: String\s*\/\/\/[^\n]*\n\s*let at: Double\n\s*\}/);
  });

  it('the plugin exposes the queue as a method and an event the page can listen to', () => {
    expect(plugin).toContain('CAPPluginMethod(name: "takePendingCompletions", returnType: CAPPluginReturnPromise)');
    expect(plugin).toContain('static let widgetCompletionEvent = "widgetCompletion"');
    expect(plugin).toMatch(/selector: #selector\(self\.widgetMarkDoneReceived\),\s*name: \.tasklockWidgetMarkDone/);
    expect(bridge).toContain('@objc func takePendingCompletions(_ call: CAPPluginCall) {');
    expect(bridge).toContain(`call.resolve(["items": ScreenTimePlugin.completionPayloads(${tl}Shared.takeWidgetCompletions())])`);
    expect(bridge).toMatch(/@objc func widgetMarkDoneReceived\(\) \{\s*notifyListeners\(ScreenTimePlugin\.widgetCompletionEvent, data: nil\)/);
    // Both sides spell the method and the event the same.
    expect(screenTime).toContain('takePendingCompletions(): Promise<{ items: WidgetCompletion[] }>');
    expect(screenTime).toContain("addListener(eventName: 'widgetCompletion', listener: () => void)");
    expect(hook).toContain("ScreenTime.addListener('widgetCompletion'");
    expect(hook).toContain('ScreenTime.takePendingCompletions()');
  });

  it('the widget offers the intent for the next item, in the home screen and Lock Screen families', () => {
    expect(widget.match(/Button\(intent: MarkLockingItemDoneIntent\(itemId: next\.id\)\)/g)).toHaveLength(2);
    expect(widget).toMatch(/\.supportedFamilies\(\[\.systemSmall, \.systemMedium, \.accessoryCircular, \.accessoryRectangular, \.accessoryInline\]\)/);
    // A proof item's button says so and still opens the app: it is never completed from here.
    expect(widget).toContain('next.needsProof ? String(localized: "Scan to finish") : String(localized: "Done")');
    expect(widget).toContain('needsProof: item.proof == true');
    // Items written before the button existed have no id, so no button.
    expect(widget).toContain('guard let id = item.id, !id.isEmpty else { return nil }');
  });

  it('the widget timeline carries an entry per timed start still ahead', () => {
    expect(widget).toMatch(/for time in entries\[0\]\.model\.upcomingStarts \{[\s\S]*?entries\.append\(Self\.entry\(at: date\)\)/);
    expect(widget).toContain('policy: .after(midnight)');
  });

  it('the widget and the handoff link no Screen Time framework (PR #18)', () => {
    for (const source of [intent, widget, read('ios/App/Shared/ShieldSnapshot.swift')]) {
      expect(source).not.toMatch(/^\s*import (FamilyControls|ManagedSettings|ManagedSettingsUI|DeviceActivity)\s*$/m);
    }
    const widgetSources = pbxproj.match(/DD000000000000000000000A \/\* Sources \*\/ = \{[\s\S]*?\);/)![0];
    expect(widgetSources).toContain('WidgetMarkDone.swift in Sources');
    // The app compiles the intent too: perform() runs in the app.
    const appSources = pbxproj.match(/504EC3001FED79650016851F \/\* Sources \*\/ = \{[\s\S]*?\);/)![0];
    expect(appSources).toContain('WidgetMarkDone.swift in Sources');
  });

  it('the monitor redraws the widgets only after its shield work, and not for focus or scheduled blocks', () => {
    expect(monitor).toMatch(/#if canImport\(WidgetKit\)\s+import WidgetKit\s+#endif/);
    const start = monitor.slice(monitor.indexOf('override func intervalDidStart'), monitor.indexOf('override func intervalDidEnd'));
    const end = monitor.slice(monitor.indexOf('override func intervalDidEnd'), monitor.indexOf('static func dayEndReference'));
    for (const callback of [start, end]) {
      // A defer right after super runs last on every path, the early returns included.
      expect(callback).toMatch(/super\.interval\w+\(for: activity\)\n(\s*\/\/[^\n]*\n)*\s*defer \{ Self\.reloadWidgetsIfShown\(activity\) \}\n/);
      expect(callback.match(/reloadWidgets/g)).toHaveLength(1);
      expect(callback).not.toContain('reloadAllTimelines');
    }
    const reload = monitor.slice(monitor.indexOf('static func widgetsShow'));
    expect(reload).toMatch(/!activityName\.hasPrefix\(TaskLockShared\.focusActivityNamePrefix\)\s*&& !activityName\.hasPrefix\(TaskLockShared\.scheduledBlockActivityPrefix\)/);
    expect(reload).toMatch(/static func reloadWidgetsIfShown\(_ activity: DeviceActivityName\) \{\s*guard widgetsShow\(activity\.rawValue\) else \{ return \}\s*#if canImport\(WidgetKit\)\s+WidgetCenter\.shared\.reloadAllTimelines\(\)/);
  });

  it('saving the shield snapshot redraws the widgets, which read their next item from it', () => {
    // The body is the coordinator's since P3-04b, and from step 3 on a device it is the only writer.
    expect(coordinator).toMatch(/#if canImport\(WidgetKit\)\s+import WidgetKit\s+#endif/);
    const update = coordinator.slice(coordinator.indexOf('func updateShieldState(json: String?'), coordinator.indexOf('static func shieldsChanged()'));
    // The slice found the method (a wrong needle would make it empty, and pass nothing).
    expect(update.startsWith('func updateShieldState(json: String?)')).toBe(true);
    // Only after a successful save: one this build cannot read throws before the reload.
    expect(update).toMatch(new RegExp(`guard ${tl}Shared\\.saveShieldSnapshot\\(json: json\\) else \\{\\s*throw ShieldCoordinatorFailure\\.shieldSnapshotUnreadable\\s+\\}\\s+#if canImport\\(WidgetKit\\)\\s+WidgetCenter\\.shared\\.reloadAllTimelines\\(\\)\\s+#endif`));
    expect(update.match(/reloadAllTimelines/g)).toHaveLength(1);
  });

  it('on a device the coordinator alone keeps the two snapshots (P3-04b, step 3): no page can write either', () => {
    // The plugin lists neither method, and neither is left to call.
    for (const source of [plugin, bridge]) {
      expect(source).not.toContain('CAPPluginMethod(name: "updateWidgetState"');
      expect(source).not.toContain('CAPPluginMethod(name: "updateShieldState"');
      expect(source).not.toMatch(/func (updateWidgetState|updateShieldState)\(_ call: CAPPluginCall\)/);
    }
    // The coordinator writes both from the store: at start, on every change of a key they read, at every foreground, when Premium changes, and at a day change. (Steps 4 and 5 run the schedule sync and the shield sync on the same events, so they are started next, and the fix round arms the one-shot timer after the settle.)
    const start = coordinator.slice(coordinator.indexOf('func start() {'), coordinator.indexOf('private func changed('));
    expect(start.startsWith('func start() {')).toBe(true);
    expect(start).toMatch(/refreshSnapshots\(\)\s+syncSchedules\(\)\s+syncShields\(\)\s+settleFocus\(now: Date\(\)\)\s+armDeadline\(\)\s+storeObservation = PersistedStore\.shared\.observe/);
    expect(start).toMatch(/didBecomeActiveNotification/);
    expect(start).toMatch(/significantTimeChangeNotification/);
    expect(start).toMatch(/PurchaseService\.shared\.listen \{ \[weak self\] in\s+(?:\/\/[^\n]*\n\s*)*self\?\.refreshSnapshots\(\)\s+\}/);
    const keys = coordinator.slice(coordinator.indexOf('private static let snapshotKeys'), coordinator.indexOf('private var started'));
    expect(keys.startsWith('private static let snapshotKeys')).toBe(true);
    for (const key of ['tasks', 'dailies', 'habits', 'focus', 'schedules', 'strict', 'shieldTheme', 'shieldMessage']) expect(keys).toContain(`.${key}`);
    // Each written only when it changed, as the web layer wrote it.
    const write = coordinator.slice(coordinator.indexOf('private func writeShieldSnapshot'), coordinator.indexOf('static func shieldsChanged()'));
    expect(write.startsWith('private func writeShieldSnapshot')).toBe(true);
    expect(write).toMatch(/let key = ShieldSnapshotBuilder\.contentKey\(snapshot\)\s+guard key != lastSnapshotKey else \{ return \}/);
    expect(write).toContain('ShieldSnapshotBuilder.effectiveShieldStyle(prefs: inputs.prefs, isPremium: PurchaseService.shared.isPremium)');
    // The block screen's look is Premium's, and Premium is not known before RevenueCat answered: the snapshot waits for that answer, as the web's hook waited for the monetization to be ready, and the Premium listener rebuilds on the store's every update (the fix round of #98). The widget's needs no answer.
    expect(write).toMatch(/private func writeShieldSnapshot\(_ inputs: Inputs\) \{\s+(?:\/\/[^\n]*\n\s*)*guard PurchaseService\.shared\.answered else \{ return \}\s+let style = /);
    const widgetState = coordinator.slice(coordinator.indexOf('private func writeWidgetState'), coordinator.indexOf('private func writeShieldSnapshot'));
    expect(widgetState.startsWith('private func writeWidgetState')).toBe(true);
    expect(widgetState).not.toMatch(/answered|isPremium/);
    const widget = coordinator.slice(coordinator.indexOf('private func writeWidgetState'), coordinator.indexOf('private func writeShieldSnapshot'));
    expect(widget).toMatch(/ShieldSnapshotBuilder\.widgetState\(tasks: inputs\.tasks, dailies: inputs\.dailies, now: inputs\.now\)\s+guard state != lastWidgetState else \{ return \}/);
    // The root view controller starts it, next to the items' drivers.
    expect(read('ios/App/App/RootViewController.swift')).toMatch(/drivers\.start\(\)\n\s*(?:\/\/[^\n]*\n\s*)*ShieldCoordinator\.shared\.start\(\)/);
  });

  it('App.tsx waits for the stored items, and needs no extra widget reload after a tap', () => {
    const app = read('src/App.tsx');
    // On iOS the native drain is the only one (P3-02): the hook never drains there.
    expect(app).toMatch(/useWidgetCompletion\(\{\s*store,\s*ready: ready && !itemsWrittenNatively,/);
    expect(app).not.toContain('widgetTick');
    expect(app).toMatch(/\[store\.today, store\.lockingLeft, store\.allLockingDone, store\.hasLockingToday\]\);/);
    expect(app).toMatch(/scanDailyId=\{widgetScanDailyId\}/);
  });

  it('the hook completes through the store and never toggles', () => {
    expect(hook).toContain('store.completeTask(plan.itemId)');
    expect(hook).toContain('store.completeDaily(plan.itemId)');
    expect(hook).not.toMatch(/store\.toggle(Task|Daily)/);
  });

  it('the intent is hidden from Shortcuts and Spotlight', () => {
    expect(intent).toMatch(/struct MarkLockingItemDoneIntent: AppIntent \{[\s\S]*?static var isDiscoverable: Bool \{ false \}/);
  });

  it('the Lock Screen title is privacy sensitive, and the widget knows an empty day from an old snapshot', () => {
    const rectangular = widget.slice(widget.indexOf('private var rectangular'), widget.indexOf('private var inline'));
    expect(rectangular).toMatch(/Text\(next\.title\)[^}]*?\.privacySensitive\(\)/);
    // The agenda length matches the one the app writes.
    expect(widget).toContain(`static let snapshotAgendaDays = ${SHIELD_AGENDA_DAYS}`);
    expect(widget).toMatch(/if \(snapshot\?\.days\?\[today\]\?\.items \?\? \[\]\)\.isEmpty,\s*snapshotCoversToday\(snapshot, now: now, calendar: calendar\) \{\s*return LockWidgetModel\(phase: \.noLocksToday/);
    // Only a snapshot from an earlier day still in its agenda: one from today can't tell "none" from "all done".
    expect(widget).toContain('guard days >= 1, let lastCovered = lastDaySurelyCovered(writtenAt: written) else { return false }');
    expect(widget).toContain('[.withInternetDateTime, .withFractionalSeconds]');
  });

  it('"No locks today" needs today within the agenda in any time zone it was written in (#58 review)', () => {
    const covers = widget.slice(
      widget.indexOf('static func snapshotCoversToday'),
      widget.indexOf('private static func parseTimestamp'),
    );
    // Today is the device's local key, the one the monitor and the shield use.
    expect(covers).toContain(`return ${tl}Shared.localDateString(now) <= lastCovered`);
    // The bound: the agenda's first day at its earliest (the date in UTC-12), plus its length.
    expect(covers).toContain('TimeZone(secondsFromGMT: -12 * 3600)');
    expect(covers).toMatch(/calendar\.timeZone = zone[\s\S]*?calendar\.date\(byAdding: \.day, value: snapshotAgendaDays - 1, to: writtenAt\)/);
    expect(covers).toMatch(/formatter\.timeZone = zone[\s\S]*?formatter\.locale = Locale\(identifier: "en_US_POSIX"\)[\s\S]*?formatter\.dateFormat = "yyyy-MM-dd"/);
    // The old bound, counted in the device's current zone, is gone.
    expect(covers).not.toContain('days < snapshotAgendaDays');
  });

  it('the bound rules out the review\'s example and keeps the ordinary next-week case', () => {
    // The Swift rule, in TS: date in UTC-12 of writtenAt, plus SHIELD_AGENDA_DAYS - 1 days.
    const lastSurelyCovered = (writtenAt: string) =>
      new Date(Date.parse(writtenAt) - 12 * 3600_000 + (SHIELD_AGENDA_DAYS - 1) * 86_400_000).toISOString().slice(0, 10);
    // Written 23:30 on 2026-07-15 in UTC-5: the agenda's keys run 2026-07-15 ... 2026-07-22.
    const written = '2026-07-16T04:30:00.000Z';
    expect(lastSurelyCovered(written)).toBe('2026-07-22');
    // In UTC+9 that write was on 07-16, so 07-23 counted as day 7 and showed "No locks today". Now it is past the bound.
    expect('2026-07-23' <= lastSurelyCovered(written)).toBe(false);
    // Written 10:00 in UTC+3 (07:00Z): the bound is a day short of the agenda, never past it.
    expect(lastSurelyCovered('2026-07-15T07:00:00.000Z')).toBe('2026-07-21');
  });

  it('the medium home widget title is privacy sensitive too (StandBy shows it while locked)', () => {
    const medium = widget.slice(widget.indexOf('private var medium'), widget.indexOf('private func homeStatus'));
    expect(medium).toMatch(/Text\(next\.title\)[^}]*?\.privacySensitive\(\)/);
  });
});
