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
const offers = [];
for (const [name, plans] of planSets) for (const entry of ['day7', 'user']) for (const isPremium of [false, true]) {
  offers.push({ name, entry, isPremium, plans, expect: wr.weeklyReportOffer({ entry, isPremium, plans }) });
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
  attempts, weeks, offers, buckets, blocks, paywallSource: wr.WEEKLY_REPORT_PAYWALL_SOURCE,
}, null, 2) + String.fromCharCode(10));
console.log(`wrote ${weeklyOut}: ${weeks.length} weeks, ${offers.length} offers, ${blocks.length} day-7 checks`);
