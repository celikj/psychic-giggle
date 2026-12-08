// Regenerates, from the TypeScript reference each is generated from, every
// fixture under src/lib/__fixtures__/ that both test layers are held to.
// Vitest checks the TypeScript against the file, and a Swift test class in
// ios/App/TaskLockTests holds its port to the same bytes, so change a rule in
// the module, add its cases below, and run:
//
//   node scripts/gen-fixtures.mjs
//
// The outputs, in the order they are written:
//   onboarding-flow.json   src/lib/nativeOnboardingPlan.ts
//                          nativeOnboardingPlan.test.ts, OnboardingFlowTests.swift
//   screen-time-auth.json  src/lib/screenTimeAuth.ts
//                          screenTimeAuth.test.ts, ScreenTimeAuthClassifierTests.swift
//   trial-reminder.json    src/lib/trialTimeline.ts and src/lib/trialReminder.ts (TZ = America/New_York)
//                          trialReminder.fixture.test.ts, TrialReminderTests.swift
//   task-actions.json      src/lib/taskActions.ts, src/lib/storeLogic.ts and src/lib/monetization.ts
//                          taskActions.fixture.test.ts, TaskRulesTests.swift
//   weekly-report.json     src/lib/nativeWeeklyReportPlan.ts
//                          weeklyReport.fixture.test.ts, WeeklyReportRulesTests (PaywallRulesTests.swift)
//   item-rules.json        src/lib/itemActions.ts, storeLogic.ts streaks, streakInsurance.ts, widgetCompletion.ts, starterPlan.ts
//                          itemRules.fixture.test.ts (ItemRules.swift, WidgetCompletionRules.swift)
//   first-unlock.json      src/lib/paywallTiming.ts (stepUnlockWatch, shouldOfferAfterUnlock, countCompletedLocking)
//                          paywallTiming.fixture.test.ts, FirstUnlockRulesTests in TasksModelTests.swift
//   stats.json             src/lib/monthlyStats.ts, src/lib/statsView.ts and storeLogic.ts's weekly stats (TZ = America/New_York)
//                          stats.fixture.test.ts, TaskRulesTests.swift (StatsRules.swift)
//   blocker-rules.json     src/lib/shieldSync.ts, src/lib/focusSessions.ts, storeLogic.ts's pending dates,
//                          src/lib/blockerActions.ts, src/lib/nativeBlockerPlan.ts, src/lib/shieldSnapshot.ts
//                          and src/lib/shieldThemes.ts (TZ = America/New_York)
//                          blockerRules.fixture.test.ts (ShieldSync.swift, BlockerRules.swift, BlockerModel.swift
//                          and ShieldSnapshotBuilder.swift; P3-04b)
//   settings.json         src/lib/reminderHash.ts, src/lib/notificationTimes.ts, src/lib/backup.ts
//                          and src/lib/shieldThemes.ts (TZ = America/New_York)
//                          settings.fixture.test.ts, TrialReminderTests.swift and StoredValueLeniencyTests.swift
//                          (Reminders.swift, BackupArchive.swift and ShieldSettingsRules.swift; P3-06)
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';

const root = fileURLToPath(new URL('..', import.meta.url));
async function load(entry) {
  const bundled = await build({
    entryPoints: [`${root}/${entry}`],
    bundle: true, format: 'esm', platform: 'node', write: false, logLevel: 'warning',
    // Modules that read Vite's env (telemetry keys) see none, as in a test.
    define: { 'import.meta.env': '{}' },
  });
  return import(`data:text/javascript;base64,${Buffer.from(bundled.outputFiles[0].text).toString('base64')}`);
}
const m = await load('src/lib/nativeOnboardingPlan.ts');
const out = `${root}/src/lib/__fixtures__/onboarding-flow.json`;

const next = { type: 'next' };
const back = { type: 'back' };
const skip = { type: 'skip' };
const later = { type: 'setup_later' };
const configured = { type: 'setup_done', authorization: 'approved', selectionCount: 1 };
const granted = { type: 'auth_result', result: { outcome: 'granted' } };
const denied = { type: 'auth_result', result: { outcome: 'denied', code: 'canceled', message: 'denied message' } };
const failed = { type: 'auth_result', result: { outcome: 'failed', code: 'noPasscode', message: 'failed message' } };
const item = tryNow => ({ type: 'first_item_done', tryNow });
const tried = outcome => ({ type: 'try_now_done', outcome });
const nexts = n => Array.from({ length: n }, () => next);

const sequences = [
  ['start', 'first_run', []],
  ['start replay', 'replay', []],
  ['configured first run', 'first_run', [...nexts(5), configured, item('offer'), tried('started')]],
  ['through the plan to setup', 'first_run', nexts(5)],
  ['next is ignored on setup', 'first_run', [...nexts(6)]],
  ['skip from the first step', 'first_run', [skip]],
  ['skip from a later step', 'first_run', [...nexts(4), skip]],
  ['setup needs apps', 'first_run', [skip, { ...configured, selectionCount: 0 }]],
  ['setup needs approval', 'first_run', [skip, { ...configured, authorization: 'denied' }]],
  ['denial keeps setup', 'first_run', [skip, denied]],
  ['retry after denial', 'first_run', [skip, denied, failed]],
  ['granted, then configured', 'first_run', [skip, denied, granted, configured]],
  ['set up later after denial', 'first_run', [skip, denied, later]],
  ['set up later, no eligibility', 'first_run', [skip, denied, later, item('none')]],
  ['set up later, apps chosen on the first-item step', 'first_run', [skip, granted, later, item('offer')]],
  ['no eligibility after setup', 'first_run', [skip, configured, item('none')]],
  ['try now preset: running', 'first_run', [skip, configured, item('running')]],
  ['try now preset: locked', 'first_run', [skip, configured, item('locked')]],
  ['try now preset: offer', 'first_run', [skip, configured, item('offer')]],
  ['try now declined', 'first_run', [skip, configured, item('offer'), tried('declined')]],
  ['try now locked by item', 'first_run', [skip, configured, item('locked'), tried('locked_by_item')]],
  ['done ignores everything', 'first_run', [skip, configured, item('none'), next, back, skip, later, configured, item('offer'), tried('started')]],
  ['replay ends after setup (configured)', 'replay', [skip, configured]],
  ['replay ends after setup (later)', 'replay', [skip, later]],
  ['back at the first step', 'first_run', [back]],
  ['back within the plan', 'first_run', [next, next, back]],
  ['back from setup', 'first_run', [...nexts(5), back]],
  ['back from setup after an auth result', 'first_run', [...nexts(5), denied, back]],
  ['no back after skip', 'first_run', [skip, back]],
  ['back in a replay', 'replay', [...nexts(5), back]],
  ['no back on the first item', 'first_run', [skip, configured, back]],
  ['no back on try now', 'first_run', [skip, configured, item('offer'), back]],
  ['plan ignores step actions', 'first_run', [granted, configured, later, item('offer'), tried('started')]],
  ['try now ignores other actions', 'first_run', [skip, configured, item('offer'), next, skip, later, configured, granted, item('offer')]],
  ['first item ignores other actions', 'first_run', [skip, configured, next, skip, later, granted, configured, tried('started')]],
  ['setup again after back clears the result', 'first_run', [...nexts(5), denied, back, next]],
  ['skip after back from setup', 'first_run', [...nexts(5), back, skip]],
  ['refused back after skip keeps the result', 'first_run', [skip, failed, back]],
  ['setup needs approval, not notDetermined', 'first_run', [skip, { ...configured, authorization: 'notDetermined' }]],
  ['setup needs approval, not unavailable', 'first_run', [skip, { ...configured, authorization: 'unavailable', selectionCount: 3 }]],
];

const run = (mode, actions) => actions.reduce(m.advanceOnboarding, m.startOnboarding(mode));

const transitions = sequences.map(([name, mode, actions]) => ({ name, mode, actions, expect: run(mode, actions) }));

const milestones = [
  ['completed', 'first_run', [...nexts(5), configured, item('offer'), tried('started')], 'typed'],
  ['skipped, declined', 'first_run', [skip, configured, item('offer'), tried('declined')], 'suggestion'],
  ['skipped, locked by item', 'first_run', [skip, configured, item('locked'), tried('locked_by_item')], 'suggestion'],
  ['nothing set up', 'first_run', [skip, later, item('none')], 'none'],
  ['incomplete', 'first_run', [skip, configured], 'none'],
  ['replay', 'replay', [skip, configured], 'none'],
].map(([name, mode, actions, firstItem]) => ({
  name, mode, actions, firstItem, expect: m.onboardingMilestones(run(mode, actions), firstItem),
}));

const projection = [0, 49.99, 50, 97.5, 149.99, 150, 180, 300, 1440, 1441, -1, null, 1000000]
  .map(estimate => ({ estimate, expect: m.projectReclaimedTime(estimate) }));

const personalPlan = [
  { distractions: ['games', 'social', 'games'], estimatedDailyMinutes: 180, goal: 'build_routine' },
  { distractions: [], estimatedDailyMinutes: -5, goal: 'finish_task' },
  { distractions: ['news'], estimatedDailyMinutes: 30, goal: 'make_focus_time' },
  { distractions: ['other', 'video'], estimatedDailyMinutes: null, goal: null },
  { distractions: ['social'], estimatedDailyMinutes: 1500, goal: 'build_routine' },
  { distractions: [], estimatedDailyMinutes: 97.5, goal: null },
].map(answers => ({ answers, expect: m.buildPersonalPlan(answers) }));

const initialTryNow = ['running', 'locked', 'offer'].map(state => ({ state, expect: m.initialTryNowOutcome(state) }));

const firstRunEntry = [];
for (const onboarded of [false, true]) {
  for (const backup of ['pending', 'none', 'declined', 'restored', 'restore_failed']) {
    firstRunEntry.push({ onboarded, backup, expect: m.firstRunEntry(onboarded, backup) });
  }
}

const fixture = {
  _comment: 'Generated from src/lib/nativeOnboardingPlan.ts by scripts/gen-fixtures.mjs. Both src/lib/nativeOnboardingPlan.test.ts and ios/App/TaskLockTests/OnboardingFlowTests.swift hold their implementation to it. An absent member is absent in the state.',
  steps: [...m.onboardingSteps],
  transitions, milestones, projection, personalPlan, initialTryNow, firstRunEntry,
};
writeFileSync(out, JSON.stringify(fixture, null, 2) + '\n');
console.log(`wrote ${out}: ${transitions.length} transitions`);

// Screen Time authorization (src/lib/screenTimeAuth.ts), for ScreenTimeAuthClassifier.swift.
const auth = await load('src/lib/screenTimeAuth.ts');
const { APP_DISPLAY_NAME } = await load('src/lib/appName.ts');
const authCases = [];
for (const statusAfter of [undefined, 'approved', 'denied', 'notDetermined', 'unavailable']) {
  authCases.push({ approved: true, statusAfter, expect: auth.classifyAuthResult({ resolved: 'approved', statusAfter }) });
  for (const errorCode of [undefined, ...auth.AUTH_ERROR_CODES, 'somethingNew']) {
    authCases.push({ approved: false, errorCode, statusAfter, expect: auth.classifyAuthResult({ rejected: true, errorCode, statusAfter }) });
  }
}
const authOut = `${root}/src/lib/__fixtures__/screen-time-auth.json`;
writeFileSync(authOut, JSON.stringify({
  _comment: 'Generated from src/lib/screenTimeAuth.ts by scripts/gen-fixtures.mjs. ios/App/TaskLockTests/ScreenTimeAuthClassifierTests.swift holds the Swift port to it. An absent member is absent.',
  appName: APP_DISPLAY_NAME,
  cases: authCases,
}, null, 2) + String.fromCharCode(10));
console.log(`wrote ${authOut}: ${authCases.length} cases`);

