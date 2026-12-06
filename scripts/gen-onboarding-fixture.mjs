// Regenerates src/lib/__fixtures__/onboarding-flow.json from the TypeScript
// reference, src/lib/nativeOnboardingPlan.ts (roadmap P2-04b1). Both
// src/lib/nativeOnboardingPlan.test.ts and ios/App/TaskLockTests/OnboardingFlowTests.swift
// hold their implementation to the file, so change a rule in the module,
// add its cases below, and run:
//
//   node scripts/gen-onboarding-fixture.mjs
import { writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';

const root = fileURLToPath(new URL('..', import.meta.url));
async function load(entry) {
  const bundled = await build({
    entryPoints: [`${root}/${entry}`],
    bundle: true, format: 'esm', platform: 'node', write: false, logLevel: 'warning',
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
  _comment: 'Generated from src/lib/nativeOnboardingPlan.ts by scripts/gen-onboarding-fixture.mjs. Both src/lib/nativeOnboardingPlan.test.ts and ios/App/TaskLockTests/OnboardingFlowTests.swift hold their implementation to it. An absent member is absent in the state.',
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
  _comment: 'Generated from src/lib/screenTimeAuth.ts by scripts/gen-onboarding-fixture.mjs. ios/App/TaskLockTests/ScreenTimeAuthClassifierTests.swift holds the Swift port to it. An absent member is absent.',
  appName: APP_DISPLAY_NAME,
  cases: authCases,
}, null, 2) + String.fromCharCode(10));
console.log(`wrote ${authOut}: ${authCases.length} cases`);