// The trial timeline and the day-5 reminder (P2-05b1): src/lib/trialTimeline.ts
// and src/lib/trialReminder.ts against TrialTimeline.swift and TrialReminder.swift,
// in a zone with daylight saving, so the calendar arithmetic is checked across both changes.
const TRIAL_ZONE = 'America/New_York';
process.env.TZ = TRIAL_ZONE;
const tl = await load('src/lib/trialTimeline.ts');
const tr = await load('src/lib/trialReminder.ts');
const local = (y, mo, d, h, mi = 0) => new Date(y, mo - 1, d, h, mi).getTime();
const HOUR = 3600 * 1000;

const starts = [
  ['december morning', local(2026, 12, 7, 10)],
  ['just before midnight', local(2026, 12, 7, 23, 50)],
  ['across the fall-back change', local(2026, 10, 26, 0, 30)],
  ['across the spring-forward change', local(2026, 3, 2, 23, 30)],
  ['leap February', local(2028, 2, 25, 9)],
];
const timelineCases = [];
for (const [name, start] of starts) {
  for (const trialDays of [1, 3, 4, 7, 14]) {
    const end = tl.trialEndsAt(start, trialDays);
    timelineCases.push({ name: `${name}, ${trialDays} days, prospective`, trialDays, startedAt: start, expectEndsAt: end, now: start, expect: tl.prospectiveTrialTimeline(start, trialDays) });
    for (const offset of [-HOUR, 5 * 60 * 1000, 2 * 24 * HOUR, 4 * 24 * HOUR + 10 * HOUR, (trialDays - 1) * 24 * HOUR + 12 * HOUR, trialDays * 24 * HOUR - 1, trialDays * 24 * HOUR, trialDays * 24 * HOUR + 3 * HOUR]) {
      const now = start + offset;
      timelineCases.push({ name: `${name}, ${trialDays} days, at +${offset}ms`, startedAt: start, endsAt: end, now, expect: tl.trialTimeline({ startedAt: start, endsAt: end, now }) });
    }
  }
}
// A sandbox trial (minutes long) and a custom hour.
const sandbox = local(2026, 12, 7, 10);
timelineCases.push({ name: 'sandbox: minutes long', startedAt: sandbox, endsAt: sandbox + 5 * 60 * 1000, now: sandbox + 60 * 1000, expect: tl.trialTimeline({ startedAt: sandbox, endsAt: sandbox + 5 * 60 * 1000, now: sandbox + 60 * 1000 }) });
timelineCases.push({ name: 'reminder hour 9', startedAt: sandbox, endsAt: tl.trialEndsAt(sandbox, 7), now: sandbox, reminderHour: 9, expect: tl.trialTimeline({ startedAt: sandbox, endsAt: tl.trialEndsAt(sandbox, 7), now: sandbox, reminderHour: 9 }) });

const START7 = local(2026, 12, 7, 10);
const END7 = tl.trialEndsAt(START7, 7);
const base = { active: true, trial: true, willRenew: true, startedAt: START7, endsAt: END7, ownership: 'PURCHASED' };
const wanted = tr.reconcileTrialReminder({ subscription: base, record: null, permission: 'granted', now: START7 + 60000 });
const scheduled = wanted.record;
const stale = { v: 1, trialEndsAt: END7 - 7 * 24 * HOUR, remindAt: scheduled.remindAt - 7 * 24 * HOUR };
const subs = [
  ['an active purchased trial', base],
  ['renewal turned off', { ...base, willRenew: false }],
  ['not active', { ...base, active: false }],
  ['converted', { ...base, trial: false }],
  ['family shared', { ...base, ownership: 'FAMILY_SHARED' }],
  ['unknown ownership', { ...base, ownership: 'UNKNOWN' }],
  ['no start date', { ...base, startedAt: null }],
  ['no end date', { ...base, endsAt: null }],
  ['other dates', { ...base, endsAt: END7 + 24 * HOUR }],
  ['a 3-day trial', { ...base, endsAt: tl.trialEndsAt(START7, 3) }],
];
const reminderCases = [];
for (const [name, subscription] of subs) {
  for (const [recordName, record] of [['none', null], ['the wanted one', scheduled], ['a stale one', stale]]) {
    for (const permission of ['granted', 'denied', 'prompt']) {
      for (const [when, now] of [['day 1', START7 + 60000], ['just before the reminder', scheduled.remindAt - 1], ['at the reminder', scheduled.remindAt], ['day 7', START7 + 6 * 24 * HOUR]]) {
        reminderCases.push({ name: `${name}; record ${recordName}; ${permission}; ${when}`, subscription, record, permission, now, expect: tr.reconcileTrialReminder({ subscription, record, permission, now }) });
      }
    }
  }
}
const records = [
  null, '', 'not json', '[]', '{}', '{"v":2,"trialEndsAt":1,"remindAt":1}', `{"v":1,"trialEndsAt":${END7}}`,
  `{"v":1,"trialEndsAt":"${END7}","remindAt":1}`, `{"v":1,"trialEndsAt":${END7}.5,"remindAt":1}`,
  tr.encodeTrialReminder(scheduled), `{"remindAt":${scheduled.remindAt},"v":1,"trialEndsAt":${END7},"extra":true}`,
].map(raw => ({ raw, expect: tr.parseTrialReminder(raw) }));
const ids = [0, 1, 20999, 2_000_000_000, 2_099_999_999, 2_100_000_000, 3_000_000_000, -1, 1.5].map(id => ({ id, expect: tr.isWebReminderId(id) }));

const trialOut = `${root}/src/lib/__fixtures__/trial-reminder.json`;
writeFileSync(trialOut, JSON.stringify({
  _comment: 'Generated from src/lib/trialTimeline.ts and src/lib/trialReminder.ts by scripts/gen-fixtures.mjs, with TZ=' + TRIAL_ZONE + '. ios/App/TaskLockTests/TrialReminderTests.swift holds the Swift ports to it. Times are epoch milliseconds.',
  timeZone: TRIAL_ZONE,
  reminderId: tr.TRIAL_REMINDER_ID,
  reminderHour: tl.TRIAL_REMINDER_HOUR,
  daysBeforeBilling: tl.TRIAL_REMINDER_DAYS_BEFORE_BILLING,
  encoded: tr.encodeTrialReminder(scheduled),
  timelines: timelineCases,
  reminders: reminderCases,
  records,
  ids,
}, null, 2) + String.fromCharCode(10));
console.log(`wrote ${trialOut}: ${timelineCases.length} timelines, ${reminderCases.length} reminder decisions`);

// The Tasks tab's rules (P3-01b1): src/lib/taskActions.ts and the helpers of
// src/lib/storeLogic.ts and src/lib/monetization.ts against TaskRules.swift.
const ta = await load('src/lib/taskActions.ts');
const sl = await load('src/lib/storeLogic.ts');
const mo = await load('src/lib/monetization.ts');
const todo = (id, over = {}) => ({ id, title: `Task ${id}`, completed: false, date: '2026-12-06', priority: 'high', isLocking: false, ...over });
const baseTasks = [
  todo('a', { isLocking: true }), todo('b'), todo('c', { completed: true }), todo('d', { date: '2026-12-01' }),
  todo('e', { date: '2026-12-03', isLocking: true }), todo('f', { date: '2026-12-01', completed: true }), todo('g', { date: '2026-12-07' }),
  // Same overdue day as d (a tie the sort must keep in stored order), and a field this build doesn't know.
  todo('k', { date: '2026-12-01', note: 'kept as stored' }),
];
const add = (over = {}) => ({ type: 'add', id: 'n', title: '  Write  ', isLocking: false, date: '2026-12-06', source: 'form', userSet: true, ...over });
/** The to-dos the 1.0 release stored (preferences-1.0.json): tl_tasks has had the same six fields since. The dump holds each key's stored text, so tl_tasks is parsed twice. */
const firstReleaseDump = JSON.parse(readFileSync(`${root}/src/lib/__fixtures__/preferences-1.0.json`, 'utf8'));
const firstReleaseTasks = JSON.parse(firstReleaseDump.tl_tasks);
// A case is [name, action] on the shared list, or [name, action, stored] on a list of its own.
const actionCases = [
  ['add', add()], ['add locking from a chip, a default', add({ isLocking: true, source: 'chip', userSet: false })],
  ['add with an empty title', add({ title: '   ' })], ['add a repeated id', add({ id: 'a' })],
  ['edit', { type: 'edit', id: 'b', title: ' Read more ', isLocking: true }], ['edit to an empty title', { type: 'edit', id: 'b', title: ' ', isLocking: true }],
  ['edit an unknown id', { type: 'edit', id: 'z', title: 'x', isLocking: false }],
  ['edit a locking to-do and keep it locking: the stored priority stays', { type: 'edit', id: 'a', title: 'Still locking', isLocking: true }],
  ['toggle open locking', { type: 'toggle', id: 'a' }], ['toggle done', { type: 'toggle', id: 'c' }], ['toggle open, not locking', { type: 'toggle', id: 'b' }], ['toggle unknown', { type: 'toggle', id: 'z' }],
  ['complete open', { type: 'complete', id: 'a' }], ['complete done', { type: 'complete', id: 'c' }], ['complete open, not locking', { type: 'complete', id: 'b' }],
  ['delete locking', { type: 'delete', id: 'a' }], ['delete unknown', { type: 'delete', id: 'z' }], ['delete one that is not locking', { type: 'delete', id: 'b' }],
  ['undo a deleted one', { type: 'undo_delete', task: todo('x', { isLocking: true }) }], ['undo one already back', { type: 'undo_delete', task: baseTasks[1] }],
  ['undo one with a field this build does not know', { type: 'undo_delete', task: { ...todo('u', { isLocking: true }), note: 'kept as stored' } }],
  ['move one to today', { type: 'move_to_today', id: 'd', today: '2026-12-06' }], ['move one already today', { type: 'move_to_today', id: 'b', today: '2026-12-06' }], ['move an unknown one', { type: 'move_to_today', id: 'z', today: '2026-12-06' }],
  ['move all overdue', { type: 'move_all_overdue', today: '2026-12-06' }], ['move all with none overdue', { type: 'move_all_overdue', today: '2026-11-01' }],
  ['reorder a subset', { type: 'reorder', ids: ['b', 'a'] }], ['reorder with an unknown id', { type: 'reorder', ids: ['z', 'b', 'a'] }],
  ['reorder with a repeated id', { type: 'reorder', ids: ['a', 'a', 'b'] }], ['reorder with only unknown ids', { type: 'reorder', ids: ['y', 'z'] }],
  ['add with tabs and newlines around the title', add({ title: '\t Write \n' })], ['edit the one with an unknown field', { type: 'edit', id: 'k', title: 'Kept', isLocking: false }],
  // JavaScript's trim(): the byte order mark goes, the next-line character (U+0085) stays.
  ['add a title wrapped in a byte order mark and a next-line character', add({ title: '\uFEFFWrite\u0085' })],
  ['edit to a title wrapped in a byte order mark and a next-line character', { type: 'edit', id: 'b', title: '\uFEFFRead\u0085', isLocking: false }],
  ['add a title of only invisible characters', add({ title: '\uFEFF\u00A0\u3000' })],
  // Corrupt data: two stored to-dos with one id. No new order for them is safe, so nothing moves (#88 review).
  ['reorder when a named id is stored twice', { type: 'reorder', ids: ['b', 'a'] }, [todo('a'), todo('a', { title: 'Second a' }), todo('b')]],
  ['reorder when a stored-twice id is not named', { type: 'reorder', ids: ['b', 'a'] }, [todo('x'), todo('x', { title: 'Second x' }), todo('a'), todo('b')]],
  ['delete and undo with a stored-twice id', { type: 'delete', id: 'a' }, [todo('a'), todo('a', { title: 'Second a' }), todo('b')]],
  // A to-do as the 1.0 release stored it, edited: every field comes back as it was, but the two edited.
  ['edit a to-do stored by the 1.0 release', { type: 'edit', id: 't1', title: 'Paid', isLocking: false }, firstReleaseTasks],
].map(([name, action, stored]) => ({
  name, action, ...(stored ? { tasks: stored } : {}), expect: ta.applyTaskAction(stored ?? baseTasks, action),
}));
const daily = (id, over = {}) => ({ id, title: `Daily ${id}`, emoji: '🎯', targetDays: [0, 1, 2, 3, 4, 5, 6], isLocking: true, completedDates: [], ...over });
const dailies = [
  daily('m'), daily('t', { time: '09:30' }), daily('u', { time: '18:00' }), daily('v', { time: '07:00' }),
  daily('w', { completedDates: ['2026-12-06'] }), daily('x', { isLocking: false }), daily('y', { targetDays: [1] }), daily('z', { time: '' }), daily('q', { time: 'soon' }),
  // A tie with t's start time, and times only corrupt data could hold, read as timeToMinutes reads them:
  // a part wrapped in the byte order mark is a number to Number(), one wrapped in U+0085 is not.
  daily('t2', { time: '09:30' }), daily('r', { time: '8:' }), daily('s', { time: ' 21:30' }), daily('p', { time: '22:15 ' }), daily('o', { time: '9' }),
  daily('b1', { time: '\uFEFF08:00' }), daily('n1', { time: '\u008510:00' }),
];
const at = (h, mi) => new Date(2026, 11, 6, h, mi);
const lockCases = [];
for (const [name, tasks, ds] of [['all', baseTasks, dailies], ['tasks only', baseTasks, []], ['dailies only', [], dailies], ['nothing', [], []], ['done', baseTasks.map(t => ({ ...t, completed: true })), dailies.filter(d => d.id === 'w')]]) {
  for (const [h, mi] of [[6, 0], [9, 29], [9, 30], [20, 0]]) {
    const now = at(h, mi);
    const lock = sl.computeLockState(tasks, ds, '2026-12-06', now);
    const pick = l => ({
      dueDailyIds: l.dueDailies.map(d => d.id), gatingDailyIds: l.gatingDailies.map(d => d.id), nextGateId: l.nextGate?.id ?? null,
      lockingTaskIdsToday: l.lockingTasksToday.map(t => t.id), lockingLeft: l.lockingLeft, allLockingDone: l.allLockingDone, hasLockingToday: l.hasLockingToday,
    });
    const strict = [true, false].flatMap(strictEnabled => [true, false].map(emergencyUsedToday => {
      const s = sl.computeStrictState(strictEnabled, lock, emergencyUsedToday);
      return { strictEnabled, emergencyUsedToday, expect: { isActive: s.isActive, canToggleBlocker: s.canToggleBlocker, canDeleteLockingItem: s.canDeleteLockingItem, canRemoveLocking: s.canRemoveLocking, canUseEmergencyPass: s.canUseEmergencyPass } };
    }));
    lockCases.push({ name: `${name} at ${h}:${mi}`, tasks, dailies: ds, today: '2026-12-06', weekday: now.getDay(), nowMinutes: h * 60 + mi, expect: pick(lock), strict });
  }
}
const helpers = {
  overdue: sl.computeOverdueTasks(baseTasks, '2026-12-06').map(t => t.id),
  orderForList: sl.orderTasksForList(baseTasks.filter(t => t.date === '2026-12-06')).map(t => t.id),
  completedDates: [...sl.computeCompletedDates([...baseTasks, todo('h', { date: '2026-12-02', completed: true })])].sort(),
  limits: [false, true].flatMap(isPremium => ['2026-12-06', '2026-12-03', '2026-12-09'].map(date => ({
    isPremium, date,
    canAdd: mo.canAddLockingTask(baseTasks, date, isPremium),
    canMake: Object.fromEntries(['a', 'b', 'e', 'z'].map(id => [id, mo.canMakeTaskLocking(baseTasks, id, date, isPremium)])),
  }))),
};
// What Strict Mode refuses on a to-do (TasksView.tsx): only an open locking one, only while active.
const refusals = [
  todo('a', { isLocking: true }), todo('b'), todo('c', { completed: true }), todo('l', { completed: true, isLocking: true }),
  // An overdue open locking to-do: the predicate says yes, and the Overdue rows never ask.
  todo('o1', { date: '2026-12-01', isLocking: true }),
].flatMap(task => [true, false].map(strictActive => ({ id: task.id, task, strictActive, refuse: ta.strictModeRefuses(task, strictActive) })));
/**
 * The trim cases hold invisible characters. JSON lets them be escaped or raw
 * and reads both the same, so the file spells them: a reader can see what the
 * case is about, and no editor silently strips a byte order mark.
 */
const escapeInvisible = text => text.replaceAll('\uFEFF', '\\ufeff').replaceAll('\u0085', '\\u0085').replaceAll('\u00A0', '\\u00a0').replaceAll('\u3000', '\\u3000');
const tasksOut = `${root}/src/lib/__fixtures__/task-actions.json`;
writeFileSync(tasksOut, escapeInvisible(JSON.stringify({
  _comment: 'Generated from src/lib/taskActions.ts, src/lib/storeLogic.ts and src/lib/monetization.ts by scripts/gen-fixtures.mjs. src/lib/taskActions.fixture.test.ts holds the TypeScript to it and ios/App/TaskLockTests/TaskRulesTests.swift holds TaskRules.swift. Invisible characters in titles are written escaped.',
  freeLockingTasksPerDay: mo.LIMITS.FREE_LOCKING_TASKS_PER_DAY,
  tasks: baseTasks,
  actions: actionCases,
  locks: lockCases,
  helpers,
  refusals,
}, null, 2)) + String.fromCharCode(10));
console.log(`wrote ${tasksOut}: ${actionCases.length} actions, ${lockCases.length} lock states, ${refusals.length} refusals`);

// The weekly report (P2-06b): src/lib/nativeWeeklyReportPlan.ts against WeeklyReportRules.swift.
const wr = await load('src/lib/nativeWeeklyReportPlan.ts');
const wkNoon = day => { const [y, m, d] = day.split('-').map(Number); return new Date(y, m - 1, d, 12); };
const attempts = [{ date: '2026-12-01', count: 3 }, { date: '2026-12-04', count: 2 }, { date: '2026-12-04', count: 1 }, { date: '2026-12-07', count: 5 }, { date: '2026-11-20', count: 9 }];
const weeks = ['2026-12-07', '2026-12-05', '2026-11-03', '2026-03-10'].map(today => {
  const w = wr.weeklyReportWeek(attempts, wkNoon(today));
  return { today, expect: { days: w.days, bars: w.bars, weekCount: w.weekCount, headline: w.headline } };
});
const product = (intro, period = 'P1Y') => ({ identifier: 'p', priceString: '$29.99', subscriptionPeriod: period, introPrice: intro });
const freeTrial = { price: 0, priceString: '$0.00', cycles: 1, periodUnit: 'DAY', periodNumberOfUnits: 7 };
const paidIntro = { price: 0.99, priceString: '$0.99', cycles: 1, periodUnit: 'MONTH', periodNumberOfUnits: 1 };
const planSets = [
  ['a free trial, eligible', [{ product: product(freeTrial), eligibility: 'eligible' }]],
  ['a free trial, ineligible', [{ product: product(freeTrial), eligibility: 'ineligible' }]],
  ['a free trial, unknown', [{ product: product(freeTrial), eligibility: 'unknown' }]],
  ['a free trial, not checked', [{ product: product(freeTrial) }]],
  ['a paid intro only', [{ product: product(paidIntro), eligibility: 'eligible' }]],
  ['no intro', [{ product: product(null, 'P1M'), eligibility: 'eligible' }]],
  ['no plans', []],
];
const reportOffers = [];
for (const [name, plans] of planSets) for (const entry of ['day7', 'user']) for (const isPremium of [false, true]) {
  reportOffers.push({ name, entry, isPremium, plans, expect: wr.weeklyReportOffer({ entry, isPremium, plans }) });
}
const buckets = [0, 1, 2, 3, 5, 6, 10, 11, 20, 21, 500, -1].map(n => ({ n, expect: wr.bucketWeeklyAttempts(n) }));
const blocks = [];
for (const installDate of ['2026-12-01', '2026-11-25', '2026-11-30', 'pre', 'unknown']) {
  for (const [today, shown, isPremium, onboardingVisible, paywallOpen, webSheetVisible] of [
    ['2026-12-08', false, false, false, false, false], ['2026-12-08', true, false, false, false, false], ['2026-12-08', false, true, false, false, false],
    ['2026-12-08', false, null, false, false, false], ['2026-12-08', false, false, true, false, false], ['2026-12-08', false, false, false, true, false],
    ['2026-12-14', false, false, false, false, false], ['2026-12-15', false, false, false, false, false], ['2026-12-06', false, false, false, false, false],
    ['2026-12-08', false, false, false, false, true], ['2026-12-08', false, false, true, false, true],
  ]) {
    const input = { installDate, today, shown, isPremium, onboardingVisible, paywallOpen, webSheetVisible };
    blocks.push({ input, expect: wr.day7ReportBlockedBy(input) });
  }
}
const weeklyOut = `${root}/src/lib/__fixtures__/weekly-report.json`;
writeFileSync(weeklyOut, JSON.stringify({
  _comment: 'Generated from src/lib/nativeWeeklyReportPlan.ts by scripts/gen-fixtures.mjs. src/lib/weeklyReport.fixture.test.ts holds the TypeScript to it, and WeeklyReportRulesTests (at the end of ios/App/TaskLockTests/PaywallRulesTests.swift) holds WeeklyReportRules.swift. Offer notes are the English source.',
  attempts, weeks, offers: reportOffers, buckets, blocks, paywallSource: wr.WEEKLY_REPORT_PAYWALL_SOURCE,
}, null, 2) + String.fromCharCode(10));
console.log(`wrote ${weeklyOut}: ${weeks.length} weeks, ${reportOffers.length} offers, ${blocks.length} day-7 checks`);
// The Dailies and Habits tabs' rules (P3-02): src/lib/itemActions.ts, the
// streaks of src/lib/storeLogic.ts and the freezes of src/lib/streakInsurance.ts
// against ItemRules.swift. Streaks take today's local day; the TS takes a Date
// at local noon of it, which is the same day in every zone.
const ia = await load('src/lib/itemActions.ts');
const si = await load('src/lib/streakInsurance.ts');
const noon = day => { const [y, m, d] = day.split('-').map(Number); return new Date(y, m - 1, d, 12); };
const dly = (id, over = {}) => ({ id, title: `Daily ${id}`, emoji: '📚', targetDays: [1, 3, 5], isLocking: true, completedDates: [], ...over });
const hab = (id, over = {}) => ({ id, title: `Habit ${id}`, emoji: '🚶', completedDates: [], color: '#ffffff', targetDays: [0, 1, 2, 3, 4, 5, 6], ...over });
const dailiesBase = [dly('a'), dly('b', { time: '09:00', completedDates: ['2026-12-07'], frozenDates: ['2026-12-02'] }), dly('c', { isLocking: false, barcode: '123', note: 'kept' })];
const habitsBase = [hab('h'), hab('i', { completedDates: ['2026-12-06'] })];
const form = { title: 'Read', emoji: '📖', targetDays: [1, 2], time: '08:30', isLocking: true };
const dailyActions = [
  ['add locking', { type: 'add', id: 'n', daily: form, source: 'builder', userSet: false }],
  ['add plain', { type: 'add', id: 'n', daily: { ...form, isLocking: false, time: undefined }, source: 'form', userSet: true }],
  ['add a repeated id', { type: 'add', id: 'a', daily: form, source: 'form', userSet: true }],
  ['edit', { type: 'edit', id: 'b', daily: { ...form, isLocking: false } }], ['edit unknown', { type: 'edit', id: 'z', daily: form }],
  ['toggle open', { type: 'toggle', id: 'a', today: '2026-12-07' }], ['toggle done', { type: 'toggle', id: 'b', today: '2026-12-07' }],
  ['complete open', { type: 'complete', id: 'a', today: '2026-12-07' }], ['complete done', { type: 'complete', id: 'b', today: '2026-12-07' }],
  ['delete', { type: 'delete', id: 'b' }], ['delete unknown', { type: 'delete', id: 'z' }],
  ['undo', { type: 'undo_delete', daily: dly('x') }], ['undo one already back', { type: 'undo_delete', daily: dailiesBase[0] }],
  ['freeze', { type: 'apply_freeze', id: 'a', date: '2026-12-06' }], ['freeze one with frozen days', { type: 'apply_freeze', id: 'b', date: '2026-12-06' }],
  ['freeze unknown', { type: 'apply_freeze', id: 'z', date: '2026-12-06' }],
].map(([name, action]) => ({ name, action, expect: ia.applyDailyAction(dailiesBase, action) }));
const hform = { title: 'Run', emoji: '🏃', color: '#000000', targetDays: [1] };
const habitActions = [
  ['add', { type: 'add', id: 'n', habit: hform }], ['add a repeated id', { type: 'add', id: 'h', habit: hform }],
  ['edit', { type: 'edit', id: 'i', habit: hform }], ['edit unknown', { type: 'edit', id: 'z', habit: hform }],
  ['toggle today', { type: 'toggle', id: 'h', date: '2026-12-07' }], ['toggle a done day', { type: 'toggle', id: 'i', date: '2026-12-06' }],
  ['delete', { type: 'delete', id: 'i' }], ['undo', { type: 'undo_delete', habit: hab('x') }],
  ['freeze', { type: 'apply_freeze', id: 'h', date: '2026-12-06' }],
].map(([name, action]) => ({ name, action, expect: ia.applyHabitAction(habitsBase, action) }));
const streakDays = ['2026-11-28', '2026-11-30', '2026-12-01', '2026-12-02', '2026-12-04', '2026-12-05', '2026-12-07'];
const streakItems = [
  dly('s1', { completedDates: streakDays }), dly('s2', { completedDates: ['2026-12-04', '2026-12-02'], frozenDates: ['2026-11-30'] }),
  dly('s3', { targetDays: [0, 1, 2, 3, 4, 5, 6], completedDates: ['2026-12-06', '2026-12-05'] }), dly('s4', { targetDays: [] }),
];
const streakHabits = [hab('t1', { completedDates: streakDays }), hab('t2', { completedDates: ['2026-12-06', '2026-12-05'], frozenDates: ['2026-12-04'] }), hab('t3')];
const streaks = [];
for (const today of ['2026-12-07', '2026-12-08', '2026-12-06', '2026-03-09']) {
  for (const d of streakItems) streaks.push({ kind: 'daily', item: d, today, expect: sl.computeDailyStreak(d, noon(today)) });
  for (const h of streakHabits) streaks.push({ kind: 'habit', item: h, today, expect: sl.computeHabitStreak(h, noon(today)) });
}
const freezeHabits = [hab('f1', { completedDates: ['2026-12-05'] }), hab('f2', { completedDates: ['2026-12-06'] }), hab('f3', { frozenDates: ['2026-12-05'] }), hab('f4')];
const freezeDailies = [dly('g1', { targetDays: [6], completedDates: ['2026-11-29'] }), dly('g2', { targetDays: [6, 5], completedDates: ['2026-12-04'] }), dly('g3', { targetDays: [1] }), dly('g4', { targetDays: [6] })];
const freezes = [0, 1, 2, 3, 9].flatMap(inventory => ['2026-12-07', '2026-03-09'].map(today => ({
  today, inventory, expect: si.planAutoFreezes(freezeHabits, freezeDailies, today, inventory),
})));
const inventories = [false, true].flatMap(isPremium => [0, 1, 2, 3, 5].map(used => ({ isPremium, used, remaining: si.computeFreezeInventory(isPremium, used).remaining })));
const passes = [
  { pass: null, today: '2026-12-07', now: 1_000, minutes: 5, strictEnabled: true },
  { pass: { date: '2026-12-07', expiresAt: 301_000 }, today: '2026-12-07', now: 9_000_000, minutes: 5, strictEnabled: false },
  { pass: { date: '2026-12-06', expiresAt: 301_000 }, today: '2026-12-07', now: 2_000, minutes: 10, strictEnabled: false },
].map(input => ({ input, expect: ia.startEmergencyPass(input) }));
const itemsOut = `${root}/src/lib/__fixtures__/item-rules.json`;
writeFileSync(itemsOut, JSON.stringify({
  _comment: 'Generated from src/lib/itemActions.ts, src/lib/storeLogic.ts and src/lib/streakInsurance.ts by scripts/gen-fixtures.mjs. ItemRules.swift is held to it (P3-02).',
  dailies: dailiesBase, habits: habitsBase, dailyActions, habitActions, streaks, freezes: { habits: freezeHabits, dailies: freezeDailies, cases: freezes }, inventories, passes,
}, null, 2) + String.fromCharCode(10));
console.log(`wrote ${itemsOut}: ${dailyActions.length + habitActions.length} actions, ${streaks.length} streaks, ${freezes.length} freeze plans`);

// The widget completion plan and the starter builder (P3-02), into the same item-rules fixture.
const wc = await load('src/lib/widgetCompletion.ts');
const sp = await load('src/lib/starterPlan.ts');
const tmpl = await load('src/lib/templates.ts');
const WNOW = new Date(2026, 11, 7, 10, 0).getTime(); // a Monday
const wTasks = [todo('ta', { date: '2026-12-07', isLocking: true }), todo('tb', { date: '2026-12-07', completed: true, isLocking: true }), todo('tc', { date: '2026-12-06', isLocking: true }), todo('td', { date: '2026-12-07' })];
const wDailies = [dly('da', { targetDays: [1] }), dly('db', { targetDays: [1], completedDates: ['2026-12-07'] }), dly('dc', { targetDays: [2] }), dly('dd', { targetDays: [1], isLocking: false }), dly('de', { targetDays: [1], barcode: '42' }), dly('df', { targetDays: [1], barcode: '' })];
const taps = [['ta', 0], ['tb', 0], ['tc', 0], ['td', 0], ['da', 0], ['db', 0], ['dc', 0], ['dd', 0], ['de', 0], ['df', 0], ['zz', 0], ['ta', -3 * 60_000], ['ta', 3 * 60_000], ['da', -10 * 3600_000]];
const widgetCases = taps.map(([itemId, offset]) => {
  const plan = wc.planWidgetCompletion({ itemId, at: WNOW + offset }, { tasks: wTasks, dailies: wDailies, today: '2026-12-07' }, WNOW);
  return { itemId, at: WNOW + offset, now: WNOW, expect: plan, props: wc.widgetCompletionEventProps(plan) };
});
const newest = wc.newestPerItem([{ itemId: 'a', at: 1 }, { itemId: 'b', at: 5 }, { itemId: 'a', at: 3 }, { itemId: 'b', at: 5 }, { itemId: 'c', at: 2 }]);
const starterCases = [];
for (const isPremium of [false, true]) {
  for (const existing of [[], [dly('lock')], [dly('plain', { isLocking: false })]]) {
    for (const selected of [[0, 1, 2, 3], [1, 3], []]) {
      const times = tmpl.STARTER_QUESTIONS.map((q, i) => (i === 1 ? '06:45' : undefined));
      starterCases.push({ isPremium, existing, selected, times, expect: sp.planStarterDailies(tmpl.STARTER_QUESTIONS, new Set(selected), times, existing, isPremium) });
    }
  }
}
const items = JSON.parse(readFileSync(itemsOut, 'utf8'));
Object.assign(items, {
  widget: { timeZone: process.env.TZ, tasks: wTasks, dailies: wDailies, today: '2026-12-07', cases: widgetCases, newest: { input: [{ itemId: 'a', at: 1 }, { itemId: 'b', at: 5 }, { itemId: 'a', at: 3 }, { itemId: 'b', at: 5 }, { itemId: 'c', at: 2 }], expect: newest } },
  starter: { questions: tmpl.STARTER_QUESTIONS, freeLockingDailies: mo.LIMITS.FREE_LOCKING_DAILIES, cases: starterCases },
});
writeFileSync(itemsOut, JSON.stringify(items, null, 2) + String.fromCharCode(10));
console.log(`added to ${itemsOut}: ${widgetCases.length} widget taps, ${starterCases.length} starter plans`);

// The first-unlock rules (P3-02b, D11): src/lib/paywallTiming.ts against FirstUnlockRules in FirstRun.swift.
const pt = await load('src/lib/paywallTiming.ts');
const watches = [pt.UNLOCK_WATCH_START, { armed: true, completedAtArm: 0 }, { armed: true, completedAtArm: 2 }];
const unlockSteps = [];
for (const prev of watches) {
  for (const lockingPending of [false, true]) {
    for (const completedLocking of [0, 1, 2, 3]) {
      for (const taskShield of [false, true]) {
        for (const otherShield of [false, true]) {
          const obs = { lockingPending, completedLocking, taskShield, otherShield };
          unlockSteps.push({ prev, obs, expect: pt.stepUnlockWatch(prev, obs) });
        }
      }
    }
  }
}
const offers = [];
for (let bits = 0; bits < 16; bits++) {
  const input = { shown: !!(bits & 1), legacyOnboardingOfferShown: !!(bits & 2), isPremium: !!(bits & 4), onboardingVisible: !!(bits & 8) };
  offers.push({ input, expect: pt.shouldOfferAfterUnlock(input) });
}
const uTasks = [todo('u1', { date: '2026-12-07', isLocking: true, completed: true }), todo('u2', { date: '2026-12-07', isLocking: true }), todo('u3', { date: '2026-12-07', completed: true }), todo('u4', { date: '2026-12-06', isLocking: true, completed: true })];
const uDailies = [dly('v1', { targetDays: [1], completedDates: ['2026-12-07'] }), dly('v2', { targetDays: [2], completedDates: ['2026-12-07'] }), dly('v3', { targetDays: [1], isLocking: false, completedDates: ['2026-12-07'] }), dly('v4', { targetDays: [1, 2], completedDates: ['2026-12-08'] })];
const counts = ['2026-12-07', '2026-12-08', '2026-12-06', 'not a day'].map(today => ({ today, expect: pt.countCompletedLocking(uTasks, uDailies, today) }));
const unlockOut = `${root}/src/lib/__fixtures__/first-unlock.json`;
writeFileSync(unlockOut, JSON.stringify({
  _comment: 'Generated from src/lib/paywallTiming.ts by scripts/gen-fixtures.mjs. paywallTiming.fixture.test.ts holds the TypeScript to it and FirstUnlockRulesTests (ios/App/TaskLockTests/TasksModelTests.swift) holds FirstUnlockRules in FirstRun.swift (P3-02b).',
  offerDelayMs: pt.FIRST_UNLOCK_OFFER_DELAY_MS,
  steps: unlockSteps, offers, count: { tasks: uTasks, dailies: uDailies, cases: counts },
}, null, 2) + String.fromCharCode(10));
console.log(`wrote ${unlockOut}: ${unlockSteps.length} steps, ${offers.length} offers, ${counts.length} counts`);
// The stats (P3-03): src/lib/monthlyStats.ts, src/lib/statsView.ts and the
// weekly stats of src/lib/storeLogic.ts against StatsRules.swift. Still in
// America/New_York (set for the trial fixture above), so the months of both
// daylight saving changes show that no day is dropped or repeated. The weekly
// stats take a Date at local noon of today, the same day in every zone.
const ms = await load('src/lib/monthlyStats.ts');
const sv = await load('src/lib/statsView.ts');
const statsNoon = day => { const [y, mo, d] = day.split('-').map(Number); return new Date(y, mo - 1, d, 12); };
const range = (from, to) => { const out = []; for (let d = statsNoon(from); toDay(d) <= to; d.setDate(d.getDate() + 1)) out.push(toDay(d)); return out; };
const toDay = d => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
const statsDaily = (id, over = {}) => ({ id, title: `Daily ${id}`, emoji: '📚', targetDays: [1, 3, 5], isLocking: false, completedDates: [], ...over });
const statsHabit = (id, over = {}) => ({ id, title: `Habit ${id}`, emoji: '🚶', completedDates: [], color: '#ffffff', targetDays: [0, 1, 2, 3, 4, 5, 6], ...over });
const statsItems = [
  // monthlyStats.test.ts's daily: a missed Monday, a frozen Friday.
  ['daily mon wed fri', 'daily', statsDaily('d1', { completedDates: ['2026-07-01', '2026-07-03', '2026-07-08', '2026-07-13', '2026-07-15'], frozenDates: ['2026-07-10'] })],
  // Done on days it is not due: counted as done, not as due, so above 100 %.
  ['daily done off days', 'daily', statsDaily('d2', { targetDays: [1], completedDates: range('2026-07-01', '2026-07-12') })],
  ['daily never due', 'daily', statsDaily('d3', { targetDays: [], completedDates: ['2026-07-04'] })],
  // Weekends: eight due days in February 2026, one and three of them done (12.5 % and 37.5 %).
  ['weekend one of eight', 'daily', statsDaily('d4', { targetDays: [0, 6], completedDates: ['2026-02-07'] })],
  ['weekend three of eight', 'daily', statsDaily('d5', { targetDays: [0, 6], completedDates: ['2026-02-01', '2026-02-07', '2026-02-08'] })],
  ['daily without frozen days', 'daily', (({ frozenDates, ...d }) => d)(statsDaily('d6', { targetDays: [2, 4], completedDates: ['2026-03-03', '2026-03-05', '2026-03-10', '2026-11-03'] }))],
  ['habit every day', 'habit', statsHabit('h1', { completedDates: [...range('2026-03-01', '2026-03-20'), ...range('2026-10-25', '2026-11-10'), ...range('2028-02-20', '2028-02-29')] })],
  // A habit's own days: it is due on them only, as a daily is.
  ['habit some days', 'habit', statsHabit('h2', { targetDays: [1, 2, 3, 4, 5], completedDates: ['2026-07-06', '2026-07-07', '2026-07-11', '2026-07-13'], frozenDates: ['2026-07-08', '2026-07-09'] })],
  // Done and frozen on one day: done wins; a run kept by freezes across the turn of the month starts again.
  ['habit frozen runs', 'habit', statsHabit('h3', { completedDates: ['2026-12-30', '2026-12-31', '2027-01-01', '2027-01-03', '2027-01-04'], frozenDates: ['2026-12-31', '2027-01-02', '2027-01-05'] })],
  ['habit empty', 'habit', statsHabit('h4', { frozenDates: [] })],
];
const statsMonths = ['2026-07', '2026-02', '2026-03', '2026-11', '2026-12', '2027-01', '2028-02'];
const pickMonth = s => ({ ...s, days: s.days.map(d => [d.date, d.completed, d.frozen, d.rate]) });
const enPercent = new Intl.NumberFormat('en-US', { style: 'percent' });
const monthCases = statsItems.flatMap(([name, kind, item]) => statsMonths.map(month => {
  const s = ms.computeItemMonthlyStats(item, month);
  return {
    name: `${name}, ${month}`, kind, item, month,
    expect: pickMonth(s),
    percent: enPercent.format(s.completionRate),
    heatmap: { leading: sv.heatmapLeading(s), states: s.days.map(sv.heatmapState) },
  };
}));
// Months the web layer cannot read: no days.
for (const month of ['2026-13', '2026-00', 'garbage']) {
  const s = ms.computeItemMonthlyStats(statsItems[0][2], month);
  monthCases.push({ name: `unreadable ${month}`, kind: 'daily', item: statsItems[0][2], month, expect: pickMonth(s), percent: enPercent.format(s.completionRate), heatmap: { leading: sv.heatmapLeading(s), states: [] } });
}
// formatPercent's rounding, against the integer port: every done / due a month can show.
const percents = [];
for (let due = 1; due <= 31; due++) for (let done = 0; done <= due + 3; done++) percents.push([done, due, enPercent.format(done / due)]);
const prev = isPremium => ({ type: 'previous', isPremium });
const nextMonth = today => ({ type: 'next', today });
const dismissUpsell = { type: 'dismiss_upsell' };
const navSequences = [
  ['free asks for a past month', '2026-12-07', [prev(false), nextMonth('2026-12-07'), dismissUpsell, prev(false)]],
  ['premium goes back over the turn of the year and forward to today', '2027-01-15', [prev(true), prev(true), nextMonth('2027-01-15'), nextMonth('2027-01-15'), nextMonth('2027-01-15')]],
  ['free then premium', '2026-07-31', [prev(false), prev(true), dismissUpsell, nextMonth('2026-07-31')]],
  ['open over midnight into a new month', '2026-11-30', [nextMonth('2026-11-30'), nextMonth('2026-12-01'), nextMonth('2026-12-01')]],
  ['a year back', '2026-03-08', Array.from({ length: 13 }, () => prev(true))],
];
const navCases = navSequences.map(([name, today, actions]) => {
  let state = sv.openStatsNavigation(today);
  const opening = state;
  const steps = actions.map(action => { state = sv.navigateStats(state, action); return state; });
  return { name, today, opening, actions, steps };
});
const stripCompleted = ['2026-12-01', '2026-12-05', '2026-12-07'];
const stripWithTasks = ['2026-12-01', '2026-12-03', '2026-12-05', '2026-12-07', '2026-12-09'];
const stripCases = ['2026-11-30', '2026-12-01', '2026-12-03', '2026-12-05', '2026-12-07', '2026-12-08', '2026-12-09', '2027-01-02'].flatMap(date =>
  ['2026-12-07', '2026-12-03', '2026-12-09'].map(selected => ({ date, selected, expect: sv.stripCell(date, selected, '2026-12-07', new Set(stripCompleted), new Set(stripWithTasks)) })));
const weekTodo = (id, date, completed) => ({ id, title: `Task ${id}`, completed, date, priority: 'medium', isLocking: false });
const weekTasks = [weekTodo('a', '2026-03-08', true), weekTodo('b', '2026-03-08', true), weekTodo('c', '2026-03-09', false), weekTodo('d', '2026-03-10', true), weekTodo('e', '2026-11-01', true), weekTodo('f', '2027-01-01', true), weekTodo('g', '2026-03-11', true)];
const weekDailies = [
  statsDaily('wd1', { targetDays: [0, 1, 2, 3, 4, 5, 6], completedDates: [...range('2026-02-20', '2026-03-10'), ...range('2026-10-28', '2026-11-03')], frozenDates: ['2026-02-25'] }),
  statsDaily('wd2', { completedDates: ['2026-03-04', '2026-03-06', '2026-03-09', '2026-12-28', '2026-12-30', '2027-01-01'] }),
];
const weekHabits = [
  statsHabit('wh1', { completedDates: ['2026-03-07', '2026-03-08', '2026-11-01', '2026-12-31', '2027-01-01', '2027-01-02'] }),
  statsHabit('wh2', { completedDates: range('2026-12-20', '2027-01-01') }),
];
const weeklyCases = [
  ['across the March change', '2026-03-10'], ['the March change day', '2026-03-08'],
  ['across the November change', '2026-11-03'], ['over the turn of the year', '2027-01-02'],
  ['a week with nothing', '2026-06-15'],
].map(([name, today]) => ({ name, today, expect: sl.computeWeeklyStats(weekTasks, weekDailies, weekHabits, statsNoon(today)), last7: sl.computeLast7Days(statsNoon(today)) }));
weeklyCases.push({ name: 'no items', today: '2026-12-07', tasks: [], dailies: [], habits: [], expect: sl.computeWeeklyStats([], [], [], statsNoon('2026-12-07')), last7: sl.computeLast7Days(statsNoon('2026-12-07')) });
const bars = [[0, 1], [0, 5], [1, 1], [1, 5], [1, 13], [1, 20], [2, 3], [7, 7], [3, 40]].map(([total, max]) => ({ total, max, expect: sv.barHeightPercent(total, max) }));
const statsOut = `${root}/src/lib/__fixtures__/stats.json`;
// Arrays of plain values (a month day, a percent, a list of days) on one line each, so the file stays readable.
const oneLineArrays = text => text.replace(/\[\n\s+([^\[\]{}]*?)\n\s+\]/g, (_, inner) => `[${inner.split(/,\n\s+/).join(', ')}]`);
writeFileSync(statsOut, oneLineArrays(JSON.stringify({
  _comment: 'Generated from src/lib/monthlyStats.ts, src/lib/statsView.ts and src/lib/storeLogic.ts by scripts/gen-fixtures.mjs, in America/New_York. src/lib/stats.fixture.test.ts holds the TypeScript to it and ios/App/TaskLockTests/TaskRulesTests.swift holds StatsRules.swift. A month day is [date, completed, frozen, rate]; a percent is [done, due, en-US text].',
  months: monthCases,
  percents,
  navigation: navCases,
  strip: { today: '2026-12-07', completed: stripCompleted, withTasks: stripWithTasks, cases: stripCases },
  weekly: { tasks: weekTasks, dailies: weekDailies, habits: weekHabits, cases: weeklyCases },
  bars,
}, null, 2)) + String.fromCharCode(10));
console.log(`wrote ${statsOut}: ${monthCases.length} months, ${percents.length} percents, ${navCases.length} navigations, ${stripCases.length} strip cells, ${weeklyCases.length} weeks`);

// The Blocker tab's rules (P3-04a): the shield plans of src/lib/shieldSync.ts,
// ported verbatim, the active windows of src/lib/focusSessions.ts, the
// pending-date helpers of storeLogic.ts, the actions and driver inputs of
// src/lib/blockerActions.ts and the handover and screen rules of
// src/lib/nativeBlockerPlan.ts, against ShieldSync.swift, BlockerRules.swift
// and BlockerModel.swift (P3-04b). Still in America/New_York, so the block
// windows are read across a daylight saving change too. Times are epoch
// milliseconds; a `now` the Swift side rebuilds with that zone.
const ss = await load('src/lib/shieldSync.ts');
const fs = await load('src/lib/focusSessions.ts');
const ba = await load('src/lib/blockerActions.ts');
const np = await load('src/lib/nativeBlockerPlan.ts');
const BZONE = process.env.TZ;
const flags = [false, true];
const shieldInputs = [];
for (const enabled of flags) for (const tasksPending of flags) for (const scheduleActive of flags) for (const focusActive of flags) for (const emergencyActive of flags) {
  shieldInputs.push({ enabled, tasksPending, scheduleActive, focusActive, emergencyActive });
}
const blocking = [];
for (const tasksBlocking of flags) for (const scheduleBlocking of flags) for (const focusBlocking of flags) blocking.push({ tasksBlocking, scheduleBlocking, focusBlocking });
const approved = { authorization: 'approved', selectionCount: 3 };
const shieldStatuses = [
  ...blocking.map(b => ({ ...approved, ...b })),
  // No apps to block: a main-selection shield is lifted, never applied.
  ...blocking.map(b => ({ ...approved, selectionCount: 0, ...b })),
  // A launch-time reading, a denial and no framework: nothing changes, whatever is up.
  ...['notDetermined', 'denied', 'unavailable'].flatMap(authorization => blocking.map(b => ({ authorization, selectionCount: 3, ...b }))),
];
// What the five inputs want, then every want against every status the plugin can report.
const shieldDesired = shieldInputs.map(inputs => ({ inputs, expect: ss.desiredShields(inputs) }));
const wants = blocking.map(({ tasksBlocking, scheduleBlocking, focusBlocking }) => ({ tasks: tasksBlocking, schedule: scheduleBlocking, focus: focusBlocking }));
const shieldPlans = [];
for (const want of wants) {
  for (const status of shieldStatuses) {
    const plan = ss.planShieldSync(want, status);
    shieldPlans.push({ name: `${JSON.stringify(want)} / ${JSON.stringify(status)}`, want, status, plan, appliesMainShield: plan ? ss.appliesMainShield(plan, status) : null, firstShield: plan ? ba.mainShieldContext(plan, status) : null });
  }
}
const scheduleGate = [];
for (const storeReady of flags) for (const enabledReady of flags) for (const enabled of flags) for (const authorization of ['approved', 'denied', 'notDetermined', 'unavailable']) {
  const input = { storeReady, enabledReady, enabled, authorization };
  scheduleGate.push({ input, expect: ss.shouldSyncNativeSchedules(input) });
}
const blk = (id, over = {}) => ({ id, label: `Block ${id}`, startTime: '09:00', endTime: '17:00', days: [1, 2, 3, 4, 5], enabled: true, ...over });
const blockSets = {
  weekdays: [blk('a'), blk('b', { enabled: false }), blk('night', { startTime: '22:00', endTime: '06:00' })],
  weekend: [blk('sat', { days: [6], startTime: '10:00', endTime: '12:00' }), blk('overnight', { days: [0, 6], startTime: '23:00', endTime: '01:00' }), blk('equal', { startTime: '08:00', endTime: '08:00' }), blk('gap', { days: [0, 6], startTime: '01:30', endTime: '02:15' })],
  none: [],
};
const localMs = (y, mo, d, h, mi = 0) => new Date(y, mo - 1, d, h, mi).getTime();
const activeTimes = [
  ['monday morning', localMs(2026, 12, 7, 10)], ['monday at the start', localMs(2026, 12, 7, 9)], ['monday at the end', localMs(2026, 12, 7, 17)],
  ['monday night', localMs(2026, 12, 7, 23)], ['tuesday early', localMs(2026, 12, 8, 5)], ['tuesday at the end', localMs(2026, 12, 8, 6)],
  ['sunday morning', localMs(2026, 12, 6, 10)], ['saturday noon', localMs(2026, 12, 5, 12)], ['saturday night', localMs(2026, 12, 5, 23, 30)],
  ['sunday half past midnight', localMs(2026, 12, 6, 0, 30)], ['the november change, 1:30 the first time', localMs(2026, 11, 1, 1, 30)], ['the november change, 1:30 the second time', Date.UTC(2026, 10, 1, 6, 30)], ['the november change, night', localMs(2026, 11, 1, 23)],
  // 1 November 2026: 01:30 comes twice; a local constructor answers the first (daylight time), the second is 06:30 UTC.
  // 14 March 2027: 02:00 to 02:59 does not exist.
  ['the march change, 1:59', localMs(2027, 3, 14, 1, 59)], ['the march change, 3:00', localMs(2027, 3, 14, 3, 0)],
];
const activeSchedules = [];
for (const [setName, blocks] of Object.entries(blockSets)) {
  for (const [name, now] of activeTimes) {
    activeSchedules.push({ name: `${setName}: ${name}`, blocks, now, expect: fs.computeActiveSchedules(blocks, new Date(now)).map(b => b.id) });
  }
}
const btodo = (id, over = {}) => ({ id, title: `Task ${id}`, completed: false, date: '2026-12-07', priority: 'medium', isLocking: false, ...over });
const bdaily = (id, over = {}) => ({ id, title: `Daily ${id}`, emoji: '📚', targetDays: [1], isLocking: true, completedDates: [], ...over });
const pendingTasks = [btodo('t', { isLocking: true }), btodo('done', { isLocking: true, completed: true, date: '2026-12-09' }), btodo('future', { isLocking: true, date: '2027-01-04' }), btodo('past', { isLocking: true, date: '2026-12-01' }), btodo('plain')];
const pendingDailies = [bdaily('all', { targetDays: [1, 3] }), bdaily('nine', { time: '09:00' }), bdaily('six', { time: '18:00', targetDays: [1, 2], completedDates: ['2026-12-08'] }), bdaily('done', { time: '09:00', targetDays: [2], completedDates: ['2026-12-08', '2026-12-15'] }), bdaily('plain', { isLocking: false, time: '09:00' })];
const pendingDates = [['monday noon', '2026-12-07', localMs(2026, 12, 7, 12)], ['new year', '2027-01-01', localMs(2027, 1, 1, 0, 5)], ['the end of february', '2028-02-28', localMs(2028, 2, 28, 23)]]
  .map(([name, today, now]) => ({ name, today, now, expect: ba.pendingLockSchedules({ tasks: pendingTasks, dailies: pendingDailies, today, now: new Date(now) }) }));
const bblocks = [blk('a'), blk('b', { enabled: false }), blk('c', { startTime: '22:00', endTime: '06:00', note: 'kept as stored' })];
const scheduleActions = [
  ['add', { type: 'add', block: blk('n', { days: [] }) }],
  ['edit', { type: 'edit', id: 'a', updates: { label: 'Work', enabled: false } }],
  ['edit the one with an unknown field', { type: 'edit', id: 'c', updates: { label: 'Night' } }],
  ['edit unknown', { type: 'edit', id: 'z', updates: { label: 'x' } }],
  ['delete', { type: 'delete', id: 'a' }],
  ['delete unknown', { type: 'delete', id: 'z' }],
  ['toggle off', { type: 'toggle', id: 'a' }],
  ['toggle on', { type: 'toggle', id: 'b' }],
  ['toggle unknown', { type: 'toggle', id: 'z' }],
].map(([name, action]) => ({ name, action, expect: ba.applyScheduleAction(bblocks, action) }));
const bsession = (over = {}) => ({ id: 'f1', duration: 25, startedAt: '2026-12-07T10:00:00.000Z', endsAt: '2026-12-07T10:25:00.000Z', completed: false, ...over });
const startedAt = Date.parse('2026-12-07T10:00:00.000Z');
const focusEvents = {
  started: [undefined, 'try_now'].map(source => ({ source, expect: ba.focusStartedEvent(30, source) })),
  early: [['cancelled', 0], ['cancelled', 999], ['cancelled', 1000], ['cancelled', 3 * 60_000], ['start_failed', 10 * 60_000], ['start_failed', 90 * 60_000], ['cancelled', -1]]
    .map(([reason, offset]) => ({ reason, offset, expect: ba.focusEndedEarlyEvent(bsession(), reason, startedAt + offset) })),
  earlyOver: ba.focusEndedEarlyEvent(bsession({ completed: true }), 'cancelled', startedAt + 1000),
  completed: ba.focusEndedCompletedEvent(bsession()),
  report: [
    ['a session this build started', { id: 'f1', ended: false }, bsession()],
    ['already reported', { id: 'f1', ended: true }, bsession()],
    ['another session', { id: 'f2', ended: false }, bsession()],
    ['no marker', null, bsession()],
    ['cancelled', { id: 'f1', ended: false }, bsession({ completed: true })],
    ['no session', { id: 'f1', ended: false }, null],
  ].map(([name, marker, session]) => ({ name, marker, session, expect: ba.shouldReportFocusEnd(marker, session) })),
};
const bnoon = new Date(localMs(2026, 12, 7, 12));
const inputsCases = [
  ['locking, a block on', {}, bnoon],
  ['all done', { tasks: [btodo('t', { isLocking: true, completed: true })], dailies: [bdaily('d', { completedDates: ['2026-12-07'] })] }, bnoon],
  ['block off', {}, new Date(localMs(2026, 12, 7, 20))],
  ['focus running', { focusSession: bsession({ startedAt: bnoon.toISOString(), endsAt: new Date(localMs(2026, 12, 7, 12, 25)).toISOString() }) }, bnoon],
  ['focus over', { focusSession: bsession({ startedAt: new Date(localMs(2026, 12, 7, 11, 0)).toISOString(), endsAt: new Date(localMs(2026, 12, 7, 11, 25)).toISOString() }) }, bnoon],
  ['pass running', { emergencyPass: { date: '2026-12-07', expiresAt: bnoon.getTime() + 60_000 } }, bnoon],
  ['pass over', { emergencyPass: { date: '2026-12-07', expiresAt: bnoon.getTime() } }, bnoon],
  ['switch off', { enabled: false }, bnoon],
  ['a timed daily before its time', { tasks: [], dailies: [bdaily('late', { time: '21:00' })] }, bnoon],
  ['nothing today', { tasks: [], dailies: [], scheduledBlocks: [] }, bnoon],
].map(([name, over, now]) => {
  const input = { tasks: [btodo('t', { isLocking: true })], dailies: [bdaily('d')], scheduledBlocks: [blk('a')], focusSession: null, emergencyPass: null, enabled: true, today: '2026-12-07', now, ...over };
  return { name, input, expect: ba.blockerInputs(input), shields: ss.desiredShields(ba.blockerInputs(input)) };
});
const stodo = (id, over = {}) => ({ id, title: `Task ${id}`, completed: false, date: '2026-12-07', priority: 'medium', isLocking: true, ...over });
const screenItems = { tasks: [stodo('t1'), stodo('done', { completed: true }), stodo('other', { isLocking: false }), stodo('tomorrow', { date: '2026-12-08' })], dailies: [bdaily('d1', { time: '21:00' }), bdaily('d2', { completedDates: ['2026-12-07'] }), bdaily('plain', { isLocking: false }), bdaily('tuesday', { targetDays: [2] })] };
const screen = {
  today: '2026-12-07',
  now: bnoon.getTime(),
  items: { ...screenItems, expect: np.lockingItemsToday(screenItems.tasks, screenItems.dailies, '2026-12-07', bnoon, d => d.completedDates.includes('2026-12-07')) },
  progress: [[], [{ id: 'a', title: 'a', done: true }], [{ id: 'a', title: 'a', done: true }, { id: 'b', title: 'b', done: false }], [{ id: 'a', title: 'a', done: true }, { id: 'b', title: 'b', done: false }, { id: 'c', title: 'c', done: true }], [{ id: 'a', title: 'a', done: false }]]
    .map(items => ({ items, expect: np.lockingProgress(items) })),
  headers: [
    [{ allLockingDone: false, nextGate: null }, 2], [{ allLockingDone: true, nextGate: { time: '21:00' } }, 1], [{ allLockingDone: true, nextGate: null }, 2],
    [{ allLockingDone: true, nextGate: null }, 0], [{ allLockingDone: true, nextGate: {} }, 1],
  ].map(([lock, count]) => ({ lock, count, expect: np.headerLine(lock, count) })),
  switches: flags.flatMap(enabled => flags.map(blocking => ({ enabled, blocking, expect: np.switchLines(enabled, blocking) }))),
  advanced: flags.flatMap(strict => [[], [{}]].map(blocks => ({ strictEnabled: strict, blocks, expect: np.advancedOpenByDefault(strict, blocks) }))),
  auth: [
    ['nothing', null, 'approved'], ['granted', { outcome: 'granted' }, 'approved'], ['a failed tap', { outcome: 'failed', code: 'noPasscode', message: 'x' }, 'notDetermined'],
    ['a denied tap', { outcome: 'denied', code: 'canceled', message: 'x' }, 'approved'], ['denied status after a grant', { outcome: 'granted' }, 'denied'], ['denied status', null, 'denied'], ['not determined', null, 'notDetermined'],
  ].map(([name, last, authorization]) => ({ name, last, authorization, expect: np.authProblemKind(last, authorization) })),
};
// The block screen's snapshot (P3-04b, ShieldSnapshotBuilder.swift): src/lib/shieldSnapshot.ts, built in Swift for
// the first time. The first case is the golden shield-snapshot.v1.json's own input: the input of
// shieldSnapshot.test.ts, with its two zone-dependent values (`writtenAt` and `focusEndsAt`, which that suite pins
// before comparing) pinned here by taking UTC noon as `now`, so the builder is held to the very file the reader
// decodes (`expectFile` names it). The rest are the module's own cases: what is left out, clipped, capped and cleaned,
// and the D4 gate of shieldThemes.ts. Every `now` is epoch milliseconds; the Swift side rebuilds it in `timeZone`.
const sh = await load('src/lib/shieldSnapshot.ts');
const th = await load('src/lib/shieldThemes.ts');
const dt = await load('src/lib/date.ts');
const GOLDEN_NOW = Date.UTC(2026, 6, 20, 12);
const gday = offset => new Date(Date.UTC(2026, 6, 20 + offset, 12));
const gds = offset => dt.toLocalDateStr(gday(offset));
const snapTask = (id, o = {}) => ({ id, title: 'Task', completed: false, date: gds(0), priority: 'medium', isLocking: true, ...o });
const snapDaily = (id, o = {}) => ({ id, title: 'Daily', emoji: '', targetDays: [0, 1, 2, 3, 4, 5, 6], isLocking: true, completedDates: [], ...o });
const snapHabit = (id, o = {}) => ({ id, title: 'Habit', emoji: '', completedDates: [], color: '#FF6B35', targetDays: [0, 1, 2, 3, 4, 5, 6], ...o });
const goldenInput = {
  now: GOLDEN_NOW,
  tasks: [
    snapTask('task-invoice', { title: 'Send the invoice' }),
    snapTask('task-done', { title: 'Done already', completed: true }),
    snapTask('task-plain', { title: 'Not locking', isLocking: false }),
    snapTask('task-dentist', { title: 'Call the dentist', date: gds(1) }),
    snapTask('task-overdue', { title: 'Overdue', date: gds(-1) }),
  ],
  dailies: [
    snapDaily('daily-brush', { title: 'Brush teeth', emoji: '🦷', time: '21:30' }),
    snapDaily('daily-read', { title: 'Read 10 pages', emoji: '📚', completedDates: [gds(-1), gds(-2)] }),
    // Timed, and checked off only after a barcode scan: the one item with every field.
    snapDaily('daily-vitamins', { title: 'Take vitamins', emoji: '💊', time: '07:30', barcode: '4006381333931' }),
    // Due on the fourth day from the Monday the golden week starts on.
    snapDaily('daily-run', { title: 'Run', emoji: '🏃', targetDays: [4] }),
    snapDaily('daily-water', { title: 'Water plants', isLocking: false }),
  ],
  habits: [snapHabit('habit-read', { completedDates: [gds(0), gds(-1), gds(-2)] })],
  focusSession: { id: 'focus-1', duration: 25, startedAt: new Date(GOLDEN_NOW).toISOString(), endsAt: new Date(GOLDEN_NOW + 25 * 60_000).toISOString(), completed: false },
  scheduledBlocks: [
    { id: 's1', label: 'Work hours', startTime: '09:00', endTime: '17:00', days: [5, 1, 2, 3, 4, 1], enabled: true },
    { id: 's2', label: 'Late night', startTime: '23:00', endTime: '06:00', days: [0, 6], enabled: true },
    { id: 's3', label: 'Off', startTime: '10:00', endTime: '11:00', days: [1], enabled: false },
  ],
  strictEnabled: true,
  style: { theme: 'ocean', message: 'Back to work.' },
};
const emptySnapshotInput = now => ({ tasks: [], dailies: [], habits: [], focusSession: null, scheduledBlocks: [], strictEnabled: false, style: null, now });
// The other cases start from the Monday noon of the Blocker fixture (7 December 2026, America/New_York).
const noonMs = localMs(2026, 12, 7, 12);
const decTask = (id, o = {}) => snapTask(id, { date: '2026-12-07', ...o });
const decDaily = (id, o = {}) => snapDaily(id, { completedDates: [], ...o });
const sblock = (id, o = {}) => ({ id, label: `Block ${id}`, startTime: '09:00', endTime: '17:00', days: [1, 2, 3, 4, 5], enabled: true, ...o });
const snapshotCases = [
  ['nothing to say', {}],
  ['a session running', { focusSession: bsession({ startedAt: '2026-12-07T16:50:00.000Z', endsAt: '2026-12-07T17:15:00.000Z' }) }],
  ['a session that ran out', { focusSession: bsession() }],
  ['a session that was cancelled', { focusSession: bsession({ startedAt: '2026-12-07T16:50:00.000Z', endsAt: '2026-12-07T17:15:00.000Z', completed: true }) }],
  ['titles on one line, clipped without splitting an emoji', {
    tasks: [
      decTask('t-lines', { title: `  Line\none\t${'é'.repeat(80)}  ` }),
      decTask('t-emoji', { title: '🦷'.repeat(sh.SHIELD_TITLE_MAX + 5) }),
      decTask('t-short', { title: ' Plain ' }),
      decTask('t-done', { title: 'Done', completed: true }),
      decTask('t-plain', { title: 'Not locking', isLocking: false }),
      decTask('t-late', { title: 'Tomorrow', date: '2026-12-08' }),
    ],
    dailies: [
      decDaily('d-emoji', { title: 'Read', emoji: '📚' }),
      decDaily('d-bare', { title: 'Bare' }),
      decDaily('d-proof', { title: 'Odd time', time: '7pm', barcode: '4006381333931' }),
      decDaily('d-off', { title: 'Off', isLocking: false }),
      decDaily('d-done', { title: 'Done today', completedDates: ['2026-12-07'] }),
      decDaily('d-late', { title: 'Evening', time: '22:15' }),
      decDaily('d-early', { title: 'Early', time: '06:00' }),
    ],
  }],
  ['the item cap', { tasks: Array.from({ length: sh.SHIELD_ITEMS_MAX + 3 }, (_, i) => decTask(`t${i}`, { title: `T${i}` })) }],
  ['blocks with odd times, no days, repeated or out-of-range days, or switched off', {
    scheduledBlocks: [
      sblock('odd', { startTime: '9', endTime: '17:00' }),
      sblock('none', { days: [] }),
      sblock('off', { enabled: false }),
      sblock('repeat', { days: [1, 1, 7, -1, 3, 0, 6] }),
      sblock('labelled', { label: `L${'x'.repeat(sh.SHIELD_LABEL_MAX + 10)}` }),
      sblock('unlabelled', { label: null }),
    ],
  }],
  ['the best streak, today and tomorrow only', {
    dailies: [
      decDaily('d-three', { completedDates: ['2026-12-07', '2026-12-06', '2026-12-05'] }),
      decDaily('d-two', { completedDates: ['2026-12-06', '2026-12-05', '2026-12-04', '2026-12-03'] }),
    ],
    habits: [snapHabit('h-two', { completedDates: ['2026-12-06', '2026-12-05'] })],
  }],
  ['across the November change, in its repeated hour', { now: localMs(2026, 11, 1, 1, 30), tasks: [decTask('t', { date: '2026-11-01' })] }],
  ['over the turn of the year, at 23:30', { now: localMs(2026, 12, 31, 23, 30), tasks: [decTask('t', { date: '2026-12-31' })] }],
  ['strict on, a style for a subscriber', { strictEnabled: true, style: { theme: 'dusk', message: '' }, tasks: [decTask('t')] }],
].map(([name, over]) => {
  const input = { ...emptySnapshotInput(noonMs), ...over };
  return { name, input, expect: sh.buildShieldSnapshot({ ...input, now: new Date(input.now) }) };
});
const styleCases = [
  ['free: the default, whatever is saved', { theme: 'ocean', message: 'Back to it.' }, false],
  ['premium, the default theme, no message', { theme: 'ember', message: '' }, true],
  ['premium, a theme this build does not know, a message', { theme: 'nope', message: '  Back\n\tto   it.  ' }, true],
  ['premium, a theme, no message', { theme: 'dusk', message: '' }, true],
  ['premium, the default theme, a message', { theme: 'ember', message: 'Focus.' }, true],
].map(([name, prefs, isPremium]) => ({ name, prefs, isPremium, expect: th.effectiveShieldStyle(prefs, isPremium) }));
const messageCases = [
  ['one line, trimmed', '  Back\n\tto   it.  '],
  ['empty', ''],
  ['clipped at the limit', `a${'é'.repeat(th.SHIELD_MESSAGE_MAX)}`],
  ['an emoji at the edge', '🦷'.repeat(th.SHIELD_MESSAGE_MAX + 5)],
  ['trailing whitespace after the cut', `x${' '.repeat(5)}${'y'.repeat(th.SHIELD_MESSAGE_MAX)}`],
].map(([name, raw]) => ({ name, raw, expect: th.normalizeShieldMessage(raw) }));
// The first-selection rule and the switch, Strict Mode and picker events: `useScreenTime`'s `chooseApps` and
// `setEnabled` and `useStore`'s `setStrictEnabled`, which the port of `BlockerRules` decides and sends from native.
// The sources are the ones the web layer passes; a switch written with no source sends nothing.
const firstSelection = [];
for (const type of ['tasks', 'focus']) for (const count of [0, 1, 3]) for (const hadSelection of flags) for (const enabled of flags) {
  const input = { count, hadSelection, enabled, type };
  firstSelection.push({ input, expect: ba.firstSelectionEnablesBlocking(input) });
}
const switchEvents = [
  ['on, by the toggle', true, 'toggle'], ['off, by the toggle', false, 'toggle'], ['on, by itself', true, 'auto'],
  ['on, written silently', true], ['off, written silently', false],
].map(([name, value, source]) => (source ? { name, value, source, expect: ba.blockingSwitchEvent(value, source) } : { name, value, expect: ba.blockingSwitchEvent(value) }));
const strictEvents = flags.flatMap(before => flags.map(value => ({ before, value, expect: ba.strictModeEvent(before, value) })));
const pickerEvents = [['onboarding', 'tasks'], ['blocker', 'tasks'], ['focus', 'focus'], ['scheduled', 'tasks']]
  .flatMap(([source, type]) => [0, 1, 5].map(count => ({ source, type, count, expect: ba.appsPickerEvent(count, source, type) })));
const focusMarkers = flags.map(ended => ({ id: 'f1', ended, expect: ba.focusMarker('f1', ended) }));
const blockerOut = `${root}/src/lib/__fixtures__/blocker-rules.json`;
writeFileSync(blockerOut, JSON.stringify({
  _comment: 'Generated from src/lib/shieldSync.ts, src/lib/focusSessions.ts, src/lib/storeLogic.ts, src/lib/blockerActions.ts, src/lib/nativeBlockerPlan.ts, src/lib/shieldSnapshot.ts and src/lib/shieldThemes.ts by scripts/gen-fixtures.mjs, with TZ=' + BZONE + '. src/lib/blockerRules.fixture.test.ts holds the TypeScript to it; ShieldSync.swift, BlockerRules.swift, BlockerModel.swift and ShieldSnapshotBuilder.swift (P3-04b) are held to it. Times are epoch milliseconds.',
  timeZone: BZONE,
  shields: { desired: shieldDesired, plans: shieldPlans },
  scheduleGate,
  activeSchedules,
  pendingDates: { tasks: pendingTasks, dailies: pendingDailies, cases: pendingDates },
  scheduleActions: { blocks: bblocks, cases: scheduleActions },
  focus: { session: bsession(), events: focusEvents },
  inputs: inputsCases,
  events: { firstSelection, switch: switchEvents, strict: strictEvents, picker: pickerEvents, marker: focusMarkers },
  screen,
  snapshot: { golden: { input: goldenInput, expectFile: 'shield-snapshot.v1.json' }, cases: snapshotCases, styles: styleCases, messages: messageCases },
}, null, 2) + String.fromCharCode(10));
console.log(`wrote ${blockerOut}: ${shieldPlans.length} shield plans, ${scheduleGate.length} schedule gates, ${activeSchedules.length} block windows, ${pendingDates.length} pending-date sets, ${scheduleActions.length} schedule actions, ${firstSelection.length} first-selection cases, ${switchEvents.length} switch events, ${strictEvents.length} Strict Mode events, ${pickerEvents.length} picker events, ${snapshotCases.length} snapshot cases`);

// The Settings tab's rules (P3-06): the reminder ids of src/lib/reminderHash.ts,
// the lead and the quiet hours of src/lib/notificationTimes.ts, the validity
// rule of src/lib/backup.ts and the gate of src/lib/shieldThemes.ts, against
// Reminders.swift, BackupArchive.swift and ShieldSettingsRules.swift. Still in
// America/New_York: the deferred times are epoch milliseconds the Swift side
// rebuilds with that zone.
const rh = await load('src/lib/reminderHash.ts');
const nt = await load('src/lib/notificationTimes.ts');
const bk = await load('src/lib/backup.ts');
const SZONE = process.env.TZ;
// Daily ids are uuid strings, lowercase with dashes. The set includes the ones whose hash has the sign bit set
// (nearly all of a run of sequential uuids do), the empty string, and ids that are not ASCII, so the hash is
// read over UTF-16 code units as JavaScript does.
const uuidLike = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const hashedIds = [
  ...Array.from({ length: 24 }, (_, i) => uuidLike(i)),
  'd1a2b3c4-5e6f-4a7b-8c9d-0e1f2a3b4c5d', 'ffffffff-ffff-4fff-bfff-ffffffffffff', '12345678-90ab-cdef-0123-456789abcdef',
  '', 'a', 'ab', 'abc', '00', 'zzzz-zzzz-zzzz-zzzz-zzzzzzzzzzzz', 'x'.repeat(100),
  'café', '\u{1FAB7}', 'a\u{1FAB7}b', ' 1', '1 ',
];
const hashIds = hashedIds.map(id => ({ id, expect: rh.hashId(id) }));
const leads = [];
// Every minute of a day, as `[minuteOfDay, dayOffset, leadMinutes]` (a NaN minute is null in JSON).
const leadRow = time => { const { minuteOfDay, dayOffset, leadMinutes } = nt.computeLeadReminder(time); return { time, expect: [minuteOfDay, dayOffset, leadMinutes] }; };
for (let h = 0; h < 24; h++) for (let m = 0; m < 60; m++) {
  const time = `${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}`;
  leads.push(leadRow(time));
}
// The texts timeToMinutes reads otherwise: blank parts, spaces, a missing minute.
for (const time of ['', '9', '9:5', ' 9 : 05 ', '0:0', '00:00:30', '24:00', '23:59']) leads.push(leadRow(time));
const slocal = (y, mo, d, h, mi, s = 0, ms = 0) => new Date(y, mo - 1, d, h, mi, s, ms).getTime();
const deferCases = [
  ['midnight', slocal(2026, 12, 7, 0, 0, 0, 0)],
  ['ten past midnight', slocal(2026, 12, 7, 0, 10, 0, 0)],
  ['the last quiet minute', slocal(2026, 12, 7, 0, 29, 59, 999)],
  ['half past midnight', slocal(2026, 12, 7, 0, 30, 0, 0)],
  ['just after the quiet hours', slocal(2026, 12, 7, 0, 30, 0, 1)],
  ['three in the morning', slocal(2026, 12, 7, 3, 0)],
  ['noon', slocal(2026, 12, 7, 12, 0)],
  ['the end of the day', slocal(2026, 12, 7, 23, 59, 59, 999)],
  ['across the spring-forward change, before it', slocal(2026, 3, 8, 0, 15)],
  ['across the fall-back change, before it', slocal(2026, 11, 1, 0, 15)],
  ['the day after a change', slocal(2026, 3, 9, 0, 5)],
].map(([name, at]) => ({ name, at, expect: nt.deferOutOfQuietHours(new Date(at)).getTime() }));
// The validity rule reads a parsed value; the rows are the JSON text a file holds.
const backupTexts = [
  ['a full backup', { version: 1, exportedAt: '2026-11-19T20:00:00.000Z', tasks: [{ id: 't1', title: 'T', completed: false, date: '2026-12-06', priority: 'medium', isLocking: true }], habits: [], dailies: [{ id: 'd1', title: 'D', emoji: '', targetDays: [1], isLocking: true, completedDates: [], extra: 'kept' }] }],
  ['empty lists', { version: 1, exportedAt: '2026-11-19T20:00:00.000Z', tasks: [], habits: [], dailies: [] }],
  ['no version', { tasks: [], habits: [], dailies: [] }],
  ['another version', { version: 2, tasks: [], habits: [], dailies: [] }],
  ['unknown members', { version: 1, exportedAt: 'x', tasks: [], habits: [], dailies: [], junk: { a: [1] } }],
  ['no habits', { version: 1, tasks: [], dailies: [] }],
  ['habits is null', { version: 1, tasks: [], habits: null, dailies: [] }],
  ['habits is an object', { version: 1, tasks: [], habits: {}, dailies: [] }],
  ['tasks is a string', { version: 1, tasks: '[]', habits: [], dailies: [] }],
  ['dailies is a list of anything', { version: 1, tasks: [], habits: [], dailies: [1, 'two', null, { a: 1 }, []] }],
];
const backupValidity = [
  ...backupTexts.map(([name, value]) => ({ name, text: JSON.stringify(value), expect: bk.isBackupData(value) })),
  ...[['an array', '[]'], ['a string', '"backup"'], ['a number', '1'], ['nothing', 'null'], ['an empty object', '{}']]
    .map(([name, text]) => ({ name, text, expect: bk.isBackupData(JSON.parse(text)) })),
];
const themeUse = [...th.SHIELD_THEMES.map(t => t.id), 'nope', ''].flatMap(id => flags.map(isPremium => ({ id, isPremium, expect: th.canUseShieldTheme(id, isPremium) })));
const themeAccess = {
  themes: th.SHIELD_THEMES.map(t => ({ ...t, name: th.shieldThemeById(t.id).name })),
  premiumTheme: [...th.SHIELD_THEMES.map(t => t.id), 'nope', ''].map(id => ({ id, expect: th.isPremiumShieldTheme(id) })),
  byId: [...th.SHIELD_THEMES.map(t => t.id), 'nope', '', null, undefined].map(id => ({ id: id ?? null, expect: th.shieldThemeById(id).id })),
  use: themeUse,
  canMessage: flags.map(isPremium => ({ isPremium, expect: th.canSetShieldMessage(isPremium) })),
};
const settingsOut = `${root}/src/lib/__fixtures__/settings.json`;
// A lead row on one line (arrays of plain values too), so a table of every minute of a day stays readable.
const oneLineLeads = text => text.replace(/\{\n\s+"time": ("(?:[^"\\]|\\.)*"),\n\s+"expect": (\[[^\[\]]*\])\n\s+\}/g, '{ "time": $1, "expect": $2 }')
  .replace(/\[\n\s+([^\[\]{}]*?)\n\s+\]/g, (_, inner) => `[${inner.split(/,\n\s+/).join(', ')}]`);
writeFileSync(settingsOut, oneLineLeads(JSON.stringify({
  _comment: 'Generated from src/lib/reminderHash.ts, src/lib/notificationTimes.ts, src/lib/backup.ts and src/lib/shieldThemes.ts by scripts/gen-fixtures.mjs, with TZ=' + SZONE + '. src/lib/settings.fixture.test.ts holds the TypeScript to it; Reminders.swift, BackupArchive.swift and ShieldSettingsRules.swift (P3-06) are held to it. The deferred times are epoch milliseconds.',
  timeZone: SZONE,
  leadMinutes: nt.REMINDER_LEAD_MINUTES,
  quietHours: { start: nt.QUIET_HOURS_START, end: nt.QUIET_HOURS_END },
  hashIds,
  leads,
  defers: deferCases,
  backupValidity,
  themes: themeAccess,
}, null, 2)) + String.fromCharCode(10));
console.log(`wrote ${settingsOut}: ${hashIds.length} hashed ids, ${leads.length} lead reminders, ${deferCases.length} deferred times, ${backupValidity.length} backup texts, ${themeUse.length} theme uses`);
